#!/usr/bin/env python3
"""Desensamblador (parcial) del parche de InjectFix que sirve ROMEFFHX.

IFix baraja los numeros de opcode en cada proyecto, asi que la tabla de abajo
esta deducida de los propios 390 metodos del parche (por el rango de los
operandos y por el contexto en que aparecen):

  175 CallExtern  el operando bajo (o & 0xFFFF) es un id de las 273 firmas
  16  Ldstr       operando siempre 0..2207 (los 2208 strings internos)
  180 Ldc_I4      constantes enteras
  3   Ldc_R4      constantes float (1056964608 = 1.0f)
  144 Ldfld       operandos siempre 0..689 (los 690 campos)
  154 Stfld       igual, en posicion de escritura
  151 Ldsfld      operando (tipo << 16) | slot
  17  Ldthis      operando siempre 0
  20  Ldloc       operandos pequenos (indice de local)
  176 Stloc
  28  Ldarg
  62  Brfalse     operando siempre dentro del metodo (salto)
  136 Ret         ultima instruccion de los 390 metodos

El resto de opcodes salen con su numero (code#N) porque el barajado no
permite asegurarlos sin el dump de IFix.Core del juego.

Uso:
  ifix_dis.py cab.bin list
  ifix_dis.py cab.bin find SendWebRequest
  ifix_dis.py cab.bin disasm 255
"""

import os
import struct
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ifix  # noqa: E402

OPS = {
    175: "CallExtern", 16: "Ldstr", 180: "Ldc_I4", 3: "Ldc_R4",
    144: "Ldfld", 154: "Stfld", 151: "Ldsfld", 17: "Ldthis",
    20: "Ldloc", 176: "Stloc", 28: "Ldarg", 62: "Brfalse", 136: "Ret",
}


def short(t):
    return t.split(",")[0]


def load(path):
    data = open(path, "rb").read()
    return ifix.parse(data, ifix.find_start(data))


def describe(p, op, og):
    e, t, f = p["metodosExternos"], p["tipos"], p["campos"]
    if op == 175 and (og & 0xFFFF) < len(e):
        x = e[og & 0xFFFF]
        return "%s::%s(args=%d)" % (short(t[x["tipo"]]), x["nombre"], len(x["args"]))
    if op in (144, 154) and 0 <= og < len(f):
        return "campo %s" % f[og]["nombre"]
    if op == 16:
        return "str#%d" % og
    if op == 3:
        try:
            return "f32=%g" % struct.unpack("<f", struct.pack("<i", og))[0]
        except Exception:
            pass
    if op == 151 and (og >> 16) < len(t):
        return "%s slot %d" % (short(t[og >> 16]), og & 0xFFFF)
    return ""


def disasm(p, mid):
    m = p["metodos"][mid]
    print("metodo %d: %d instrucciones" % (mid, len(m["code"])))
    for i, (op, og) in enumerate(m["code"]):
        print("%4d  %-10s %12d  %s" % (i, OPS.get(op, "code#%d" % op), og, describe(p, op, og)))


def main():
    if len(sys.argv) < 3:
        raise SystemExit(__doc__)
    p = load(sys.argv[1])
    cmd = sys.argv[2]
    if cmd == "list":
        for m in p["metodos"]:
            calls = [p["metodosExternos"][o & 0xFFFF] for c, o in m["code"]
                     if c == 175 and (o & 0xFFFF) < len(p["metodosExternos"])]
            top = sorted({x["nombre"] for x in calls})[:4]
            print("%4d  %5d instr  %s" % (m["id"], len(m["code"]), ", ".join(top)))
    elif cmd == "find":
        want = sys.argv[3]
        for m in p["metodos"]:
            for c, o in m["code"]:
                if c == 175 and (o & 0xFFFF) < len(p["metodosExternos"]):
                    if want.lower() in p["metodosExternos"][o & 0xFFFF]["nombre"].lower():
                        print("metodo %d usa %s" % (m["id"], p["metodosExternos"][o & 0xFFFF]["nombre"]))
                        break
    elif cmd == "disasm":
        disasm(p, int(sys.argv[3]))
    else:
        print(__doc__)


if __name__ == "__main__":
    main()
