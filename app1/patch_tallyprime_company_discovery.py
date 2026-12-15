import os
import re

agent_path = r"D:\app001\tally_sync_agent\agent.py"

with open(agent_path, "r", encoding="utf-8") as f:
    code = f.read()

old_test_conn_start = code.find("def test_connection(self):")
assert old_test_conn_start != -1, "test_connection not found"

old_fetch_start = code.find("def fetch_all_data(self):", old_test_conn_start)
assert old_fetch_start != -1, "fetch_all_data not found"

new_test_connection = '''def test_connection(self):
        """
        Tests connection to local Tally XML server.
        Uses TallyPrime TDL Collection to reliably detect open companies.
        Distinguishes between:
        - Connection refused (server not enabled / Tally closed)
        - Connected with active company
        - Connected but no company loaded
        """
        ping_xml = """<ENVELOPE>
  <HEADER>
    <VERSION>1</VERSION>
    <TALLYREQUEST>Export</TALLYREQUEST>
    <TYPE>Collection</TYPE>
    <ID>Company Collection</ID>
  </HEADER>
  <BODY>
    <DESC>
      <STATICVARIABLES>
        <SVEXPORTFORMAT>$$SysName:XML</SVEXPORTFORMAT>
      </STATICVARIABLES>
      <TDL>
        <TDLMESSAGE>
          <COLLECTION NAME="Company Collection" ISINITIALIZE="Yes">
            <TYPE>Company</TYPE>
            <NATIVEMETHOD>Name</NATIVEMETHOD>
          </COLLECTION>
        </TDLMESSAGE>
      </TDL>
    </DESC>
  </BODY>
</ENVELOPE>"""
        try:
            resp = requests.post(self.tally_url, data=ping_xml.encode('utf-8'), headers={"Content-Type": "text/xml"}, timeout=4)
            if resp.status_code == 200:
                cleaned = sanitize_tally_xml(resp.content)
                companies = []
                try:
                    root = ET.fromstring(cleaned)
                    for comp in root.findall(".//COLLECTION/COMPANY"):
                        name = comp.get("NAME") or comp.findtext("NAME") or ""
                        if name and name.strip() and name.strip() not in companies:
                            companies.append(name.strip())
                    if not companies:
                        for comp in root.findall(".//COMPANYNAME"):
                            if comp.text and comp.text.strip():
                                companies.append(comp.text.strip())
                except Exception as pe:
                    logger.warning(f"Could not parse company list XML: {pe}")
                return {
                    "ok": True,
                    "company_count": len(companies),
                    "companies": companies,
                    "active_company": companies[0] if companies else None
                }
            return {"ok": False, "error": f"HTTP {resp.status_code}", "companies": []}
        except requests.exceptions.ConnectionError:
            return {"ok": False, "error": "connection_refused", "companies": []}
        except Exception as e:
            return {"ok": False, "error": str(e), "companies": []}

    '''

code = code[:old_test_conn_start] + new_test_connection + code[old_fetch_start:]

with open(agent_path, "w", encoding="utf-8") as f:
    f.write(code)

print("TallyPrime company discovery successfully patched in agent.py!")
