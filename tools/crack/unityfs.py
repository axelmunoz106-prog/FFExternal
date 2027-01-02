#!/usr/bin/env python3
"""Lee un paquete UnityFS (formato de Unity 2018.4) y saca los archivos que
lleva dentro. Solo biblioteca estándar: LZ4 en bloque implementado a mano.

  extract bundle outdir [--list]
"""

import lzma
import struct
import sys


def lz4_block(src, out_size):
    dst = bytearray()
    i, n = 0, len(src)
    while i < n:
        token = src[i]
        i += 1
        lit = token >> 4
        if lit == 15:
            while True:
                b = src[i]
                i += 1
                lit += b
                if b != 255:
                    break
        dst += src[i:i + lit]
        i += lit
        if i >= n or len(dst) >= out_size:
            break
        off = src[i] | (src[i + 1] << 8)
        i += 2
        mlen = token & 0xF
        if mlen == 15:
            while True:
                b = src[i]
                i += 1
                mlen += b
                if b != 255:
                    break
        mlen += 4
        start = len(dst) - off
        if start < 0:
            raise ValueError("LZ4: offset fuera de rango")
        for k in range(mlen):
            dst.append(dst[start + k])
    return bytes(dst)


def cstr(buf, off):
    end = buf.index(b"\0", off)
    return buf[off:end].decode("utf-8", "replace"), end + 1


def read_bundle(data):
    if data[:7] != b"UnityFS":
        raise ValueError("no es UnityFS")
    off = 8
    version = struct.unpack_from(">I", data, off)[0]
    off += 4
    unity_version, off = cstr(data, off)
    unity_revision, off = cstr(data, off)
    size = struct.unpack_from(">q", data, off)[0]
    off += 8
    csize, usize, flags = struct.unpack_from(">III", data, off)
    off += 12
    if version >= 7:
        off = (off + 15) & ~15
    comp = flags & 0x3F
    info = data[len(data) - csize:] if flags & 0x80 else data[off:off + csize]
    if not flags & 0x80:
        off += csize
    if comp == 0:
        raw = info
    elif comp in (2, 3):
        raw = lz4_block(info, usize)
    elif comp == 1:
        raw = lzma.decompress(info)
    else:
        raise ValueError("compresion desconocida %d" % comp)
    if len(raw) != usize:
        raise ValueError("blocksInfo: %d != %d" % (len(raw), usize))
    p = 16
    nblocks = struct.unpack_from(">I", raw, p)[0]
    p += 4
    blocks = []
    for _ in range(nblocks):
        u, c, f = struct.unpack_from(">IIH", raw, p)
        p += 10
        blocks.append((u, c, f & 0x3F))
    nnodes = struct.unpack_from(">I", raw, p)[0]
    p += 4
    nodes = []
    for _ in range(nnodes):
        noff, nsize, nflags = struct.unpack_from(">qqI", raw, p)
        p += 20
        path, p = cstr(raw, p)
        nodes.append((noff, nsize, path))
    # bloques de datos
    stream = bytearray()
    for u, c, f in blocks:
        chunk = data[off:off + c]
        off += c
        if f == 0:
            stream += chunk
        elif f in (2, 3):
            stream += lz4_block(chunk, u)
        elif f == 1:
            stream += lzma.decompress(chunk)
        else:
            raise ValueError("bloque con compresion %d" % f)
    return version, unity_version, unity_revision, nodes, bytes(stream)


def main():
    if len(sys.argv) < 3:
        print(__doc__)
        return
    data = open(sys.argv[1], "rb").read()
    version, uv, ur, nodes, stream = read_bundle(data)
    print("UnityFS v%d unity=%s rev=%s  (%d bytes descomprimidos)"
          % (version, uv, ur, len(stream)))
    for noff, nsize, path in nodes:
        print("  %-70s %9d" % (path, nsize))
    if "--list" not in sys.argv:
        import os
        os.makedirs(sys.argv[2], exist_ok=True)
        for noff, nsize, path in nodes:
            name = os.path.basename(path) or "cAB-00000000000000000000000000000000"
            with open(os.path.join(sys.argv[2], name), "wb") as fh:
                fh.write(stream[noff:noff + nsize])
            print("escrito", name)


if __name__ == "__main__":
    main()
