#!/usr/bin/env python3
"""Desensambla anubis con anotaciones (stubs, binds, strings, selectores, VM).

Uso:
  anubis_dis.py anubis [--stubs] [--vmcalls] [0xADDR:N ...]
Requiere capstone (pip install capstone).
"""

import struct
import sys

try:
    import capstone
except ImportError:
    raise SystemExit("falta capstone: pip install capstone")

VM_RANGES = [(0xC30000, 0xC80000), (0xC80000, 0x18C4000)]


def uleb(data, i):
    r = 0
    s = 0
    while True:
        b = data[i]
        i += 1
        r |= (b & 0x7F) << s
        if not (b & 0x80):
            return r, i
        s += 7


def sleb(data, i):
    r = 0
    s = 0
    while True:
        b = data[i]
        i += 1
        r |= (b & 0x7F) << s
        s += 7
        if not (b & 0x80):
            if b & 0x40:
                r -= 1 << s
            return r, i


def parse(data):
    ncmds = struct.unpack_from("<I", data, 16)[0]
    off = 32
    secs = []
    segs = []
    symtab = None
    dyld = None
    for _ in range(ncmds):
        cmd, cs = struct.unpack_from("<II", data, off)
        if cmd == 0x19:
            segname = data[off + 8:off + 24].split(b"\0")[0].decode("latin1")
            vmaddr, vmsize, fileoff, filesize = struct.unpack_from("<QQQQ", data, off + 24)
            segs.append(dict(name=segname, addr=vmaddr, size=vmsize, off=fileoff))
            nsects = struct.unpack_from("<I", data, off + 64)[0]
            so = off + 72
            for _ in range(nsects):
                sect = data[so:so + 16].split(b"\0")[0].decode("latin1")
                seg = data[so + 16:so + 32].split(b"\0")[0].decode("latin1")
                addr, size = struct.unpack_from("<QQ", data, so + 32)
                foff = struct.unpack_from("<I", data, so + 48)[0]
                flags, res1, res2 = struct.unpack_from("<III", data, so + 64)
                secs.append(dict(seg=seg, sect=sect, addr=addr, size=size, off=foff,
                                 flags=flags, res1=res1, res2=res2))
                so += 80
        elif cmd == 0x2:
            symtab = struct.unpack_from("<IIII", data, off + 8)
        elif cmd == 0x80000022:
            v = struct.unpack_from("<10I", data, off + 8)
            dyld = dict(bind_off=v[2], bind_size=v[3], lazy_off=v[6], lazy_size=v[7])
        off += cs
    return secs, segs, symtab, dyld


def _uleb_at(data, boff, i):
    v, p = uleb(data, boff + i)
    return v, p - boff


def binds(data, boff, bsize, segs):
    out = {}
    i = 0
    seg = 0
    addr = 0
    sym = ""
    ptr = 8
    while i < bsize:
        b = data[boff + i]
        i += 1
        op = b & 0xF0
        imm = b & 0x0F
        if op == 0x00:
            continue
        elif op == 0x10:
            continue
        elif op in (0x20, 0x30):
            _, i = _uleb_at(data, boff, i)
        elif op == 0x40:
            e = data.find(b"\0", boff + i)
            sym = data[boff + i:e].decode("latin1", "replace")
            i = e - boff + 1
        elif op == 0x50:
            continue
        elif op == 0x60:
            _, pp = sleb(data, boff + i)
            i = pp - boff
        elif op == 0x70:
            seg = imm
            off2, i = _uleb_at(data, boff, i)
            addr = segs[seg]["addr"] + off2
        elif op == 0x80:
            d, i = _uleb_at(data, boff, i)
            addr += d
        elif op == 0x90:
            out[addr] = sym
            addr += ptr
        elif op == 0xA0:
            d, i = _uleb_at(data, boff, i)
            out[addr] = sym
            addr += d + ptr
        elif op == 0xB0:
            out[addr] = sym
            addr += imm * ptr + ptr
        elif op == 0xC0:
            cnt, i = _uleb_at(data, boff, i)
            skip, i = _uleb_at(data, boff, i)
            for _ in range(cnt):
                out[addr] = sym
                addr += ptr + skip
        elif op == 0xD0:
            sub = data[boff + i]
            i += 1
            if sub == 0x00:
                _, i = _uleb_at(data, boff, i)
            elif sub == 0x01:
                addr += ptr
        else:
            raise SystemExit("bind opcode raro %#x en %#x" % (op, i))
    return out


class A:
    def __init__(self, data):
        self.data = data
        self.secs, self.segs, self.symtab, self.dyld = parse(data)
        self.slotnames = {}
        if self.dyld:
            self.slotnames.update(binds(data, self.dyld["bind_off"], self.dyld["bind_size"], self.segs))
            self.slotnames.update(binds(data, self.dyld["lazy_off"], self.dyld["lazy_size"], self.segs))
        self.stubs = self._stubs()
        self.ostubs = self._objcstubs()

    def _objcstubs(self):
        out = {}
        for s in self.secs:
            if s["sect"] != "__objc_stubs":
                continue
            n = s["size"] // 16
            for i in range(n):
                va = s["addr"] + i * 16
                off = s["off"] + i * 16
                w0, w1, w2, w3 = struct.unpack_from("<IIII", self.data, off)
                if (w0 & 0x9F000000) != 0x90000000:
                    continue
                immlo = (w0 >> 29) & 3
                immhi = (w0 >> 5) & 0x7FFFF
                imm = (immhi << 2) | immlo
                if imm & 0x100000:
                    imm -= 0x200000
                page = (va & ~0xFFF) + (imm << 12)
                if (w1 & 0xFFC00000) != 0xF9400000:
                    continue
                ptr = page + ((w1 >> 10) & 0xFFF) * 8
                p = self.ptr(ptr)
                if p:
                    cs = self.cstr(p)
                    if cs:
                        out[va] = cs
        return out

    def _stubs(self):
        out = {}
        for s in self.secs:
            if s["sect"] not in ("__stubs", "__auth_stubs"):
                continue
            size = s["res2"] or 12
            n = s["size"] // size
            for i in range(n):
                va = s["addr"] + i * size
                off = s["off"] + i * size
                w0, w1 = struct.unpack_from("<II", self.data, off)
                v = va
                if (w0 & 0xFF000000) == 0x58000000:
                    w1 = w0
                    v = va
                elif size >= 12:
                    v = va + 4
                if (w1 & 0xFF000000) != 0x58000000:
                    continue
                imm19 = (w1 >> 5) & 0x7FFFF
                if imm19 & 0x40000:
                    imm19 -= 0x80000
                ptr = v + (imm19 << 2)
                name = self.slotnames.get(ptr)
                if name:
                    out[va] = name
        return out

    def sec_of(self, va):
        for s in self.secs:
            if s["addr"] and s["addr"] <= va < s["addr"] + s["size"]:
                return s
        return None

    def cstr(self, va):
        s = self.sec_of(va)
        if not s or s["sect"] not in ("__cstring", "__objc_methname", "__objc_classname"):
            return None
        o = s["off"] + (va - s["addr"])
        e = self.data.find(b"\0", o)
        if e < 0 or e - o > 300:
            return None
        return self.data[o:e].decode("latin1", "replace")

    def ptr(self, va):
        s = self.sec_of(va)
        if not s:
            return None
        off = s["off"] + (va - s["addr"])
        if off + 8 > len(self.data):
            return None
        return struct.unpack_from("<Q", self.data, off)[0]


def is_vm(va):
    return any(a <= va < b for a, b in VM_RANGES)


def annotate(a, start, n):
    md = capstone.Cs(capstone.CS_ARCH_ARM64, capstone.CS_MODE_ARM)
    md.detail = True
    code = a.data[start:start + n * 4]
    pages = {}
    out = []
    for insn in md.disasm(code, start):
        txt = "%#010x  %-7s %s" % (insn.address, insn.mnemonic, insn.op_str)
        note = ""
        ops = insn.operands
        m = insn.mnemonic
        if m == "adrp" and len(ops) >= 2:
            pages[ops[0].reg] = ops[1].imm
        elif m == "add" and len(ops) >= 3 and ops[2].type == capstone.arm64.ARM64_OP_IMM:
            base = pages.get(ops[1].reg)
            if base is not None:
                va = base + ops[2].imm
                s = a.cstr(va)
                note = '; = "%s"' % s if s else "; = %#x" % va
        elif m in ("ldr", "ldrb", "str", "ldrsb", "ldrh", "ldrsw") and len(ops) >= 2 and ops[1].type == capstone.arm64.ARM64_OP_MEM:
            base = pages.get(ops[1].mem.base)
            if base is not None:
                va = base + ops[1].mem.disp
                s = a.sec_of(va)
                sname = s["sect"] if s else "?"
                note = "; -> %#x (%s)" % (va, sname)
                if s and s["sect"] == "__objc_selrefs":
                    p = a.ptr(va)
                    if p:
                        cs = a.cstr(p)
                        if cs:
                            note += ' sel "%s"' % cs
                if s and s["sect"] in ("__objc_classrefs", "__objc_superrefs"):
                    nm = a.slotnames.get(va)
                    if nm:
                        note += " class %s" % nm.replace("_OBJC_CLASS_$_", "")
                if s and s["sect"] == "__got":
                    nm = a.slotnames.get(va)
                    if nm:
                        note += " import %s" % nm
        elif len(ops) >= 1 and ops[0].type == capstone.arm64.ARM64_OP_IMM and m != "adrp":
            t = ops[0].imm
            if t in a.stubs:
                note = "; %s" % a.stubs[t]
            elif t in a.ostubs:
                note = '; objc "%s"' % a.ostubs[t]
            elif is_vm(t):
                note = "; VM %#x" % t
            else:
                s = a.cstr(t)
                note = '; -> %#x "%s"' % (t, s) if s else "; -> %#x" % t
        out.append(txt + ("   " + note if note else ""))
    return "\n".join(out)


def vmcalls(a):
    md = capstone.Cs(capstone.CS_ARCH_ARM64, capstone.CS_MODE_ARM)
    md.detail = True
    text = [s for s in a.secs if s["sect"] == "__text"][0]
    data = a.data[text["off"]:text["off"] + text["size"]]
    out = []
    for insn in md.disasm(data, text["addr"]):
        if insn.mnemonic in ("bl", "b") and insn.operands and insn.operands[0].type == capstone.arm64.ARM64_OP_IMM:
            t = insn.operands[0].imm
            if is_vm(t):
                out.append((insn.address, insn.mnemonic, t))
    return out


def main():
    if len(sys.argv) < 2:
        raise SystemExit(__doc__)
    data = open(sys.argv[1], "rb").read()
    a = A(data)
    for arg in sys.argv[2:]:
        if arg == "--stubs":
            print("stubs: %d" % len(a.stubs))
            for k in sorted(a.stubs):
                print("  %#x %s" % (k, a.stubs[k]))
        elif arg == "--vmcalls":
            for pc, mn, t in vmcalls(a):
                print("  %#x %s %#x" % (pc, mn, t))
        else:
            s, _, n = arg.partition(":")
            start = int(s, 16)
            print("=== %#x" % start)
            print(annotate(a, start, int(n) if n else 40))


if __name__ == "__main__":
    main()
