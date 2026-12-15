import os

agent_path = r"D:\app001\tally_sync_agent\agent.py"

with open(agent_path, "r", encoding="utf-8") as f:
    code = f.read()

start_idx = code.find("class SyncAgentApp:")
assert start_idx != -1, "class SyncAgentApp not found"

new_sync_agent_app = '''class SyncAgentApp:
    def __init__(self, config):
        self.config = config
        self.tally = TallyConnector(tally_url=self.config.get("tally_url", "http://localhost:9000"))
        self.running = True
        self.last_sync_time = "Never"
        self.last_status = "Ready"
        self.icon = None
        self._syncing = False
        self.is_connected = False

        if self.config.get("auto_start_on_boot", True):
            set_windows_autostart(True)

    def _clean_err(self, err):
        err_s = str(err).lower()
        if "refused" in err_s or "10061" in err_s or "closed" in err_s:
            return "Tally Closed / Offline"
        elif "timed out" in err_s or "timeout" in err_s:
            return "Tally Timeout"
        return "Tally Offline"

    def perform_sync(self):
        if self._syncing:
            return False
        self._syncing = True
        try:
            logger.info("Starting synchronization cycle...")
            backend_url = self.config.get("backend_url", DEFAULT_BACKEND).rstrip("/")
            sync_api_url = f"{backend_url}/api/tally/sync/"

            conn_state = self.tally.test_connection()
            if not conn_state.get("ok"):
                self.is_connected = False
                err = conn_state.get("error", "offline")
                self.last_status = self._clean_err(err)
                logger.warning(f"Skipping sync: {self.last_status} ({err})")
                self.update_tray(status="offline")
                return False

            self.is_connected = True
            data = self.tally.fetch_all_data()
            s_bills = data.get("supplier_bills", [])
            c_bills = data.get("customer_bills", [])
            prods = data.get("products", [])

            if not s_bills and not c_bills and not prods:
                logger.info("No bills or products found in active Tally company.")
                self.last_status = "Synced (0 Items)"
                self.update_tray(status="active")
                return True

            payload = {
                "company_id": self.config.get("company_id"),
                "company_phone": str(self.config.get("company_phone")),
                "supplier_bills": s_bills,
                "customer_bills": c_bills,
                "products": prods
            }

            resp = requests.post(sync_api_url, json=payload, timeout=20)
            if resp.status_code == 200:
                self.last_sync_time = datetime.now().strftime("%H:%M:%S")
                total_synced = len(s_bills) + len(c_bills)
                self.last_status = f"Synced {total_synced} items"
                logger.info(f"Sync successful: {self.last_status}")
                self.update_tray(status="active")
                if self.icon:
                    try:
                        cname = self.config.get("company_name", f"Company #{self.config.get('company_id')}")
                        self.icon.notify(f"Sync successful! {total_synced} bills and vouchers updated.", title=f"Frontlly: {cname}")
                    except Exception:
                        pass
                return True
            else:
                self.last_status = f"Backend HTTP {resp.status_code}"
                logger.error(f"Backend rejected sync: {resp.text}")
                self.update_tray(status="offline")
                return False
        except Exception as e:
            self.last_status = "Connection Error"
            logger.error(f"Failed to post to backend: {e}")
            self.update_tray(status="offline")
            return False
        finally:
            self._syncing = False

    def update_tray(self, status="active"):
        if self.icon:
            try:
                self.icon.icon = create_tray_icon(status)
                cname = str(self.config.get("company_name", f"Company #{self.config.get('company_id')}"))[:18]
                stat = str(self.last_status)[:22]
                last = str(self.last_sync_time)[:10]
                tip = f"Frontlly: {cname}\\nStatus: {stat}\\nLast: {last}"
                # Win32 NOTIFYICONDATAW buffer limit is 128 characters
                self.icon.title = tip[:80]
            except Exception as e:
                logger.error(f"Tray update exception: {e}")

    def heartbeat_loop(self):
        """
        Continuously polls Tally port 9000 every 4 seconds.
        Instantly turns tray icon RED / OFFLINE when Tally is closed.
        Instantly turns tray icon GREEN / ACTIVE and triggers sync when Tally is opened.
        """
        time.sleep(2)
        while self.running:
            try:
                conn_state = self.tally.test_connection()
                is_ok = conn_state.get("ok", False)
                
                if is_ok:
                    if not self.is_connected:
                        self.is_connected = True
                        comp = conn_state.get("active_company") or self.config.get("company_name", "")
                        logger.info(f"Tally connection detected ONLINE (Active company: {comp}).")
                        if "Synced" not in self.last_status:
                            self.last_status = f"Connected ({comp[:12]})"
                        self.update_tray(status="active")
                        threading.Thread(target=self.perform_sync, daemon=True).start()
                else:
                    if self.is_connected or self.last_status == "Ready":
                        self.is_connected = False
                        err = conn_state.get("error", "closed")
                        self.last_status = self._clean_err(err)
                        logger.info(f"Tally state changed: {self.last_status}")
                        self.update_tray(status="offline")
            except Exception as e:
                logger.debug(f"Heartbeat loop exception: {e}")

            for _ in range(4):
                if not self.running:
                    break
                time.sleep(1)

    def sync_loop(self):
        interval_secs = max(60, int(self.config.get("sync_interval_minutes", 15)) * 60)
        time.sleep(3)
        self.perform_sync()
        
        while self.running:
            for _ in range(interval_secs):
                if not self.running:
                    break
                time.sleep(1)
            if self.running:
                self.perform_sync()

    def on_sync_now(self, icon, item):
        logger.info("User clicked 'Sync Now' in tray menu.")
        if self.icon:
            try:
                cname = self.config.get("company_name", f"Company #{self.config.get('company_id')}")
                self.icon.notify("Connecting to Tally and syncing...", title=f"Frontlly: {cname}")
            except Exception:
                pass
        threading.Thread(target=self.perform_sync, daemon=True).start()

    def on_reconfigure(self, icon, item):
        def _open():
            srv = SetupWebServer(port=9099)
            new_cfg = srv.start_and_wait()
            if new_cfg:
                self.config = new_cfg
                self.tally = TallyConnector(tally_url=self.config.get("tally_url", "http://localhost:9000"))
                self.perform_sync()
        threading.Thread(target=_open, daemon=True).start()

    def on_quit(self, icon, item):
        logger.info("Shutting down Frontlly Tally Sync Agent...")
        self.running = False
        icon.stop()

    def run(self):
        conn_init = self.tally.test_connection()
        self.is_connected = conn_init.get("ok", False)
        cname = self.config.get("company_name", f"Company #{self.config.get('company_id')}")
        
        if self.is_connected:
            initial_status = "active"
            act_comp = conn_init.get("active_company") or cname
            self.last_status = f"Connected ({act_comp[:12]})"
        else:
            initial_status = "offline"
            self.last_status = "Tally Closed / Offline"

        worker = threading.Thread(target=self.sync_loop, daemon=True)
        worker.start()

        heartbeat = threading.Thread(target=self.heartbeat_loop, daemon=True)
        heartbeat.start()

        menu = Menu(
            item(f"🏢 Store: {cname}", lambda icon, item: None, enabled=False),
            item(lambda item: f"Last Synced: {self.last_sync_time}", lambda icon, item: None, enabled=False),
            item("🔄 Sync Now", self.on_sync_now),
            item("⚙️ Switch / Reconfigure Store", self.on_reconfigure),
            Menu.SEPARATOR,
            item("❌ Exit", self.on_quit)
        )

        stat_short = self.last_status[:20]
        init_tip = f"Frontlly: {cname[:18]}\\nStatus: {stat_short}\\nLast: {self.last_sync_time}"[:80]

        self.icon = pystray.Icon(
            "FrontllyTallySync",
            create_tray_icon(initial_status),
            init_tip,
            menu=menu
        )
        logger.info(f"System Tray initialized for store: {cname} (Initial status: {initial_status}). Running in background.")
        self.icon.run()
'''

main_idx = code.find("def main():", start_idx)
if main_idx == -1:
    main_idx = code.find("if __name__ ==", start_idx)

assert main_idx != -1, "main block not found"

updated_code = code[:start_idx] + new_sync_agent_app + "\n\n" + code[main_idx:]

with open(agent_path, "w", encoding="utf-8") as f:
    f.write(updated_code)

print("agent.py successfully patched with safe title truncation and clean status strings!")
