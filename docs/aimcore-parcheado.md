# AIM CORE PRO (ZENInjector 2.0) parcheado

IPA original: AIM CORE PRO.ipa (`com.giGzw.xpCCm`, ZENInjector 2.0, arm64).
Parche: `tools/crack/patch_aimcore.py` sobre el IPA original; el resultado es
`aimcore/AIM-CORE-PRO-crack.ipa`.

## Licencia

La app pedía la llave a `https://aimcore.160-236-59-174.sslip.io/verify` y
decidía con el campo `valid` de la respuesta (el servidor contesta
`{"valid":false,"reason":"Invalid Key or Key Deleted"}` para cualquier llave
que no tenga en su base). Se anulan dos saltos con NOP:

- `-[ZENAuthVC activate]`, bloque de la respuesta (`0x100053CBC`, `cbz w26`):
  la activación sigue por el camino bueno y guarda `zen_auth_key_v1 = 1`,
  `zen_key_expires_at = PERMANENT` y `zen_key_tier = premium` (el servidor no
  manda `expires_at` ni `key_type`, la app pone esos valores por defecto),
  reproduce «Welcome_Baby» y llama a `onAuth`.
- `verifySavedKeyDuringLoading:` (bloque de la respuesta, `0x1000850F0`,
  `cbz w23`): la llave guardada se da por buena al arrancar y la app entra
  directa a la pantalla principal.

## Mods (el espejo `aimcore/mirror`)

El `/config` del servidor original devuelve todas las listas vacías
(`option1Slots` … `option5Slots`: `[]`), por eso la app se veía vacía. La URL
base es una sola cadena CFString (`0x1000AFE48`) que usan todas las llamadas,
así que el parche la cambia por la carpeta de este repo:

```
https://raw.githubusercontent.com/axelmunoz106-prog/FFExternal/main/aimcore/mirror
```

El texto nuevo va en el relleno de ceros de la cabecera Mach-O (`__TEXT`,
`0x1100`) y se ajustan el puntero (chained fixup de 36 bits) y la longitud del
CFString. En `_AIMLicenseRequest` se anulan `setHTTPMethod:@"POST"`
(`0x1000530DC`) y `setHTTPBody:` (`0x100053574`) para que `/verify` sea un GET
sin cuerpo, que es lo que sirve raw.githubusercontent.

Pestañas y opciones (la app mapea así los slots):

| Pestaña | Config |
| --- | --- |
| AIMs | `option1Slots` (`/slot-file/1/<id>`) |
| LOCATION | `option4Slots` (`/slot-file/4/<id>`) |
| MOD SKIN | `option3Slots` (`/slot-file/3/<id>`) |
| EXTRA | `option5Slots` (`/slot-file/5/<id>`) |
| SYSTEM | no lleva slots |

La app filtra los slots por el texto: en modo Free Fire oculta los que tengan
`MAX` (o ` MAX` / `FFMAX`) en el nombre o la descripción, y en modo Free Fire
MAX oculta los que tengan `FFTH` o `NORMAL`. Por eso las descripciones de los
mods que sirven para los dos juegos no dicen `MAX`, y los de solo Free Fire MAX
(AIMBOT MAX, GUN RAYOS RGB, GUN BLOOD V1) sí lo dicen y solo salen en ese modo.

`aimcore/mirror` contiene `config`, `verify` y `slot-file/<opción>/<id>` (un
ZIP por slot). `tools/crack/build_aimcore_mirror.py` arma esos archivos.

Cómo viaja un slot al juego (`doInject:dir:optNum:ip:`):

1. ruta = `targetPathForSubPath:` del `ffthPath` (o `ffmaxPath` si el modo es
   FF MAX) → contenedor del juego + `Documents/...` (con worse_query).
2. baja `<base>/slot-file/<opción>/<id>`; el ZIP se descomprime en esa carpeta
   y cada archivo se escribe por su nombre, con respaldo del original
   (`ZEN_ORG_BACKUPS`) para poder quitar el mod después.
3. apagar el interruptor restaura el original.

Contenido actual del espejo (los mismos parches del catálogo de FF External):

- AIMs: HS HEADD, HS PECHO, HS CUELLO, HS DRAGG (V1 para Free Fire y V2 para
  Free Fire MAX en el mismo slot) y AIMBOT (Free Fire MAX).
- MOD SKIN: MORDECAI (Free Fire y MAX).
- EXTRA: GUN RAYOS RGB y GUN BLOOD V1 (Free Fire MAX).
- LOCATION: vacía (no hay parches de ese tipo en el catálogo).

Los HS salen de `catalog/packages/hs-*.3105` descifrados con
`tools/crack/decrypt3105.swift` (contraseña `moonxcheat`); el resto de
`catalog/files/*.bin`. Todos apuntan a los archivos reales del juego
(`assetindexer.*~3D` en `avatar`, `optionalab_avatar_66.*~3D` en
`optionalavatarres`, `shaders.*~3D` en `Optional/ios/gameassetbundles`).
