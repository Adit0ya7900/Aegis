# Deploying Aegis to AWS Lightsail

## One-time Lightsail setup (in the AWS console)
1. Create instance: Linux/Unix -> **Ubuntu 24.04**, **1 GB** plan (512 MB is too tight).
2. Networking tab: **attach a static IP** (otherwise the IP changes on restart) and add firewall rules for **HTTP 80** and **HTTPS 443** (SSH 22 is already open).
3. Download the SSH key (Account -> SSH keys, e.g. `LightsailDefaultKey-<region>.pem`) and run `chmod 600` on it.

## Deploy (from your own machine)
```bash
cp deploy/deploy.env.example deploy/deploy.env   # git-ignored
# fill in SSH_HOST, SSH_KEY, JWT_SECRET, DATABASE_URL, GEMINI_API_KEY, SMTP_* ...
bash deploy/deploy.sh
```
First run installs Node 22, Caddy (HTTPS), swap, systemd services and a health-check timer, then syncs code, writes
`backend/.env` on the server (chmod 600), applies the DB schema and starts everything.
Re-running the same command later just syncs code and restarts. Uploaded media in `backend/uploads` is never deleted.

If Flutter is installed locally the script builds `frontend/build/web` first; otherwise the server falls back to the
simple built-in web page (`backend/public`).

## Domain / URL
**No domain (default):** leave `DOMAIN=''`. You get `https://<ip-with-dashes>.sslip.io` (IP `203.0.113.5` ->
`203-0-113-5.sslip.io`) with a real Let's Encrypt certificate. Free, nothing to configure. The address changes if you
ever change the static IP.

**Your own domain or free subdomain** (nicer, permanent):
1. Free option: create a subdomain at duckdns.org (e.g. `aegis-ngo.duckdns.org`) and set its IP to your static IP.
   Paid option: buy a domain (Route 53, Namecheap, ...) and add an **A record** pointing to your static IP.
2. Wait for DNS to resolve (`nslookup your.domain` shows the static IP).
3. Set `DOMAIN='your.domain'` in `deploy/deploy.env` and run `bash deploy/deploy.sh` again.
   Caddy gets the certificate automatically and `CORS_ORIGIN` updates itself. The script warns if DNS isn't ready.

Mobile apps: build with `--dart-define=API_BASE_URL=https://<your address>`.

## Operations
- Logs: `ssh ... 'journalctl -u aegis -f'` and `journalctl -u caddy -f`
- Health: `https://<address>/health`; `aegis-health.timer` restarts the backend if it stops answering.
- Backups: take Lightsail snapshots (uploads live on the instance disk); the database is on Neon.
