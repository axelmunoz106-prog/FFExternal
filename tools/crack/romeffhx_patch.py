#!/usr/bin/env python3
"""Abre el parche `assembly-csharp-patch` que sirve el proxy de ROMEFFHX
(UnityFS -> CAB serializado) y saca los registros que lleva dentro.

Estructura encontrada dentro del CAB
------------------------------------
Tras los nombres de metadatos .NET (409 cadenas: `SendWebRequest`,
`get_deviceUniqueIdentifier`, `DeleteKey`, `SetAimRotation`…) hay una zona de
texto base64 (425 754 bytes) formada por piezas separadas por 1-2 bytes
binarios (0x60, 0x7c, 0x84, 0x88 0x01…).  Al decodificar una pieza sale un
registro de este formato (little-endian):

    0        byte     tipo (hasta ahora siempre 0x02)
    1..4     uint32   id del método (3..2168)
    5..28    24 bytes campo desconocido (hash?)
    29..32   uint32   0
    33..     resto    cuerpo del parche (bytes de alta entropía: no es IL
                      legible, no descomprime con zlib/deflate/LZ4 ni con XOR
                      simple de 1 byte, del campo de 24 bytes ni del id)

Uso:
  patch [carpeta]   baja el parche, lo abre y deja los registros en la carpeta
  list              solo resume lo que hay (sin escribir nada)
"""

import base64
import collections
import gzip
import os
import re
import struct
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import romeffhx_clone as rc  # noqa: E402
import unityfs  # noqa: E402

PATH = "/live/ABHotUpdates/ios/1.135.11/codepatch/assembly-csharp-patch"
META_END = 814310  # donde acaban las cadenas de metadatos y empieza el base64
ZERO_AT = 29        # el uint32 a cero que marca el formato de registro


def download():
    code, body = rc.fetch(rc.PROXY_IP, rc.CDN_HOST, PATH)
    if code != 200:
        raise SystemExit("el proxy contesto HTTP %s" % code)
    _, _, _, _, stream = unityfs.read_bundle(gzip.decompress(body))
    return stream


def records(stream):
    s = stream[META_END:]
    out, skipped = [], 0
    for m in re.finditer(rb"[A-Za-z0-9+/=]+", s):
        piece = m.group(0)
        for off in (0, 1, 2):
            q = piece[off:]
            if len(q) % 4:
                continue
            try:
                d = base64.b64decode(q, validate=True)
            except Exception:
                continue
            if len(d) > 33 and d[ZERO_AT:ZERO_AT + 4] == b"\0\0\0\0":
                if d[0] == 0x02:
                    out.append((struct.unpack_from("<I", d, 1)[0], d))
                else:
                    skipped += 1
            break
    return out, skipped


def main():
    args = sys.argv[1:]
    cmd = args[0] if args else "list"
    stream = download()
    recs, skipped = records(stream)
    ids = [r[0] for r in recs]
    print("CAB %d bytes  registros=%d  otros=%d" % (len(stream), len(recs), skipped))
    if recs:
        print("ids: %d..%d  unicos=%d  cuerpo=%d..%d bytes"
              % (min(ids), max(ids), len(set(ids)),
                 min(len(d) - 33 for _, d in recs), max(len(d) - 33 for _, d in recs)))
        print("tipos:", collections.Counter(d[0] for _, d in recs).most_common())
    if cmd == "patch" and recs:
        folder = args[1] if len(args) > 1 else "romeffhx_patch"
        os.makedirs(folder, exist_ok=True)
        with open(os.path.join(folder, "records.tsv"), "w") as fh:
            for mid, d in recs:
                fh.write("%d\t%d\t%s\n" % (mid, len(d) - 33, d[5:29].hex()))
        print("indice en", os.path.join(folder, "records.tsv"))
    elif cmd not in ("list", "patch"):
        print(__doc__)


if __name__ == "__main__":
    main()
