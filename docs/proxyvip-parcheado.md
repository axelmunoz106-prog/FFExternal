# PROXY VIP VN (`proxyvip.click`)

Proxy de Free Fire para Happ: un **mitmproxy 10.0.0** en `103.69.96.215:2005`
que desvía el tráfico de `freefiremobile.com` y compañía y le aplica los menús
de aim (MENU FLUORITE, MENU MIZZE V1/V2, MENU PROXY VIP VN). La web
`proxyvip.click` (Flask + MongoDB detrás de Cloudflare, nginx en
`103.69.96.215:443`) vende las keys y sirve la configuración.

En este repo quedan la configuración y el certificado públicos:

- `catalog/proxyvip/PROXY-VIP-VN.json`: la configuración de Happ que da
  `GET /api/client/happ-sub` (con `User-Agent: Happ/1.0`; sin ese UA responde
  403 «Only Happ client is allowed.»).
- `catalog/proxyvip/mitmproxy-ca-cert.pem`: el certificado CA que cifra el
  tráfico (`GET /api/mitm-cert/download`, sha256
  `80ba7679205301c1fe402ca8015b351f7e6377dbc89e71089c485221789bcbf5`).
- `tools/crack/proxyvip_activate.py`: estado de la IP, pedir el link de key
  gratis y activar una key en la IP actual.

## El candado (lo que importa)

No está en la app ni en el perfil: está en el servidor. El addon de mitmproxy
mira la IP desde la que entra la conexión y, si esa IP no está activada con una
key, contesta **403** con la página «IP chưa được cấp phép» («tu IP no está
autorizada») a todo lo que no sea el propio dominio:

- Sólo deja pasar `Host: proxyvip.click` y subdominios (`*.proxyvip.click`).
  Probado: `core-ak.freefiremobile.com`, `version.ggwhitehawk.com`,
  `dl.ak.freefiremobile.com`, `garena.com`, `example.com`, `google.com`,
  `www.google.com`... todos 403. `example.com.proxyvip.click` sí pasa.
- **HTTP en claro no está filtrado** (`curl -x ... http://example.com/` → 200),
  pero Free Fire y los menús van por HTTPS con CONNECT.
- El CONNECT siempre contesta `200 Connection established`; el 403 sale después,
  ya dentro del TLS, y el addon contesta él mismo `https://*/whoami`
  (`{"ip": "…", "via_proxy": true}`) aunque la IP esté bloqueada.
- El filtro usa el mismo `Host` con el que mitmproxy decide el destino: probé
  CONNECT a un host con SNI y Host de otro, Host con IP, con puerto, sin Host,
  `X-Forwarded-For`, `X-Real-IP`, `X-Client-IP`, `CF-Connecting-IP`,
  `True-Client-IP`, `X-Key`, `X-License-Key`, cambios de credenciales del proxy
  y puertos 80/8443; siempre gana el Host y siempre 403 si no es `proxyvip.click`.
- Las credenciales del proxy son fijas para todos (`happ` /
  `AHW4K2-ZoQdS_OoJZTJbhYwJhZe2nXjv`); con otra contraseña o sin auth contesta
  407.

## Cómo se activa

`POST https://proxyvip.click/submit` con JSON `{"ip": "...", "key": "..."}`.
La key (formato `AAAA-BBBBB-CCCC`) la vende el admin; las gratuitas duran
1 hora y al activarlas se sincroniza la IP (el panel de la web muestra el menú
de aim y el aviso «Key đã được kích hoạt»). Con la key activa, la IP entra en
la lista del addon y deja de ver el 403.

## Keys gratis (1 hora)

`https://serveripa.proxyvip.click/getkey` (otro Express del mismo dueño) da
keys gratis de 1 hora: `ipa` (PROXY IPA), `fluorite` (FLUORITE) y `moroco`
(MOROCO IOS). Su API es `POST /api/getkey` con `{"keyType": "ipa"|"fluorite"|"moroco"}`
y devuelve un enlace `https://layma.net/…`; `/api/getkey/stats` dice la cuota
(2 keys por IP y día, 3000 al día; el servidor guarda el link pendiente y lo
reutiliza).

El problema: la key aparece **detrás de layma.net**, un acortador vietnamita con
anuncios y captcha. Ese dominio sólo se abre desde Vietnam (desde Chile/USA
Cloudflare devuelve *Sorry, you have been blocked*; lo pude leer a través de
proxies SOCKS vietnamitas). El destino del enlace es `geodip.com.co` (el
anuncio) y el `redirectUrl` con el token del claim lo entrega
`https://api.layma.net/api/traffic/checkcode` tras pasar la misión y el captcha.
Así que, fuera de Vietnam, la parte de reclamar la key hay que hacerla con una
IP vietnamita (o con un proxy de Vietnam).

## Lo que no funcionó (para que no se repita)

- Login del admin `POST /login` (JSON `username`, `password`, `device_id`):
  probados ~110 usuarios/contraseñas comunes; tras varios fallos responde
  `429 Quá nhiều lần đăng nhập sai` (bloqueo temporal por IP). Sin inyección:
  los campos tienen que ser texto (con diccionario, `/submit` contesta 400 y
  los endpoints de cliente 500).
- `GET /api/keys` y `/admin`: 401/302 sin sesión. Cookie de sesión Flask
  forjada con 50 secretos típicos × payloads × 2 formatos de timestamp: 432
  respuestas 401 seguidas.
- `GET /api/check?key=…`: siempre `401 {"message":"Invalid key"}` (también con
  el formato `AAAA-BBBBB-CCCC`, IP o lista).
- Sin MongoDB/Redis expuestos: en `103.69.96.215` sólo están abiertos 22, 80,
  443 y 2005. `proxyvip.click/aim-ports` y `/api/aim-ports` vacíos.
- El addon deja pasar los subdominios `vip2.proxyvip.click`,
  `vip3.proxyvip.click` y `serveripa.proxyvip.click` sin key, pero son la web
  de activación y las herramientas INNOVA/getkey, no el proxy.

## Uso

```sh
python3 tools/crack/proxyvip_activate.py status      # IP, si el proxy deja pasar y cuota
python3 tools/crack/proxyvip_activate.py key ipa     # link layma para la key de 1 hora
python3 tools/crack/proxyvip_activate.py activate AAAA-BBBBB-CCCC
python3 tools/crack/proxyvip_activate.py probe       # prueba HTTPS a Free Fire por el proxy
```

En el iPhone, con Happ: importar `catalog/proxyvip/PROXY-VIP-VN.json` (o añadir
la suscripción `https://proxyvip.click/api/client/happ-sub` desde Happ),
instalar `catalog/proxyvip/mitmproxy-ca-cert.pem` como perfil y activar
*Ajustes → General → Información → Ajustes de confianza de certificados* para
`mitmproxy`, activar la key y conectar. La configuración sólo manda por el
proxy el juego y sus dominios (y bloquea los de analítica); el resto va directo.
