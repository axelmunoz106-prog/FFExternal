#!/usr/bin/env python3
"""Arma el espejo de AIM CORE PRO (config + zips de los mods) que la app pide
a su servidor.

La app (ZENInjector 2.0) lee la configuración de <base>/config y cada mod lo
baja de <base>/slot-file/<opción>/<id> como un ZIP; el ZIP se descomprime
dentro de la carpeta que diga la ruta del slot (ffthPath / ffmaxPath), que
tiene la forma "<bundle>/Documents/..." y se resuelve al contenedor del juego
con worse_query. Cada archivo del ZIP se escribe con su nombre (solo cuenta el
último componente) en esa carpeta, con respaldo del original para poder
quitarlo después.

Las pestañas de la app son: AIMs -> option1Slots, LOCATION -> option4Slots,
MOD SKIN -> option3Slots, EXTRA -> option5Slots, SYSTEM no lleva slots.
Los ids de los slots son los que van en la URL: /slot-file/<opción>/<id>.

Los mods salen de los mismos archivos que usa FF External:
  * HS HEADD/PECHO/CUELLO/DRAGG V1 (Free Fire) y V2 (Free Fire MAX): se
    descifran de catalog/packages/hs-*.3105 (ver decrypt3105.swift).
  * AIMBOT, MORDECAI y los efectos de arma: catalog/files/*.bin.

Uso: build_aimcore_mirror.py <salida> <carga>
  <salida>  carpeta aimcore/mirror
  <carga>   carpeta con hs-headd-v1_0.bin ... hs-drag-v2_0.bin ya
            descifrados (swift decrypt3105.swift catalog/packages <carga>) y
            los .bin de catalog/files copiados con esos nombres.
"""

import json
import os
import sys
import zipfile

AVATAR = "Documents/contentcache/Compulsory/ios/gameassetbundles/avatar"
SKINS = "Documents/contentcache/Optional/ios/optionalavatarres/gameassetbundles"
SHADERS = "Documents/contentcache/Optional/ios/gameassetbundles"

FF = "com.dts.freefireth/"
MAX = "com.dts.freefiremax/"
IDX_FF = "assetindexer.dPZCmLmuumo4oaLW5H6oNbHz1EI~3D"
IDX_MAX = "assetindexer.JV5ox4JAgWmTes~2BQunuAmJqR5S8~3D"
MORDECAI_FF = "optionalab_avatar_66.1GZrX1l5Sm~2FgqXYqB7dDyULWdn4~3D"
MORDECAI_MAX = "optionalab_avatar_66.PB9xjBkeW6coem1hSCiGvokg7O8~3D"
SHADERS_MAX = "shaders.LJHS8Eq~2BbINXb70pCKJXKATCqWI~3D"

# (opción, id, nombre, descripción, carpeta, [(archivo dentro del juego, carga)])
# La app filtra por el texto: en Free Fire oculta los slots cuyo nombre o
# descripción contenga "MAX" (también " MAX"/"FFMAX") y en Free Fire MAX
# oculta los que contengan "FFTH" o "NORMAL".
SLOTS = [
    (1, 1, "HS HEADD", "Head aim - Free Fire", AVATAR, [
        (IDX_FF, "hs-headd-v1_0.bin"), (IDX_MAX, "hs-headd-v2_0.bin")]),
    (1, 2, "HS PECHO", "Chest aim - Free Fire", AVATAR, [
        (IDX_FF, "hs-pecho-v1_0.bin"), (IDX_MAX, "hs-pecho-v2_0.bin")]),
    (1, 3, "HS CUELLO", "Neck aim - Free Fire", AVATAR, [
        (IDX_FF, "hs-cuello-v1_0.bin"), (IDX_MAX, "hs-cuello-v2_0.bin")]),
    (1, 4, "HS DRAGG", "Drag aim - Free Fire", AVATAR, [
        (IDX_FF, "hs-drag-v1_0.bin"), (IDX_MAX, "hs-drag-v2_0.bin")]),
    (1, 5, "AIMBOT MAX", "Aimbot - Free Fire MAX", AVATAR, [
        (IDX_MAX, "aimbot-ffmax.bin")]),
    (3, 6, "MORDECAI", "Mordecai skin - Free Fire", SKINS, [
        (MORDECAI_FF, "mordecai-ff.bin"), (MORDECAI_MAX, "mordecai-max.bin")]),
    (5, 7, "GUN RAYOS RGB", "RGB weapon rays - Free Fire MAX", SHADERS, [
        (SHADERS_MAX, "rayos-rgb.bin")]),
    (5, 8, "GUN BLOOD V1", "Blood weapon effect - Free Fire MAX", SHADERS, [
        (SHADERS_MAX, "blood-v1.bin")]),
]


def slot_dict(opt, sid, name, desc, folder):
    return {
        "id": sid,
        "name": name,
        "description": desc,
        "fileUrl": "",
        "fileName": "%s.zip" % name.lower().replace(" ", "-"),
        "imageUrl": "",
        "soundUrl": "",
        "ffthPath": FF + folder,
        "ffmaxPath": MAX + folder,
        "tier": "premium",
        "locked": False,
    }


def main():
    if len(sys.argv) != 3:
        raise SystemExit("uso: build_aimcore_mirror.py <salida> <carga>")
    out, pay = sys.argv[1], sys.argv[2]
    os.makedirs(os.path.join(out, "slot-file"), exist_ok=True)

    options = {1: [], 2: [], 3: [], 4: [], 5: []}
    for opt, sid, name, desc, folder, entries in SLOTS:
        options[opt].append(slot_dict(opt, sid, name, desc, folder))
        path = os.path.join(out, "slot-file", str(opt), str(sid))
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED) as z:
            for arc, src in entries:
                zi = zipfile.ZipInfo(arc, date_time=(2026, 1, 1, 0, 0, 0))
                zi.compress_type = zipfile.ZIP_DEFLATED
                zi.external_attr = 0o644 << 16
                z.writestr(zi, open(os.path.join(pay, src), "rb").read())
        print("slot-file/%d/%d  %-14s %d bytes" % (opt, sid, name, os.path.getsize(path)))

    config = {
        "version": "3.0",
        "appName": "AIM CORE PRO",
        "maintenance": False,
        "deviceBanned": False,
        "option1Name": "AIMs",
        "option2Name": "LOCATION",
        "option3Name": "MOD SKIN",
        "option4Name": "LOCATION",
        "option5Name": "EXTRA",
        "option1Locked": False,
        "option2Locked": False,
        "option3Locked": False,
        "option4Locked": False,
        "option5Locked": False,
        "option1Note": "",
        "option2Note": "",
        "notice": "",
        "option1Slots": options[1],
        "option2Slots": options[2],
        "option3Slots": options[3],
        "option4Slots": options[4],
        "option5Slots": options[5],
    }
    with open(os.path.join(out, "config"), "w") as f:
        json.dump(config, f, indent=1)

    # Respuesta de /verify (la app la pide con GET a la URL base + /verify)
    with open(os.path.join(out, "verify"), "w") as f:
        f.write('{"valid":true}\n')
    print("ok:", out)


if __name__ == "__main__":
    main()
