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


## Enganchar libc por slots (lo que sí funciona)

`__interpose` en el ejecutable principal no intercepta las llamadas del
framework. Lo que funciona es sobrescribir los punteros de `__la_symbol_ptr` /
`__got` de `anubis` tras el `dlopen` (direcciones de la tabla de binds):

| símbolo | slot | símbolo | slot |
|---|---|---|---|
| `_fopen` | 0x5f88e8 | `_fgets` | 0x5f88c8 |
| `_fread` | 0x5f8910 | `_fwrite` | 0x5f8958 |
| `_fseek` | 0x5f8930 | `_ftell` | 0x5f8948 |
| `_fclose` | 0x5f8898 | `_strlen` | 0x5f8e00 |
| `_vsnprintf` | 0x5f8ed8 | `_snprintf` | 0x5f8d80 |
| `_getaddrinfo` | 0x5f8968 | `_connect` | 0x5f87f0 |
| `___cxa_throw` | 0x5f86c8 | `_class_replaceMethod` | 0x5f87c8 |
| `_method_setImplementation` | 0x5f8af0 | | |

## Correr ImGui headless (sin GPU)

El Mac no tiene Metal (`MTLCreateSystemDefaultDevice()` = nil), pero ImGui se
puede ejecutar a mano:

- `ImGui::CreateContext` = 0x228240 (lo llama `MKTRenderer initWithView:`).
- `ImFontAtlas::AddFontDefault(atlas, NULL)` = 0x2634e4; después poner
  `((void**)font)[0x40/8] = atlas` (ContainerAtlas) a cada fuente de la lista
  (`atlas+0x60` es el vector `Data`; `atlas+0x68` el Size).
- `ImGui::GetIO` = 0x22b0f4; IO en `GImGui+8` (GImGui en 0xc2c968);
  `DisplaySize` en `io+0x08`, `MousePos` en `io+0xdf4`/`0xdf8`.
- Frame: `ImGui::NewFrame` (0x22beb4) → `-[RMTSwapper draw]` (0x4cdfc) →
  `ImGui::Render` (0x233ed4). `ImGui::PushFont` = 0x23671c.

## Inicio falso de la app

Para que el código que usa la app no salga antes de tiempo: swizzlear
`+[UIApplication sharedApplication]` para devolver un objeto con `keyWindow`
→ `UIView` con `rootViewController`, y falsear `NSBundle mainBundle` como
`com.activision.callofduty.shooter` (1.0.59, build 202610300).

## key.txt y settings.bin

- `Documents/key.txt`: la licencia. La función virtualizada `0xc930` la lee con
  `fopen(...,"r+")` + `fgets`.
- `Documents/settings.bin`: JSON de ajustes; un contenido inválido lanza
  `nlohmann::json::parse_error` (aborta).
- El menú dibuja: toast `##TOAST0` → `Success` /
  `Payload has been successfully extracted.`, lista de armas, `Enemies Count`,
  y el pie `0asis.app / Build Date / Client Version`.


## verify.m (prueba automática)

Ejecuta y comprueba: inicio, interruptores de los 6 iconos (flags en
`__bss`: tipo 1 `0xc2ac14`, tipo 2 `0xc2adc4`, tipo 3 `0xc2ae1c`), diálogo
`Login / Insert your license key to proceed!`, envío de la key `1` por el
camino real (`buttonTapped:` → `actionBlock` → `0x64c8`) y 40 frames de ImGui.
Salida esperada: cinco líneas `PASS` y `fin`.
