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
- Para dejarlo **sin key** hay que parchear la comprobación dentro de
  `anubis.framework`. Al estar virtualizada, el camino es dinámico: cargar el
  framework en un entorno controlado (simulador/harness) con libcurl
  interceptado para ver la URL de licencia y la respuesta esperada, y luego
  forzar la rama de éxito (o reemplazar el servidor). Alternativa: encontrar
  una key válida del sistema Oasis/Anubis.

## Cómo se extrae sin bajar todo el IPA

```sh
unzip -p 0asis.app_com.activision.callofduty.shooter_1.0.59_31122026.ipa \
  Payload/cod.app/Frameworks/anubis.framework/anubis > anubis
unzip -p 0asis.app_com.activision.callofduty.shooter_1.0.59_31122026.ipa \
  Payload/cod.app/Frameworks/MSDKPIXSensitivity.framework/MSDKPIXSensitivity > MSDKPIXSensitivity
otool -L MSDKPIXSensitivity | grep anubis
```
