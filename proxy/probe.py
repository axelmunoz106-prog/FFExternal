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
        p = ifix.parse(cab, ifix.find_start(cab))
        vistas = set()
        legibles = re.compile(rb"[ -~]{5,}")
        claves = ("http", "sslip", "license", "api", "rome", ".xyz", "hwid", "key",
                  "freefire", "185.", "v1", "validate", "session")
        for s in p["strings"]:
            b = s.encode("utf-8", "replace")
            bloques = [b]
            try:
                d = base64.b64decode(b + b"=" * (-len(b) % 4))
                bloques.append(d)
                if len(d) > 33 and d[0] in (1, 2):
                    bloques.append(d[33:])
            except Exception:
                pass
            for c in bloques:
                for m in legibles.findall(c):
                    t = m.decode("ascii", "replace").strip()
                    if any(k in t.lower() for k in claves):
                        vistas.add(t)
        print("textos utiles en el parche: %d" % len(vistas))
        for t in sorted(vistas)[:120]:
            print("  ", t[:140])
    except Exception as err:
        print("urls: fallo %s" % err)


def main():
    probar_archivos()
    urls_del_parche()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
