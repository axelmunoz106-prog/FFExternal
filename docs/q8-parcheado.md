# Q8 GLOBAL SERVERS EXTERNAL parcheado

IPA original: Q8-DEFAULT.ipa (Q8, `3105.app`, versión 2.0 build 8, arm64,
Swift; build del 28 de diciembre con símbolos y `SecurityShield`). Parche:
`tools/crack/patch_q8.py` sobre el IPA original; el resultado es
`q8/Q8-GLOBAL-SERVERS-EXTERNAL-crack.ipa`.

## Licencia

La app (rebrand del motor 3105) valida la llave con su `KeyAuthService` en
Swift contra `https://ipa.gamingtools.fun/api/v1/auth/verify` (POST JSON con
`key`, `device_id`, `device_model`, `os_version`, `ipa_code`). El servidor
responde `401` con `{"status":"invalid","message":"Invalid license key..."}` a
una llave que no tiene, y el cliente exige dos cosas para darla por buena:
`statusCode == 200` y que el campo `status` de la respuesta sea `"valid"`. Se
fuerzan las dos en los dos sitios que verifican:

- `KeyAuthService.verifyKey(_:)` (botón Login):
  - `0x100204E70`: `b.eq` (HTTP 200) → `b 0x100204ED4`.
  - `0x100204F70`: `tbnz w0` (status == "valid") → `b 0x100204FD0`.
- `KeyAuthService.checkLicenseExpiryAndStatus()` (revisión periódica):
  - `0x100211F34`: `b.eq` (HTTP 200) → `b 0x100211F88`.
  - `0x100212014`: `tbnz w0` (status == "valid") → `b 0x100212064`.

Así la app sigue por su camino bueno aunque el servidor conteste inválido:
guarda la llave en el Keychain (`Q8iOSAccess`/`licenseKey`) y en UserDefaults
(`q8.license_key`), pone `isAuthenticated = true`, muestra «License Verified!
Access Granted» y calcula el hash que usa `validateRuntimeIntegrity()`. Como
la respuesta no trae `expires_at`, la fecha de caducidad queda vacía y
`checkLocalExpiry()` la trata como permanente.

## Kill switch del servidor

`SecurityShield.executeRemoteKill()` borra `q8.license_key`, `q8.expires_at` y
`q8.auth_mode` y marca `q8.kill_switch_active` cuando `/api/v1/settings` trae
`kill_switch`. Se reemplaza su primera instrucción por `ret` (`0x1000F323C`)
para que el servidor no pueda borrar el estado.

`SecurityShield.verifyIntegrity()` sólo comprueba que el bundle id sea
`com.apple.mobile.MobileHouseArrest` o `com.qingtang.3105` (el IPA lo es).

## Cómo comprobarlo en el IPA parcheado

- `Payload/3105.app/3105` en `0x100204E70`, `0x100204F70`, `0x100211F34`,
  `0x100212014` y `0x1000F323C` tiene que tener `0x14000019`, `0x14000018`,
  `0x14000015`, `0x14000014` y `0xD65F03C0`.
- `unzip -t` del IPA sin errores.
