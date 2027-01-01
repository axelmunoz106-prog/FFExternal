#!/usr/bin/env python3
"""ROMEOFFHX IOS (Free Fire DNS proxy): licencia y keys gratis.

El perfil DNS manda Free Fire a un proxy MITM en 185.87.255.208 que sirve el
menú parcheado. El menú pide una key de 17 caracteres (A-Z, 0-9) y la valida
contra https://185-87-255-208.sslip.io/api/v1/license/*.

  info                      estado de la API y del mantenimiento
  check KEY [--hwid HWID]   consulta una key (no debería gastar el dispositivo)
  activate KEY [--hwid HWID] activa la key y la ata al HWID indicado
  watch [--hwid HWID]       vigila los canales de Telegram que regalan keys de
                            12 horas y prueba las nuevas al momento
  dns HOST                  consulta el DoH del proxy (185-87-255-208.sslip.io)

Sólo usa la biblioteca estándar de Python 3.
"""

import base64
import json
import os
import random
import re
import socket
import ssl
import struct
import sys
import time
import urllib.error
import urllib.request

API = "https://185-87-255-208.sslip.io/api/v1"
DOH_HOST = "185-87-255-208.sslip.io"
DOH_IP = "185.87.255.208"
CHANNELS = ["romeoffhx", "diyzu_cheat_ios"]
UA = "Mozilla/5.0"
KEY_RE = re.compile(r"^[A-Z0-9]{17}$")
SEEN_FILE = "romeffhx_seen.txt"


def post(path, payload, timeout=15):
    req = urllib.request.Request(
        API + path,
        data=json.dumps(payload).encode(),
        headers={"Content-Type": "application/json", "User-Agent": UA},
        method="POST",
    )
    try:
        with urllib.request.urlopen(req, timeout=timeout) as res:
            return res.status, res.read().decode("utf-8", "replace")
    except urllib.error.HTTPError as err:
        return err.code, err.read().decode("utf-8", "replace")


def get(url, timeout=20):
    req = urllib.request.Request(url, headers={"User-Agent": UA})
    with urllib.request.urlopen(req, timeout=timeout) as res:
        return res.read().decode("utf-8", "replace")


def default_hwid():
    return "ROMEOFFHX-%04X-%04X" % (random.randint(0, 65535), random.randint(0, 65535))


def show(status, body):
    try:
        data = json.loads(body)
        msg = data.get("message") or ""
        code = data.get("code") or ""
        extra = ""
        if data.get("success") and isinstance(data.get("data"), dict):
            extra = " " + json.dumps(data["data"])[:300]
        print("HTTP %s  %s  %s%s" % (status, code, msg, extra))
    except ValueError:
        print("HTTP %s  %s" % (status, body[:300]))


def cmd_info():
    for url in (API + "/status", API + "/maintenance"):
        try:
            print(get(url))
        except Exception as err:
            print("error:", err)


def test_key(key, hwid):
    status, body = post("/license/check", {"key": key, "hwid": hwid})
    try:
        data = json.loads(body)
    except ValueError:
        data = {"raw": body[:200]}
    return status, data


def cmd_check(key, hwid):
    key = key.strip().upper()
    if not KEY_RE.match(key):
        print("formato inválido: la key son 17 caracteres A-Z y 0-9")
        return
    show(*post("/license/check", {"key": key, "hwid": hwid or default_hwid()}))


def cmd_activate(key, hwid):
    key = key.strip().upper()
    if not KEY_RE.match(key):
        print("formato inválido: la key son 17 caracteres A-Z y 0-9")
        return
    show(*post("/license/activate", {"key": key, "hwid": hwid or default_hwid()}))


def key_in_text(text):
    return set(t for t in re.findall(r"\b[A-Z0-9]{17}\b", text) if KEY_RE.match(t))


def load_seen():
    if not os.path.exists(SEEN_FILE):
        return set()
    with open(SEEN_FILE) as fh:
        return set(line.strip() for line in fh if line.strip())


def save_seen(seen):
    with open(SEEN_FILE, "w") as fh:
        fh.write("\n".join(sorted(seen)) + "\n")


def cmd_watch(hwid, interval, rounds):
    hwid = hwid or default_hwid()
    seen = load_seen()
    print("HWID de prueba: %s (escribiendo en %s)" % (hwid, SEEN_FILE))
    rounds_done = 0
    while True:
        for channel in CHANNELS:
            try:
                page = get("https://t.me/s/" + channel)
            except Exception as err:
                print("  %s: %s" % (channel, err))
                continue
            new = key_in_text(page) - seen
            for key in sorted(new):
                status, data = test_key(key, hwid)
                line = "  %s %s %s" % (key, status, data.get("code") or data.get("message") or "")
                if status == 200 and data.get("success"):
                    print("KEY VÁLIDA en %s: %s -> %s" % (channel, key, json.dumps(data)[:400]))
                    print("Escríbela en el menú del juego (o prueba: activate %s --hwid <HWID>)" % key)
                else:
                    print(line)
                seen.add(key)
            save_seen(seen)
        rounds_done += 1
        if rounds and rounds_done >= rounds:
            return
        time.sleep(interval)


def build_dns_query(name):
    tid = random.randint(0, 65535)
    labels = b"".join(bytes([len(p)]) + p.encode() for p in name.rstrip(".").split(".")) + b"\x00"
    return struct.pack(">HHHHHH", tid, 0x0100, 1, 0, 0, 0) + labels + struct.pack(">HH", 1, 1)


def parse_dns(data):
    try:
        _, _, qd, an, _, _ = struct.unpack(">HHHHHH", data[:12])
    except Exception:
        return []
    off = 12

    def skip(o):
        while True:
            length = data[o]
            if length == 0:
                return o + 1
            if length & 0xC0 == 0xC0:
                return o + 2
            o += length + 1

    for _ in range(qd):
        off = skip(off) + 4
    answers = []
    for _ in range(an):
        off = off + 2 if data[off] & 0xC0 == 0xC0 else skip(off)
        rtype, _, _, rdlen = struct.unpack(">HHIH", data[off:off + 10])
        off += 10
        rdata = data[off:off + rdlen]
        off += rdlen
        if rtype == 1 and rdlen == 4:
            answers.append(".".join(str(b) for b in rdata))
        elif rtype == 28 and rdlen == 16:
            answers.append(socket.inet_ntop(socket.AF_INET6, rdata))
    return answers


def cmd_dns(host):
    query = build_dns_query(host)
    b64 = base64.urlsafe_b64encode(query).rstrip(b"=").decode()
    ctx = ssl._create_unverified_context()
    sock = ctx.wrap_socket(socket.create_connection((DOH_IP, 443), timeout=10), server_hostname=DOH_HOST)
    req = "GET /dns-query?dns=%s HTTP/1.1\r\nHost: %s\r\nAccept: application/dns-message\r\nConnection: close\r\n\r\n" % (b64, DOH_HOST)
    sock.sendall(req.encode())
    out = b""
    while b"\r\n\r\n" not in out:
        out += sock.recv(4096)
    head, _, rest = out.partition(b"\r\n\r\n")
    m = re.search(rb"content-length:\s*(\d+)", head, re.I)
    need = int(m.group(1)) if m else 0
    while len(rest) < need:
        rest += sock.recv(4096)
    print("%s -> %s" % (host, parse_dns(rest[:need])))


def main():
    args = sys.argv[1:]
    if not args:
        print(__doc__)
        return
    cmd = args[0]
    hwid = None
    if "--hwid" in args:
        idx = args.index("--hwid")
        if idx + 1 < len(args):
            hwid = args[idx + 1]
    if cmd == "info":
        cmd_info()
    elif cmd == "check" and len(args) > 1:
        cmd_check(args[1], hwid)
    elif cmd == "activate" and len(args) > 1:
        cmd_activate(args[1], hwid)
    elif cmd == "watch":
        interval = 30
        rounds = 0
        if "--interval" in args:
            interval = int(args[args.index("--interval") + 1])
        if "--rounds" in args:
            rounds = int(args[args.index("--rounds") + 1])
        cmd_watch(hwid, interval, rounds)
    elif cmd == "dns" and len(args) > 1:
        cmd_dns(args[1])
    else:
        print(__doc__)


if __name__ == "__main__":
    main()
