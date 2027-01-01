#!/usr/bin/env python3
"""Clona el "codepatch" de ROMEFFHX IOS para hacer nuestra versión sin key.

El perfil DNS manda el hotupdate de Free Fire al proxy MITM de ROMEFFHX
(185.87.255.208). El proxy sirve versioninfo/fileinfo y los archivos
parcheados (codepatch/assembly-csharp-patch, avatar/assetindexer) en
/live/ABHotUpdates/ios/<versión>/...  Este script baja esos archivos por el
proxy y por el CDN real, los compara y busca dentro los textos de la licencia
(/api/v1/license, hwid, ROME, ...). Con el archivo parcheado en la mano se
puede quitar la comprobación y repartirlo con FF External.

  capture [version] [carpeta]   baja y compara (version por defecto 1.135.11)
  status [version]              mira si el proxy está en mantenimiento

Sólo usa la biblioteca estándar de Python 3.
"""

import hashlib
import os
import re
import socket
import ssl
import sys

PROXY_IP = "185.87.255.208"
CDN_HOST = "dl-core.cdn.freefiremobile.com"
VERSION_HOST = "version.ggwhitehawk.com"
UA = "UnityPlayer/2018.4.12f1 (UnityWebRequest/1.0, libcurl/8.5.0-DEV)"
FILES = [
    "/live/ABHotUpdates/ios/{v}/versioninfo",
    "/live/ABHotUpdates/ios/{v}/fileinfo",
    "/live/ABHotUpdates/ios/{v}/codepatch/assembly-csharp-patch",
    "/live/ABHotUpdates/ios/{v}/avatar/assetindexer",
]
MARKERS = ["api/v1/license", "license", "hwid", "ROMEOFFHX", "sslip", "185.87",
           "validate", "heartbeat", "session_token", "api/v1"]


def fetch(ip, sni, path, limit=8000000):
    ctx = ssl._create_unverified_context()
    sock = ctx.wrap_socket(socket.create_connection((ip, 443), timeout=15), server_hostname=sni)
    req = "GET %s HTTP/1.1\r\nHost: %s\r\nUser-Agent: %s\r\nAccept: */*\r\nConnection: close\r\n\r\n" % (path, sni, UA)
    sock.sendall(req.encode())
    out = b""
    while len(out) < limit:
        chunk = sock.recv(65536)
        if not chunk:
            break
        out += chunk
    sock.close()
    head, _, body = out.partition(b"\r\n\r\n")
    first = head.split(b"\r\n")[0].decode("utf-8", "replace")
    code = int(first.split()[1]) if len(first.split()) > 1 else 0
    return code, body


def real_ips():
    return sorted(set(a[4][0] for a in socket.getaddrinfo(CDN_HOST, 443, type=socket.SOCK_STREAM)))


def version_now():
    path = "/live/ver.php?version=1.135.4&lang=en&device=ios&channel=3rd_party&appstore=thirdparty&region=DEFAULT"
    try:
        import json
        code, body = fetch(real_ips()[0], VERSION_HOST, path)
        if code == 200:
            return json.loads(body.decode("utf-8", "replace")).get("remote_version") or "1.135.11"
    except Exception:
        pass
    return "1.135.11"


def status(version):
    code, body = fetch(PROXY_IP, CDN_HOST, "/live/ABHotUpdates/ios/%s/versioninfo" % version)
    print("proxy %s/versioninfo -> HTTP %s %s" % (version, code, body[:120].decode("utf-8", "replace")))
    code, body = fetch(real_ips()[0], CDN_HOST, "/live/ABHotUpdates/ios/%s/versioninfo" % version)
    print("real  %s/versioninfo -> HTTP %s %s" % (version, code, body[:120].decode("utf-8", "replace")))


def capture(version, folder):
    os.makedirs(folder, exist_ok=True)
    for tpl in FILES:
        path = tpl.format(v=version)
        name = path.rstrip("/").replace("/", "_").lstrip("_")
        rows = []
        for label, ip, sni in (("proxy", PROXY_IP, CDN_HOST), ("real", real_ips()[0], CDN_HOST)):
            try:
                code, body = fetch(ip, sni, path)
            except Exception as err:
                code, body = -1, str(err).encode()
            out = os.path.join(folder, label + "_" + name)
            with open(out, "wb") as fh:
                fh.write(body)
            rows.append((label, code, len(body), hashlib.sha256(body).hexdigest()[:12], body))
            print("%-5s HTTP %-4s %8d %s  %s" % (label, code, len(body), hashlib.sha256(body).hexdigest()[:12], path))
        if rows[0][4] and rows[1][4] and rows[0][4] != rows[1][4]:
            print("  DIFERENTE entre proxy y real")
            text = rows[0][4].decode("utf-8", "replace").lower()
            hits = [m for m in MARKERS if m.lower() in text]
            if hits:
                print("  textos encontrados:", ", ".join(hits))
            for m in re.finditer(r"/api/v1/license[\w/]*", rows[0][4].decode("utf-8", "replace")):
                print("  ", m.group(0))


def main():
    args = sys.argv[1:]
    cmd = args[0] if args else "capture"
    if cmd == "status":
        status(args[1] if len(args) > 1 else version_now())
    elif cmd == "capture":
        version = args[1] if len(args) > 1 else version_now()
        folder = args[2] if len(args) > 2 else "romeffhx_capture"
        print("versión:", version, "carpeta:", folder)
        capture(version, folder)
    else:
        print(__doc__)


if __name__ == "__main__":
    main()
