#!/usr/bin/env python3
"""Inyecta FFExternalPatch.dylib en un IPA de Free Fire y escribe el IPA nuevo.

Uso:
    python3 tools/inject_ipa.py freefire.ipa build/FFExternalPatch.dylib external.ipa

Necesita lief (pip install lief). El IPA que sale queda sin firma válida:
instálalo con ESign, Scarlet o Sideloadly para que lo firmen con tu Apple ID.
"""

import os
import shutil
import sys
import tempfile
import zipfile

DYLIB_NAME = "FFExternalPatch.dylib"
LOAD_PATH = "@executable_path/Frameworks/" + DYLIB_NAME


def main():
    if len(sys.argv) != 4:
        print(__doc__)
        sys.exit(1)

    ipa_path, dylib_path, out_path = sys.argv[1:4]

    try:
        import lief
    except ImportError:
        print("Falta lief: pip install lief")
        sys.exit(1)

    with tempfile.TemporaryDirectory() as tmp:
        with zipfile.ZipFile(ipa_path) as archive:
            archive.extractall(tmp)

        payload = os.path.join(tmp, "Payload")
        apps = [d for d in os.listdir(payload) if d.endswith(".app")] if os.path.isdir(payload) else []
        if not apps:
            print("El IPA no tiene Payload/*.app")
            sys.exit(1)

        app_dir = os.path.join(payload, apps[0])
        frameworks = os.path.join(app_dir, "Frameworks")
        os.makedirs(frameworks, exist_ok=True)
        shutil.copy(dylib_path, os.path.join(frameworks, DYLIB_NAME))

        executable = os.path.join(app_dir, os.path.splitext(apps[0])[0])
        binary = lief.parse(executable)
        if binary is None:
            print("No se pudo leer el Mach-O:", executable)
            sys.exit(1)

        if any(lib.name in (LOAD_PATH, DYLIB_NAME) for lib in binary.libraries):
            print("El dylib ya estaba inyectado")
        else:
            if binary.add_library(LOAD_PATH) is None:
                print("No se pudo agregar LC_LOAD_DYLIB")
                sys.exit(1)
            binary.write(executable)
            print("LC_LOAD_DYLIB agregado")

        if os.path.exists(out_path):
            os.remove(out_path)
        with zipfile.ZipFile(out_path, "w", zipfile.ZIP_DEFLATED) as archive:
            for root, _, files in os.walk(tmp):
                for name in files:
                    full = os.path.join(root, name)
                    archive.write(full, os.path.relpath(full, tmp))

    print("Listo:", out_path)


if __name__ == "__main__":
    main()
