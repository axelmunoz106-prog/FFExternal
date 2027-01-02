# CODM 0asis/Oasis (1.0.59) — dónde está el mod menu

Archivos dados:

- `0asis.app_com.activision.callofduty.shooter_1.0.59_31122026.ipa`
  (385.120.335 bytes): CODM 1.0.59 (`com.activision.callofduty.shooter`,
  build 202610300) con el mod menu inyectado.
- `GC_Oasis_com.activision.callofduty.shooter_1.0.59.img`
  (2.682.192.675 bytes): es un ZIP con la carpeta `Data/` completa del juego
  (AssetBundles `Data/Raw/AssetBundle/base/AssetBundle_base*.pak` ~2,35 GB,
  audio, vídeos, etc.). Es el data original del juego para que arranque sin
  descargarlo; los archivos que también están en el IPA son idénticos
  (mismos SHA-256), no trae el menú.

## El mod menu: `anubis.framework`

Está dentro del IPA en `Payload/cod.app/Frameworks/anubis.framework/`:

- `anubis` — binario arm64 de 26.374.424 bytes, SHA-256
  `dedc6226de1e41ba482dfb1e497a2227c54ec4fb02a57c0253466785c96c1c76`,
  fechado el 31-12-2026 (el resto de frameworks son del 30-10).
- `Info.plist`: `CFBundleIdentifier com.plp.anubis`, `CFBundleExecutable anubis`,
  versión 1.0. O sea es **Anubis/Oasis** (el canal de Oasis reenvía anuncios
  de "Anubis iOS Official"; mismo framework para los dos productos).
- `otool -D` da install name `/Library/Frameworks/anubis.framework/anubis`
  (viene de la versión de jailbreak), pero el IPA no lo enlaza desde `cod`:
  está enganchado desde `MSDKPIXSensitivity.framework`, que fue parcheado el
  09-11-2026 para añadir `@rpath/anubis.framework/anubis` como dependencia
  (`MSDKPIXSensitivity` es un framework stock que `cod` ya carga).

Dentro del framework:

- Menú **Dear ImGui** con render Metal (`MKTRenderer`, `MetalContext`,
  `FrameBufferDescription`), ventana táctil flotante (`VRTouchWindow`,
  `VRFloatingView`, `VRFloatingWindows`) y alertas (`SKTAlertView`, `SCL*`).
- Está enlazado estáticamente con **OpenSSL**, **libcurl** y
  **nlohmann::json** (peticiones HTTPS + JSON para la licencia/config), y
  `SSZipArchive` para descomprimir.
- Clase ObjC propia `FKGNASNT` (UIView) con métodos añadidos por runtime
  (`init`, `entry`, `startMainTimer`, `cancelTimer`, `UpdateIcon`,
  `floatingMenuView`, `menuToggleView`, `fightToggleView`, …); clase
  `RMTSwapper` para swizzling.
- **Protegido con Code Virtualizer**: segmentos `__CV` (320 KB) y `.vlizer`
  (12,9 MB). Por eso no aparecen en claro las cadenas del menú ni la URL de
  licencias: `strings` sólo saca ImGui/OpenSSL/curl/fuentes. La comprobación
  de key está dentro de código virtualizado.

## Estado

- Identificado: **el mod menu está en el IPA** (`anubis.framework`), no en el
  `.img`; el `.img` es el data stock del juego.
- La comprobación de key está dentro de código **virtualizado** (Code
  Virtualizer) y las cadenas del menú/licencia se construyen en tiempo de
  ejecución (no aparecen en `__cstring`).
- **Todavía no hay IPA parcheado sin key.** Lo que hay es el entorno para
  ejecutar el framework en un Mac (ver "Harness") y el análisis estático
  anotado (ver `tools/crack/anubis_dis.py`).

## Anatomía del framework (actualizado)

- Segmentos: `__TEXT` (texto 0x6088..0x521c28), `__DATA`, `__CV` (320 KB, vmaddr
  0xc30000, fileoff 0xc20000), `.vlizer` (12,9 MB, vmaddr 0xc80000, fileoff
  0xc70000), `__LINKEDIT`. `__CV` y `.vlizer` no tienen secciones Mach-O: es el
  bytecode del virtualizador.
- 52 funciones virtualizadas: su entrada en `__text` es un prólogo normal y
  luego `b <vm>`; 9 sitios más son `bl <vm>` dentro de código normal (61 en
  total). Ninguna es método ObjC; son funciones C++ internas.
- Todos los enlaces externos se resuelven por `__stubs` (390, vía `__got` /
  `__la_symbol_ptr`) y las llamadas a métodos ObjC por `__objc_stubs` (stubs
  por selector con `selref`), así que el desensamblado se puede anotar entero
  (`tools/crack/anubis_dis.py`).
- Enlaza estáticamente OpenSSL, libcurl (+ nghttp2), nlohmann::json y
  SSZipArchive **sin símbolos** (los únicos símbolos del binario son de
  OpenSSL/libstdc++/libSystem).
- Cadenas: no hay ni una cadena propia (ni URL, ni "license", ni textos del
  menú) en `__cstring`. En `entry` se ve la construcción de cadenas con
  `mov/movk` + aritmética (ofuscación de constantes).

### Flujo de arranque (deducido del desensamblado)

- `FKGNASNT` es la clase principal (UIView). Sus 24 métodos se añaden en
  `+initialize` con `class_addMethod`; los IMPs reales: `init` 0xe8a8,
  `entry` 0xea3c, `startMainTimer` 0x15104, `cancelTimer` 0x151e8,
  `UpdateIcon` 0x15264, y getters/setters a partir de 0x170f4.
- `entry`: crea un `UIView` a pantalla completa (fondo `clearColor`, sin
  interacción), le añade un **`UITextField` con `secureTextEntry = YES`**
  (donde se escribe la key), toma el `delegate` de la primera `CALayer` de su
  layer como referencia, lo añade a `[UIApplication sharedApplication].keyWindow`,
  crea las imágenes del icono flotante desde bytes embebidos
  (`dataWithBytes:length:` + `imageWithData:`), añade a `keyWindow` las vistas
  `overlayView`, `floatingMenuView`, `menuToggleView`, `fightToggleView`,
  `floatingMenuViewTwo`, `menuToggleViewTwo`, `fightToggleViewTwo` y arranca el
  temporizador (`startMainTimer`).
- `startMainTimer`: `NSTimer` repetido que llama a `UpdateIcon` y lo añade al
  `currentRunLoop` (`addTimer:forMode:`).
- `UpdateIcon`: actualiza icono/textfield (y usa el global 0xc2a3e0 = el
  `UITextField`).
- Render: Dear ImGui + Metal. `MKTRenderer initWithView:` (0x219a40) llama a
  `ImGui::CreateContext` (0x228240, GImGui vive en 0xc2c968) y monta el backend;
  `RMTSwapper` (initWithFrame: 0x3c658 → `setupUI`; `setup` 0x4cbf0) prepara
  estilo/estado y `draw` (0x4cdfc) hace `ImGui::NewFrame` + dibujo + render.
- Los selectores presentes incluyen `alertControllerWithTitle:message:preferredStyle:`,
  `addTextField:setDefaultText:`, `showAlertView:onViewController:`,
  `setObject:forKey:`/`objectForKey:` (NSUserDefaults),
  `dataWithContentsOfURL:`, `writeToFile:atomically:`,
  `unzipFileAtPath:toDestination:` (SSZipArchive) y `URLWithString:`: la
  licencia se pide por la UI de alertas/ImGui y se guarda en algún sitio, pero
  el código que lo hace está virtualizado.
- Anti-ban: dentro de `__DATA` de `anubis` van embebidos dos Mach-O dylibs
  **cifrados con XOR 0xAA** (mismo esquema que `Core/vi_data` del juego):
  `anogs` (fileoff 0x8639e4) y `MSDKPIXSensitivity` (fileoff 0xb352a4), con
  mensajes de Tencent AnoSDK ("Your device has been jailbroken...",
  `_AnoSDKSetUserInfoWithLicense`, `wait_token_resp`). Es el material
  anti-ban; no tocar esos blobs ni el `MSDKPIXSensitivity` del IPA (que es el
  que hace `@rpath/anubis.framework/anubis`).

## Harness (ejecutar `anubis` en un Mac con Catalyst)

El Mac de compilación no puede crear simuladores (`simctl create` da 403),
pero sí ejecutar binarios Mac Catalyst. Receta que funciona:

```sh
# 1) extraer anubis del IPA y pasarlo a plataforma Mac Catalyst (6)
unzip -p 0asis.app_...ipa Payload/cod.app/Frameworks/anubis.framework/anubis > anubis
xcrun vtool -arch arm64 -set-build-version 6 18.0 18.0 -replace -output anubis_cat anubis
codesign --force --sign - anubis_cat
# 2) UIKit de Catalyst para que dyld lo encuentre
mkdir -p fw/UIKit.framework
ln -s /System/iOSSupport/System/Library/Frameworks/UIKit.framework/Versions/A/UIKit \
      fw/UIKit.framework/UIKit
# 3) compilar el harness
SDK=$(xcrun --sdk macosx --show-sdk-path)
clang -target arm64-apple-ios18.0-macabi -isysroot "$SDK" \
  -iframework "$SDK/System/iOSSupport/System/Library/Frameworks" \
  -framework UIKit -framework Foundation -framework Metal -framework MetalKit \
  -O0 tools/crack/codm_harness/probe6.m -o probe6
# 4) ejecutar
DYLD_FRAMEWORK_PATH=$PWD/fw ./probe6 "$PWD/anubis_cat"
```

Orden de inicialización que funciona sin crashear (lo hace `probe6.m`):

1. interponer `getaddrinfo`/`connect` para ver cualquier conexión (loguea
   `NET ...`);
2. `dlopen(anubis_cat)`;
3. crear un `MTKView` y `MKTRenderer initWithView:` (esto crea el contexto
   ImGui; sin él, `RMTSwapper setup` revienta al leer GImGui = NULL);
4. `FKGNASNT alloc/init` + `entry`;
5. `RMTSwapper initWithFrame:` + `setRenderer:` + `setup` + `setupUI`.

Resultado: `entry`, `setup` y `setupUI` terminan sin error. `draw` se cae
dentro de ImGui (0x22fb4c) porque el Mac no tiene dispositivo Metal
(`MTLCreateSystemDefaultDevice()` = nil) y el backend no queda inicializado.
Con lo que se ha ejecutado hasta ahora **no se dispara ninguna petición de
red**: la validación de la licencia ocurre cuando se abre el menú/toca el
icono o en un hook del juego, y esa parte es la virtualizada.

## Qué se descubrió después (harness con ImGui corriendo)

Con el harness se consiguió ejecutar el menú de verdad en el Mac:

- **Truco para enganchar libc**: `__interpose` en el ejecutable principal no
  interceptaba las llamadas del framework; lo que sí funciona es reescribir
  los slots de `__la_symbol_ptr` / `__got` del propio `anubis` después del
  `dlopen` (direcciones sacadas de la tabla de binds; p. ej.
  `_fopen` 0x5f88e8, `_fgets` 0x5f88c8, `_fread` 0x5f8910, `_strlen` 0x5f8e00,
  `_vsnprintf` 0x5f8ed8, `_getaddrinfo` 0x5f8968, `_connect` 0x5f87f0,
  `___cxa_throw` 0x5f86c8, `_class_replaceMethod` 0x5f87c8,
  `_method_setImplementation` 0x5f8af0). Con eso se ven cadenas, ficheros,
  red, excepciones C++ y swizzles.
- **ImGui en modo headless** (sin GPU): `MKTRenderer initWithView:` crea el
  contexto; hay que añadir una fuente con `ImFontAtlas::AddFontDefault`
  (0x2634e4) y poner a mano `font->ContainerAtlas = atlas` (offset 0x40), y
  luego ya se puede hacer un frame completo:
  `ImGui::NewFrame` (0x22beb4) → `-[RMTSwapper draw]` (0x4cdfc) →
  `ImGui::Render` (0x233ed4). `ImGui::GetIO` es 0x22b0f4 (el IO está en
  `GImGui+8`; `GImGui` en 0xc2c968), `DisplaySize` en `io+0x08`,
  `MousePos` en `io+0xdf4`/`0xdf8`, `ImGui::PushFont` en 0x23671c.
- `-[RMTSwapper touchesBegan:withEvent:]` reenvía a
  `-[MKTRenderer handleEvent:view:]` (0x219e98), que lee
  `[event allTouches]`, `locationInView:` y `phase` del touch y escribe la
  posición en el IO (se puede simular con un `UITouch` falso).
- Inicio forzado para que el código de UI no salga antes de tiempo: devolver
  un `UIApplication` falso (`+sharedApplication` con `keyWindow` →
  `UIView` con `rootViewController`) y falsear `NSBundle mainBundle` como
  `com.activision.callofduty.shooter` (1.0.59 / 202610300).

### Lo que dibuja el menú (cadenas capturadas en ejecución)

- Toast de arranque: `##TOAST0`, `Success`, `Payload has been successfully
  extracted.` (el payload va embebido en el framework; se extrae al cargar).
- Lista de armas (Swordfish, AK117, Fennec, DL Q33, … más de 150, con sufijos
  `_BR`/`_W`), `Enemies Count: {}` → `Enemies Count: 0`.
- Pie/acerca de: `0asis.app`, `Build Date: 31.12.2026`, `Client Version: 1.0`
  (y `arm64`).
- Ficheros que toca: `imgui.ini`, `Documents/settings.bin` (JSON; si existe y
  no es válido lanza `nlohmann::json::parse_error` y aborta),
  y **`Documents/key.txt`**.

### La licencia: `Documents/key.txt`

- La función virtualizada `0xc930` (entrada `__text` 0xc970 → VM) abre
  `Documents/key.txt` con `fopen(..., "r+")`, lee una línea con `fgets`,
  la cierra y devuelve un puntero. Si el fichero no existe devuelve sin más.
  Antes calcula una huella del dispositivo (16 bytes en hex, p. ej.
  `C8 85 8C 52 88 8D AD 72 A8 6A 34 B8 E0 03 15 AA`), la plantilla
  `{}_iOS{}`, la arquitectura (`arm64`) y la versión de iOS.
- Después de leer la key inicializa las clases de `SKTAlertView` (alerta
  UIKit propia, la que pide la key; `+initialize` registra sus 200 métodos vía
  `class_replaceMethod`) y carga el `anogs` embebido (anti-ban).
- Probando la función con distintas keys: no hace ninguna petición de red ni
  muestra `UIAlertController`; con key o sin key el menú ImGui dibuja lo mismo
  (toast + lista de armas + about) y no se ha visto aún la pantalla/prompt de
  licencia ni la validación contra servidor. Queda por encontrar quién llama a
  0xc930 en el juego real (no tiene `bl` en `__text`: se llama desde código
  virtualizado) y la función virtualizada que valida la key.

### Estado

- El menú **corre** en el harness, se dibuja con ImGui todos los frames y no
  pide key en ese entorno.
- La clave se guarda en `Documents/key.txt`; la validación (probablemente
  online con libcurl/OpenSSL, cuyos símbolos no están en el binario) está
  dentro de las funciones virtualizadas y **todavía no se ha podido disparar**.
- Sigue **sin haber IPA parcheado**.

## El diálogo de licencia (harness, ejecutado de verdad)

Llamando a la función virtualizada `0xc930` (la que lee `Documents/key.txt`) se
crea y muestra un `SKTAlertView` con:

- título: `Login`
- texto: `Insert your license key to proceed!`
- campo de texto: un `SCLTextView` en `_inputs` (se le puede fijar `text`)
- botones: `Login` y `Exit` (`SCLButton`, `actionType = 2`, con `actionBlock`)

Al pulsar `Login` (`-[SKTAlertView buttonTapped:]`, 0x2a2128) se llama al
`actionBlock` del botón, cuyo `invoke` está en `0xb5d4`: lee `[input text]` y
llama a la función virtualizada `0x64c8(key)`.

`0x64c8` construye cadenas con la huella del dispositivo (`{}_iOS{}`, `arm64`,
`27.2.1`, `arm64_iOS27.2.1`), la key introducida y la constante
`xU7T5DkrZgJmYMb4fXB2wA6H2taC7Edk` (32 caracteres). En el harness, con la key
`1` (y con cualquier otra): no hay ninguna petición de red (`getaddrinfo`,
`socket`, `connect` sin llamadas), no se escribe ningún fichero ni
NSUserDefaults, no se muestra ningún error ni caducidad, y el menú sigue
dibujándose igual. El botón `Exit` hace lo mismo con su `actionBlock` (0xb68c).

Con lo que se puede probar en el Mac, el diálogo **pide la key** y al enviar
`1` el flujo del Login termina **sin errores y sin aviso de expiración**.

## La validación de la licencia (error "License does not exist.")

Reproducido en el harness el mismo error que sale en el móvil al enviar `1`:
al pulsar `Login`, la función virtualizada `0x64c8` (la del `actionBlock` del
botón) termina lanzando en la cola principal un bloque que crea otro
`SKTAlertView` con:

- título `Error`, texto `License does not exist.`, botón `Exit`

Traza (con `dispatch_async` enganchado):

```
anubis+0x2a21ec  (buttonTapped: del SKTAlertView -> actionBlock)
anubis+0xb5f8    (actionBlock invoke -> bl 0x64c8)
anubis+0x1550238 (handler de la VM llamando a dispatch_async)
anubis+0x2197a8  (bloque que construye/muestra el alerta Error)
```

En el harness, durante `0x64c8` **no hay ninguna llamada de red** (ni
`getaddrinfo`, ni `socket`, ni `connect`; comprobado con un self-test del
propio hook), no abre ficheros (ni `fopen` ni `open`), no toca
NSUserDefaults, y no se ven `strcmp`/`memcmp` con la key. Se construyen las
cadenas del dispositivo (`{}_iOS{}`, `arm64`, `27.2.1`, `arm64_iOS27.2.1`),
la key y la constante `xU7T5DkrZgJmYMb4fXB2wA6H2taC7Edk`. La comprobación, por
tanto, es local y está dentro del código virtualizado. Cadenas capturadas con
`stringWithUTF8String:`: `Login`, `Key`, `key.txt`, `logs.txt`, `Exit`,
`Error`, `Insert your license key to proceed!`, `License does not exist.`.

Probadas como key, todas dan `License does not exist.`: `1`, `2`, la
constante de 32 caracteres, la huella de 16 bytes en hex (`C8858C52…`) y
variantes en minúsculas. Queda pendiente el parche que fuerce la rama buena.

## Parche de licencia (acepta cualquier key, sin error)

En `anubis` hay dos despachadores de alerta que usa la función de login
(`0x64c8`) según el resultado:

- **éxito**: `0x21943c` → bloque `0x2194cc` → `showSuccess:title:subTitle:
  closeButtonTitle:duration:` con título `Sucess`, subtítulo = cadena
  capturada y botón `Close`.
- **error**: `0x219738` → bloque `0x2197c8` → `showError:title:subTitle:
  closeButtonTitle:duration:` con título `Error`, subtítulo
  `License does not exist.` y botón `Exit`.

Parche (8 bytes en `anubis`, `__TEXT` vmaddr = fileoff):

| offset | original | nuevo | efecto |
|---|---|---|---|
| `0x219738` | `0xd10143ff` | `0x17ffff41` | `sub sp,#0x50` → `b 0x21943c`: el cuadro de error salta al de éxito |
| `0x219600` | `0xf94012b5` | `0xaa1f03f5` | `ldr x21,[x21,#0x20]` → `mov x21,xzr`: el subtítulo del éxito queda vacío |

Verificado en el harness con `verify` sobre el `anubis` parcheado y key `1`:
`ALERTSHOW title=[Login]` → `PASS pide key` → `PASS login con 1` →
`ALERTSHOW title=[Sucess]`, `INFO final alert title=[Sucess] body=[nil]`,
`btn=[Close]`, sin `Error` ni `License does not exist.`, y 40 frames de ImGui
sin fallos. Solo se tocan esos 8 bytes: el juego y el anti-ban
(`anogs`, `MSDKPIXSensitivity`) quedan intactos.

Genera el IPA parcheado con `tools/crack/patch_codm_anubis.py` (lo publica el
job `codm-ipa` en la Release `codm-ipa-cracked`).

### v2 (actual): solo se anula el cuadro de error

El primer parche (redirigir el despachador de error al de éxito) hacía
aparecer el cuadro `Sucess`; en el móvil el juego se cerró solo a los ~4 s
según el crash log (`EXC_BAD_ACCESS` en `cod` desde un `__NSFireDelayedPerform`,
offset `0xa38f4b4`). Versión más conservadora (v2):

| offset | original | nuevo | efecto |
|---|---|---|---|
| `0x2197c8` | `0xd10143ff` | `0xd65f03c0` | bloque que muestra el Error → `ret` (no se muestra) |

Verificado en el arnés con `verify` y key `1`: `ALERTSHOW title=[Login]` →
`PASS pide key` → `PASS login con 1` → (sin segundo alerta) →
`PASS frames dibujados: 40`, sin `Error` ni `License does not exist.`.
El estado queda igual que en el IPA original (no pasa a "licenciado"), así
que el comportamiento del mod menu es el mismo que ya funcionaba.

### Pruebas en el móvil del usuario y v3 (empaquetado mínimo)

El usuario probó en su iPhone:

| IPA | resultado |
|---|---|
| original (`codm-ipa`, sin tocar) | abre bien, sale el cuadro `Login`, con el Data `.img` instalado |
| v1 (salto al éxito, 8 bytes) | se cierra solo a los ~4 s (`__NSFireDelayedPerform` en `cod`) |
| v2 (`ret` en el bloque de error, 4 bytes) | sale el `Login` y se cierra a los ~1,8 s (rebind de CrashSight) |

Como el original funciona y los dos parches no, quedan dos sospechosos: los
bytes parcheados o el **reempaquetado** del IPA (la v1/v2 se rehacían con
`zipfile`, recomprimiendo las ~3.000 entradas; el IPA salía ~726 KB más
pequeño que el original).

La v3 (`tools/crack/patch_codm_anubis.py` + `tools/crack/zipraw.py`) aplica
el mismo parche de 4 bytes pero reconstruye el IPA **copiando tal cual los
flujos comprimidos** de todas las demás entradas: mismo CRC, mismo tamaño
comprimido, mismos bytes. Lo único distinto del original es el miembro de
anubis. El propio script lo verifica tras escribir (`testzip` + CRC de cada
miembro + comparación byte a byte de los datos comprimidos).

Junto con la v3 se publica un **IPA control** (`--control`: el mismo
empaquetado con anubis sin tocar) en la Release `codm-ipa-control`. Así se
distingue en una sola prueba si el cierre lo causa el parche (v3 se cierra,
control no) o el empaquetado (se cierran los dos).

- v3: Release `codm-ipa-v3`, `0asis-CODM-1.0.59-anubis-cracked.ipa`.
- control: Release `codm-ipa-control`, `0asis-CODM-1.0.59-anubis-control.ipa`.
- `tools/crack/check_codm_ipa.py` compara dos IPA miembro a miembro y volca
  los segmentos/secciones de anubis (lo ejecuta el job `codm-ipa` como
  comprobación).

## Verificación automática (`codm/verify.m` en el harness)

Resultado de ejecutar el arnés de pruebas sobre `anubis` (Mac Catalyst,
`DYLD_FRAMEWORK_PATH=fw ./verify anubis_cat`):

```
PASS init
PASS opciones: los interruptores cambian flags
PASS pide key: dialogo Login            (título "Login", texto "Insert your license key to proceed!")
PASS login con 1 (sin excepcion)
PASS frames dibujados: 40
```

- `opciones`: los 6 iconos flotantes (`floatingMenuView/MenuToggle/FightToggle`
  y sus `...Two`) son `VRFloatingView` de tipo 2, 1 y 3; su `didTapIconView`
  conmuta los flags del mod menu en `__bss`:
  tipo 1 → `0xc2ac14`, tipo 2 → `0xc2adc4` (si `0xc2ae54`), tipo 3 → `0xc2ae1c`
  (si `0xc2ae1d`). Se comprueba que cada toque cambia el flag correspondiente.
- `pide key`: al cargar la licencia (`0xc930`) aparece el `SKTAlertView` con
  título `Login` y texto `Insert your license key to proceed!`, campo
  `SCLTextView` y botones `Login`/`Exit`.
- `login con 1`: se escribe `1` en el campo y se pulsa `Login` (se invoca
  `buttonTapped:` → `actionBlock` → `0x64c8("1")`): sin excepción, sin error,
  sin caducidad y sin red.
- `frames`: 40 frames seguidos de ImGui (`NewFrame` → `-[RMTSwapper draw]` →
  `Render`) sin excepciones ni fallos.

El IPA publicado es **byte a byte el original** (SHA-256
`1e7bb961e449f7eb8743282c79af0cdd5a5ebf766215cd3fb82b0067573b3015`), así que
la estructura del mod menu y del juego (incluido el anti-ban embebido `anogs`
y el `MSDKPIXSensitivity` del IPA) queda intacta.

## Cómo se extrae sin bajar todo el IPA

```sh
unzip -p 0asis.app_com.activision.callofduty.shooter_1.0.59_31122026.ipa \
  Payload/cod.app/Frameworks/anubis.framework/anubis > anubis
unzip -p 0asis.app_com.activision.callofduty.shooter_1.0.59_31122026.ipa \
  Payload/cod.app/Frameworks/MSDKPIXSensitivity.framework/MSDKPIXSensitivity > MSDKPIXSensitivity
otool -L MSDKPIXSensitivity | grep anubis
# desensamblado anotado (stubs, imports, selectores, strings, VM)
pip install capstone
python3 tools/crack/anubis_dis.py anubis 0xea3c:200        # entry
python3 tools/crack/anubis_dis.py anubis --stubs | grep objc
python3 tools/crack/anubis_dis.py anubis --vmcalls         # 61 sitios VM
python3 tools/crack/anubis_dis.py anubis 0x6088:1339112 > dis.txt  # todo __text
```

`anubis_probe.py` sirve para lo básico: secciones, cadenas de `__cstring`,
xrefs ADRP+ADD y símbolos.
