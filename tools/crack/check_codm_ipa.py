#!/usr/bin/env python3
"""Compara dos IPA (original y parcheado) miembro a miembro y vuelca los
segmentos y secciones del Mach-O de anubis.

Sirve para dos cosas:
  * confirmar que el IPA parcheado solo se diferencia del original en anubis
    (y en el rezip);
  * ver en que segmento caen las secciones de punteros de simbolos
    (__got / __la_symbol_ptr) de anubis: si estan en __DATA_CONST (solo
    lectura) el rebind de CrashSight las reescribe sin mprotect y se cae con
    KERN_PROTECTION_FAILURE, con o sin parche.

Uso: check_codm_ipa.py original.ipa parcheado.ipa
"""

import hashlib
import struct
import sys
import zipfile

ANUBIS = "Payload/cod.app/Frameworks/anubis.framework/anubis"

LC_SEGMENT_64 = 0x19
PTR_TYPES = {0x6: "S_NON_LAZY_SYMBOL_POINTERS", 0x7: "S_LAZY_SYMBOL_POINTERS",
             0x8: "S_SYMBOL_STUBS"}
PROT = {1: "r", 2: "w", 3: "rw", 4: "x", 5: "rx", 7: "rwx"}


def sections(data):
    if struct.unpack_from("<I", data, 0)[0] != 0xFEEDFACF:
        raise SystemExit("no es Mach-O 64")
    ncmds = struct.unpack_from("<I", data, 16)[0]
    off = 32
    segs, out = [], []
    for _ in range(ncmds):
        cmd, cmdsize = struct.unpack_from("<II", data, off)
        if cmd == LC_SEGMENT_64:
            name, = struct.unpack_from("<16s", data, off + 8)
            vmaddr, vmsize, fileoff, filesize = struct.unpack_from("<QQQQ", data, off + 24)
            initprot = struct.unpack_from("<i", data, off + 60)[0]
            nsects = struct.unpack_from("<I", data, off + 64)[0]
            sname = name.rstrip(b"\0").decode()
            segs.append((sname, vmaddr, fileoff, initprot))
            so = off + 72
            for _ in range(nsects):
                sect, = struct.unpack_from("<16s", data, so)
                addr, size = struct.unpack_from("<QQ", data, so + 32)
                offset = struct.unpack_from("<I", data, so + 48)[0]
                flags = struct.unpack_from("<I", data, so + 64)[0]
                out.append((sname, sect.rstrip(b"\0").decode(), addr, size, offset, flags))
                so += 80
        off += cmdsize
    return segs, out


def compare(path_a, path_b):
    with zipfile.ZipFile(path_a) as za, zipfile.ZipFile(path_b) as zb:
        ma = {i.filename: i for i in za.infolist()}
        mb = {i.filename: i for i in zb.infolist()}
        print("A: %d entradas   B: %d entradas" % (len(ma), len(mb)))
        solo_a = sorted(set(ma) - set(mb))
        solo_b = sorted(set(mb) - set(ma))
        if solo_a:
            print("solo en A:", solo_a[:20], "..." if len(solo_a) > 20 else "")
        if solo_b:
            print("solo en B:", solo_b[:20], "..." if len(solo_b) > 20 else "")
        dif = []
        for n in ma:
            if n not in mb:
                continue
            ia, ib = ma[n], mb[n]
            if ia.CRC != ib.CRC or ia.file_size != ib.file_size:
                dif.append((n, "contenido"))
            elif ia.compress_type != ib.compress_type:
                dif.append((n, "compresion %d -> %d" % (ia.compress_type, ib.compress_type)))
            elif ia.compress_size != ib.compress_size:
                dif.append((n, "tamano comprimido %d -> %d" % (ia.compress_size, ib.compress_size)))
        print("miembros con diferencias: %d" % len(dif))
        for n, why in dif[:40]:
            print("  %-70s %s" % (n, why))
        da, db = za.read(ANUBIS), zb.read(ANUBIS)
    print("anubis A %d sha=%s" % (len(da), hashlib.sha256(da).hexdigest()))
    print("anubis B %d sha=%s" % (len(db), hashlib.sha256(db).hexdigest()))
    if len(da) == len(db):
        ch = [i for i in range(len(da)) if da[i] != db[i]]
        print("bytes distintos en anubis: %d %s" % (len(ch), [hex(i) for i in ch[:16]]))
    return da, db


def dump(data, tag):
    segs, sects = sections(data)
    print("--- %s segmentos ---" % tag)
    for name, vmaddr, fileoff, prot in segs:
        print("  %-16s vmaddr=%#x fileoff=%#x prot=%s" % (name, vmaddr, fileoff, PROT.get(prot & 7, prot)))
    print("--- %s secciones de punteros / stubs ---" % tag)
    for seg, sect, addr, size, offset, flags in sects:
        t = flags & 0xFF
        if t in PTR_TYPES or t == 0x2 or sect in ("__got", "__la_symbol_ptr", "__nl_symbol_ptr", "__auth_got"):
            print("  %-14s %-18s addr=%#x size=%#x off=%#x tipo=%s prot_seg=%s" % (
                seg, sect, addr, size, offset, PTR_TYPES.get(t, hex(t)),
                PROT.get(dict((s[0], s[3]) for s in segs).get(seg, 0) & 7, "?")))


def main():
    if len(sys.argv) != 3:
        raise SystemExit(__doc__)
    da, db = compare(sys.argv[1], sys.argv[2])
    dump(da, "A")
    if da != db:
        dump(db, "B")
        segs_a, sects_a = sections(da)
        segs_b, sects_b = sections(db)
        for sa, sb in zip(sects_a, sects_b):
            if sa != sb:
                print("seccion distinta:", sa, sb)


if __name__ == "__main__":
    main()
