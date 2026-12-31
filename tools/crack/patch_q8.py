#!/usr/bin/env python3
"""Parchea Q8 GLOBAL SERVERS EXTERNAL (Q8-DEFAULT, 3105.app 2.0 build 8, arm64)
para que acepte cualquier llave (p. ej. "1") como licencia permanente y para
que el interruptor remoto del servidor no borre el estado.

La app valida la llave con su KeyAuthService (Swift) contra
https://ipa.gamingtools.fun/api/v1/auth/verify (POST JSON {key, device_id,
device_model, os_version, ipa_code}). El servidor contesta 401
{"status":"invalid","message":"Invalid license key..."} a una llave que no
tiene, y el cliente exige dos cosas para darla por buena: statusCode == 200 y
que el campo status de la respuesta sea "valid". Se fuerzan las dos en los dos
sitios que verifican:

  * KeyAuthService.verifyKey(_:) (botón Login):
      - 0x100204E70: b.eq (statusCode == 200) -> b 0x100204ED4.
      - 0x100204F70: tbnz w0 (status == "valid") -> b 0x100204FD0.
  * KeyAuthService.checkLicenseExpiryAndStatus() (revisión periódica):
      - 0x100211F34: b.eq (statusCode == 200) -> b 0x100211F88.
      - 0x100212014: tbnz w0 (status == "valid") -> b 0x100212064.

Al seguir el camino bueno sin "expires_at" en la respuesta la caducidad queda
vacía y checkLocalExpiry() la trata como permanente; el hash que valida
validateRuntimeIntegrity() se calcula en el propio camino bueno con la llave y
el dispositivo, así que sigue cuadrando.

Además se anula el "kill switch" del servidor: SecurityShield.executeRemoteKill
borra q8.license_key / q8.expires_at / q8.auth_mode y marca
q8.kill_switch_active cuando /api/v1/settings trae kill_switch. Se reemplaza su
primera instrucción por ret (0x1000F323C).

Uso: patch_q8.py entrada.ipa salida.ipa
"""

import os
import struct
import sys
import zipfile

TEXT_BIAS = 0x100000000
BIN_NAME = "Payload/3105.app/3105"

RET = 0xD65F03C0

# dirección -> (palabra nueva, palabra original esperada)
PATCHES = {
    # verifyKey: b.eq (HTTP 200) -> b: siempre entra al chequeo de status
    0x100204E70: (0x14000019, 0x54000320),
    # verifyKey: tbnz w0 (status == "valid") -> b: siempre camino bueno
    0x100204F70: (0x14000018, 0x37000300),
    # checkLicenseExpiryAndStatus: b.eq (HTTP 200) -> b
    0x100211F34: (0x14000015, 0x540002A0),
    # checkLicenseExpiryAndStatus: tbnz w0 (status == "valid") -> b
    0x100212014: (0x14000014, 0x37000280),
    # SecurityShield.executeRemoteKill: ret (no borra el estado)
    0x1000F323C: (RET, 0xD10303FF),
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
