#!/bin/sh
# Compila FFExternalPatch.dylib para iOS (arm64) con el SDK de Xcode.
# Uso: ./patch/build.sh [salida.dylib]
set -e

OUT="${1:-build/FFExternalPatch.dylib}"
ROOT="$(cd "$(dirname "$0")" && pwd)"
mkdir -p "$(dirname "$OUT")"

xcrun --sdk iphoneos clang++ \
  -arch arm64 \
  -miphoneos-version-min=15.0 \
  -fobjc-arc \
  -O2 \
  -dynamiclib \
  -install_name @executable_path/Frameworks/FFExternalPatch.dylib \
  -framework Foundation \
  -framework UIKit \
  -framework CoreGraphics \
  -I "$ROOT/include" \
  -o "$OUT" \
  "$ROOT"/src/*.mm

echo "Listo: $OUT"
