#!/usr/bin/env python3
"""PROXY VIP VN (proxyvip.click): estado de la IP, keys gratis y activación.

El proxy es un mitmproxy en 103.69.96.215:2005 que sólo deja pasar HTTPS a las
IPs activadas con una key. Este script habla con la web del servicio:

  status              IP pública, si el proxy ya deja pasar HTTPS y cuota de keys
  key [tipo]          pide una key gratis de 1 hora (tipo: ipa, fluorite, moroco)
  activate KEY        activa la key para la IP actual (POST /submit)
  probe               prueba HTTPS a Free Fire a través del proxy

Sólo usa la biblioteca estándar de Python 3.
"""

import json
import socket
import ssl
import sys
import urllib.error
import urllib.request

SITE = "https://proxyvip.click"
GETKEY = "https://serveripa.proxyvip.click"
PROXY_HOST = "103.69.96.215"
PROXY_PORT = 2005
PROXY_USER = "happ"
PROXY_PASS = "AHW4K2-ZoQdS_OoJZTJbhYwJhZe2nXjv"
UA = "Mozilla/5.0"


def http_json(url, payload=None, headers=None):
    data = json.dumps(payload).encode() if payload is not None else None
    req = urllib.request.Request(url, data=data, method="POST" if data else "GET")
    req.add_header("User-Agent", UA)
    if data:
        req.add_header("Content-Type", "application/json")
    for k, v in (headers or {}).items():
        req.add_header(k, v)
    try:
        with urllib.request.urlopen(req, timeout=20) as res:
            body = res.read().decode("utf-8", "replace")
            return res.status, body
    except urllib.error.HTTPError as err:
        return err.code, err.read().decode("utf-8", "replace")


def get_ip():
    _, body = http_json(SITE + "/whoami")
    return json.loads(body).get("ip", "")


def quota():
    _, body = http_json(GETKEY + "/api/getkey/stats")
    return json.loads(body)


def probe_proxy():
    """Abre HTTPS a Free Fire por el proxy y dice si la IP está admitida."""
    auth = "%s:%s" % (PROXY_USER, PROXY_PASS)
    raw = socket.create_connection((PROXY_HOST, PROXY_PORT), timeout=15)
    connect = "CONNECT core-ak.freefiremobile.com:443 HTTP/1.1\r\nHost: core-ak.freefiremobile.com:443\r\n"
    connect += "Proxy-Authorization: Basic %s\r\n\r\n" % __import__("base64").b64encode(auth.encode()).decode()
    raw.sendall(connect.encode())
    head = b""
    while b"\r\n\r\n" not in head:
        chunk = raw.recv(4096)
        if not chunk:
            break
        head += chunk
    if b" 200" not in head.split(b"\r\n")[0]:
        return False, head.split(b"\r\n")[0].decode("utf-8", "replace")
    tls = ssl._create_unverified_context().wrap_socket(raw, server_hostname="core-ak.freefiremobile.com")
    tls.sendall(b"GET / HTTP/1.1\r\nHost: core-ak.freefiremobile.com\r\nUser-Agent: Mozilla/5.0\r\nConnection: close\r\n\r\n")
    out = b""
    while b"\r\n\r\n" not in out:
        chunk = tls.recv(65536)
        if not chunk:
            break
        out += chunk
    tls.close()
    status = out.split(b"\r\n")[0].decode("utf-8", "replace")
    blocked = "chưa được cấp phép" in out.decode("utf-8", "replace")
    return (not blocked) and " 200" in status, status


def cmd_status():
    ip = get_ip()
    ok, status = probe_proxy()
    q = quota()
    print("IP pública:      %s" % ip)
    print("Proxy HTTPS FF:  %s (%s)" % ("PERMITIDO" if ok else "BLOQUEADO (IP chưa được cấp phép)", status))
    print("Keys hoy:        %s/%s usadas, quedan %s/%s para esta IP" % (
        q.get("dailyUsed"), q.get("dailyLimit"),
        max(0, (q.get("ipLimit") or 0) - (q.get("ipUsed") or 0)), q.get("ipLimit")))


def cmd_key(kind):
    if kind not in ("ipa", "fluorite", "moroco"):
        kind = "ipa"
    status, body = http_json(GETKEY + "/api/getkey", {"keyType": kind})
    try:
        data = json.loads(body)
    except ValueError:
        print("respuesta HTTP %s: %s" % (status, body[:200]))
        return
    if not data.get("ok"):
        print("sin key: %s" % (data.get("msg") or data))
        return
    print("Tipo:  %s (1 hora)" % kind)
    print("Link:  %s" % data.get("url"))
    print("Abre ese link en Happ/Safari (se ve la página de layma.net) y sigue las")
    print("instrucciones para que te muestre la key; luego: activate KEY")


def cmd_activate(key, ip=None):
    ip = ip or get_ip()
    status, body = http_json(SITE + "/submit", {"ip": ip, "key": key.strip()})
    try:
        data = json.loads(body)
    except ValueError:
        data = {"message": body[:200]}
    print("HTTP %s  %s" % (status, data.get("message", "")))
    if status == 200:
        print("IP activada: %s  (expira: %s)" % (ip, data.get("expires_at", "según la key")))
        for aim in data.get("aims", []):
            print("  Aim: %s (puerto %s)" % (aim.get("name"), aim.get("port")))
        ok, st = probe_proxy()
        print("Proxy HTTPS FF: %s (%s)" % ("PERMITIDO" if ok else "BLOQUEADO", st))


def main():
    args = sys.argv[1:]
    if not args or args[0] == "status":
        cmd_status()
    elif args[0] == "key":
        cmd_key(args[1] if len(args) > 1 else "ipa")
    elif args[0] == "activate" and len(args) > 1:
        cmd_activate(args[1], args[2] if len(args) > 2 else None)
    elif args[0] == "probe":
        ok, status = probe_proxy()
        print("%s  %s" % ("PERMITIDO" if ok else "BLOQUEADO", status))
    else:
        print(__doc__)


if __name__ == "__main__":
    main()
