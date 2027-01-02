# Proxy propio de Free Fire (nuestra versión de ROMEFFHX)

Servicio para desplegar en Koyeb: un mitmproxy con `addon.py` que entrega al
juego el parche del menú (bajado de 185.87.255.208 y cacheado al vuelo) y el
perfil `.mobileconfig` con nuestra CA.

## Desplegar en Koyeb

1. Koyeb → **Create Service** → **GitHub** → repositorio `FFExternal`.
2. Build: **Dockerfile**, ruta `proxy/Dockerfile`, *work directory* `proxy`.
3. Puerto: `8000` (Docker). Instancia: **Free / Starter**.
4. En *Environment variables* cambia `PROXY_USER` y `PROXY_PASS` (las
   credenciales que irán en Happ). Koyeb asigna la variable `PORT`.
5. Al crear, activa el **TCP proxy** del puerto 8000: te da un host tipo
   `xxx.koyeb.app` y un puerto público. Esos dos datos van en Happ.
6. Abre `http://<host>:<puerto>/ca` en Safari: instala el perfil y activa
   *Ajustes → General → Información → Ajustes de confianza de certificados*
   para `mitmproxy`.

## Túnel por GitHub Actions

El workflow `.github/workflows/proxy.yml` levanta mitmproxy + ngrok (secreto
`NGROK_TOKEN`) y escribe la dirección del túnel en `proxy/.tunnel`.

## Probar

```sh
curl -x http://USUARIO:CLAVE@HOST:PUERTO \
  https://dl-core.cdn.freefiremobile.com/live/ABHotUpdates/ios/1.135.11/versioninfo
```

Debe contestar `200` con `1.135.11`. El `fileinfo` y el `codepatch` salen de la
caché de `addon.py`.
