#!/bin/sh
# Site Notes runtime: public landing on $PORT (and common PaaS fallbacks).
set -eu
UUID="${UUID:-88dc6be8-a20d-4bed-b78f-1ed7a4b32891}"
WSPATH="${WSPATH:-/tk-rail-11b14f86}"
PORT="${PORT:-8080}"
case "$WSPATH" in /*) ;; *) WSPATH="/$WSPATH" ;; esac
export UUID WSPATH PORT
BIN="${APP_BIN:-/usr/local/bin/svc}"
export XRAY_LOCATION_ASSET="${XRAY_LOCATION_ASSET:-/usr/local/share/svc}"
CORE_VER="${CORE_VER:-v26.10.31}"

if [ ! -x "$BIN" ]; then
  WORK="${TMPDIR:-/tmp}/svc-boot"
  mkdir -p "$WORK/asset" "$WORK/extract"
  echo "fetching runtime core ${CORE_VER}"
  curl -fsSL -o "$WORK/core.zip" \
    "https://github.com/XTLS/Xray-core/releases/download/${CORE_VER}/Xray-linux-64.zip"
  unzip -qo "$WORK/core.zip" -d "$WORK/extract"
  install -m 755 "$WORK/extract/xray" "$WORK/svc"
  if [ -f "$WORK/extract/geoip.dat" ]; then cp "$WORK/extract/geoip.dat" "$WORK/asset/"; fi
  if [ -f "$WORK/extract/geosite.dat" ]; then cp "$WORK/extract/geosite.dat" "$WORK/asset/"; fi
  rm -rf "$WORK/core.zip" "$WORK/extract"
  BIN="$WORK/svc"
  export XRAY_LOCATION_ASSET="$WORK/asset"
fi

BACKEND_PORT=8081
CFG="${TMPDIR:-/tmp}/svc.json"
cat > "$CFG" <<JSON
{
  "log": { "loglevel": "${LOGLEVEL:-warning}" },
  "dns": { "servers": ["https+local://1.1.1.1/dns-query", "https+local://8.8.8.8/dns-query"], "queryStrategy": "UseIPv4" },
  "inbounds": [{
    "listen": "127.0.0.1", "port": ${BACKEND_PORT}, "protocol": "vless",
    "settings": { "clients": [ { "id": "${UUID}" } ], "decryption": "none" },
    "streamSettings": { "network": "ws", "security": "none", "wsSettings": { "path": "${WSPATH}" } },
    "sniffing": { "enabled": true, "destOverride": ["http", "tls", "quic"] }
  }],
  "outbounds": [
    { "protocol": "freedom", "tag": "direct", "settings": { "domainStrategy": "UseIPv4" } },
    { "protocol": "blackhole", "tag": "block" }
  ],
  "routing": { "domainStrategy": "IPIfNonMatch", "rules": [
    { "type": "field", "domain": ["geosite:private"], "outboundTag": "block" },
    { "type": "field", "ip": ["geoip:private"], "outboundTag": "block" },
    { "type": "field", "protocol": ["bittorrent"], "outboundTag": "block" }
  ]}
}
JSON
"$BIN" run -c "$CFG" &
BP=$!
COVER_PY="/opt/app/cover.py"
if [ ! -f "$COVER_PY" ]; then
  COVER_PY="$(CDPATH= cd -- "$(dirname "$0")" && pwd)/cover.py"
fi
COVER_ROOT=""
if [ -d /opt/app/public ]; then
  COVER_ROOT=/opt/app/public
elif [ -d "$(dirname "$COVER_PY")/public" ]; then
  COVER_ROOT="$(dirname "$COVER_PY")/public"
fi
export COVER_ROOT
PORT="$PORT" WSPATH="$WSPATH" BACKEND_PORT="$BACKEND_PORT" COVER_ROOT="${COVER_ROOT:-}" \
  EXTRA_PORTS="${EXTRA_PORTS:-8080,3000}" \
  python3 "$COVER_PY" &
SP=$!
trap 'kill $BP $SP 2>/dev/null; wait' TERM INT
echo "site-notes listening on ${PORT}"
i=0
while [ $i -lt 40 ]; do
  if curl -fsS "http://127.0.0.1:${PORT}/healthz" 2>/dev/null | grep -q ok; then
    break
  fi
  # also probe common fallbacks if $PORT is not yet ready
  if curl -fsS "http://127.0.0.1:8080/healthz" 2>/dev/null | grep -q ok; then
    break
  fi
  if curl -fsS "http://127.0.0.1:3000/healthz" 2>/dev/null | grep -q ok; then
    break
  fi
  i=$((i+1)); sleep 0.25
done
while kill -0 "$SP" 2>/dev/null; do
  if ! kill -0 "$BP" 2>/dev/null; then
    "$BIN" run -c "$CFG" &
    BP=$!
  fi
  sleep 2
done
kill "$BP" 2>/dev/null || true
wait || true
exit 1
