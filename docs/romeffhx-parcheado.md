# ROMEFFHX IOS (proxy DNS de Free Fire) — análisis

Perfil: `catalog/romeffhx/romeffhx-freefire-dns.mobileconfig` (el
`romeffhx-freefire-dns.mobileconfig` de MediaFire). Herramienta:
`tools/crack/romeffhx_key.py`. No hay IPA que parchear: el "proxy" es un DNS
cifrado + proxy MITM, y la verificación de licencia está dentro del menú que
el proxy sirve al juego.

## Qué trae el perfil

Dos payloads en un `.mobileconfig`:

1. **CA raíz** `Mitmproxy Root CA (ROMEOFFHX)` — certificado autofirmado con
   CN `ROMEOFFHX PROXY`, O `ROMEOFFHX`, que el iPhone debe marcar como
   *confiable* (Ajustes → General → Información → Ajustes de confianza de
   certificados). Es la CA con la que el proxy firma `*.freefiremobile.com` y
   los hosts de versión.
2. **DNS sobre HTTPS siempre activo** (`com.apple.dnsSettings.managed`):
   `ServerURL https://185-87-255-208.sslip.io/dns-query` y
   `ServerAddresses 185.87.255.208`, para WiFi y datos móviles.

## Qué hace el proxy

Consultado por el DoH (`GET /dns-query?dns=<base64>` con `Accept:
application/dns-message`), responde `185.87.255.208` para
`core-ak.freefiremobile.com`, `dl-core.cdn.freefiremobile.com`,
`client.freefiremobile.com`, `version.ggwhitehawk.com`… y respuestas normales
para el resto (`google.com`, `example.com`).

En `185.87.255.208:443` hay un MITM con nginx + CA propia (el certificado de
`core-ak.freefiremobile.com` lo emite `ROMEOFFHX PROXY`). El tráfico se
reenvía a los servidores reales (Garena/GCS/AWS) pero se modifica lo
necesario:

- `https://version.ggwhitehawk.com/live/ver.php?...` responde 200 con el JSON
  de versión real (OB56, 1.135.11) con cambios de región/geo (`client_ip`,
  `country_code GB`, `gamevar`) y `gamevar` con `EnableResourceLoadV2/V3 =
  false`.
- Las rutas de **hotupdate** del juego (`/live/ABHotUpdates/ios/<versión>/…`)
  son la parte interceptada: en la prueba devolvieron
  `503 ROMEOFFHX MAINTENANCE - Server update in progress` (estaban
  actualizando el parche). En el CDN real esas rutas existen:
  `versioninfo` (`1.135.11\n0`), `fileinfo` (96 líneas con nombre, md5, tamaño,
  md5 de compresión, tamaño comprimido, flag) y dentro de `fileinfo` están
  justo `codepatch/assembly-csharp-patch` (220 KB) y `avatar/assetindexer`
  (46 KB): ahí es donde el proxy inyecta su "codepatch" (UnityFS / Assembly-CSharp
  parcheado) con el menú y la verificación de licencia.
- El panel del sitio (`https://185-87-255-208.sslip.io`) es un Express con
  `/login` y API `/api/v1/*` (cuentas, keys, partner API, IPA releases,
  mantenimiento); el puerto 5000 del mismo servidor es otro panel Flask de
  revendedor (`ROMEOFFHX RESELLER`).

## La licencia

La API de licencias es pública y está en el mismo servidor:

| Ruta | Campos requeridos | Respuesta |
| --- | --- | --- |
| `POST /api/v1/license/check` | `key`, `hwid` | estado de la key |
| `POST /api/v1/license/validate` | `key`, `hwid` | valida (sesión) |
| `POST /api/v1/license/activate` | `key`, `hwid` | activa y ata el HWID |
| `POST /api/v1/license/heartbeat` | `session_token`, `hwid` | latido (cada 3 min) |
| `POST /api/v1/license/logout` | `session_token` | cierra sesión |

Formato de key: `^[A-Z0-9]{17}$` (lo dice `GET /api/v1/status`, junto a
`min_app_version 1.0.0` y `supported_platforms ["ios"]`). Errores vistos:
`INVALID_REQUEST` (400, falta key/hwid), `INVALID_KEY_FORMAT` (400, la key no
es 17 caracteres A-Z0-9), `INVALID_KEY` (401, no existe), `KEY_DELETED` (403,
key borrada/caducada), `INVALID_SESSION` (401, token de heartbeat malo).
Los campos tienen que ser texto: con un objeto (`{"$ne": null}`) responde
`INVALID_REQUEST`; no hay inyección NoSQL.

## Keys gratis (y por qué no sirven las publicadas)

Los canales de Telegram `t.me/romeoffhx` y `t.me/diyzu_cheat_ios` publican
lotes de keys de 12 horas (formato de 17 caracteres, p.ej.
`1JT8TJ0AXEEVCR3D7`). Probé las 43 keys publicadas (lote de 12 horas del
canal y lotes anteriores de Diyzu) contra `/license/check`: **todas** dan
`403 KEY_DELETED` — se agotan/borran enseguida. La vía gratis es vigilar esos
canales y probar las keys en cuanto salen:

```sh
python3 tools/crack/romeffhx_key.py watch --interval 30
python3 tools/crack/romeffhx_key.py check 1JT8TJ0AXEEVCR3D7
python3 tools/crack/romeffhx_key.py activate <KEY> --hwid <HWID_DEL_JUEGO>
```

`watch` guarda en `romeffhx_seen.txt` las keys ya probadas y avisa de la
primera que responda `success: true`. El HWID lo calcula el menú del juego a
partir del dispositivo; si no se le pasa, el script usa uno de prueba (con
`check` no se ata el dispositivo; con `activate` sí).

## Lo que se probó y no abrió la API

- Login del panel Express (`POST /api/v1/auth/login`): limitado a 20 intentos
  cada 15 min (`ratelimit-policy: 20;w=900`); credenciales comunes fallan
  (`admin/admin`, `admin/123456`, `admin/password`, `developer/developer`…).
- Inyección `{"$ne": null}` en `username`/`password` y en `key`/`hwid`: la API
  exige cadenas (`INVALID_REQUEST`).
- `/api/v1/keys*` y `/api/v1/pricing` piden sesión (401); la API de socios
  (`/api/v1/partner/keys`) exige `X-API-Key` y responde `INVALID_API_KEY` a
  cualquier token inventado.
- Puertos abiertos en `185.87.255.208`: 80, 443, 5000 (panel Flask de
  revendedor) y 8443 (Akamai); sin MongoDB/Redis expuestos.
- El panel Flask del puerto 5000 (`ROMEOFFHX RESELLER`, `@fluoritexx35`):
  probado login con credenciales comunes e inyección SQL básica, sin éxito.

## Nuestro clon (gratis, sin key)

Para tener nuestro propio "ROMEFFHX" sin pagar key hay dos piezas:

- `catalog/romeffhx/romeffhx-free-clone.mobileconfig`: nuestro perfil, clonado
  del de MediaFire con identificadores propios (`com.ffexternal.romeffhxclone`,
  nombre «ROMEFFHX FreeFire DNS (clone FFExternal)») y la misma CA y el mismo
  DoH. Sirve para no depender del archivo original y poder llevar el clon en
  nuestro repo.
- `tools/crack/romeffhx_clone.py`: baja por el proxy de ROMEFFHX y por el CDN
  real los archivos del hotupdate (`versioninfo`, `fileinfo`,
  `codepatch/assembly-csharp-patch`, `avatar/assetindexer`), los compara y
  busca dentro los textos de la licencia (`/api/v1/license`, `hwid`,
  `ROMEOFFHX`…). Con el `assembly-csharp-patch` parcheado se quita la
  comprobación y se reparte con FF External (reemplazo en `contentcache`),
  con lo que el menú queda sin key y sin depender del proxy.

```sh
python3 tools/crack/romeffhx_clone.py status
python3 tools/crack/romeffhx_clone.py capture 1.135.11 romeffhx_capture
```

### El proxy ya no está en mantenimiento (comprobado)

Estado de hoy: el proxy contesta otra vez `200` en las rutas de hotupdate
(`get versioninfo -> HTTP 200 1.135.11`), la misma respuesta que el CDN real.
La captura de `1.135.11` saca estos archivos:

| archivo | proxy | CDN real |
| --- | --- | --- |
| `versioninfo` | 200, 10 bytes | 200, 10 bytes (iguales) |
| `fileinfo` | 200, 10797 bytes | 200, 10796 bytes (cambia solo la línea de abajo) |
| `codepatch/assembly-csharp-patch` | 200, 469 218 bytes | 403 |
| `avatar/assetindexer` | 403 | 403 |

En `fileinfo` la única línea distinta es la del `codepatch`:

```
real : codepatch/assembly-csharp-patch,JF52Gn+…,220144,0,TZzwi9…,218430,True,0
proxy: codepatch/assembly-csharp-patch,R2sIyA+…,1240192,0,hPy6Mh…,469218,True,0
```

Es decir, el proxy sustituye el parche de IFix del juego (`Assembly-CSharp-patch`)
por el suyo, 1,24 MB en crudo (469 KB gzip) frente a los 220 KB del original.
El `avatar/assetindexer` da 403 en los dos lados ahora mismo (el CDN real ya no
lo sirve por `dl-core.cdn.freefiremobile.com`), así que no hay con qué compararlo.

### Qué hay dentro del parche del proxy

`assembly-csharp-patch` es un gzip que al abrir es un paquete **UnityFS**
(Unity 2018.4.12f1, versión 8) con un único archivo serializado
`CAB-fb083c06d442e25cd401db5b071fbaea` = `Assembly-CSharp-patch`, el asset que
IFix carga como parche. Para leerlo está `tools/crack/unityfs.py` (LZ4 en
bloque en Python puro):

```sh
python3 tools/crack/unityfs.py bundle.fs salida --list
```

Dentro se ven los textos del parche: nombres de métodos y clases parcheados
(`SetAimRotation`, `get_HeadTF`, `get_MaxHP`, `IsInStealth`, `GetChestPos`,
`get_LegBoneLeft`…, el menú de aim/ESP), referencias a `UnityWebRequest`,
`DownloadHandler` e `IFix.ILFixInterfaceBridge`, un método `DeleteKey`, un PNG
(`iVBORw0KGgo…`, el icono del menú) y ~890 bloques en base64 con el IL del
parche, que salen cifrados/empaquetados (al decodificarlos no hay texto
plano). La comprobación de licencia viaja ahí dentro, no en el perfil.

### El parche es un parche de InjectFix (IFix), no está cifrado

El CAB (1 240 064 bytes) es un archivo serializado de Unity con un TextAsset
`m_Script` de 1 237 208 bytes que empieza en `0xa50`. Ese contenido es un
**parche estándar de InjectFix** (el sistema de hotfix de Tencent) y se puede
leer entero con `tools/crack/ifix.py`, siguiendo el formato de
`IFixPatchTools/IFixPatch.Core/PatchReader.cs`:

```
magic 0x66a319b20db4a2cb
puente            IFix.ILFixInterfaceBridge, Assembly-CSharp, Version=0.86.0.518…
tipos externos    143
métodos VM        390   (bytecode propio de IFix: pares int32 opcode + int32 operando)
firmas externas   273   (SendWebRequest, get_deviceUniqueIdentifier, DeleteKey, Parse…)
strings internos  2208  (todos en base64, es lo que codificó el modder)
campos            690   (campos nuevos que el parche añade a clases del juego)
estáticos         0    anónimos 0    clases nuevas 0
lista "fix"       9     (métodos del juego que el parche sustituye)
```

Los 9 métodos del juego que el parche intercepta son `OnGUI`, `FinalHash`,
`IsReallyInStealth`, `get_LastAimingInfoFromWeapon`, `GetScatterRate`,
`get_UIModelLobbySocial`, `get_UIModelFriends`, `get_UIModelMatch` y
`get_UIModelRole` (los cuatro últimos son los "hooks" del menú).

La zona que antes parecía base64 "cifrado" son los **strings internos del
parche**: 2 208 literales que el modder guardó en base64 (los 1-2 bytes
binarios que los separan son las longitudes del formato de strings de .NET).
Al decodificarlos salen bloques con este formato:

| offset | tamaño | qué |
| --- | --- | --- |
| 0 | 1 | tipo (`0x02` en todos) |
| 1..4 | uint32 | id (3..2168) |
| 5..28 | 24 bytes | campo opaco |
| 29..32 | uint32 | siempre `0` |
| 33.. | resto | datos (34..6 532 bytes) |

Es decir: no hay cifrado que romper; la comprobación de licencia está en el
bytecode de esos 390 métodos VM y en esas firmas externas
(`SendWebRequest`, `get_deviceUniqueIdentifier`, `DeleteKey`).

```sh
python3 tools/crack/ifix.py cab.bin          # resume el parche completo
python3 tools/crack/ifix.py cab.bin --dump-strings   # los 2208 strings internos
python3 tools/crack/ifix_dis.py cab.bin list          # los 390 metodos con sus llamadas
python3 tools/crack/ifix_dis.py cab.bin find SendWebRequest
python3 tools/crack/ifix_dis.py cab.bin disasm 255    # desensambla un metodo
```

También hay una vía gratis oficial mientras tanto: el bot
`https://t.me/romeoffhx_freebot` da una key de prueba de 1 hora (canal
`t.me/romeoffhx`, mensaje de la prueba gratuita), y `romeoffhx.xyz` y
`www.fluoritereseller.com` son la web y el panel Flask de revendedor del
mismo servidor (`fluoritereseller.com` es el mismo panel del puerto 5000).

### Los opcodes y los métodos de la licencia

IFix **baraja los números de opcode** en cada proyecto
(`ShuffleInstruction`), así que no sirve la tabla de serie (`Nop = 0 …` de
InjectFix). Deduciéndola por el uso de los operandos y por la estructura de
los 390 métodos:

| code | opcode | cómo se reconoce |
| --- | --- | --- |
| `175` | `CallExtern` | el operando bajo (`o & 0xFFFF`) es un id de la tabla de 273 firmas externas |
| `16` | `Ldstr` | operando siempre 0..2207 (los 2 208 strings internos) |
| `180` | `Ldc_I4` | constantes enteras grandes (23 118 usos) |
| `3` | `Ldc_R4` | constantes como `1056964608` = 1.0f |
| `144`, `154` | `Ldfld`/`Stfld` | operandos siempre 0..689 (los 690 campos del parche) |
| `136` | `Ret` | es la última instrucción de los 390 métodos |

Con eso ya salen los métodos que hablan con la API de licencias (los que
llaman a `UnityWebRequest`/`SimpleJSON`):

| método | instrucciones | qué hace |
| --- | --- | --- |
| `255` | 602 | `SendWebRequest`, `get_isDone`, `get_error`, `get_text`, `JSONNode.Parse`, `get_Item`, `get_AsInt`, `get_Value` → lee la respuesta de la API |
| `157` | 158 | `SetRequestHeader` + `SendWebRequest` + `Dispose` (monta la petición) |
| `29` | 73 | `UnityWebRequest.Get` + `SetRequestHeader` + `SendWebRequest` |
| `172` | 111 | `get_downloadHandler`, `get_error`, `get_isDone`, `get_text` (espera la respuesta) |
| `251` | 148 | `get_isDone`, `get_error` (bucle de espera) |

El código está **ofuscado** además de barajado: las constantes van partidas
(`Ldc_I4 666251357`, el campo `ePIjqzK7eXlFI`, `Ldc_I4 1111401460`…), los
nombres de campo son aleatorios (`hdGZz80FX8`, `mQ4ZxH2K`, `JDDGgDcu7TY`) y
los strings están en base64. Falta terminar de identificar el resto de opcodes
(saltos, `Ldnull`, `Ldloc/Stloc`, `Ceq`, `Brfalse`…) para leer la condición de
"licencia válida" y parchearla.

## Estado y siguiente paso

La API de licencias está online y el proxy ya salió del mantenimiento (ver
arriba), así que la captura de `1.135.11` está hecha: el parche que sirve el
proxy es un paquete UnityFS con el `Assembly-CSharp-patch` de IFix (1,24 MB en
crudo), descargable con `tools/crack/romeffhx_clone.py capture 1.135.11`.

Siguiente paso, para dejarlo sin key:

1. Desensamblar los 390 métodos VM con la tabla de opcodes de IFix. Ojo: IFix
   baraja los opcodes al compilar (`ShuffleInstruction`), así que los números
   del parche no son los del `Code` de InjectFix de serie: hay que sacar la
   tabla del `IFix.Core` del propio juego (`dump.cs` de Assembly-CSharp / su
   IFix.Core) o deducirla.
2. Localizar el método que llama a `SendWebRequest` + `get_deviceUniqueIdentifier`
   (`/api/v1/license/validate` y el heartbeat) y cambiarlo para que de por
   buena la key, o directamente quitar la llamada.
3. Volver a montar el parche (mismo formato, y el `fileinfo` con su md5 y
   tamaño) y servirlo por el proxy o por FF External en `contentcache`.
4. Mientras tanto, lo que funciona ya es el perfil DNS + CA (gratis), el menú
   del proxy tal cual (pide key) y las keys de 12 horas de los canales de
   Telegram con el vigilante de este repo.
