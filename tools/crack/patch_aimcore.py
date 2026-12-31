#!/usr/bin/env python3
"""Parchea AIM CORE PRO (ZENInjector 2.0, bundle com.giGzw.xpCCm) para que
acepte cualquier llave (p. ej. "1") como licencia permanente y para que los
mods salgan de nuestro espejo (aimcore/mirror) en vez del servidor original,
que no tiene ninguno cargado (su /config devuelve todas las listas vacías).

Licencia (servidor original https://aimcore.160-236-59-174.sslip.io):
  * -[ZENAuthVC activate], bloque ___21-[ZENAuthVC activate]_block_invoke_2:
    el cbz w26 (campo "valid" de la respuesta) que salta a la rama de llave
    inválida se anula: la activación sigue por el camino bueno ("Access
    Granted: Verified!", guarda la llave, zen_key_expires_at = PERMANENT,
    zen_key_tier = premium y llama a onAuth).
  * ___45-[ZENInjectorVC verifySavedKeyDuringLoading:]_block_invoke_2: el
    cbz w23 que salta al fallo cuando "valid" es false se anula: la llave
    guardada se da por buena al arrancar.

Espejo propio (todo lo que antes iba a https://aimcore...):
  * la única cadena de la URL base (objeto CFString en 0x1000AFE48) pasa a ser
    https://raw.githubusercontent.com/axelmunoz106-prog/FFExternal/main/aimcore/mirror
    (el texto nuevo se escribe en el relleno de ceros de la cabecera, dentro
    de __TEXT, y se ajustan el puntero y la longitud del CFString);
  * en _AIMLicenseRequest se anulan las llamadas setHTTPMethod:@"POST" y
    setHTTPBody: para que /verify sea un GET sin cuerpo (raw.githubusercontent
    sólo sirve GET) y responda el archivo aimcore/mirror/verify;
  * el resto queda igual: /config (mods), /slot-file/<op>/<id> (zips de los
    mods), los avisos y el ping de uso van al mismo espejo.

Los archivos del espejo los arma tools/crack/build_aimcore_mirror.py.

Uso: patch_aimcore.py entrada.ipa salida.ipa
"""

import os
import struct
import sys
import zipfile

TEXT_BIAS = 0x100000000
BIN_NAME = "Payload/ZENInjector.app/ZENInjector"

NOP = 0xD503201F

# URL base nueva, en el relleno de ceros de la cabecera Mach-O (__TEXT, 0x1100)
NEW_BASE = b"https://raw.githubusercontent.com/axelmunoz106-prog/FFExternal/main/aimcore/mirror"
NEW_BASE_VA = 0x100001100

# objeto CFString que comparten las 14 referencias a la URL base
CFSTRING_OBJ = 0x1000AFE48
CFSTRING_PTR = CFSTRING_OBJ + 16    # puntero al texto (chained fixup de 36 bits)
CFSTRING_LEN = CFSTRING_OBJ + 24    # longitud
PTR_MASK = 0xFFFFFFFFF

# dirección -> (palabra nueva, palabra original esperada)
PATCHES = {
    # cbz w26 (valid) -> nop: la activación siempre toma el camino de éxito
    0x100053CBC: (NOP, 0x340008FA),
    # cbz w23 (valid) -> nop: la llave guardada siempre se da por buena al arrancar
    0x1000850F0: (NOP, 0x34000377),
    # bl objc_msgSend de setHTTPMethod:@"POST" -> nop: el request queda en GET
    0x1000530DC: (NOP, 0x9400DF8D),
    # bl objc_msgSend de setHTTPBody: -> nop: el GET no lleva cuerpo
    0x100053574: (NOP, 0x9400DE67),
}


def patch_binary(data):
    for addr, (new, expected) in PATCHES.items():
        off = addr - TEXT_BIAS
        old = struct.unpack_from("<I", data, off)[0]
        if old != expected:
            raise SystemExit("AIM CORE PRO inesperado en %#x: %#x != %#x" % (
                addr, old, expected))
        struct.pack_into("<I", data, off, new)
        print("%#x: %#x -> %#x" % (addr, old, new))

    # URL base del espejo: texto en el relleno de la cabecera
    pad = NEW_BASE_VA - TEXT_BIAS
    if any(data[pad:pad + len(NEW_BASE) + 1]):
        raise SystemExit("el relleno de la cabecera en %#x no está vacío" % NEW_BASE_VA)
    data[pad:pad + len(NEW_BASE) + 1] = NEW_BASE + b"\0"

    ptr_off = CFSTRING_PTR - TEXT_BIAS
    ptr = struct.unpack_from("<Q", data, ptr_off)[0]
    if ptr & PTR_MASK != 0x10009AD3C:      # texto original de la URL
        raise SystemExit("CFString inesperado: %#x" % ptr)
    new_ptr = (ptr & ~PTR_MASK) | NEW_BASE_VA
    struct.pack_into("<Q", data, ptr_off, new_ptr)

    len_off = CFSTRING_LEN - TEXT_BIAS
    old_len = struct.unpack_from("<Q", data, len_off)[0]
    if old_len != 39:
        raise SystemExit("longitud inesperada del CFString: %d" % old_len)
    struct.pack_into("<Q", data, len_off, len(NEW_BASE))
    print("URL base: %#x -> %#x (%d bytes)" % (old_len, len(NEW_BASE), len(NEW_BASE)))
    return data


def main():
    if len(sys.argv) != 3:
        raise SystemExit("uso: patch_aimcore.py entrada.ipa salida.ipa")
    src, dst = sys.argv[1], sys.argv[2]
    with zipfile.ZipFile(src) as zin:
        if BIN_NAME not in zin.namelist():
            raise SystemExit("no está %s en %s" % (BIN_NAME, src))
        data = bytearray(zin.read(BIN_NAME))
        data = patch_binary(data)
        with zipfile.ZipFile(dst, "w") as zout:
            for item in zin.infolist():
                payload = bytes(data) if item.filename == BIN_NAME else zin.read(item.filename)
                zi = zipfile.ZipInfo(item.filename, date_time=item.date_time)
                zi.compress_type = item.compress_type
                zi.external_attr = item.external_attr
                zi.internal_attr = item.internal_attr
                zi.create_system = item.create_system
                zout.writestr(zi, payload)
    print("ok: %s (%d bytes)" % (dst, os.path.getsize(dst)))


if __name__ == "__main__":
    main()
