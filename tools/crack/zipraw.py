#!/usr/bin/env python3
"""Reescribe un ZIP copiando los flujos comprimidos tal cual.

Sirve para parchear un IPA tocando solo el miembro que se cambia: el resto de
entradas se copian byte a byte (mismos datos comprimidos, mismo CRC, mismo
tamano), asi que lo unico distinto del IPA nuevo es ese miembro.
"""

import struct
import zipfile
import zlib


def _dos_time(dt):
    y, mo, d, h, mi, s = dt
    if y < 1980:
        y = 1980
    return ((h << 11) | (mi << 5) | (s // 2)), (((y - 1980) << 9) | (mo << 5) | d)


def raw_members(path):
    """[(ZipInfo, bytes comprimidos, extra local, nombre en bytes)]"""
    raw = open(path, "rb").read()
    out = []
    with zipfile.ZipFile(path) as z:
        comment = z.comment
        for info in z.infolist():
            ho = info.header_offset
            nlen, elen = struct.unpack_from("<HH", raw, ho + 26)
            nameb = raw[ho + 30:ho + 30 + nlen]
            lextra = raw[ho + 30 + nlen:ho + 30 + nlen + elen]
            doff = ho + 30 + nlen + elen
            out.append((info, raw[doff:doff + info.compress_size], lextra, nameb))
    return out, comment


def _deflate(payload):
    co = zlib.compressobj(9, zlib.DEFLATED, -15)
    return co.compress(payload) + co.flush()


def rewrite(orig_path, out_path, replacements=None):
    """Copia orig_path a out_path cambiando solo los miembros de replacements."""
    replacements = replacements or {}
    members, comment = raw_members(orig_path)
    central = []
    with open(out_path, "wb") as f:
        for info, comp, lextra, nameb in members:
            method = info.compress_type
            crc, csize, usize = info.CRC, info.compress_size, info.file_size
            data = comp
            if info.filename in replacements:
                payload = replacements[info.filename]
                crc = zlib.crc32(payload) & 0xFFFFFFFF
                usize = len(payload)
                if method == zipfile.ZIP_STORED:
                    data = payload
                else:
                    data = _deflate(payload)
                    method = zipfile.ZIP_DEFLATED
                csize = len(data)
            flags = info.flag_bits & ~0x08
            dtime, ddate = _dos_time(info.date_time)
            offset = f.tell()
            f.write(struct.pack("<IHHHHHIIIHH", 0x04034B50, info.extract_version, flags,
                                method, dtime, ddate, crc, csize, usize,
                                len(nameb), len(lextra)))
            f.write(nameb)
            f.write(lextra)
            f.write(data)
            central.append(struct.pack(
                "<IHHHHHHIIIHHHHHII", 0x02014B50,
                (info.create_system << 8) | info.create_version, info.extract_version,
                flags, method, dtime, ddate, crc, csize, usize,
                len(nameb), len(info.extra), len(info.comment), 0,
                info.internal_attr, info.external_attr, offset)
                + nameb + info.extra + info.comment)
        cd_start = f.tell()
        for rec in central:
            f.write(rec)
        cd_size = f.tell() - cd_start
        f.write(struct.pack("<IHHHHIIH", 0x06054B50, 0, 0, len(central), len(central),
                            cd_size, cd_start, len(comment)))
        f.write(comment)
