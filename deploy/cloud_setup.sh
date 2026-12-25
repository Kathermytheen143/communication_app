#!/usr/bin/env bash
set -euo pipefail

echo "=================================================="
echo "  Private Connect - Cloud VPS Setup (Ubuntu)"
echo "=================================================="

# 1. Install Docker & Docker Compose plugin if missing
if ! command -v docker >/dev/null 2>&1; then
  echo "[INFO] Installing Docker..."
  curl -fsSL https://get.docker.com | sh
  systemctl enable --now docker
fi

# 2. Detect public IPv4
PUBLIC_IP=$(curl -4 -s https://ifconfig.me || curl -4 -s https://api.ipify.org || echo "")
if [ -z "$PUBLIC_IP" ]; then
  read -rp "Enter your VPS Public IPv4 address: " PUBLIC_IP
fi
echo "[INFO] Detected Public IP: $PUBLIC_IP"

read -rp "Enter your API domain (e.g. api.yourdomain.com, or press Enter for IP-only): " API_DOMAIN
read -rp "Enter your LiveKit domain (e.g. livekit.yourdomain.com, or press Enter for IP-only): " LIVEKIT_DOMAIN

# 3. Generate strong secrets if .env does not exist
if [ ! -f ".env" ]; then
  JWT_SECRET=$(openssl rand -hex 32)
  LK_SECRET=$(openssl rand -hex 24)
  TURN_PASS=$(openssl rand -hex 16)

  if [ -n "$API_DOMAIN" ] && [ -n "$LIVEKIT_DOMAIN" ]; then
    LK_PUBLIC_URL="wss://${LIVEKIT_DOMAIN}"
    TURN_HOST="${API_DOMAIN}"
  else
    API_DOMAIN=":80"
    LIVEKIT_DOMAIN=":7880"
    LK_PUBLIC_URL="ws://${PUBLIC_IP}:7880"
    TURN_HOST="${PUBLIC_IP}"
  fi

  cat > .env <<EOF
APP_NAME=Private Connect
APP_ENV=production
DEBUG=false
BACKEND_PORT=8000
PUBLIC_IP=${PUBLIC_IP}

API_DOMAIN=${API_DOMAIN}
LIVEKIT_DOMAIN=${LIVEKIT_DOMAIN}

JWT_SECRET_KEY=${JWT_SECRET}
JWT_ALGORITHM=HS256
ACCESS_TOKEN_EXPIRE_MINUTES=10080
CORS_ORIGINS=*

LIVEKIT_API_KEY=pc_livekit_key
LIVEKIT_API_SECRET=${LK_SECRET}
LIVEKIT_PUBLIC_URL=${LK_PUBLIC_URL}

TURN_REALM=${TURN_HOST}
TURN_USERNAME=privateconnect
TURN_PASSWORD=${TURN_PASS}
TURN_URL=turn:${PUBLIC_IP}:3478?transport=udp
TURNS_URL=turn:${PUBLIC_IP}:3478?transport=tcp
EOF

  # Sync LiveKit key/secret and port range in infra/livekit/livekit.yaml
  cat > infra/livekit/livekit.yaml <<EOF
port: 7880
bind_addresses:
  - "0.0.0.0"

rtc:
  tcp_port: 7881
  port_range_start: 50000
  port_range_end: 50200
  use_external_ip: true

keys:
  pc_livekit_key: ${LK_SECRET}

logging:
  level: info
  pion_level: warn

room:
  auto_create: true
  empty_timeout: 300
  max_participants: 16
EOF
  echo "[INFO] Generated .env and infra/livekit/livekit.yaml with fresh secrets."
fi

# 4. Open required firewall ports if UFW is active
if command -v ufw >/dev/null 2>&1; then
  echo "[INFO] Configuring UFW firewall rules..."
  ufw allow 22/tcp
  ufw allow 80/tcp
  ufw allow 443/tcp
  ufw allow 8000/tcp
  ufw allow 7880/tcp
  ufw allow 7881/tcp
  ufw allow 3478/tcp
  ufw allow 3478/udp
  ufw allow 5349/tcp
  ufw allow 50000:50200/udp
  ufw allow 49152:49352/udp
fi

# 5. Start the Cloud Stack
echo "[INFO] Building and starting Private Connect Cloud stack..."
docker compose -f docker-compose.cloud.yml up -d --build

echo ""
echo "=================================================="
echo "  Private Connect Cloud Server is RUNNING!"
echo "=================================================="
if [ "$API_DOMAIN" != ":80" ]; then
  echo "  App Server URL: https://${API_DOMAIN}"
  echo "  LiveKit URL:    wss://${LIVEKIT_DOMAIN}"
else
  echo "  App Server URL: http://${PUBLIC_IP}:8000"
  echo "  LiveKit URL:    ws://${PUBLIC_IP}:7880"
fi
echo "=================================================="
