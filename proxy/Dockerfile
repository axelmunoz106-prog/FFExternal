FROM mitmproxy/mitmproxy:11

COPY addon.py /addon.py

ENV PROXY_USER=ffproxy
ENV PROXY_PASS=cambia-esto

EXPOSE 8000

CMD sh -c "exec mitmdump --listen-host 0.0.0.0 --listen-port ${PORT:-8000} \
  --set proxyauth=${PROXY_USER}:${PROXY_PASS} \
  --set block_global=false \
  --scripts /addon.py"
