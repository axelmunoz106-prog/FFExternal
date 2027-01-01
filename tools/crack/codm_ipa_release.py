#!/usr/bin/env python3
"""Descarga el IPA de Call of Duty Mobile 1.0.59 con el mod menu Oasis/Anubis
(el de 0asis.app, anubis.framework), comprueba que el ZIP y el framework
estan intactos y lo deja en dist/ listo para publicar.

Uso: codm_ipa_release.py
"""

import hashlib
import os
import re
import sys
import urllib.request
import zipfile

PAGE = ("https://www.mediafire.com/file/2hsasaacfsk1nrn/"
        "0asis.app_com.activision.callofduty.shooter_1.0.59_31122026.ipa/file")
UA = ("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 "
      "(KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36")
ANUBIS_SHA = "dedc6226de1e41ba482dfb1e497a2227c54ec4fb02a57c0253466785c96c1c76"
ANUBIS_SIZE = 26374424
IPA_MEMBER = "Payload/cod.app/Frameworks/anubis.framework/anubis"
OUT = "dist/0asis-CODM-1.0.59-anubis.ipa"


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
    link = direct_link()
    print("enlace:", link)
    h = hashlib.sha256()
    total = 0
    req = urllib.request.Request(link, headers={"User-Agent": UA})
    with urllib.request.urlopen(req, timeout=600) as r, open(OUT, "wb") as f:
        while True:
            b = r.read(1 << 20)
            if not b:
                break
            f.write(b)
            h.update(b)
            total += len(b)
    print("descargado: %d bytes" % total)
    print("sha256 ipa: %s" % h.hexdigest())

    with zipfile.ZipFile(OUT) as z:
        bad = z.testzip()
        if bad is not None:
            raise SystemExit("zip corrupto en %s" % bad)
        names = set(z.namelist())
        for need in ("Payload/cod.app/cod", IPA_MEMBER,
                     "Payload/cod.app/Frameworks/MSDKPIXSensitivity.framework/MSDKPIXSensitivity"):
            if need not in names:
                raise SystemExit("falta %s en el IPA" % need)
        data = z.read(IPA_MEMBER)
        ah = hashlib.sha256(data).hexdigest()
        print("anubis: %d bytes sha256=%s" % (len(data), ah))
        if len(data) != ANUBIS_SIZE or ah != ANUBIS_SHA:
            raise SystemExit("anubis inesperado (mod menu distinto)")
    print("OK: IPA verificado y sin modificaciones")


if __name__ == "__main__":
    main()
