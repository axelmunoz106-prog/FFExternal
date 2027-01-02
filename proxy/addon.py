"""Addon de mitmproxy: proxy de Free Fire con el parche de ROMEOFFHX.

- Intercepta el hotupdate del juego (versioninfo, fileinfo, codepatch) y
  entrega los archivos que capturamos del proxy de ROMEOFFHX, asi el juego
  recibe el menú sin depender de su servidor.
- Todo lo demas pasa a los servidores reales.
- En http://<host>:<puerto>/ca entrega el perfil .mobileconfig con nuestra CA
  para instalarlo en el iPhone.
"""

import gzip
import json
import os
import socket
import ssl
import threading
import time
import base64
import urllib.request
from pathlib import Path

from mitmproxy import http

ROMEO_IP = "185.87.255.208"
CDN = "dl-core.cdn.freefiremobile.com"
VER = "1.135.11"
FILES = ["versioninfo", "fileinfo", "codepatch/assembly-csharp-patch"]
HOSTS = {CDN, "dl.ak.freefiremobile.com", "dl.cdn.freefiremobile.com"}
UA = "UnityPlayer/2018.4.12f1 (UnityWebRequest/1.0, libcurl/8.5.0-DEV)"
VERSION_HOSTS = {
    "version.ggwhitehawk.com",
    "version.common.redflamenco.com",
    "version.ffmax.pencilorange.com",
    "version.ffmax.purplevioleto.com",
    "vnversion.ggpinkpenguin.com",
    "vnversion.ppmainecoonghj.com",
}

_cache = {}
_lock = threading.Lock()


def fetch(path, host=CDN):
    ctx = ssl._create_unverified_context()
    s = ctx.wrap_socket(socket.create_connection((ROMEO_IP, 443), timeout=20),
                        server_hostname=host)
    req = "GET %s HTTP/1.1\r\nHost: %s\r\nUser-Agent: %s\r\nAccept: */*\r\nConnection: close\r\n\r\n" % (
        path, host, UA)
    s.sendall(req.encode())
    out = b""
    while True:
        c = s.recv(65536)
        if not c:
            break
        out += c
    s.close()
    head, _, body = out.partition(b"\r\n\r\n")
    code = int(head.split(b"\r\n")[0].split()[1])
    return code, body


def get(name):
    with _lock:
        if name in _cache:
            return _cache[name]
    path = "/live/ABHotUpdates/ios/%s/%s" % (VER, name)
    try:
        code, body = fetch(path)
    except Exception as err:
        print("fallo bajando %s: %s" % (name, err), flush=True)
        return None
    if code != 200:
        print(" %s -> HTTP %s" % (name, code), flush=True)
        return None
    with _lock:
        _cache[name] = body
    print("cacheado %s (%d bytes)" % (name, len(body)), flush=True)
    return body


def mobileconfig():
    fijo = Path(__file__).resolve().parent / "ca.mobileconfig"
    if fijo.exists():
        return fijo.read_bytes()
    ca = Path(os.path.expanduser("~/.mitmproxy/mitmproxy-ca-cert.pem"))
    if not ca.exists():
        return None
    b64 = base64.b64encode(ca.read_bytes()).decode()
    return ("""<?xml version="1.0" encoding="UTF-8"?>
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
<key>PayloadCertificateFileName</key><string>ffproxyca.cer</string>
<key>PayloadContent</key><data>%s</data>
</dict></array>
<key>PayloadDisplayName</key><string>FF Proxy CA</string>
<key>PayloadIdentifier</key><string>com.ffexternal.proxy</string>
<key>PayloadType</key><string>Configuration</string>
<key>PayloadUUID</key><string>4C1A0F4E-1E4B-4C2B-9C6E-2A6B7A8D9E02</string>
<key>PayloadVersion</key><integer>1</integer>
</dict></plist>""" % b64).encode()


def log(msg):
    """Apunta lo que pide el juego en runtime/seen.log (lo publica el workflow)."""
    try:
        p = Path("runtime/seen.log")
        p.parent.mkdir(exist_ok=True)
        line = "%s %s\n" % (time.strftime("%H:%M:%S"), msg)
        with _lock:
            with p.open("a") as f:
                f.write(line)
            if p.stat().st_size > 200000:
                lines = p.read_text().splitlines()[-1500:]
                p.write_text("\n".join(lines) + "\n")
    except Exception as err:
        print("log fallo: %s" % err, flush=True)


def licencia(flow):
    """Contesta a la API de licencia de ROMEOFFHX como si la key fuera valida."""
    texto = ""
    try:
        texto = flow.request.get_text(strict=False) or ""
    except Exception:
        texto = ""
    try:
        datos = json.loads(texto)
    except Exception:
        datos = {}
    key = datos.get("key") or "FFEXTERNAL0000001"
    hwid = datos.get("hwid") or "ffexternal"
    data = {
        "valid": True,
        "active": True,
        "status": "active",
        "plan": "lifetime",
        "key": key,
        "hwid": hwid,
        "session_token": "ffexternal-session-token",
        "token": "ffexternal-session-token",
        "expires_at": "2035-01-01T00:00:00.000Z",
        "expiresAt": "2035-01-01T00:00:00.000Z",
    }
    return json.dumps({
        "success": True,
        "status": "success",
        "code": "OK",
        "message": "License valid",
        "data": data,
    })


def request(flow: http.HTTPFlow):
    host = flow.request.pretty_host
    path = flow.request.path
    if path.split("?")[0].rstrip("/").endswith("/ca"):
        mc = mobileconfig()
        if mc:
            flow.response = http.Response.make(200, mc, {"Content-Type": "application/x-apple-aspen-config"})
            return
    if any(k in (host + path).lower() for k in
           ("freefire", "garena", "rome", "sslip", "license", "ver.php", "/api/")) \
            and "ABHotUpdates" not in path and host not in VERSION_HOSTS:
        log("veo %s%s" % (host, path))
    if host in VERSION_HOSTS:
        log("version %s%s" % (host, path))
        try:
            code, body = fetch(path, host)
            log("  version -> HTTP %s (%d bytes)" % (code, len(body)))
            if code == 200 and body:
                if body[:2] == b"\x1f\x8b":
                    body = gzip.decompress(body)
                flow.response = http.Response.make(200, body, {
                    "Content-Type": "application/json",
                    "Connection": "close",
                })
                return
        except Exception as err:
            log("  version fallo: %s" % err)
    if "/api/v1" in path or "sslip.io" in host or "romeoffhx" in host:
        log("api %s %s%s" % (flow.request.method, host, path))
        try:
            log("  cuerpo: %s" % (flow.request.get_text(strict=False) or "")[:200])
        except Exception:
            pass
        flow.response = http.Response.make(
            200, licencia(flow), {"Content-Type": "application/json"})
        return
    if "ABHotUpdates" in path:
        log("pide %s%s" % (host, path))
        name = None
        p0 = path.split("?")[0]
        if p0.startswith("/live/ABHotUpdates/ios/"):
            resto = p0.split("/live/ABHotUpdates/ios/", 1)[1]
            if "/" in resto:
                ver_pedida, name = resto.split("/", 1)
                if ver_pedida != VER:
                    log("  version del juego %s (el parche es de %s)" % (ver_pedida, VER))
        if name in FILES:
            body = get(name)
            if body is not None:
                log("  servido %s (%d bytes)" % (name, len(body)))
                flow.response = http.Response.make(200, body, {
                    "Content-Type": "application/octet-stream",
                    "Connection": "close",
                })
            else:
                log("  fallo bajando %s, sigue al CDN real" % name)
        else:
            log("  no interceptado, sigue al CDN real")

