# Private Connect – Self-Hosted Real-Time Communication App

**Private Connect** is a production-quality, self-hosted real-time communication mobile application built with **Flutter**, **FastAPI**, **SQLite**, **LiveKit SFU**, and **coturn**. It supports private 8-digit rooms, instant WebSocket chat, multi-user audio/video calling, and **simultaneous mobile screen sharing + live front-camera picture-in-picture**.

---

## 1. Architecture Overview

- **Mobile App (`mobile/`)**: Flutter (Material 3 dark/light theme, Riverpod, GoRouter, Dio, WebSockets, LiveKit Flutter SDK, Secure Storage).
- **Backend (`backend/`)**: Python FastAPI, SQLAlchemy + SQLite, JWT auth (`PyJWT` + `bcrypt`), WebSocket room manager, LiveKit Server SDK token generator, sliding-window rate limiter.
- **Real-Time Media (`infra/`)**: Self-hosted LiveKit SFU (`livekit.yaml`) + `coturn` STUN/TURN/TURNS (`turnserver.conf`) orchestrated via `docker-compose.yml` on your Windows laptop.

---

## 2. Prerequisites on Windows Laptop

1. **Docker Desktop for Windows**: Install from https://www.docker.com/products/docker-desktop/ and ensure WSL2 backend is enabled and running.
2. **Python 3.11+**: For local backend testing/development.
3. **Flutter SDK (3.24+ / 3.50+)**: For building and running the Android/iOS mobile app.
4. **Android Studio / Android SDK**: Required to build Android APKs (`flutter build apk`).

---

## 3. Starting the Self-Hosted Server (Windows)

1. Copy the root environment file:
   ```bat
   copy .env.example .env
   ```
2. Edit `.env` and set strong values for:
   - `JWT_SECRET_KEY` (generate with `python -c "import secrets; print(secrets.token_urlsafe(48))"`)
   - `LIVEKIT_API_KEY` & `LIVEKIT_API_SECRET` (must match `infra/livekit/livekit.yaml`)
   - `TURN_USERNAME` & `TURN_PASSWORD`
3. Start the entire stack:
   ```bat
   start_server.bat
   ```
4. Verify the server is healthy:
   - Health check: `http://localhost:8000/health`
   - Interactive API docs: `http://localhost:8000/docs`
5. Stop the stack anytime with:
   ```bat
   stop_server.bat
   ```

---

## 4. Public Network Access & WebRTC / TURN Configuration

### A. HTTP API & WebSocket Signaling (Cloudflare Tunnel)
1. Create a Cloudflare Tunnel in the Zero Trust dashboard pointing:
   - `api.yourdomain.com` -> `http://backend:8000`
   - `livekit.yourdomain.com` -> `http://livekit:7880`
2. Put your tunnel token in `.env` as `CLOUDFLARE_TUNNEL_TOKEN=...` and run:
   ```bat
   docker compose --profile tunnel up -d
   ```

### B. WebRTC Media (UDP / TURN Fallback)
> **Important:** Cloudflare Tunnel only carries HTTP/WebSocket traffic—it does **not** carry WebRTC UDP media.

For devices on different internet networks (e.g., 4G/5G mobile data + remote Wi-Fi):
1. **Router Port Forwarding** on your Windows laptop's router:
   - `7881/TCP` -> LiveKit RTC TCP fallback
   - `50000-50100/UDP` -> LiveKit direct WebRTC media
   - `3478/UDP` & `3478/TCP` -> coturn STUN/TURN
   - `5349/TCP` (or `443/TCP`) -> coturn TURNS (TLS)
   - `49152-49252/UDP` -> coturn media relay range
2. **Windows Firewall**: Allow inbound traffic on those ports.
3. **CGNAT Limitation**: If your home ISP uses Carrier-Grade NAT (CGNAT) and blocks inbound port forwarding, direct UDP and self-hosted TURN on your home IP cannot receive inbound packets. In that case, either:
   - Use a lightweight VPS/relay running only `coturn` (or WireGuard/Tailscale mesh between phones and laptop), or
   - Upgrade to a public IPv4 plan from your ISP.

---

## 5. Flutter Mobile App Setup & APK Build

1. Install Flutter dependencies:
   ```bat
   cd mobile
   flutter pub get
   ```
2. Run static analysis and tests:
   ```bat
   flutter analyze
   flutter test
   ```
3. Build release APK (no hardcoded secrets; server URL can also be changed in Settings at runtime):
   ```bat
   flutter build apk --release --dart-define=API_BASE_URL=https://api.yourdomain.com
   ```
   For local Wi-Fi testing without a domain, replace `API_BASE_URL` with your laptop's LAN IP (e.g., `http://192.168.1.50:8000`) or change it directly in the app's **Settings** screen.

---

## 6. Simultaneous Screen Sharing & Face Camera (Platform Notes)

- **Design**: Screen sharing publishes a **second independent LiveKit video track** (`TrackSource.screenShareVideo`) alongside the front camera (`TrackSource.camera`). Both streams are received and rendered simultaneously: the shared screen fills the main area while the presenter's face camera appears in a movable, resizable Picture-in-Picture (PiP) overlay.
- **Android**: Uses `MediaProjection` + `flutter_background` foreground service (`mediaProjection|camera|microphone`). Both front camera and screen capture run simultaneously on supported Android devices.
- **iOS**: Requires a **ReplayKit Broadcast Upload Extension** target in Xcode sharing App Group `group.com.privateconnect.app`. Note that iOS restricts simultaneous `AVCaptureSession` front-camera capture while the app is backgrounded during a system-wide ReplayKit broadcast; camera video remains active while the app is foregrounded, and resumes automatically when returning to the app.

---

## 7. Testing on Two Physical Mobile Devices

1. Install the built APK on **Phone A** and **Phone B**.
2. Open **Settings** (server icon on Login screen) on both phones and verify the Backend API URL points to your Windows laptop (LAN IP on same Wi-Fi, or `https://api.yourdomain.com` across different networks).
3. **Register** User A on Phone A and User B on Phone B.
4. On Phone A, tap **Create Room** -> copy the **8-digit code**.
5. On Phone B, tap **Join Room** -> enter the **8-digit code**.
6. Test **Chat** (instant delivery & typing indicators), **Call & Share** (mic/camera/flip camera), and **Share** (screen sharing + floating face camera PiP on Phone B).
