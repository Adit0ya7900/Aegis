# Deploying Aegis on AWS Lightsail (no custom domain)

1. Lightsail: create Ubuntu 22.04/24.04 instance (>=1 GB RAM), attach a **static IP**, open ports **80** and **443** in the Networking tab.
2. Build the web app locally: `cd frontend && flutter build web --release`
3. On the instance: `git clone <repo> ~/Aegis && cd ~/Aegis && bash deploy/setup-lightsail.sh`
4. Upload the build from your machine: `rsync -av frontend/build/web/ ubuntu@<ip>:~/Aegis/frontend/build/web/`
5. Edit `backend/.env`: `NODE_ENV=production`, `JWT_SECRET`, `DATABASE_URL`, `PGSSL=true`, `CORS_ORIGIN=https://<ip-with-dashes>.sslip.io`, SMTP vars, and optionally `GEMINI_API_KEY` (+ `GEMINI_MODEL`, default `gemini-3.5-flash-lite`).
6. Run migrations once: `cd backend && npm run db:migrate`
7. `sudo systemctl restart aegis caddy aegis-health.timer` then open `https://<ip-with-dashes>.sslip.io` (e.g. IP 203.0.113.5 -> `203-0-113-5.sslip.io`).

Logs: `journalctl -u aegis -f`, `journalctl -u caddy -f`.
Uploads live in `backend/uploads` on the instance; back it up with Lightsail snapshots.

Health check: `aegis-health.timer` curls `/health` every minute and restarts the backend if it fails.
Sizing: 1 GB plan recommended (setup script adds 1 GB swap). Node >= 22 is required by the Gemini SDK.
