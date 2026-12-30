#!/bin/sh
# Corre las comprobaciones de la lógica de FF External en la Mac.
set -e
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT"

swiftc -parse-as-library -o tools/verify/verify-bin \
  "FF External/Services/CatalogService.swift" \
  "FF External/Services/GameMode.swift" \
  "FF External/Services/PatchManager.swift" \
  "FF External/Services/WorseQuery.swift" \
  "FF External/Services/GameContainer.swift" \
  "FF External/Services/GameProcess.swift" \
  "FF External/Services/AppGroups.swift" \
  "FF External/Services/PatchPackage.swift" \
  tools/verify/Verify.swift

./tools/verify/verify-bin
