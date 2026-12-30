#!/usr/bin/env python3
"""Parchea 3106 v3.2.8 (x7lean.ipa) para que la licencia valga siempre.

La app de Moon valida la llave contra su servidor Supabase
(MoonLicense.rpc -> https://<proyecto>.supabase.co/rest/v1/rpc/activate_license
y .../verify_license) y baja su catálogo de .../functions/v1/patch-catalog.
Este parche cambia solo la dirección base (MoonConfig.supabaseURL) para que
las tres respuestas las sirva nuestro repo público:

  https://raw.githubusercontent.com/axelmunoz106-prog/FFExternal/main/rest/v1/rpc/activate_license
  https://raw.githubusercontent.com/axelmunoz106-prog/FFExternal/main/rest/v1/rpc/verify_license
  https://raw.githubusercontent.com/axelmunoz106-prog/FFExternal/main/functions/v1/patch-catalog

El JSON de las dos primeras responde success=true / status="active" y sin
expires_at, así que cualquier llave (por ejemplo "1") queda activa y sin
caducidad. La tercera es una copia del catálogo de Moon apuntando a los
paquetes espejados en este mismo repo.

Tres cambios en el binario arm64 `Payload/3106.app/3106`:

  1. 0x10047f6cc (init de MoonConfig.supabaseURL): la cadena de la URL se
     mueve al relleno cero de __TEXT en 0x1005f3800 y se ajusta el largo.
  2. 0x1004972bc (MoonLicense.rpc): el método HTTP pasa de POST a GET,
     copiando las tres instrucciones que ya usa MoonCatalog.fetchSync, y
     0x1004973ec (httpBody = datos) se cambia por un nop para que el GET no
     lleve cuerpo.
  3. Nada más: no se toca la UI ni la lógica de licencias.

Uso: python3 tools/crack/patch_3106.py entrada.ipa salida.ipa
"""

import os
import struct
import sys
import zipfile

BASE_URL = "https://raw.githubusercontent.com/axelmunoz106-prog/FFExternal/main"
NEW_BASE = 0x1005F3800          # relleno entre __eh_frame y __oslogstring
TEXT_BIAS = 0x100000000         # __TEXT se mapea en 0x100000000 y fileoff 0

INIT_PC = 0x10047F6CC           # one-time initialization for supabaseURL
INIT_STR_LEN = 0x10047F6E0      # mov x0, #40 (largo de la cadena)
RPC_HTTP_METHOD = 0x1004972BC   # httpMethod = "POST"
RPC_HTTP_BODY = 0x1004973EC     # httpBody = <datos JSON>
GET_METHOD_SRC = 0x1004851F8    # httpMethod = "GET" en MoonCatalog.fetchSync

OLD_WORDS = {
    0x10047F6CC: 0xB0000428,    # adrp x8, 0x100504000
    0x10047F6D0: 0x91068108,    # add x8, x8, #0x1a0
    0x10047F6E0: 0xD2800500,    # mov x0, #0x28
    0x1004972BC: 0x5289EA00,    # mov w0, #0x4f50  ("PO")
    0x1004972C0: 0x72AA8A60,    # movk w0, #0x5453, lsl #16 ("ST")
    0x1004972C4: 0xD2FC8001,    # mov x1, #-0x1c00000000000000 (4 bytes)
    0x1004973EC: 0x940149B8,    # bl URLRequest.httpBody.setter
}


def adrp(rd, target, pc):
    imm = ((target & ~0xFFF) - (pc & ~0xFFF)) >> 12
    immlo = imm & 3
    immhi = (imm >> 2) & 0x7FFFF
    return 0x90000000 | (immlo << 29) | (immhi << 5) | rd


def add_imm(rd, rn, imm):
    return 0x91000000 | ((imm & 0xFFF) << 10) | (rn << 5) | rd


def movz(rd, imm, hw=0, sf=1):
    base = 0xD2800000 if sf else 0x52800000
    return base | (hw << 21) | ((imm & 0xFFFF) << 5) | rd


def patch_binary(data):
    def word(addr):
        return struct.unpack_from("<I", data, addr - TEXT_BIAS)[0]

    for addr, expected in OLD_WORDS.items():
        actual = word(addr)
        if actual != expected:
            raise SystemExit("3106 inesperado en %#x: %#x != %#x" % (addr, actual, expected))

    url = BASE_URL.encode()
    if len(url) > 0x7FF:
        raise SystemExit("URL demasiado larga")
    site = NEW_BASE - TEXT_BIAS
    if any(data[site:site + len(url) + 1]):
        raise SystemExit("el hueco %#x no está vacío" % NEW_BASE)
    data[site:site + len(url) + 1] = url + b"\0"

    # 1. URL base: adrp/add a la cadena nueva y el largo en movz
    struct.pack_into("<I", data, INIT_PC - TEXT_BIAS, adrp(8, NEW_BASE, INIT_PC))
    struct.pack_into("<I", data, INIT_PC + 4 - TEXT_BIAS, add_imm(8, 8, NEW_BASE & 0xFFF))
    struct.pack_into("<I", data, INIT_STR_LEN - TEXT_BIAS, movz(0, len(url)))

    # 2. rpc: POST -> GET (las mismas tres instrucciones de fetchSync) y sin
    #    cuerpo: raw.githubusercontent.com contesta 200 a un GET normal, pero
    #    el cuerpo de un GET sobra (y un POST da 403).
    for i in range(3):
        src = word(GET_METHOD_SRC + 4 * i)
        struct.pack_into("<I", data, RPC_HTTP_METHOD + 4 * i - TEXT_BIAS, src)
    if word(GET_METHOD_SRC) != 0x5288A8E0 or word(GET_METHOD_SRC + 8) != 0xD2FC6001:
        raise SystemExit("fetchSync no usa GET como se esperaba")
    struct.pack_into("<I", data, RPC_HTTP_BODY - TEXT_BIAS, 0xD503201F)  # nop
    return data


def main():
    if len(sys.argv) != 3:
        raise SystemExit("uso: patch_3106.py entrada.ipa salida.ipa")
    src, dst = sys.argv[1], sys.argv[2]
    bin_name = "Payload/3106.app/3106"
    with zipfile.ZipFile(src) as zin:
        names = zin.namelist()
        if bin_name not in names:
            raise SystemExit("no está %s en %s" % (bin_name, src))
        info = zin.getinfo(bin_name)
        data = bytearray(zin.read(bin_name))
        data = patch_binary(data)
        with zipfile.ZipFile(dst, "w") as zout:
            for item in zin.infolist():
                payload = bytes(data) if item.filename == bin_name else zin.read(item.filename)
                zi = zipfile.ZipInfo(item.filename, date_time=item.date_time)
                zi.compress_type = item.compress_type
                zi.external_attr = item.external_attr
                zi.internal_attr = item.internal_attr
                zi.create_system = item.create_system
                zout.writestr(zi, payload)
        print("ok: %s (%d bytes), url de %d caracteres en %#x" % (dst, os.path.getsize(dst), len(BASE_URL), NEW_BASE))
        print("método HTTP en %#x: %#x %#x %#x" % (
            RPC_HTTP_METHOD, struct.unpack_from("<I", data, RPC_HTTP_METHOD - TEXT_BIAS)[0],
            struct.unpack_from("<I", data, RPC_HTTP_METHOD + 4 - TEXT_BIAS)[0],
            struct.unpack_from("<I", data, RPC_HTTP_METHOD + 8 - TEXT_BIAS)[0]))


if __name__ == "__main__":
    main()
