#!/usr/bin/env python3
"""Parchea OG-ASSEMBLE 5.6 (build 94) para que acepte cualquier llave (p. ej.
"1") sin fecha de expiración y para que los mods salgan del propio IPA.

La app es un XenonZa 5.6 rebrandado (com.apple.mobile.MobileHouseArrest) contra
https://xenonkeys.sauravthapa601.workers.dev. Ya venía con parte de la
seguridad anulada (GuardManager y XZSecurity devuelven limpio, canUnlockFeatures
e isFeatureLicensed ya devuelven YES); aquí sólo se toca lo que falta:

  * login: el bloque de resultado da siempre éxito (el fallo se decide por la
    captura [bloque+0x38]; se anula el cbnz que salta a la rama de error), y
    el camino de éxito ya guarda UserKey / LicenseValid / isLoggedIn y llama a
    enterApp;
  * LiveSession: valid, hasKey, leaseActive y serverValidated devuelven YES;
    unreachable NO; remainingSeconds y daysLeft devuelven "sin caducidad";
    clearSession no borra nada;
  * -[AppDelegate sessionExpired:] y -[AppDelegate showPunishScreenWithMessage:]
    no hacen nada;
  * se salta el bloque de "[LIVE] session ended" de la revalidación;
  * mods sin servidor: modsDirectory devuelve la ruta del bundle y se saltan
    las comprobaciones de hash (caché y "Payload hash mismatch"); los
    payloads de los 10 mods se meten en el IPA con el nombre de download_file
    (el contenido es catalog/files/aimbot-ffmax.bin).

Uso: patch_og.py entrada.ipa salida.ipa [payload.bin]
"""

import os
import struct
import sys
import zipfile

TEXT_BIAS = 0x100000000
BIN_NAME = "Payload/External.app/External"

RET = 0xD65F03C0
NOP = 0xD503201F
YES = [0x52800020, 0xD65F03C0]   # mov w0, #1 ; ret
NO = [0x52800000, 0xD65F03C0]    # mov w0, #0 ; ret
FOREVER = [0x529FFFE0, 0x72AFFFE0, 0xD65F03C0]
DAYS = [0x5284E1E0, 0xD65F03C0]

# dirección -> (palabras nuevas, palabras originales esperadas o None)
PATCHES = {
    0x100121970: ([NOP], [0xB50010C8]),          # cbnz x8 (resultado del login) -> nop: siempre éxito
    0x10001B7CC: (YES, None),                    # -[LiveSession valid]
    0x10001B77C: (YES, None),                    # -[LiveSession hasKey]
    0x10001BA84: (YES, None),                    # -[LiveSession leaseActive]
    0x10001BB24: (YES, None),                    # -[LiveSession serverValidated]
    0x10001B81C: (NO, None),                     # -[LiveSession unreachable]
    0x100018824: (FOREVER, None),                # -[LiveSession remainingSeconds]
    0x1000188F4: (DAYS, None),                   # -[LiveSession daysLeft]
    0x10001B334: ([RET], None),                  # -[LiveSession clearSession]
    0x10012B300: ([RET], None),                  # -[AppDelegate sessionExpired:]
    0x10012CE24: ([RET], None),                  # -[AppDelegate showPunishScreenWithMessage:]
    0x100019E6C: ([0x14000055], [0x36000AA8]),   # tbz w8 -> b: salta el bloque "[LIVE] session ended"
    0x100006A78: ([NOP], [0x540003C1]),          # b.ne largo del hash esperado (caché de payload)
    0x100006AB4: ([0x14000006], [0x370000C0]),   # tbnz w0 -> b: hash del payload distinto = aceptado
    0x10000BC78: ([NOP], [0x54000741]),          # b.ne largo del hash esperado (apply)
    0x10000BD08: ([0x1400000D], [0x370001A8]),   # tbnz w8 -> b: "Payload hash mismatch" aceptado
    # El journal del peor escaneo (worse_query) lanzaba NSInvalidArgumentException
    # ("unrecognized selector") al aplicar en iOS 27: se da por guardado sin hacerlo.
    0x10006998C: (YES, None),                    # _WQScanJournalSave -> YES
    # El refresco de config (configPushed:/XZUpdater) entra en el refresco de
    # tarjetas GlassCard y lanzaba unrecognized selector: se ignora el aviso.
    0x10012B6D0: ([RET], None),                  # -[AppDelegate configPushed:] -> ret
    # El refresco de config del updater (XZUpdater -> GlassCard/PBWallpaper) es
    # el que suelta el unrecognized selector en iOS 27: se desactiva aunque se
    # siga descargando la config (ServerAPI la guarda igual).
    0x1000EA300: ([RET], None),                  # +[XZUpdater handleConfigUpdate:required:] -> ret
    # El bloque que reventaba (unrecognized selector) es el que ejecuta
    # -[PBWallpaperFeatureController runOperationWithTitle:block:]: se anula.
    0x1000318C8: ([RET], None),                  # -[PBWallpaperFeatureController runOperationWithTitle:block:] -> ret
    # El bloque concreto que revienta (frame 5 del stack): se anula.
    0x100031A0C: ([RET], None),                  # ___60-[PBWallpaperFeatureController runOperationWithTitle:block:]_block_invoke -> ret
    # +[FFModEngine modsDirectory] -> [[NSBundle mainBundle] bundlePath]
    # (la última llamada es un salto, no bl+ret: si no, el ret vuelve a sí mismo)
    0x100005B00: ([0xF0000C08, 0xF946C900, 0x90000C29, 0xF947D121, 0x9404B6B5,
                   0x9404B6B7, 0xD0000C29, 0xF9467521, 0x1404B6B1, 0xD65F03C0], [0xD10183FF]),
}

PAYLOAD_NAMES = ["neck", "drag", "body", "head", "necka", "draga", "bodya", "heada", "ABN", "TC"]


def patch_binary(data):
    for addr, (new, expected) in PATCHES.items():
        off = addr - TEXT_BIAS
        old = list(struct.unpack_from("<%dI" % len(new), data, off))
        if expected is not None and old[:len(expected)] != expected:
            raise SystemExit("OG-ASSEMBLE inesperado en %#x: %s != %s" % (
                addr, " ".join(hex(x) for x in old), " ".join(hex(x) for x in expected)))
        struct.pack_into("<%dI" % len(new), data, off, *new)
        print("%#x: %s -> %s" % (addr, " ".join(hex(x) for x in old),
                                 " ".join(hex(x) for x in new)))
    return data


def main():
    if len(sys.argv) not in (3, 4):
        raise SystemExit("uso: patch_og.py entrada.ipa salida.ipa [payload.bin]")
    src, dst = sys.argv[1], sys.argv[2]
    payload_path = sys.argv[3] if len(sys.argv) == 4 else "catalog/files/aimbot-ffmax.bin"
    payload = open(payload_path, "rb").read()
    with zipfile.ZipFile(src) as zin:
        if BIN_NAME not in zin.namelist():
            raise SystemExit("no está %s en %s" % (BIN_NAME, src))
        data = bytearray(zin.read(BIN_NAME))
        data = patch_binary(data)
        with zipfile.ZipFile(dst, "w") as zout:
            for item in zin.infolist():
                payload_bytes = bytes(data) if item.filename == BIN_NAME else zin.read(item.filename)
                zi = zipfile.ZipInfo(item.filename, date_time=item.date_time)
                zi.compress_type = item.compress_type
                zi.external_attr = item.external_attr
                zi.internal_attr = item.internal_attr
                zi.create_system = item.create_system
                zout.writestr(zi, payload_bytes)
            for name in PAYLOAD_NAMES:
                zi = zipfile.ZipInfo("Payload/External.app/" + name, date_time=(2026, 12, 30, 0, 0, 0))
                zi.compress_type = zipfile.ZIP_DEFLATED
                zi.external_attr = 0o644 << 16
                zout.writestr(zi, payload)
    print("ok: %s (%d bytes), payloads %d (%d bytes)" % (dst, os.path.getsize(dst), len(PAYLOAD_NAMES), len(payload)))


if __name__ == "__main__":
    main()
