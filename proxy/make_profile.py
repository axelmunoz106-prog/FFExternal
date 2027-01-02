"""Genera proxy/ca.mobileconfig con el certificado raiz de mitmproxy.

Se ejecuta en el workflow (y a mano si hace falta) cuando la CA ya existe en
proxy/ca/mitmproxy-ca-cert.pem. El perfil queda en el repo para instalarlo
una sola vez en el iPhone.
"""

import base64
from pathlib import Path

ROOT = Path(__file__).resolve().parent
CERT = ROOT / "ca" / "mitmproxy-ca-cert.pem"
OUT = ROOT / "ca.mobileconfig"

PERFIL = """<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>PayloadContent</key><array><dict>
<key>PayloadCertificateFileName</key><string>FFProxyCA.cer</string>
<key>PayloadDescription</key><string>Certificado raiz del proxy de Free Fire</string>
<key>PayloadDisplayName</key><string>FF Proxy CA</string>
<key>PayloadIdentifier</key><string>com.ffexternal.proxy.ca</string>
<key>PayloadType</key><string>com.apple.security.root</string>
<key>PayloadUUID</key><string>4C1A0F4E-1E4B-4C2B-9C6E-2A6B7A8D9E01</string>
<key>PayloadVersion</key><integer>1</integer>
<key>PayloadContent</key><data>%s</data>
</dict></array>
<key>PayloadDisplayName</key><string>FF Proxy CA</string>
<key>PayloadIdentifier</key><string>com.ffexternal.proxy</string>
<key>PayloadType</key><string>Configuration</string>
<key>PayloadUUID</key><string>4C1A0F4E-1E4B-4C2B-9C6E-2A6B7A8D9E02</string>
<key>PayloadVersion</key><integer>1</integer>
</dict></plist>
"""


def main():
    if not CERT.exists():
        print("no existe %s" % CERT)
        return 1
    b64 = base64.b64encode(CERT.read_bytes()).decode()
    OUT.write_bytes((PERFIL % b64).encode())
    print("escrito %s (%d bytes)" % (OUT, OUT.stat().st_size))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
