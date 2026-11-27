#!/usr/bin/env bash
set -euo pipefail

echo "=== [1/6] Setting up 1GB Swap ==="
if [ ! -f /swapfile ]; then
  fallocate -l 1G /swapfile
  chmod 600 /swapfile
  mkswap /swapfile
  swapon /swapfile
fi
if ! grep -q '^/swapfile ' /etc/fstab; then
  echo '/swapfile none swap sw 0 0' >> /etc/fstab
fi
free -h

echo "=== [2/6] Enabling BBR ==="
cat <<'EOF' > /etc/sysctl.d/99-bbr.conf
net.core.default_qdisc=fq
net.ipv4.tcp_congestion_control=bbr
EOF
sysctl --system | grep -E 'default_qdisc|tcp_congestion_control' || true

echo "=== [3/6] Installing vnstat, jq, curl, cron, openssl ==="
apt-get update -qq
DEBIAN_FRONTEND=noninteractive apt-get install -y -qq vnstat jq curl cron openssl

PRIMARY_IFACE=$(ip -o -4 route show to default | awk '{print $5}' | head -n1)
echo "Detected primary interface: $PRIMARY_IFACE"
sed -i "s/^Interface .*/Interface \"$PRIMARY_IFACE\"/" /etc/vnstat.conf || true
systemctl enable --now vnstat
vnstat --add -i "$PRIMARY_IFACE" >/dev/null 2>&1 || true
systemctl restart vnstat
systemctl enable --now cron

echo "=== [4/6] Deploying /etc/traffic-guard ==="
mkdir -p /etc/traffic-guard
touch /var/log/traffic-guard.log
chmod 644 /var/log/traffic-guard.log

cat <<EOF > /etc/traffic-guard/config.env
LIMIT_GIB=175
WARN_GIB=150
IFACE=${PRIMARY_IFACE}
LOCK_FILE=/etc/traffic-guard/TRIPPED.lock
LOG_FILE=/var/log/traffic-guard.log
PROXY_SERVICE=sing-box
EOF

cat <<'EOF' > /etc/traffic-guard/check_quota.sh
#!/usr/bin/env bash
set -euo pipefail

source /etc/traffic-guard/config.env

CUR_YEAR=$(date +%Y)
CUR_MONTH_NUM=$(date +%-m)
CUR_YM=$(date +%Y-%m)
NOW=$(date -Iseconds)

TX_BYTES=$(vnstat -i "$IFACE" --json m 2>/dev/null | jq -r --argjson y "$CUR_YEAR" --argjson m "$CUR_MONTH_NUM" '
  (.interfaces[0].traffic.month // [])[]
  | select(.date.year == $y and .date.month == $m)
  | .tx // 0
' | head -n1 || echo 0)

if [ -z "${TX_BYTES:-}" ] || [ "$TX_BYTES" = "null" ]; then
  TX_BYTES=0
fi

TX_GIB=$(awk -v b="$TX_BYTES" 'BEGIN { printf "%.4f", b / (1024*1024*1024) }')
IS_TRIPPED=$(awk -v g="$TX_GIB" -v lim="$LIMIT_GIB" 'BEGIN { print (g >= lim) ? 1 : 0 }')
IS_WARN=$(awk -v g="$TX_GIB" -v warn="$WARN_GIB" 'BEGIN { print (g >= warn) ? 1 : 0 }')

if [ "$IS_TRIPPED" -eq 1 ]; then
  cat <<LOCK > "$LOCK_FILE"
MONTH=${CUR_YM}
TRIGGERED_AT=${NOW}
TX_GIB=${TX_GIB}
LIMIT_GIB=${LIMIT_GIB}
LOCK
  echo "${NOW} | tx=${TX_GIB} GiB | STATUS=TRIPPED (>= ${LIMIT_GIB} GiB) -> shutting down" >> "$LOG_FILE"
  systemctl stop "$PROXY_SERVICE" 2>/dev/null || true
  pkill -f "$PROXY_SERVICE" 2>/dev/null || true
  sync
  /sbin/shutdown -h now
elif [ "$IS_WARN" -eq 1 ]; then
  echo "${NOW} | tx=${TX_GIB} GiB | STATUS=WARN (>= ${WARN_GIB} GiB)" >> "$LOG_FILE"
else
  echo "${NOW} | tx=${TX_GIB} GiB | STATUS=OK" >> "$LOG_FILE"
fi
EOF
chmod +x /etc/traffic-guard/check_quota.sh

cat <<'EOF' > /etc/traffic-guard/boot_guard.sh
#!/usr/bin/env bash
set -euo pipefail

source /etc/traffic-guard/config.env

NOW=$(date -Iseconds)
CUR_YM=$(date +%Y-%m)

if [ -f "$LOCK_FILE" ]; then
  LOCK_MONTH=$(grep '^MONTH=' "$LOCK_FILE" | cut -d= -f2 || true)
  if [ "$LOCK_MONTH" = "$CUR_YM" ]; then
    echo "${NOW} | BOOT_GUARD=BLOCKED (lock month ${LOCK_MONTH} == current ${CUR_YM}) -> shutting down" >> "$LOG_FILE"
    systemctl stop "$PROXY_SERVICE" 2>/dev/null || true
    systemctl disable "$PROXY_SERVICE" 2>/dev/null || true
    sync
    /sbin/shutdown -h now
  else
    echo "${NOW} | BOOT_GUARD=RESET (new month ${CUR_YM}, old lock ${LOCK_MONTH}) -> unlocking" >> "$LOG_FILE"
    rm -f "$LOCK_FILE"
    systemctl enable --now "$PROXY_SERVICE" 2>/dev/null || true
  fi
fi
EOF
chmod +x /etc/traffic-guard/boot_guard.sh

cat <<'EOF' > /etc/systemd/system/traffic-guard-boot.service
[Unit]
Description=Traffic Guard Boot Check (Prevent accidental restart after quota trip)
After=network-online.target
Before=sing-box.service

[Service]
Type=oneshot
ExecStart=/etc/traffic-guard/boot_guard.sh
RemainAfterExit=yes

[Install]
WantedBy=multi-user.target
EOF

systemctl daemon-reload
systemctl enable traffic-guard-boot.service

cat <<'EOF' > /etc/cron.d/traffic-guard
SHELL=/bin/bash
PATH=/usr/local/sbin:/usr/local/bin:/sbin:/bin:/usr/sbin:/usr/bin
*/5 * * * * root /etc/traffic-guard/check_quota.sh
EOF
chmod 644 /etc/cron.d/traffic-guard

echo "=== [5/6] Installing sing-box (VLESS+Reality 443 & Shadowsocks-2022 8443) ==="
mkdir -p /etc/apt/keyrings
curl -fsSL https://sing-box.app/gpg.key -o /etc/apt/keyrings/sagernet.asc
chmod a+r /etc/apt/keyrings/sagernet.asc
echo "deb [signed-by=/etc/apt/keyrings/sagernet.asc] https://deb.sagernet.org/ * *" > /etc/apt/sources.list.d/sagernet.list
apt-get update -qq
DEBIAN_FRONTEND=noninteractive apt-get install -y -qq sing-box

UUID=$(sing-box generate uuid)
KEYPAIR=$(sing-box generate reality-keypair)
PRIV_KEY=$(echo "$KEYPAIR" | awk '/PrivateKey:/ {print $2}')
PUB_KEY=$(echo "$KEYPAIR" | awk '/PublicKey:/ {print $2}')
SHORT_ID=$(openssl rand -hex 8)
SNI="www.apple.com"
VLESS_PORT=443
SS_PORT=8443
SS_PASS=$(sing-box generate rand --base64 16)

cat <<EOF > /etc/sing-box/config.json
{
  "log": {
    "level": "warn",
    "timestamp": true
  },
  "inbounds": [
    {
      "type": "vless",
      "tag": "vless-in",
      "listen": "::",
      "listen_port": ${VLESS_PORT},
      "users": [
        {
          "uuid": "${UUID}",
          "flow": "xtls-rprx-vision"
        }
      ],
      "tls": {
        "enabled": true,
        "server_name": "${SNI}",
        "reality": {
          "enabled": true,
          "handshake": {
            "server": "${SNI}",
            "server_port": 443
          },
          "private_key": "${PRIV_KEY}",
          "short_id": [
            "${SHORT_ID}"
          ]
        }
      }
    },
    {
      "type": "shadowsocks",
      "tag": "ss-in",
      "listen": "::",
      "listen_port": ${SS_PORT},
      "method": "2022-blake3-aes-128-gcm",
      "password": "${SS_PASS}"
    }
  ],
  "outbounds": [
    {
      "type": "direct",
      "tag": "direct"
    }
  ]
}
EOF

sing-box check -c /etc/sing-box/config.json
systemctl enable --now sing-box
systemctl restart sing-box

echo "=== [6/6] Running initial traffic-guard check ==="
/etc/traffic-guard/check_quota.sh
tail -n 5 /var/log/traffic-guard.log

echo "=== DEPLOYMENT_INFO_START ==="
echo "UUID=${UUID}"
echo "PUB_KEY=${PUB_KEY}"
echo "SHORT_ID=${SHORT_ID}"
echo "SNI=${SNI}"
echo "VLESS_PORT=${VLESS_PORT}"
echo "SS_PORT=${SS_PORT}"
echo "SS_METHOD=2022-blake3-aes-128-gcm"
echo "SS_PASS=${SS_PASS}"
echo "IFACE=${PRIMARY_IFACE}"
echo "SING_BOX_STATUS=$(systemctl is-active sing-box)"
echo "VNSTAT_STATUS=$(systemctl is-active vnstat)"
echo "BOOT_GUARD_ENABLED=$(systemctl is-enabled traffic-guard-boot.service)"
echo "=== DEPLOYMENT_INFO_END ==="
