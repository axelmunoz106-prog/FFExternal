# Q8 GLOBAL SERVERS EXTERNAL parcheado

IPA original: Q8 GLOBAL SERVERS EXTERNAL.ipa (Q8, `3105.app`, versión 2.0 build
8, arm64, Swift). Parche: `tools/crack/patch_q8.py` sobre el IPA original; el
resultado es `q8/Q8-GLOBAL-SERVERS-EXTERNAL-crack.ipa`.

## Licencia

La app (rebrand del motor 3105) valida la llave con su `KeyAuthService` en
Swift contra `https://ipa.gamingtools.fun/api/v1/auth/verify` (POST JSON con
`key` y `device_id`). El servidor responde `401` con
`{"status":"invalid","message":"Invalid license key..."}` a una llave que no
tiene, y el cliente exige dos cosas para darla por buena: `statusCode == 200`
y que el campo `status` de la respuesta sea `"valid"`. Se fuerzan las dos en
los dos sitios que verifican (4 instrucciones):

- `KeyAuthService.verifyKey(_:)` (botón Login):
  - `0x1001625F8`: `cbnz w23` (HTTP 200) → `b 0x1001628F0`.
  - `0x100162938`: `tbz w21` (status == "valid") → `nop`.
- `KeyAuthService.checkLicenseExpiryAndStatus()` (revisión periódica):
  - `0x100167EB8`: `cbnz w23` (HTTP 200) → `b 0x1001681F4`.
  - `0x100168280`: `tbz w21` (status == "valid") → `nop`.

Así la app sigue por su camino bueno aunque el servidor conteste inválido:
guarda la llave en el Keychain (`Q8iOSAccess`/`licenseKey`) y en UserDefaults
(`q8.license_key`), pone `isAuthenticated = true`, muestra «License Verified!
Access Granted» y calcula el hash que usa `validateRuntimeIntegrity()`. Como
la respuesta no trae `expires_at`, la fecha de caducidad queda vacía y
`checkLocalExpiry()` la trata como permanente. No se toca nada más: ajustes,
funciones, motor 3105 y paquetes `.3105` siguen igual.

## Cómo comprobarlo en el IPA parcheado

- `Payload/3105.app/3105` en `0x1001625F8`, `0x100162938`, `0x100167EB8` y
  `0x100168280` tiene que tener `0x140000BE`, `0xD503201F`, `0x140000CF` y
  `0xD503201F`.
- `unzip -t` del IPA sin errores.
