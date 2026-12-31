#!/usr/bin/env python3
"""Parchea AIM CORE PRO (ZENInjector 2.0, bundle com.giGzw.xpCCm) para que
acepte cualquier llave (p. ej. "1") como licencia permanente.

La app valida la llave contra https://aimcore.160-236-59-174.sslip.io/verify
(POST con el JSON {key, device, model, ios, bundle_id}) y decide con el campo
"valid" de la respuesta; el servidor no tiene la llave y contesta
{"reason":"Invalid Key or Key Deleted","valid":false}. Se anula el salto que
lleva a la rama de llave inválida en los dos sitios que verifican:

  * -[ZENAuthVC activate], bloque ___21-[ZENAuthVC activate]_block_invoke_2:
    el cbz w26 (campo "valid" de la respuesta) que salta a la rama de llave
    inválida. Con eso la activación sigue por el camino bueno: muestra
    "Access Granted: Verified!", guarda zen_auth_key_v1 = la llave,
    zen_key_expires_at = "PERMANENT" (el servidor no manda expires_at),
    zen_key_tier = "premium" (tampoco manda key_type) y llama a onAuth.
  * ___45-[ZENInjectorVC verifySavedKeyDuringLoading:]_block_invoke_2: el
    cbz w23 que salta al fallo cuando "valid" es false (la verificación de la
    llave guardada al arrancar). Con eso la app entra directa a la pantalla
    principal en los siguientes inicios.

No se toca nada más: el resto de llamadas al servidor (config /config, avisos,
contacto, ping de uso) funcionan igual porque /config no pide llave, y la
renovación de sesión de dashboard (renewDashboardSessionIfNeeded) sólo corre
cuando license_source es "dashboard", que la respuesta no trae.

Uso: patch_aimcore.py entrada.ipa salida.ipa
"""

import os
import struct
import sys
import zipfile

TEXT_BIAS = 0x100000000
BIN_NAME = "Payload/ZENInjector.app/ZENInjector"

NOP = 0xD503201F

# dirección -> (palabra nueva, palabra original esperada)
PATCHES = {
    # cbz w26 (valid) -> nop: la activación siempre toma el camino de éxito
    0x100053CBC: (NOP, 0x340008FA),
    # cbz w23 (valid) -> nop: la llave guardada siempre se da por buena al arrancar
    0x1000850F0: (NOP, 0x34000377),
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
