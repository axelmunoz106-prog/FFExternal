# Harness para ejecutar `anubis.framework` (mod menu CODM Oasis/Anubis) en Mac Catalyst

El Mac de compilación no puede crear simuladores de iOS, pero sí ejecutar
binarios Mac Catalyst. Con esto se carga el framework, se llama a sus métodos
y se interpone la red (`getaddrinfo`/`connect`) para ver a qué host se conecta.

## Preparación

```sh
unzip -p 0asis.app_...ipa Payload/cod.app/Frameworks/anubis.framework/anubis > anubis
xcrun vtool -arch arm64 -set-build-version 6 18.0 18.0 -replace -output anubis_cat anubis
codesign --force --sign - anubis_cat
mkdir -p fw/UIKit.framework
ln -s /System/iOSSupport/System/Library/Frameworks/UIKit.framework/Versions/A/UIKit fw/UIKit.framework/UIKit
SDK=$(xcrun --sdk macosx --show-sdk-path)
clang -target arm64-apple-ios18.0-macabi -isysroot "$SDK" \
  -iframework "$SDK/System/iOSSupport/System/Library/Frameworks" \
  -framework UIKit -framework Foundation -framework Metal -framework MetalKit \
  -O0 probe6.m -o probe6
DYLD_FRAMEWORK_PATH=$PWD/fw ./probe6 "$PWD/anubis_cat"
```

`vtool` usa la plataforma numérica 6 (Mac Catalyst); el nombre `macCatalyst`
no lo acepta esta versión.

## probe6.m

Hace la secuencia de inicialización que no crashea:

1. interponer `getaddrinfo`/`connect` (loguea `NET ...`);
2. `dlopen(anubis_cat)`;
3. `MTKView` + `MKTRenderer initWithView:` (crea el contexto ImGui; sin esto
   `RMTSwapper setup` revienta leyendo GImGui = NULL);
4. `FKGNASNT alloc/init` + `entry`;
5. `RMTSwapper initWithFrame:` + `setRenderer:` + `setup` + `setupUI`.

`draw` se cae dentro de ImGui (0x22fb4c) en el Mac porque
`MTLCreateSystemDefaultDevice()` devuelve nil y el backend Metal no queda
inicializado.

## brute.m

Prueba cada una de las 52 funciones virtualizadas (direcciones sacadas con
`anubis_dis.py` / `dis.txt`) en un proceso hijo con `fork()`, llamándolas con
`(obj)` y con `(NULL)` y con alarma de 4 s, registrando si alguna hace red
(`NET ...`). Lista de direcciones en `vmstarts.txt` (una por línea, hex).
Con la versión actual ninguna disparó red: la validación de licencia solo se
ejecuta desde la UI/taps o desde hooks del juego.
