#!/usr/bin/env python3
"""Lee un parche de InjectFix (IFix) como el que sirve el proxy de ROMEFFHX.

Formato (de IFixPatch.Core/PatchReader.cs, el serializador/deserializador de
InjectFix, todo little-endian):

  uint64 magic
  string InterfaceBridgeType          (7-bit length + UTF-8)
  int32  externTypeCount  + strings
  int32  methodCount      + por metodo: int32 codeSize, codeSize x (int32 code,
                            int32 operand); int32 ehCount, ehCount x 6 int32
  int32  externMethodCount + firmas (bool generico, int32 tipo, string nombre,
                            args...)
  int32  internCount      + strings
  int32  fieldCount       + (bool esNuevo, int32 tipoDecl, string nombre,
                            [int32 tipoCampo, int32 cctorId])
  int32  staticFieldCount + (int32 tipo, int32 cctorId)
  int32  anonCount        + clases anonimas (necesita metadatos del juego si
                            tienen interfaces)
  string WrapperManagerType
  string IdMapSuffix
  int32  fixCount         + (firma + int32 methodId)
  int32  newClassCount    + strings

Uso:
  ifix.py <cabdellparche> [--dump-strings] [--methods N]
"""

import struct
import sys


class Rdr:
    def __init__(self, data, off=0):
        self.d = data
        self.p = off

    def u8(self):
        v = self.d[self.p]
        self.p += 1
        return v

    def i32(self):
        v = struct.unpack_from("<i", self.d, self.p)[0]
        self.p += 4
        return v

    def u64(self):
        v = struct.unpack_from("<Q", self.d, self.p)[0]
        self.p += 8
        return v

    def boolean(self):
        return self.u8() != 0

    def count(self):
        n = self.i32()
        if n < 0 or n > len(self.d) - self.p:
            raise ValueError("count raro %d en %#x" % (n, self.p - 4))
        return n

    def string(self):
        n = 0
        shift = 0
        while True:
            b = self.u8()
            n |= (b & 0x7F) << shift
            if b < 0x80:
                break
            shift += 7
            if shift > 35:
                raise ValueError("longitud de string rara en %#x" % self.p)
        s = self.d[self.p:self.p + n]
        self.p += n
        return s.decode("utf-8", "replace")


def method_sig(r):
    generic = r.boolean()
    tipo = r.i32()
    nombre = r.string()
    sig = {"generic": generic, "tipo": tipo, "nombre": nombre, "args": []}
    if generic:
        for _ in range(r.count()):
            sig["args"].append(r.i32())
        for _ in range(r.count()):
            if r.boolean():
                sig["args"].append(r.string())
            else:
                sig["args"].append(r.i32())
    else:
        for _ in range(r.count()):
            sig["args"].append(r.i32())
    return sig


def find_start(data):
    """El parche empieza en el magic, justo antes del tipo del puente IFix."""
    i = data.find(b"IFix.ILFixInterfaceBridge")
    while i != -1:
        if i - 9 >= 0:
            n = data[i - 1]
            if 25 <= n < 200:
                return i - 9
        i = data.find(b"IFix.ILFixInterfaceBridge", i + 1)
    raise SystemExit("no se encontro el inicio del parche")


def parse(data, start):
    r = Rdr(data, start)
    out = {"inicio": start, "magic": r.u64(), "pos": {}}

    def mark(name):
        out["pos"][name] = r.p

    out["puente"] = r.string()
    mark("puente")
    out["tipos"] = [r.string() for _ in range(r.count())]
    mark("tipos")
    n = r.count()
    methods = []
    for mid in range(n):
        code = []
        for _ in range(r.count()):
            code.append((r.i32(), r.i32()))
        eh = [r.i32() for _ in range(r.count() * 6)]
        methods.append({"id": mid, "code": code, "eh": eh})
    out["metodos"] = methods
    mark("metodos")
    out["metodosExternos"] = [method_sig(r) for _ in range(r.count())]
    mark("firmas")
    out["strings"] = [r.string() for _ in range(r.count())]
    mark("strings")
    campos = []
    for _ in range(r.count()):
        f = {"nuevo": r.boolean(), "tipoDecl": r.i32(), "nombre": r.string()}
        if f["nuevo"]:
            f["tipo"] = r.i32()
            f["cctor"] = r.i32()
        campos.append(f)
    out["campos"] = campos
    mark("campos")
    out["camposEstaticos"] = [(r.i32(), r.i32()) for _ in range(r.count())]
    mark("estaticos")
    out["anonimos"] = []
    for _ in range(r.count()):
        a = {"tiposCampos": [r.i32() for _ in range(r.count())]}
        a["ctor"] = r.i32()
        a["ctorParams"] = r.i32()
        if r.count():
            out["parcial"] = "clase anonima con interfaces: hace falta metadatos"
            return out
        a["vtable"] = [r.i32() for _ in range(r.count())]
        out["anonimos"].append(a)
    mark("anonimos")
    out["wrapper"] = r.string()
    out["idmap"] = r.string()
    mark("wrapper")
    # Tras el idmap hay un byte de mas (0x01 en este parche) antes de fixCount.
    if r.d[r.p] in (0, 1):
        out["byteTrasIdmap"] = r.u8()
    try:
        out["fix"] = [(method_sig(r), r.i32()) for _ in range(r.count())]
        mark("fix")
        out["clasesNuevas"] = [r.string() for _ in range(r.count())]
        mark("nuevas")
    except Exception as err:
        out["error"] = "tras %s: %s" % (out["pos"].get("wrapper"), err)
    out["fin"] = r.p
    return out


def main():
    if len(sys.argv) < 2:
        raise SystemExit(__doc__)
    data = open(sys.argv[1], "rb").read()
    start = find_start(data)
    p = parse(data, start)
    print("parche en %#x  magic=%#x  puente=%s" % (p["inicio"], p["magic"], p["puente"]))
    print("tipos externos: %d   metodos: %d   firmas externas: %d   strings: %d"
          % (len(p["tipos"]), len(p["metodos"]), len(p["metodosExternos"]), len(p["strings"])))
    print("campos: %d  estaticos: %d  anonimos: %d  fix: %d  clases nuevas: %d"
          % (len(p["campos"]), len(p["camposEstaticos"]), len(p["anonimos"]),
             len(p.get("fix", [])), len(p.get("clasesNuevas", []))))
    print("posiciones:", ", ".join("%s=%#x" % kv for kv in p["pos"].items()))
    if p.get("error"):
        print("ERROR:", p["error"])
    if p.get("fix"):
        print("metodos del juego parcheados (fix list):")
        for sig, mid in p["fix"]:
            print("  %-30s tipo=%-3d methodId=%d" % (sig["nombre"], sig["tipo"], mid))
    if "parcial" in p:
        print("NOTA:", p["parcial"])
    else:
        print("fin del parche en %#x (quedan %d bytes del archivo)" % (p["fin"], len(data) - p["fin"]))
    if "--dump-strings" in sys.argv:
        for i, s in enumerate(p["strings"]):
            print("  [%d] %r" % (i, s[:200]))
    if "--methods" in sys.argv:
        n = int(sys.argv[sys.argv.index("--methods") + 1])
        for m in p["metodos"][:n]:
            print("metodo %d: %d instrucciones, %d eh" % (m["id"], len(m["code"]), len(m["eh"]) // 6))
            print("   ", m["code"][:20])


if __name__ == "__main__":
    main()
