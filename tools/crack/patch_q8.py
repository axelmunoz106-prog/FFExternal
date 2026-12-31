#!/usr/bin/env python3
"""Parchea Q8 GLOBAL SERVERS EXTERNAL (Q8 / 3105.app 2.0 build 8, arm64) para
que acepte cualquier llave (p. ej. "1") como licencia permanente.

La app valida la llave contra https://ipa.gamingtools.fun/api/v1/auth/verify
(POST JSON {key, device_id, ...}) con su KeyAuthService (Swift). El servidor
contesta 401 {"status":"invalid","message":"Invalid license key..."} para una
llave que no tiene, y la app exige dos cosas para darla por buena: statusCode
200 y que el campo "status" de la respuesta sea "valid". Se fuerzan las dos
en los dos sitios que verifican:

  * KeyAuthService.verifyKey(_:) (botón Login):
      - 0x1001625F8: cbnz w23 (statusCode == 200) -> b 0x1001628F0 (siempre
        entra a comparar el status, aunque el servidor responda 401).
      - 0x100162938: tbz w21 (status == "valid") -> nop (siempre sigue por el
        camino bueno: guarda la llave, isAuthenticated = true, "License
        Verified! Access Granted" y el hash de integridad del servicio).
  * KeyAuthService.checkLicenseExpiryAndStatus() (revisión periódica):
      - 0x100167EB8: cbnz w23 (statusCode == 200) -> b 0x1001681F4.
      - 0x100168280: tbz w21 (status == "valid") -> nop (así no llama a
        logout() y devuelve true).

Al seguir el camino bueno sin "expires_at" en la respuesta, la fecha de
caducidad queda vacía y checkLocalExpiry() la trata como permanente; el hash
que valida validateRuntimeIntegrity() se calcula con la llave y el dispositivo
en el propio camino bueno, así que la integridad de la app sigue cuadrando.
No se toca nada más: el resto (ajustes, funciones, motor 3105, .3105 patches)
queda igual.

Uso: patch_q8.py entrada.ipa salida.ipa
"""

import os
import struct
import sys
import zipfile

TEXT_BIAS = 0x100000000
BIN_NAME = "Payload/3105.app/3105"

NOP = 0xD503201F

# dirección -> (palabra nueva, palabra original esperada)
PATCHES = {
    # verifyKey: cbnz w23 (HTTP 200) -> b: siempre al chequeo de status
    0x1001625F8: (0x140000BE, 0x350017D7),
    # verifyKey: tbz w21 (status == "valid") -> nop: siempre éxito
    0x100162938: (NOP, 0x3607E675),
    # checkLicenseExpiryAndStatus: cbnz w23 (HTTP 200) -> b
    0x100167EB8: (0x140000CF, 0x350019F7),
    # checkLicenseExpiryAndStatus: tbz w21 (status == "valid") -> nop
    0x100168280: (NOP, 0x3607E235),
}


def patch_binary(data):
    for addr, (new, expected) in PATCHES.items():
        off = addr - TEXT_BIAS
        old = struct.unpack_from("<I", data, off)[0]
        if old != expected:
            raise SystemExit("Q8 inesperado en %#x: %#x != %#x" % (addr, old, expected))
        struct.pack_into("<I", data, off, new)
        print("%#x: %#x -> %#x" % (addr, old, new))
    return data


def main():
    if len(sys.argv) != 3:
        raise SystemExit("uso: patch_q8.py entrada.ipa salida.ipa")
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
