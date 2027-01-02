"""Prueba la descarga directa de los archivos del parche a ROMEOFFHX.

Se ejecuta en el workflow para ver si 185.87.255.208 sigue sirviendo el
hotupdate parcheado (status, tamaño y md5 de cada archivo).
"""

import hashlib
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import addon  # noqa: E402


def main():
    for name in addon.FILES:
        ruta = "/live/ABHotUpdates/ios/%s/%s" % (addon.VER, name)
        try:
            code, body = addon.fetch(ruta)
        except Exception as err:
            print("%s -> ERROR %s" % (name, err))
            continue
        print("%s -> HTTP %s, %d bytes, md5 %s, inicio %r" % (
            name, code, len(body), hashlib.md5(body).hexdigest(), body[:70]))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
