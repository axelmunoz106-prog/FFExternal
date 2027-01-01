#!/usr/bin/env python3
"""Analiza el framework anubis (mod menu CODM 0asis/Anubis) sin capstone.

Uso: anubis_probe.py anubis [--xrefs] [--ctx] [--syms]

- Lista secciones Mach-O.
- Busca cadenas interesantes en __cstring/__objc_methname y muestra contexto.
- Busca referencias ADRP+ADD a direcciones dadas (los VA son iguales al file
  offset en __TEXT).
- Busca nombres de símbolos estáticos (curl, SSL, json, http).
"""

import re
import struct
import sys

KEYWORDS = [
    "http", "api", "key", "licen", "expire", "expir", "activ", "token",
    "device", "json", "com.", ".xyz", ".top", ".cc", ".io", "login", "auth",
    "valid", "udid", "idfa", "vpn", "proxy", "oasis", "anubis", "plp",
    "success", "fail", "error", "date", "bind", "hwid", "imei", "serial",
    "Enter", "Activate", "Expire", "Notice", "Update", "download", "version",
]


def parse(data):
    magic = struct.unpack_from("<I", data, 0)[0]
    assert magic == 0xFEEDFACF, "no es Mach-O 64 LE: %#x" % magic
    ncmds = struct.unpack_from("<I", data, 16)[0]
    off = 32
    sections = []
    symtab = None
    for _ in range(ncmds):
        cmd, cmdsize = struct.unpack_from("<II", data, off)
        if cmd == 0x19:  # LC_SEGMENT_64
            nsects = struct.unpack_from("<I", data, off + 64)[0]
            so = off + 72
            for _ in range(nsects):
                sectname = data[so:so + 16].split(b"\0")[0].decode("latin1")
                segname = data[so + 16:so + 32].split(b"\0")[0].decode("latin1")
                addr, size = struct.unpack_from("<QQ", data, so + 32)
                offset = struct.unpack_from("<I", data, so + 48)[0]
                sections.append((segname, sectname, addr, size, offset))
                so += 80
        elif cmd == 0x2:  # LC_SYMTAB
            symtab = struct.unpack_from("<IIII", data, off + 8)
        off += cmdsize
    return sections, symtab


def section(sections, name):
    for seg, sect, addr, size, offset in sections:
        if sect == name:
            return addr, size, offset
    return None


def cstrings(data, start, size):
    blob = data[start:start + size]
    pos = 0
    while pos < len(blob):
        end = blob.find(b"\0", pos)
        if end < 0:
            end = len(blob)
        s = blob[pos:end]
        if len(s) >= 3:
            yield start + pos, s.decode("latin1")
        pos = end + 1


def find_xrefs(data, text_va, text_size, targets):
    """Busca ADRP+ADD que resuelvan a cada target. Devuelve {va: [pc...]}."""
    out = {t: [] for t in targets}
    pending = {}  # pc -> pagina
    end = text_size - 4
    for i in range(0, end, 4):
        insn = struct.unpack_from("<I", data, text_va + i)[0]
        pc = text_va + i
        # ADRP: (insn & 0x9F000000) == 0x90000000
        if (insn & 0x9F000000) == 0x90000000:
            immlo = (insn >> 29) & 3
            immhi = (insn >> 5) & 0x7FFFF
            imm = (immhi << 2) | immlo
            if imm & 0x100000:
                imm -= 0x200000
            rd = insn & 0x1F
            pending[(pc, rd)] = (pc & ~0xFFF) + (imm << 12)
            continue
        # ADD (imm): (insn & 0x7F800000) == 0x11000000
        if (insn & 0x7F800000) == 0x11000000:
            rn = (insn >> 5) & 0x1F
            rd = insn & 0x1F
            imm12 = (insn >> 10) & 0xFFF
            base = pending.get((pc - 4, rn))
            if base is not None:
                va = base + imm12
                if va in out:
                    out[va].append(pc)
            continue
        # LDR (imm, 64/32-bit unsigned offset): (insn & 0xFFC00000) == 0xF9400000 / 0xB9400000
        if (insn & 0xFFC00000) in (0xF9400000, 0xB9400000):
            rn = (insn >> 5) & 0x1F
            base = pending.get((pc - 4, rn))
            if base is not None:
                scale = 8 if (insn & 0xFFC00000) == 0xF9400000 else 4
                va = base + ((insn >> 10) & 0xFFF) * scale
                if va in out:
                    out[va].append(pc)
    return out


def main():
    if len(sys.argv) < 2:
        raise SystemExit(__doc__)
    path = sys.argv[1]
    args = set(sys.argv[2:])
    data = open(path, "rb").read()
    print("tamano: %d" % len(data))
    sections, symtab = parse(data)
    for seg, sect, addr, size, offset in sections:
        if sect in ("__text", "__cstring", "__objc_methname", "__cfstring", "__data"):
            print("sect %s,%s addr=%#x size=%#x off=%#x" % (seg, sect, addr, size, offset))
    if symtab:
        print("symtab: symoff=%#x nsyms=%d stroff=%#x strsize=%d" % symtab)
        n = symtab[1]
        if n and n < 5_000_000:
            names = []
            for i in range(n):
                strx = struct.unpack_from("<I", data, symtab[0] + i * 16)[0]
                if strx == 0 or strx >= symtab[3]:
                    continue
                p = symtab[2] + strx
                e = data.find(b"\0", p)
                nm = data[p:e].decode("latin1", "replace")
                names.append(nm)
            print("simbolos: %d" % len(names))
            pat = re.compile(r"curl|SSL_|EVP_|X509|json|http|socket|connect|tcp|dns", re.I)
            hit = [n for n in names if pat.search(n)]
            print("coincidencias: %d" % len(hit))
            for n in hit[:80]:
                print("  sym %s" % n)
    cs = section(sections, "__cstring")
    if cs:
        addr, size, offset = cs
        print("== cadenas interesantes en __cstring ==")
        kw = re.compile("|".join(KEYWORDS))
        for va, s in cstrings(data, offset, size):
            if kw.search(s):
                print("  %#x: %s" % (va, s[:160]))
    if "--ctx" in args:
        for needle in (b"Expire date", b"Enter key", b"Activate"):
            p = data.find(needle)
            while p >= 0:
                print("== ctx %r @ %#x ==" % (needle.decode(), p))
                blob = data[max(0, p - 256):p + 512]
                txt = "".join(chr(c) if 32 <= c < 127 else ("\n" if c == 0 else ".") for c in blob)
                print(txt)
                p = data.find(needle, p + 1)
    if "--xrefs" in args:
        patterns = [b"Expire date", b"Enter key", b"Activate", b"Dear ImGui"]
        targets = []
        for pat in patterns:
            p = data.find(pat)
            if p >= 0:
                targets.append(p)
                print("objetivo %s @ %#x" % (pat.decode(), p))
        ts = section(sections, "__text")
        if ts and targets:
            xr = find_xrefs(data, ts[0], ts[1], set(targets))
            for t in targets:
                print("xrefs %#x: %s" % (t, ", ".join("%#x" % x for x in xr[t])))


if __name__ == "__main__":
    main()
