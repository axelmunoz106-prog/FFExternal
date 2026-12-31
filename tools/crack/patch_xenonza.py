#!/usr/bin/env python3
"""Parchea XenonZa v5.8.0 para que acepte cualquier llave (por ejemplo "1")
sin caducidad y sin errores.

XenonZa (com.xenonza.app, build 135) es una app ObjC para Free Fire con
licencia en servidor (api.xenonza.site) y mods descargados desde ese servidor.
La llave se valida en `-[LoginVC loginPressed]` -> `+[ServerAPI authKey:...]`
y el resultado lo pinta `___23-[LoginVC loginPressed]_block_invoke_2`.

Este parche no toca la red ni la interfaz: cambia unas pocas instrucciones
para que:

  * el bloque de resultado del login dé siempre "éxito" (el fallo se decide
    por el primer argumento, un indicador de error que se guarda en la
    captura del bloque; se pone a cero). El camino de éxito ya existente
    guarda `UserKey`, `LicenseValid = YES` e `isLoggedIn = YES` y llama a
    `enterApp`;
  * `LiveSession` responda siempre "tiene llave / válida / con lease /
    características desbloqueadas" (valid, hasKey, leaseActive,
    serverValidated, canUnlockFeatures, isFeatureLicensed:);
  * no quede bloqueada por un rechazo del servidor: serverRejected,
    serverBlocked y unreachable devuelven NO;
  * `clearSession` no borre nada y `-[AppDelegate sessionExpired:]` no haga
    nada (así una revalidación que el servidor rechace no devuelve a la
    pantalla de llave);
  * la caducidad no se muestre como vencida: remainingSeconds devuelve
    0x7FFFFFFF y daysLeft 9999.

Uso: python3 tools/crack/patch_xenonza.py XenonZa.ipa salida.ipa
"""

import os
import struct
import sys
import zipfile

TEXT_BIAS = 0x100000000
BIN_NAME = "Payload/XenonZa.app/XenonZa"

RET = 0xD65F03C0
YES = [0x52800020, 0xD65F03C0]   # mov w0, #1 ; ret
NO = [0x52800000, 0xD65F03C0]    # mov w0, #0 ; ret
FOREVER = [0x529FFFE0, 0x72AFFFE0, 0xD65F03C0]  # mov w0, #0xffff ; movk w0, #0x7fff, lsl 16 ; ret
DAYS = [0x5284E1E0, 0xD65F03C0]  # mov w0, #9999 ; ret

# dirección -> (palabras nuevas, palabras originales esperadas o None)
PATCHES = {
    0x100120914: ([0xAA1F03F3], [0xAA0103F3]),      # mov x19, x1 -> mov x19, xzr (login siempre OK)
    0x100018984: (YES, [0xA9BE4FF4]),               # -[LiveSession canUnlockFeatures]
    0x100018A40: (YES, [0xA9BC5FF8]),               # -[LiveSession isFeatureLicensed:]
    0x10001AB04: (YES, None),                       # -[LiveSession valid]
    0x10001AAF4: (YES, None),                       # -[LiveSession hasKey]
    0x10001ABA0: (YES, [0x39402C00]),               # -[LiveSession leaseActive]
    0x10001ABC4: (YES, [0x39403000]),               # -[LiveSession serverValidated]
    0x10001AC0C: (NO, [0x39403800]),                # -[LiveSession serverBlocked]
    0x100018950: (NO, [0xA9BF7BFD]),                # -[LiveSession serverRejected]
    0x10001AB14: (NO, [0x39402800]),                # -[LiveSession unreachable]
    0x1000186CC: (FOREVER, [0x6DBC23E9]),           # -[LiveSession remainingSeconds]
    0x100018768: (DAYS, [0xA9BF7BFD]),              # -[LiveSession daysLeft]
    0x10001A744: ([RET], [0xD106C3FF]),             # -[LiveSession clearSession]
    0x100136948: ([RET], None),                     # -[AppDelegate sessionExpired:]
    # Guardia / anti-tamper: el servidor marca el dispositivo como "binary
    # modified or patched"; que no escanee, ni reporte, ni pinte la pantalla
    # de dispositivo bloqueado.
    0x100014B94: ([RET], [0xD0000E28]),             # +[GuardManager checkNow]
    0x100014B84: ([RET], [0xD0000E28]),             # +[GuardManager reportTamperNow]
    0x100014B74: ([RET], [0xD0000E28]),             # +[GuardManager scanAndReport]
    0x100014BA4: ([RET], [0x6DB923E9]),             # +[GuardManager scanAndReportForce:]
    0x100014644: ([RET], [0xD10283FF]),             # +[GuardManager monitorTick:]
    0x1000133AC: (NO, [0xD10203FF]),                # +[GuardManager isLocallyPunished]
    0x100036724: ([RET], [0xD101C3FF]),             # +[ServerAPI guardReport:completion:]
    0x100137D84: ([RET], [0xD10383FF]),             # -[AppDelegate showPunishScreenWithMessage:]
    # Segunda cerradura: el aviso de XZSecurity ("SECURITY LOCK / binary
    # modified or patched") también pinta una pantalla y para la sesión.
    0x100135E24: ([RET], [0xD10243FF]),             # -[AppDelegate securityViolation:]
    0x100135FD8: ([RET], [0xD10143FF]),             # ___33-[AppDelegate securityViolation:]_block_invoke
    0x100139DB4: ([RET], [0x6DB82BEB]),             # -[AppDelegate showBlockScreen:message:url:]
    0x100137AFC: ([RET], [0xD10243FF]),             # -[AppDelegate serverPunished:]
    # El guardia periódico sigue registrando "binary modified or patched" y la
    # revalidación con el servidor cierra la sesión ("That key doesn't look
    # right"): se calla el watchdog y se salta el bloque de "session ended"
    # (sin tocar la llamada al completion que va justo después).
    0x100013FE8: ([RET], [0xD10383FF]),             # +[GuardManager watchdogTick]
    0x100014478: ([RET], [0xA9BE4FF4]),             # ___28+[GuardManager watchdogTick]_block_invoke
    0x1000197F8: ([0x1400002E], [0x540005C8]),      # b.hi -> b (salta el log "session ended")
    # El "Run Security Audit" de Herramientas seguía avisando de "VPN tunnel
    # detected · App identity anomaly" (sospecha por la firma/binario). Se
    # devuelve la lista de hallazgos vacía, cargando el singleton __NSArray0__:
    # adrp x8, got ; ldr x8, [x8, #8] ; ldr x0, [x8] ; ret
    # (el GOT da la dirección de la variable, que a su vez guarda el array).
    0x1000C4AF4: ([0x90000708, 0xF9400500, 0xF9400100, 0xD65F03C0], [0xD10303FF]),  # +[XZSecurity audit]
    # ServerAPI y la descarga de mods preguntan a +[XZSecurity runtimeThreats]
    # (y a runtimeThreatReasons) y bloquean con "Security check failed" si hay
    # hallazgos: se devuelve la lista vacía (__NSArray0__) y isClean = YES.
    0x1000C1708: ([0xF0000708, 0xF9400500, 0xF9400100, 0xD65F03C0], [0xA9BA6FFC]),  # +[XZSecurity runtimeThreats]
    0x1000C29B0: ([0xD0000708, 0xF9400500, 0xF9400100, 0xD65F03C0], [0xD10503FF]),  # +[XZSecurity runtimeThreatReasons]
    0x1000BE4CC: (YES, [0xA9BD57F6]),                                   # +[XZSecurity isClean]
    # Mods sin su servidor: la caché de payloads pasa a ser el propio bundle
    # (modsDirectory -> [[NSBundle mainBundle] bundlePath]) y se ignoran las
    # comprobaciones de hash (los payloads del IPA no son los originales).
    0x1000053B8: ([0x90000C48, 0xF946E900, 0xD0000C49, 0xF940A121, 0x9404E0B1,
                   0x9404E0B3, 0xF0000C49, 0xF946DD21, 0x1404E0AD, 0xD65F03C0], [0xA9BD57F6]),  # +[FFModEngine modsDirectory]
    0x10000668C: ([0xD503201F], [0x54000C21]),      # b.ne tras cmp #0x40 (largo del hash esperado)
    0x1000067FC: ([0xD503201F], [0x34000400]),      # cbz w0 (hash del payload != esperado) -> sigue
    0x10000C284: ([0xD503201F], [0x360013F7]),      # tbz w23 (manifest hash != signed payload) -> sigue
}


def patch_binary(data):
    for addr, (new, expected) in PATCHES.items():
        off = addr - TEXT_BIAS
        old = list(struct.unpack_from("<%dI" % len(new), data, off))
        if expected is not None and old[:len(expected)] != expected:
            raise SystemExit("XenonZa inesperado en %#x: %s != %s" % (
                addr, " ".join(hex(x) for x in old), " ".join(hex(x) for x in expected)))
        struct.pack_into("<%dI" % len(new), data, off, *new)
        print("%#x: %s -> %s" % (addr, " ".join(hex(x) for x in old),
                                 " ".join(hex(x) for x in new)))
    return data


def main():
    if len(sys.argv) != 3:
        raise SystemExit("uso: patch_xenonza.py entrada.ipa salida.ipa")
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
