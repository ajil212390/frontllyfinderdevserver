with open('D:/app001/tally_sync_agent/agent.py', 'r', encoding='utf-8') as f:
    content = f.read()

# 1. Update CONFIG_PATH definition
old_cfg_def = '''BASE_DIR = os.path.dirname(os.path.abspath(sys.argv[0]))
CONFIG_PATH = os.path.join(BASE_DIR, "config.json")
DEFAULT_BACKEND = "https://179.197.242.241"'''

new_cfg_def = '''def get_config_path():
    candidates = [
        os.path.join(os.path.dirname(os.path.abspath(sys.argv[0])), "config.json"),
        os.path.join(os.path.dirname(os.path.abspath(sys.argv[0])), "..", "config.json"),
        os.path.join("D:\\\\app001\\\\tally_sync_agent", "config.json"),
        os.path.join("D:\\\\app001\\\\tally_sync_agent\\\\dist", "config.json"),
        os.path.join(os.environ.get("APPDATA", ""), "FrontllyTallySync", "config.json"),
    ]
    for c in candidates:
        if os.path.exists(c):
            return os.path.abspath(c)
    return candidates[0]

CONFIG_PATH = get_config_path()
DEFAULT_BACKEND = "https://179.197.242.241"'''

assert old_cfg_def in content, "old_cfg_def not found"
content = content.replace(old_cfg_def, new_cfg_def)

# 2. Update load_config
old_load_cfg = '''def load_config():
    if os.path.exists(CONFIG_PATH):
        try:
            with open(CONFIG_PATH, "r", encoding="utf-8") as f:'''

new_load_cfg = '''def load_config():
    p = get_config_path()
    if os.path.exists(p):
        try:
            with open(p, "r", encoding="utf-8") as f:'''

assert old_load_cfg in content, "old_load_cfg not found"
content = content.replace(old_load_cfg, new_load_cfg)

# 3. Update on_sync_now to give instant desktop feedback
old_sync_now = '''    def on_sync_now(self, icon, item):
        threading.Thread(target=self.perform_sync, daemon=True).start()'''

new_sync_now = '''    def on_sync_now(self, icon, item):
        logger.info("User clicked 'Sync Now' in tray menu.")
        if self.icon:
            try:
                cname = self.config.get("company_name", f"Company #{self.config.get('company_id')}")
                self.icon.notify("Connecting to Tally and syncing...", title=f"Frontlly: {cname}")
            except Exception:
                pass
        threading.Thread(target=self.perform_sync, daemon=True).start()'''

assert old_sync_now in content, "old_sync_now not found"
content = content.replace(old_sync_now, new_sync_now)

# 4. Notify on successful sync in perform_sync
old_sync_succ = '''                self.last_status = f"Synced {data.get('processed_total', 0)} bills"
                logger.info(f"Sync successful: {self.last_status}")
                self.update_tray(status="active")
                return True'''

new_sync_succ = '''                total_synced = len(s_bills) + len(c_bills)
                self.last_status = f"Synced {total_synced} items"
                logger.info(f"Sync successful: {self.last_status}")
                self.update_tray(status="active")
                if self.icon:
                    try:
                        cname = self.config.get("company_name", f"Company #{self.config.get('company_id')}")
                        self.icon.notify(f"Sync successful! {total_synced} bills and vouchers updated.", title=f"Frontlly: {cname}")
                    except Exception:
                        pass
                return True'''

assert old_sync_succ in content, "old_sync_succ not found"
content = content.replace(old_sync_succ, new_sync_succ)

with open('D:/app001/tally_sync_agent/agent.py', 'w', encoding='utf-8') as f:
    f.write(content)

print("Successfully updated agent.py with multi-path config search and tray notifications!")
