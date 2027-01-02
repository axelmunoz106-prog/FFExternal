#!/usr/bin/env bash
# Arranca el proxy de Free Fire dentro de un GitHub Codespace y lo publica
# como TCP publico con ngrok (Happ necesita un proxy TCP, no un HTTPS).
#
#   bash proxy/codespace.sh
#
# Si no se le pasan NGROK_TOKEN / PROXY_USER / PROXY_PASS los pregunta.
set -e

PORT="${PORT:-8000}"
PROXY_USER="${PROXY_USER:-ffproxy}"
PROXY_PASS="${PROXY_PASS:-1}"

if [ -z "$NGROK_TOKEN" ]; then
  printf "Pega el authtoken de ngrok y pulsa Enter: "
  read -r NGROK_TOKEN
fi
NGROK_TOKEN="$(printf '%s' "$NGROK_TOKEN" | tr -d '[:space:]')"

echo "== instalando mitmproxy =="
python3 -m pip install --quiet --upgrade mitmproxy || sudo python3 -m pip install --quiet mitmproxy

echo "== arrancando mitmdump =="
pkill -f mitmdump 2>/dev/null || true
nohup python3 -m mitmproxy.tools.main mitmdump \
  --listen-host 0.0.0.0 --listen-port "$PORT" \
  --set proxyauth="${PROXY_USER}:${PROXY_PASS}" \
  --set block_global=false \
  --scripts proxy/addon.py > /tmp/mitm.log 2>&1 &
sleep 4
head -5 /tmp/mitm.log || true

echo "== instalando ngrok =="
if [ ! -x /tmp/ngrok ]; then
  curl -sS -o /tmp/ngrok.tgz https://bin.equinox.io/c/bNyj1mQVY4c/ngrok-v3-stable-linux-amd64.tgz
  tar -xzf /tmp/ngrok.tgz -C /tmp
fi

/tmp/ngrok config add-authtoken "$NGROK_TOKEN" >/dev/null
echo "usuario: $PROXY_USER   clave: $PROXY_PASS"
echo "== abriendo tunel TCP (deja esta terminal abierta) =="
/tmp/ngrok tcp "$PORT" --log=stdout
