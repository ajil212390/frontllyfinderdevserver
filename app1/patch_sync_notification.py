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
        self.has_active_company = False

        if self.config.get("auto_start_on_boot", True):
            set_windows_autostart(True)

    def notify_user(self, message, title=None):
        """
        Displays a native Windows toast notification via system tray icon.
        """
        if self.icon:
            try:
                cname = self.config.get("company_name", f"Company #{self.config.get('company_id')}")
                notif_title = title or f"Frontlly: {cname}"
                self.icon.notify(message, title=notif_title)
            except Exception as e:
                logger.warning(f"Could not show desktop notification: {e}")

    def _clean_err(self, err):
        err_s = str(err).lower()
        if "refused" in err_s or "10061" in err_s or "closed" in err_s:
            return "Tally Closed / Offline"
        elif "timed out" in err_s or "timeout" in err_s:
            return "Tally Busy / Timeout"
        return "Tally Offline"

    def _is_tally_port_open(self, timeout=0.8):
        """
        Pure TCP ping (sends 0 bytes to Tally).
        Completely safe and never interrupts Tally startup or license screens.
        """
        import socket
        try:
            parsed = urllib.parse.urlparse(self.config.get("tally_url", "http://localhost:9000"))
            host = parsed.hostname or "127.0.0.1"
            port = parsed.port or 9000
            with socket.create_connection((host, port), timeout=timeout):
                return True
        except Exception:
            return False

    def perform_sync(self, is_manual=False):
        if self._syncing:
            if is_manual:
                self.notify_user("Sync is already running, please wait a moment...")
            return False
        self._syncing = True
        try:
            logger.info("Starting synchronization cycle...")
            backend_url = self.config.get("backend_url", DEFAULT_BACKEND).rstrip("/")
            sync_api_url = f"{backend_url}/api/tally/sync/"

            if not self._is_tally_port_open():
                self.is_connected = False
                self.has_active_company = False
                self.last_status = "Tally Closed / Offline"
                logger.warning(f"Skipping sync: {self.last_status}")
                self.update_tray(status="offline")
                if is_manual:
                    self.notify_user("Cannot sync: Tally is closed or port 9000 is disabled.")
                return False

            conn_state = self.tally.test_connection()
            if not conn_state.get("ok"):
                self.is_connected = False
                self.has_active_company = False
                err = conn_state.get("error", "offline")
                self.last_status = self._clean_err(err)
                logger.warning(f"Skipping sync: {self.last_status} ({err})")
                self.update_tray(status="offline")
                if is_manual:
                    self.notify_user(f"Cannot sync: {self.last_status}")
                return False

            companies = conn_state.get("companies", [])
            if not companies:
                self.is_connected = True
                self.has_active_company = False
                self.last_status = "Tally Open (No Company)"
                logger.info("Tally is open but no company is loaded yet.")
                self.update_tray(status="offline")
                if is_manual:
                    self.notify_user("Cannot sync: Please open your company in TallyPrime.")
                return False

            self.is_connected = True
            self.has_active_company = True
            data = self.tally.fetch_all_data()
            s_bills = data.get("supplier_bills", [])
            c_bills = data.get("customer_bills", [])
            prods = data.get("products", [])

            if not s_bills and not c_bills and not prods:
                logger.info("No bills or products found in active Tally company.")
                self.last_sync_time = datetime.now().strftime("%H:%M:%S")
                self.last_status = "Synced (0 Items)"
                self.update_tray(status="active")
                self.notify_user("Sync successful! All bills & vouchers are up to date.")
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
                # Give a 0.3s breath so the connecting toast cleanly transitions to success
                time.sleep(0.3)
                self.notify_user(f"Sync successful! {total_synced} bills and vouchers updated.")
                return True
            else:
                self.last_status = f"Backend HTTP {resp.status_code}"
                logger.error(f"Backend rejected sync: {resp.text}")
                self.update_tray(status="offline")
                self.notify_user(f"Sync failed: Backend error {resp.status_code}")
                return False
        except Exception as e:
            self.last_status = "Connection Error"
            logger.error(f"Failed to post to backend: {e}")
            self.update_tray(status="offline")
            self.notify_user("Sync failed: Cannot connect to cloud server.")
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
                self.icon.title = tip[:80]
            except Exception as e:
                logger.error(f"Tray update exception: {e}")

    def heartbeat_loop(self):
        """
        Passive and safe heartbeat loop:
        1. Uses lightweight TCP port test (0 bytes sent to Tally).
        2. Never interrupts Tally startup / License dialog screens.
        3. When Tally starts up, waits for Tally to settle before querying company list.
        4. Updates tray instantly without causing Tally memory violations.
        """
        time.sleep(3)
        was_port_open = False
        while self.running:
            try:
                port_open = self._is_tally_port_open()

                if not port_open:
                    if was_port_open or self.last_status == "Ready":
                        was_port_open = False
                        self.is_connected = False
                        self.has_active_company = False
                        self.last_status = "Tally Closed / Offline"
                        logger.info("Tally port closed: Tray updated to Offline.")
                        self.update_tray(status="offline")
                else:
                    if not was_port_open:
                        was_port_open = True
                        logger.info("Tally process port detected OPEN. Giving Tally 6s to settle UI / License...")
                        time.sleep(6)

                    conn_state = self.tally.test_connection()
                    if conn_state.get("ok"):
                        companies = conn_state.get("companies", [])
                        if companies:
                            comp = conn_state.get("active_company") or companies[0]
                            if not self.has_active_company:
                                self.is_connected = True
                                self.has_active_company = True
                                logger.info(f"Tally Active Company loaded: {comp}")
                                if "Synced" not in self.last_status:
                                    self.last_status = f"Connected ({comp[:12]})"
                                self.update_tray(status="active")
                                threading.Thread(target=self.perform_sync, args=(False,), daemon=True).start()
                        else:
                            self.has_active_company = False
                            if self.last_status != "Tally Open (No Company)":
                                self.last_status = "Tally Open (No Company)"
                                logger.info("Tally is open, but waiting for company selection.")
                                self.update_tray(status="offline")
                    else:
                        err = conn_state.get("error", "offline")
                        self.last_status = self._clean_err(err)
                        self.update_tray(status="offline")
            except Exception as e:
                logger.debug(f"Heartbeat loop exception: {e}")

            for _ in range(6):
                if not self.running:
                    break
                time.sleep(1)

    def sync_loop(self):
        interval_secs = max(60, int(self.config.get("sync_interval_minutes", 15)) * 60)
        time.sleep(5)
        if self._is_tally_port_open():
            self.perform_sync(is_manual=False)
        
        while self.running:
            for _ in range(interval_secs):
                if not self.running:
                    break
                time.sleep(1)
            if self.running and self._is_tally_port_open():
                self.perform_sync(is_manual=False)

    def on_sync_now(self, icon, item):
        logger.info("User clicked 'Sync Now' in tray menu.")
        self.notify_user("Connecting to Tally and syncing...")
        threading.Thread(target=self.perform_sync, args=(True,), daemon=True).start()

    def on_reconfigure(self, icon, item):
        def _open():
            srv = SetupWebServer(port=9099)
            new_cfg = srv.start_and_wait()
            if new_cfg:
                self.config = new_cfg
                self.tally = TallyConnector(tally_url=self.config.get("tally_url", "http://localhost:9000"))
                self.perform_sync(is_manual=True)
        threading.Thread(target=_open, daemon=True).start()

    def on_quit(self, icon, item):
        logger.info("Shutting down Frontlly Tally Sync Agent...")
        self.running = False
        icon.stop()

    def run(self):
        port_open = self._is_tally_port_open()
        cname = self.config.get("company_name", f"Company #{self.config.get('company_id')}")
        
        if port_open:
            initial_status = "active"
            self.last_status = "Tally Connected"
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

print("Sync notification patch applied successfully!")
