#!/usr/bin/env python3
"""Descarga el IPA de CODM 1.0.59 con el mod menu Oasis/Anubis, parchea
anubis.framework para que el Login acepte cualquier key (p. ej. "1") sin
error de licencia y lo deja en dist/.

Parche (anubis, offset = VA porque __TEXT vmaddr=fileoff):
  0x219738: sub sp, sp, #0x50  (0xd10143ff) -> b 0x21943c (0x17ffff41)
            el despachador del cuadro de ERROR salta al del cuadro de EXITO
  0x219600: ldr x21, [x21, #0x20] (0xf94012b5) -> mov x21, xzr (0xaa1f03f5)
            el cuadro de exito no muestra el subtitulo con el mensaje de error

No se toca nada mas: ni el juego, ni anogs/MSDKPIXSensitivity (anti-ban).
"""

import hashlib
import os
import re
import struct
import urllib.request
import zipfile

PAGE = ("https://www.mediafire.com/file/2hsasaacfsk1nrn/"
        "0asis.app_com.activision.callofduty.shooter_1.0.59_31122026.ipa/file")
UA = ("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 "
      "(KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36")
ANUBIS_MEMBER = "Payload/cod.app/Frameworks/anubis.framework/anubis"
ANUBIS_SHA = "dedc6226de1e41ba482dfb1e497a2227c54ec4fb02a57c0253466785c96c1c76"
ANUBIS_SIZE = 26374424
OUT = "dist/0asis-CODM-1.0.59-anubis-cracked.ipa"
PATCHES = [
    (0x219738, 0xD10143FF, 0x17FFFF41, "error dispatcher -> success dispatcher"),
    (0x219600, 0xF94012B5, 0xAA1F03F5, "success subtitle -> nil"),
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


def main():
    os.makedirs("dist", exist_ok=True)
    tmp = "dist/.0asis-original.ipa"
    link = direct_link()
    print("enlace:", link)
    req = urllib.request.Request(link, headers={"User-Agent": UA})
    with urllib.request.urlopen(req, timeout=600) as r, open(tmp, "wb") as f:
        while True:
            b = r.read(1 << 20)
            if not b:
                break
            f.write(b)

    with zipfile.ZipFile(tmp) as z:
        if z.testzip() is not None:
            raise SystemExit("zip original corrupto")
        data = bytearray(z.read(ANUBIS_MEMBER))
    print("anubis original: %d bytes sha256=%s" % (len(data), hashlib.sha256(bytes(data)).hexdigest()))
    if len(data) != ANUBIS_SIZE or hashlib.sha256(bytes(data)).hexdigest() != ANUBIS_SHA:
        raise SystemExit("anubis inesperado")
    for off, old, new, what in PATCHES:
        cur = struct.unpack_from("<I", data, off)[0]
        if cur != old:
            raise SystemExit("offset %#x: esperaba %#x, hay %#x" % (off, old, cur))
        struct.pack_into("<I", data, off, new)
        print("patch %#x: %#x -> %#x (%s)" % (off, old, new, what))

    with zipfile.ZipFile(tmp) as zin, zipfile.ZipFile(OUT, "w") as zout:
        for item in zin.infolist():
            payload = bytes(data) if item.filename == ANUBIS_MEMBER else zin.read(item.filename)
            zi = zipfile.ZipInfo(item.filename, date_time=item.date_time)
            zi.compress_type = item.compress_type
            zi.external_attr = item.external_attr
            zi.internal_attr = item.internal_attr
            zi.create_system = item.create_system
            zout.writestr(zi, payload)
    os.remove(tmp)

    h = hashlib.sha256()
    with open(OUT, "rb") as f:
        while True:
            b = f.read(1 << 20)
            if not b:
                break
            h.update(b)
    print("OK %s (%d bytes) sha256=%s" % (OUT, os.path.getsize(OUT), h.hexdigest()))


if __name__ == "__main__":
    main()
