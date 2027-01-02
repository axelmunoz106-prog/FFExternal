#!/usr/bin/env python3
"""Descarga el IPA de CODM 1.0.59 con el mod menu Oasis/Anubis, parchea
anubis.framework para que el Login con cualquier key (p. ej. "1") no muestre
el error "License does not exist." y lo deja en dist/.

Parche (anubis, offset = VA porque __TEXT vmaddr=fileoff):
  0x2197c8: sub sp, sp, #0x50 (0xd10143ff) -> ret (0xd65f03c0)
            el bloque que construye y muestra el cuadro de ERROR del login
            (Error / "License does not exist." / Exit) termina al instante y
            no se muestra. El resto del flujo queda igual que en el original.

El IPA nuevo se construye copiando tal cual los flujos comprimidos de todas
las demas entradas (tools/crack/zipraw.py): lo unico distinto del original es
el miembro de anubis. Con --control se genera el mismo IPA sin parchear (para
saber si un fallo viene del parche o del reempaquetado).

No se toca nada mas: ni el juego, ni anogs/MSDKPIXSensitivity (anti-ban).
"""

import argparse
import hashlib
import os
import re
import struct
import sys
import urllib.request
import zipfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import zipraw  # noqa: E402

PAGE = ("https://www.mediafire.com/file/2hsasaacfsk1nrn/"
        "0asis.app_com.activision.callofduty.shooter_1.0.59_31122026.ipa/file")
UA = ("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 "
      "(KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36")
ANUBIS_MEMBER = "Payload/cod.app/Frameworks/anubis.framework/anubis"
ANUBIS_SHA = "dedc6226de1e41ba482dfb1e497a2227c54ec4fb02a57c0253466785c96c1c76"
ANUBIS_SIZE = 26374424
ORIG = "dist/0asis-CODM-1.0.59-anubis.ipa"
OUT = "dist/0asis-CODM-1.0.59-anubis-cracked.ipa"
CONTROL_OUT = "dist/0asis-CODM-1.0.59-anubis-control.ipa"
PATCHES = [
    (0x2197C8, 0xD10143FF, 0xD65F03C0, "bloque de error del login -> ret"),
]


def fetch(url, headers=None, timeout=180):
    req = urllib.request.Request(url, headers=headers or {"User-Agent": UA})
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return r.read()


def direct_link():
    html = fetch(PAGE).decode("utf-8", "replace")
    m = re.search(r"https://download\d*\.mediafire\.com/[^\"' <]+", html)
    if m:
        return m.group(0)
    txt = fetch("https://r.jina.ai/" + PAGE, {"x-respond-with": "html"}).decode("utf-8", "replace")
    m = re.search(r"https://download\d*\.mediafire\.com/[^\"' <]+", txt)
    if m:
        return m.group(0)
    raise SystemExit("no se encontro el enlace directo de MediaFire")


def ensure_original():
    if os.path.exists(ORIG) and os.path.getsize(ORIG) > 380_000_000:
        print("IPA original ya descargado:", ORIG)
        return
    os.makedirs("dist", exist_ok=True)
    link = direct_link()
    print("enlace:", link)
    req = urllib.request.Request(link, headers={"User-Agent": UA})
    with urllib.request.urlopen(req, timeout=600) as r, open(ORIG, "wb") as f:
        while True:
            b = r.read(1 << 20)
            if not b:
                break
            f.write(b)
    with zipfile.ZipFile(ORIG) as z:
        if z.testzip() is not None:
            raise SystemExit("zip original corrupto")


def verify(orig_path, new_path, changed):
    with zipfile.ZipFile(orig_path) as zo, zipfile.ZipFile(new_path) as zn:
        if zn.testzip() is not None:
            raise SystemExit("zip nuevo corrupto")
        lo, ln = zo.infolist(), zn.infolist()
        if [i.filename for i in lo] != [i.filename for i in ln]:
            raise SystemExit("lista de miembros distinta")
        n_diff = 0
        for a, b in zip(lo, ln):
            if a.filename in changed:
                if zo.read(a.filename) == zn.read(a.filename):
                    raise SystemExit("miembro sin cambios: " + a.filename)
                n_diff += 1
            elif a.CRC != b.CRC or a.file_size != b.file_size:
                raise SystemExit("CRC distinto en " + a.filename)
    mo, _ = zipraw.raw_members(orig_path)
    mn, _ = zipraw.raw_members(new_path)
    for (ia, ca, _, _), (ib, cb, _, _) in zip(mo, mn):
        if ia.filename not in changed and ca != cb:
            raise SystemExit("flujo comprimido distinto en " + ia.filename)
    print("verificado: %d miembros, %d cambiado(s), el resto identico byte a byte"
          % (len(lo), n_diff))


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        while True:
            b = f.read(1 << 20)
            if not b:
                break
            h.update(b)
    return h.hexdigest()


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--control", action="store_true",
                    help="mismo empaquetado sin parchear anubis")
    ap.add_argument("--out", default=None)
    args = ap.parse_args()

    ensure_original()
    out = args.out or (CONTROL_OUT if args.control else OUT)

    with zipfile.ZipFile(ORIG) as z:
        data = bytearray(z.read(ANUBIS_MEMBER))
    print("anubis original: %d bytes sha256=%s" % (len(data), hashlib.sha256(bytes(data)).hexdigest()))
    if len(data) != ANUBIS_SIZE or hashlib.sha256(bytes(data)).hexdigest() != ANUBIS_SHA:
        raise SystemExit("anubis inesperado")
    changed = {}
    if not args.control:
        for off, old, new, what in PATCHES:
            cur = struct.unpack_from("<I", data, off)[0]
            if cur != old:
                raise SystemExit("offset %#x: esperaba %#x, hay %#x" % (off, old, cur))
            struct.pack_into("<I", data, off, new)
            print("patch %#x: %#x -> %#x (%s)" % (off, old, new, what))
        changed[ANUBIS_MEMBER] = bytes(data)

    zipraw.rewrite(ORIG, out, changed)
    verify(ORIG, out, set(changed))
    print("OK %s (%d bytes) sha256=%s" % (out, os.path.getsize(out), sha256(out)))


if __name__ == "__main__":
    main()
