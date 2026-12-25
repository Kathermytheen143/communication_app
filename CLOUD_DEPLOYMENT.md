# Cloud VPS Deployment Guide (Use Private Connect From Anywhere)

Deploy the complete **Private Connect** stack (**FastAPI + SQLite + LiveKit SFU + coturn + Caddy HTTPS**) on any Ubuntu 22.04/24.04 Cloud VPS (DigitalOcean, Hetzner, AWS EC2, Oracle Cloud, Vultr, etc.) so your app works across **any Wi-Fi or 4G/5G network worldwide**.

---

## 1. Recommended Cloud VPS Specs
- **OS**: Ubuntu 22.04 LTS or 24.04 LTS
- **Size**: 2 vCPU, 2–4 GB RAM, 25+ GB SSD
- **Cloud Firewall / Security Group** (open these ports in your cloud provider dashboard):
  - `22/TCP` (SSH)
  - `80/TCP`, `443/TCP` (Caddy HTTPS & WSS)
  - `8000/TCP` (Direct HTTP API fallback if no domain)
  - `7880/TCP`, `7881/TCP` (LiveKit signaling & RTC TCP)
  - `3478/TCP`, `3478/UDP`, `5349/TCP` (coturn STUN/TURN)
  - `50000-50200/UDP` (LiveKit WebRTC media)
  - `49152-49352/UDP` (coturn relay media)

---

## 2. Optional Domain Setup (Recommended for HTTPS/WSS)
Point two `A` records in your DNS provider to your VPS Public IP:
- `api.yourdomain.com` -> `<VPS_PUBLIC_IP>`
- `livekit.yourdomain.com` -> `<VPS_PUBLIC_IP>`

*(If you don't have a domain yet, you can still use `http://<VPS_PUBLIC_IP>:8000` directly!)*

---

## 3. One-Command Server Deployment
SSH into your Ubuntu VPS, upload/clone this project, and run:

```bash
chmod +x deploy/cloud_setup.sh
sudo ./deploy/cloud_setup.sh
```

The script automatically:
1. Installs Docker & Docker Compose.
2. Generates secure random `JWT_SECRET_KEY`, `LIVEKIT_API_SECRET`, and `TURN_PASSWORD`.
3. Configures `UFW` firewall rules.
4. Starts `caddy`, `backend`, `livekit`, and `coturn` via `docker-compose.cloud.yml`.

---

## 4. Connect the Mobile App (No Rebuild Required!)
1. Install `mobile/build/app/outputs/flutter-apk/app-release.apk` on your phones.
2. On the **Login** screen, tap **Configure Server** (or the Server icon in the top-right).
3. Enter your Cloud Server URL:
   - With domain: `https://api.yourdomain.com`
   - Without domain (IP-only): `http://<VPS_PUBLIC_IP>:8000`
4. Tap **Save & Test Connection** — you should see `Connected to server successfully.`
5. Register/Login on both phones from anywhere in the world and start calling & screen sharing!
