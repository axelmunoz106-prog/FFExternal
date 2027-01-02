# Nuestro proxy de Free Fire con Happ

Está montado y funcionando en GitHub Actions (gratis, sin tarjeta ni VPS).
Dominio fijo del túnel: `chess-unnatural-unruly.ngrok-free.dev`.

Piezas:

1. `proxy/addon.py` — mitmproxy que entrega al juego el hotupdate parcheado
   (`versioninfo`, `fileinfo`, `codepatch/assembly-csharp-patch`), bajado de la
   copia de ROMEOFFHX (`185.87.255.208`) y cacheado; el resto pasa tal cual.
2. `proxy/xray-server.json` + `proxy/happ-template.json` — Xray: el iPhone
   entra por VLESS + WebSocket + TLS a ngrok y Xray pasa el tráfico a mitmproxy.
3. `proxy/ca/` y `proxy/ca.mobileconfig` — CA propia fija (no cambia entre
   ejecuciones), para instalar una sola vez en el iPhone.
4. `.github/workflows/proxy.yml` — levanta todo, comprueba la cadena completa
   (cliente Xray → ngrok → Xray → mitmproxy → CDN de Free Fire) y anota el
   resultado en `proxy/.status`. Se relanza solo cada 5 horas.

## 1. Instalar el certificado (una sola vez)

En Safari:

    https://cdn.jsdelivr.net/gh/axelmunoz106-prog/FFExternal@main/proxy/ca.mobileconfig

Ajustes → **Perfil descargado** → Instalar.
Después: Ajustes → General → Información → **Ajustes de confianza de
certificados** → activa **FF Proxy CA**.

## 2. Cargar la configuración en Happ

Archivo con el dominio ya puesto: `catalog/ffproxy/FF-PROXY.json`.

    https://raw.githubusercontent.com/axelmunoz106-prog/FFExternal/main/catalog/ffproxy/FF-PROXY.json

En Happ: **+** → pegar/importar la configuración (JSON) → conectar la VPN.

## 3. Jugar

Con Happ conectado, abre Free Fire. Solo la descarga del hotupdate va por el
túnel (VLESS); todo lo demás sale directo a internet, así que no gasta datos.

## Si deja de conectar

El túnel vive en Actions: el workflow `proxy` se relanza solo cada 5 horas
(cancela el anterior) y el dominio no cambia. Si el juego no conecta, abre
Actions → **proxy** → **Run workflow** y espera 3 minutos.

Estado de la última ejecución: `proxy/.status` (`e2e=HTTP 200` = todo bien).
