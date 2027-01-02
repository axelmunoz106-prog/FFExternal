"""Prueba la descarga del parche de ROMEOFFHX y busca dentro las URLs.

Se ejecuta en el workflow para ver:
- si 185.87.255.208 sigue sirviendo el hotupdate parcheado (status, tamaño y
  md5 de cada archivo),
- qué URLs (la API de licencia) lleva dentro el Assembly-CSharp-patch.
"""

import base64
import gzip
import hashlib
import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "tools" / "crack"))
import addon  # noqa: E402
import ifix  # noqa: E402
import unityfs  # noqa: E402

PAT = re.compile(rb"[a-z0-9][a-z0-9.\-]{2,60}\.(?:xyz|com|io|net|org)(?:/[!-~]{0,80})?", re.I)


def probar_archivos():
    for name in addon.FILES:
        ruta = "/live/ABHotUpdates/ios/%s/%s" % (addon.VER, name)
        try:
            code, body = addon.fetch(ruta)
        except Exception as err:
            print("%s -> ERROR %s" % (name, err))
            continue
        print("%s -> HTTP %s, %d bytes, md5 %s, inicio %r" % (
            name, code, len(body), hashlib.md5(body).hexdigest(), body[:70]))


def urls_del_parche():
    try:
        code, gz = addon.fetch("/live/ABHotUpdates/ios/%s/codepatch/assembly-csharp-patch" % addon.VER)
        if code != 200:
            print("codepatch HTTP %s" % code)
            return
        raw = gzip.decompress(gz)
        _, _, _, nodes, stream = unityfs.read_bundle(raw)
        noff, nsize, _ = max(nodes, key=lambda n: n[1])
        cab = stream[noff:noff + nsize]
        with open("/tmp/cab.bin", "wb") as fh:
            fh.write(cab)
        p = ifix.parse(cab, ifix.find_start(cab))
        print("muestra de strings decodificados:")
        for i, s in enumerate(p["strings"][:40]):
            b = s.encode("utf-8", "replace")
            try:
                d = base64.b64decode(b + b"=" * (-len(b) % 4))
            except Exception as err:
                print("  [%d] no base64: %s" % (i, err))
                continue
            print("  [%d] %d bytes: %r" % (i, len(d), d[:90]))
        print("strings con http/sslip/license tras decodificar:")
        hallados = 0
        for i, s in enumerate(p["strings"]):
            b = s.encode("utf-8", "replace")
            try:
                d = base64.b64decode(b + b"=" * (-len(b) % 4))
            except Exception:
                continue
            low = d.lower()
            if b"http" in low or b"sslip" in low or b"license" in low or b"/api" in low:
                print("  [%d] %r" % (i, d[:160]))
                hallados += 1
                if hallados >= 40:
                    break
    except Exception as err:
        print("urls: fallo %s" % err)


def main():
    probar_archivos()
    urls_del_parche()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
