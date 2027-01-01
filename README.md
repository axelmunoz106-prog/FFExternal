# FF External

Panel external para Free Fire en iOS, **gratis y sin licencia**, hecho en
SwiftUI. Es un external de verdad, con el Free Fire normal instalado, sin dylib
ni IPA modificado: trabaja igual que el external de referencia x7lean / Moon X7,
**reemplazando archivos dentro de la carpeta de datos del juego** y con respaldo
del original para poder restaurarlo.

## Cómo entra al juego

El panel no toca Free Fire: le pide al sistema permiso sobre la carpeta de
datos del juego (Free Fire `com.dts.freefireth` o Free Fire MAX
`com.dts.freefiremax`) con el escape de sandbox **worse_query** (iOS 26.0 –
27.2), que usa el contenedor de un App Group como puente y devuelve un
`sandbox extension` sobre la carpeta del juego. Con eso la app puede leer y
escribir `Documents/contentcache/...`, que es lo que se reemplaza en los
parches.

Para que funcione, el IPA tiene que estar firmado con un App Group: la app
detecta cuál usar leyendo los entitlements de su propia firma y el perfil
incrustado (igual que el external de referencia, que los lee con
`SecTaskCopyValueForEntitlement`); el nuestro es `group.com.ffexternal.app`,
pero sirve el que traiga el perfil (por ejemplo el de un certificado comprado).

Para encontrar la carpeta del juego se hace lo mismo que el external de
referencia: se pide permiso sobre la carpeta que contiene todos los
contenedores (`/private/var/mobile/Containers/Data/Application`), se lee el
bundle id en la metadata de cada uno (`.com.apple.mobile_container_manager
.metadata.plist`, `MCMMetadataIdentifier`) y se queda el del juego; si eso no
se puede, se busca por inodos con `fsgetpath`.

## Partes

| Carpeta | Qué es |
| --- | --- |
| `FF External/Views/` | pantallas: entrada, principal con el estado real del juego, CARPETA DEL JUEGO, GUÍA DE FIRMA, PARCHES, CATÁLOGO |
| `FF External/Services/WorseQuery.swift` | port en Swift del escape worse_query |
| `FF External/Services/GameContainer.swift` | busca el juego, abre su carpeta y comprueba los datos |
| `FF External/Services/PatchManager.swift` | aplica reemplazos con copia del original, quita un parche o restaura todo |
| `FF External/Services/PatchPackage.swift` | abre los paquetes cifrados `.3105`/`.3106` del external de referencia |
| `FF External/Services/CatalogService.swift` | catálogo: lectura del JSON, descarga con hash, copia local |
| `FF External/Services/InjectorService.swift` | AIMBODY: mods con interruptor (baja el archivo, respalda el original y lo escribe en el juego) |
| `FF External/Views/InjectorView.swift` | pantalla AIMBODY |
| `aimbody/config.json` | lista de mods de AIMBODY y archivos por juego |
| `FF External/Services/GameMode.swift` | modo de juego elegido (juego y antena) |
| `FF External/Services/GameProcess.swift` | detecta si Free Fire o Free Fire MAX están abiertos |
| `FF External/Services/PanelStore.swift` | estado real de la pantalla principal |
| `docs/como-funciona.md` | explicación del método |

## Instalar con un certificado comprado (Muacert y similares)

Los certificados comprados (por ejemplo en muacert.com) ya traen los permisos
configurados, App Groups incluido, y su perfil se genera en la web del vendedor
con el UDID del iPhone. No hace falta crear nada en developer.apple.com: en
ESign importa el `.p12` y el `.mobileprovision` que te dieron, importa el IPA y
firma. La app detecta el App Group que traiga la firma (primero busca
`group.com.ffexternal.app` y, si no está, el que venga en el perfil) y con ese
pide el permiso del escape.

## Instalar con ESign (certificado de pago)

1. En developer.apple.com crea el App ID explícito `com.ffexternal.app` con la
   capacidad App Groups, crea el grupo `group.com.ffexternal.app` y asígnalo.
2. Crea un perfil Ad Hoc para ese App ID con tu certificado y tu iPhone
   (registra su UDID si hace falta) y descarga el `.mobileprovision`.
3. En GitHub Actions descarga el artefacto `FFExternal-panel-ipa`
   (`FFExternal-panel.ipa`). Ya trae `archived-expanded-entitlements.xcent` con
   el App Group para que la firma no lo pierda.
4. En ESign importa el `.p12`, el `.mobileprovision` y el IPA, firma con ese
   perfil e instala. La misma guía está dentro de la app, en GUÍA DE FIRMA.

## Compilar e instalar

Cada push a `main` arma el IPA en GitHub Actions y lo publica en
[Releases](https://github.com/axelmunoz106-prog/FFExternal/releases) (etiqueta
`ipa-beta`): se descarga `FFExternal-panel.ipa` desde ahí sin iniciar sesión.

- App: abrir `FF External.xcodeproj` o bajar el artefacto `FFExternal-panel-ipa`
  de GitHub Actions.
- Firmar el IPA con ESign/Scarlet/Sideloadly usando un App ID explícito con el
  App Group `group.com.ffexternal.app`, instalarlo, abrir el panel → **CARPETA
  DEL JUEGO** → BUSCAR CARPETA. Dentro de esa pantalla está la **GUÍA DE FIRMA**
  con los pasos, cómo comprobar que la firma trae el App Group y qué hacer si
  la app dice que falta.

## Catálogo

Antes de abrir el catálogo se elige el modo de juego (`ELIGE TU MODO DE JUEGO`):
Free Fire o Free Fire MAX y si se juega con antena o sin antena. Esa elección
se guarda y se puede cambiar con CAMBIAR desde el propio catálogo. Con ella se
filtran las tarjetas: solo aparece el juego elegido y, en AIMBOT, los parches
de la variante con o sin antena.

Dentro se ven tarjetas por categoría (AIMBOT con CABEZA/PECHO/CUELLO/DRAG,
TRAJES, ARMAS, EXTRAS). Las tarjetas usan los archivos reales del external de
referencia: los ocho paquetes de AIM por zona (HS HEADD/PECHO/CUELLO/DRAGG en
V2 para Free Fire MAX y V1 para Free Fire, que la app abre con la contraseña
`moonxcheat`), el extra AIMBOT, la skin MORDECAI para los dos juegos y dos
efectos de arma (GUN RAYOS RGB y GUN BLOOD V1). Los paquetes `.3105` son un
formato de Moon: cabecera con un plist y el proyecto cifrado con AES-GCM
(clave PBKDF2-SHA256 y AAD `3105PATCH/v<versión>/key/<uuid>` y
`3105PATCH/v<versión>/payload/<uuid>`); al aplicarlos se descifran, se saca
la regla (bundleID, ruta y archivo de reemplazo) y se aplica con respaldo.
El catálogo es nuestro `FF External/Resources/Catalog.json`:
cada tarjeta dice su juego, la ruta del archivo dentro del juego, el enlace de
descarga, el tamaño y el SHA-256. Al bajar se comprueban tamaño y hash, se
guarda en `Application Support/FFExternal/Catalog` y queda lista para APLICAR
sin volver a bajar (eso usa el mismo motor de parches con respaldo).

```json
{
  "version": 1,
  "items": [
    {
      "id": "aim-cabeza-v2", "name": "HS HEADD V2", "category": "aimbot",
      "target": "CABEZA", "antenna": true, "bundleID": "com.dts.freefiremax",
      "relativePath": "Documents/contentcache/...", "fileName": "hs-headd.bin",
      "size": 48361, "sha256": "…", "url": "https://…"
    }
  ]
}
```

`bundledFile` (opcional) hace que la tarjeta use un archivo que va dentro de la
app, como las de EJEMPLO. En las tarjetas de AIMBOT, `antenna` dice si el parche
es de la variante con antena (`true`) o sin antena (`false`).

### Publicar el catálogo

El catálogo que la app lee desde internet es `catalog/Catalog.json` y sus
archivos viven en `catalog/files/`; cada tarjeta apunta al suyo con `url`. La
dirección está en `CatalogSource.remoteURL`
(`https://raw.githubusercontent.com/axelmunoz106-prog/FFExternal/main/catalog/Catalog.json`).
Para que GitHub sirva ese enlace sin iniciar sesión el repositorio tiene que ser
público (o se cambia por otro enlace propio).

Al abrir el catálogo la app lee ese JSON; si no hay conexión o el enlace falla,
se queda con la última copia guardada en la app (o con el `Catalog.json` que va
dentro) y lo avisa. La pantalla muestra la fecha de la última actualización y el
botón RECARGAR para volver a intentarlo.

## AIMBODY

Nuestro propio inyector con interruptores, dentro de la app. Se abre desde el
botón AIMBODY de la pantalla principal: se elige FREE FIRE o FREE FIRE MAX y
cada mod se enciende o se apaga con su switch. Al encenderlo se baja su
archivo (si no estaba guardado), se guarda el original en la app y se escribe
en la carpeta del juego; al apagarlo se deja el juego como estaba. Solo puede
haber un mod activo por archivo y el juego tiene que estar cerrado.

La lista sale de `aimbody/config.json` (y de la copia que trae la app en
`FF External/Resources/InjectorConfig.json`): cada mod dice su archivo por
juego, la ruta dentro del contenedor del juego, el enlace, el tamaño y el
SHA-256. Los archivos de los AIM (AIMBODY, HEADSHOT, NECK, DRAG) están en
`aimbody/files/` y son los mismos parches del catálogo (V1 para Free Fire, V2
para Free Fire MAX); MORDECAI, GUN RAYOS RGB y GUN BLOOD V1 salen de
`catalog/files/`.

| Mod | Free Fire | Free Fire MAX |
| --- | --- | --- |
| AIMBODY | sí | sí |
| HEADSHOT | sí | sí |
| NECK | sí | sí |
| DRAG | sí | sí |
| MORDECAI | sí | sí |
| GUN RAYOS RGB | no | sí |
| GUN BLOOD V1 | no | sí |

## PROXY VIP VN

Configuración y certificado listos para el proxy de Free Fire `proxyvip.click`
(Happ): `catalog/proxyvip/PROXY-VIP-VN.json` y
`catalog/proxyvip/mitmproxy-ca-cert.pem`. El proxy es un mitmproxy en
`103.69.96.215:2005` y **el acceso depende de la IP**: sin una key activada,
todo HTTPS que no sea `*.proxyvip.click` devuelve 403 «IP chưa được cấp phép»
(HTTP en claro sí pasa). La configuración y el certificado se sacan gratis de
la web (`/api/client/happ-sub` con User-Agent de Happ y `/api/mitm-cert/download`),
y hay keys gratis de 1 hora en `serveripa.proxyvip.click/getkey` (2 por IP al
día, detrás del acortador vietnamita layma.net) que se activan con
`POST /submit`. `tools/crack/proxyvip_activate.py` consulta el estado, pide el
link de la key y la activa en la IP actual. Todo el análisis y lo que se probó
está en `docs/proxyvip-parcheado.md`.

## ROMEFFHX IOS (proxy DNS de Free Fire)

Perfil DNS + CA listo en `catalog/romeffhx/romeffhx-freefire-dns.mobileconfig`
(el de MediaFire): instala una CA propia y un DNS sobre HTTPS
(`https://185-87-255-208.sslip.io/dns-query`) que manda el tráfico de Free
Fire a un proxy MITM en `185.87.255.208`. Ese proxy redirige el *hotupdate*
del juego (`/live/ABHotUpdates/ios/<versión>/…`, con
`codepatch/assembly-csharp-patch` y `avatar/assetindexer`) para servir su menú
parcheado. El menú pide una licencia (`^[A-Z0-9]{17}$`) que valida contra
`https://185-87-255-208.sslip.io/api/v1/license/*` (`check`, `validate`,
`activate`, `heartbeat`); las keys gratis de 12 horas se regalan en
`t.me/romeoffhx` y `t.me/diyzu_cheat_ios` y se agotan rápido.
`tools/crack/romeffhx_key.py` consulta la API, activa una key y vigila esos
canales para cazar una key válida al momento. Nuestro clon del perfil está en
`catalog/romeffhx/romeffhx-free-clone.mobileconfig` (misma CA y DoH, UUID e
identificadores propios), y `tools/crack/romeffhx_clone.py` baja y compara los
archivos del hotupdate que sirve el proxy para quitar la comprobación de
licencia y repartir el menú sin key con FF External; ahora mismo el proxy está
en mantenimiento (`503 ROMEOFFHX MAINTENANCE`), así que la captura se repite
cuando terminen su actualización. El bot `t.me/romeoffhx_freebot` da una key
de prueba gratis de 1 hora. Todo el análisis y lo que se probó está en
`docs/romeffhx-parcheado.md`.

## CODM 0asis / Oasis (mod menu)

El IPA `0asis.app_com.activision.callofduty.shooter_1.0.59_31122026.ipa` trae
un CODM 1.0.59 con el mod menu inyectado en `Frameworks/anubis.framework`
(`com.plp.anubis`, ImGui + Metal, enganchado desde un
`MSDKPIXSensitivity.framework` parcheado), protegido con Code Virtualizer
(`__CV`/`.vlizer`). El `.img` (`GC_Oasis_...img`) es un ZIP con el `Data/`
stock del juego (AssetBundles y audio), no el menú. Detalles y cómo extraerlo
en `docs/codm-oasis-modmenu.md`.

## Parches

En PARCHES se elige un archivo de reemplazo desde Files; la app busca un
archivo con ese mismo nombre dentro de `Documents/contentcache` del juego (o se
escribe la ruta a mano), guarda una copia del original en su carpeta privada y
escribe el reemplazo. Antes de tocar nada comprueba que el juego esté cerrado y
que ningún otro parche ocupe ese archivo. Los parches aplicados se pueden quitar
de uno en uno o restaurar todos.

## Comprobaciones

`sh tools/verify/run.sh` (en una Mac con Xcode) compila y corre
`tools/verify/Verify.swift`: decodifica los dos catálogos, prueba los filtros
por juego/antena, comprueba que los tamaños y SHA-256 de los archivos
coincidan y hace el ciclo completo de un parche (aplicar con respaldo, choque
con otro parche, ruta inválida, quitar y restaurar todo) sobre una carpeta de
juego simulada, además de los códigos de error del escape.

## Créditos

- Escape de sandbox: [worse_query](https://github.com/forcequitOS/worse_query)
  de Taj C (forcequitOS), GPL-3.0. Nuestro port está en
  `WorseQuery.swift` bajo la misma licencia.
- Método de parches por reemplazo de archivos: el external de referencia
  x7lean / Moon X7 sobre la base 3106 de QuinnTang.
