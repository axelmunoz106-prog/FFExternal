#!/usr/bin/env bash
# Arranca el proxy de Free Fire dentro de un GitHub Codespace y lo publica
# como TCP publico con ngrok (Happ necesita un proxy TCP, no un HTTPS).
#
#   NGROK_TOKEN=xxxx bash proxy/codespace.sh
set -e

PORT="${PORT:-8000}"
[ -f .env.proxy ] && . ./.env.proxy

echo "== instalando mitmproxy =="
python3 -m pip install --quiet --upgrade mitmproxy || sudo python3 -m pip install --quiet mitmproxy

echo "== arrancando mitmdump =="
pkill -f mitmdump 2>/dev/null || true
nohup python3 -m mitmproxy.tools.main mitmdump \
  --listen-host 0.0.0.0 --listen-port "$PORT" \
  --set proxyauth="${PROXY_USER:-ffproxy}:${PROXY_PASS:-cambia-esto}" \
  --set block_global=false \
  --scripts proxy/addon.py > /tmp/mitm.log 2>&1 &
sleep 4
head -5 /tmp/mitm.log || true

echo "== instalando ngrok =="
if [ ! -x /tmp/ngrok ]; then
  curl -sS -o /tmp/ngrok.tgz https://bin.equinox.io/c/bNyj1mQVY4c/ngrok-v3-stable-linux-amd64.tgz
  tar -xzf /tmp/ngrok.tgz -C /tmp
fi

if [ -n "$NGROK_TOKEN" ]; then
  /tmp/ngrok config add-authtoken "$NGROK_TOKEN"
else
  echo "Falta NGROK_TOKEN: saca el authtoken gratis en https://dashboard.ngrok.com/get-started/your-authtoken"
  exit 1
fi

echo "== tunel TCP =="
/tmp/ngrok tcp "$PORT" --log=stdout
