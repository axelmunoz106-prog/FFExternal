# Proxy propio de Free Fire (nuestra versión de ROMEFFHX)

Un mitmproxy con `addon.py` que entrega al juego el parche del menú (bajado de
185.87.255.208 y cacheado al vuelo), detrás de un Xray VLESS+WS+TLS publicado
con el dominio fijo gratuito de ngrok.

Todo corre en `.github/workflows/proxy.yml` (GitHub Actions), sin VPS ni
tarjeta. Guía para el iPhone: `docs/proxy-happ.md`.

## Cómo funciona

- ngrok (`https://chess-unnatural-unruly.ngrok-free.dev`) → Xray servidor
  (`proxy/xray-server.json`, VLESS+WS en `/ffws`, puerto local 8081) →
  mitmproxy (127.0.0.1:8000, usuario `ffproxy` / clave `1`).
- La CA fija está en `proxy/ca/` y el perfil en `proxy/ca.mobileconfig`.
- El workflow publica `proxy/.domain`, `proxy/.status` y la config lista para
  Happ en `catalog/ffproxy/FF-PROXY.json`, y prueba de extremo a extremo con un
  cliente Xray real. Si la prueba falla, el job termina en error para ver el
  log.

## Probar a mano (en una máquina con Xray)

    xray run -c catalog/ffproxy/FF-PROXY.json
    curl --socks5-hostname 127.0.0.1:10808 \
      --cacert proxy/ca/mitmproxy-ca-cert.pem \
      https://dl-core.cdn.freefiremobile.com/live/ABHotUpdates/ios/1.135.11/versioninfo

Debe contestar `200`. El `fileinfo` y el `codepatch` salen de la caché de
`addon.py`.
