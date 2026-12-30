# 3106 "Moon X" con la licencia abierta

`3106` v3.2.8 (`com.qingtang.3106`, el IPA de referencia de Moon) valida la
llave contra su Supabase y baja el catálogo del mismo servidor. Para que
cualquier llave sirva —por ejemplo `1`— y no caduque, no hace falta tocar la
interfaz ni la lógica de licencias: basta con que las respuestas las dé
nuestro repo público.

## Qué se parchea (`tools/crack/patch_3106.py`)

Tres sitios del binario arm64 `Payload/3106.app/3106`:

1. `0x10047f6cc` (`MoonConfig.supabaseURL`): la URL base pasa a ser
   `https://raw.githubusercontent.com/axelmunoz106-prog/FFExternal/main`
   (la cadena nueva vive en el relleno de `__TEXT` en `0x1005f3800`).
2. `0x1004972bc` (`MoonLicense.rpc`): `POST` → `GET`, copiando las tres
   instrucciones de `MoonCatalog.fetchSync`, que ya usa GET.
3. `0x1004973ec`: se anula el `httpBody` para que el GET no lleve cuerpo.

Nada más: la pantalla de llave, el guardado en el llavero y el catálogo son
los originales de la app.

## Qué responde el repo

| Ruta | Respuesta |
| --- | --- |
| `rest/v1/rpc/activate_license` | `success=true`, `status="active"`, `expires_at=null`, categorías y modos completos |
| `rest/v1/rpc/verify_license` | igual (es la comprobación que hace al arrancar y al activar) |
| `functions/v1/patch-catalog` | copia del catálogo de Moon con las descargas apuntando a `catalog/` de este repo |

Como `expires_at` va vacío, la app no muestra ni comprueba caducidad, y en
`MoonLicense.signIn` la condición es `success == true && status == "active"`.

## Uso

1. Firmar el IPA en ESign como el original (mismo bundle id; conviene borrar
   antes el 3106 que hubiera instalado).
2. Abrir la app con internet, escribir `1` y pulsar ACTIVA ESTE DISPOSITIVO.

Para rehacerlo: `python3 tools/crack/patch_3106.py x7lean.ipa salida.ipa`.
