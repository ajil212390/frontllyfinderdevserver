import requests
import xml.etree.ElementTree as ET

# 1. Standard Tally Collection for active company
req_collection = """<ENVELOPE>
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

# 2. Or using $$CurrentCompany formula
req_formula = """<ENVELOPE>
  <HEADER>
    <VERSION>1</VERSION>
    <TALLYREQUEST>Export</TALLYREQUEST>
    <TYPE>Data</TYPE>
    <ID>Current Company</ID>
  </HEADER>
  <BODY>
    <DESC>
      <STATICVARIABLES>
        <SVEXPORTFORMAT>$$SysName:XML</SVEXPORTFORMAT>
      </STATICVARIABLES>
      <TDL>
        <TDLMESSAGE>
          <REPORT NAME="Current Company">
            <FORMS>Current Company Form</FORMS>
          </REPORT>
          <FORM NAME="Current Company Form">
            <PARTS>Current Company Part</PARTS>
          </FORM>
          <PART NAME="Current Company Part">
            <LINES>Current Company Line</LINES>
          </PART>
          <LINE NAME="Current Company Line">
            <FIELDS>Current Company Field</FIELDS>
          </LINE>
          <FIELD NAME="Current Company Field">
            <SET>$$CurrentCompany</SET>
          </FIELD>
        </TDLMESSAGE>
      </TDL>
    </DESC>
  </BODY>
</ENVELOPE>"""

# 3. Simple test with $$CurrentCompany static variable export
req_sysinfo = """<ENVELOPE>
  <HEADER>
    <TALLYREQUEST>Export Data</TALLYREQUEST>
  </HEADER>
  <BODY>
    <EXPORTDATA>
      <REQUESTDESC>
        <REPORTNAME>List of Companies</REPORTNAME>
        <STATICVARIABLES>
          <SVEXPORTFORMAT>$$SysName:XML</SVEXPORTFORMAT>
        </STATICVARIABLES>
      </REQUESTDESC>
    </EXPORTDATA>
  </BODY>
</ENVELOPE>"""

for name, payload in [("Collection", req_collection), ("Formula", req_formula), ("Report", req_sysinfo)]:
    try:
        r = requests.post("http://localhost:9000", data=payload.encode('utf-8'), timeout=5)
        print(f"=== {name} (Status: {r.status_code}, Length: {len(r.content)}) ===")
        print(r.text[:400])
    except Exception as e:
        print(f"Error for {name}: {e}")
