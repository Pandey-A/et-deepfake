# ElevateTrust — AWS EC2 Deployment Guide

Deploy **elevatetrust.in** on AWS EC2 using Docker, HTTPS, and production security defaults.

## Architecture

| Public URL | Service | Internal target |
|---|---|---|
| `https://elevatetrust.in` | Next.js frontend (static export) | `client:80` |
| `https://api.elevatetrust.in` | Node/Express API | `server:5001` |
| Internal only | MongoDB, Redis, Python orchestrator | Docker network |

**Local dev:** `docker compose up -d`  
**Production:** `docker compose -f docker-compose.prod.yml up -d`

---

## Part 1 — Push code to GitHub

### 1.1 Create a GitHub repository

1. Go to [github.com/new](https://github.com/new)
2. Repository name: `ET-DeepFake` (or your preferred name)
3. Set visibility (Private recommended)
4. Do **not** initialize with README (we already have one)
5. Click **Create repository**

### 1.2 Push from your machine

```bash
cd /Users/ashutoshpandey/Desktop/ET-DeepFake

git init
git add .
git commit -m "Initial commit: ElevateTrust platform with Docker deployment"

git branch -M main
git remote add origin git@github.com:YOUR_USERNAME/ET-DeepFake.git
git push -u origin main
```

Replace `YOUR_USERNAME` with your GitHub username.

> **Important:** `server/.env` is gitignored and will **not** be pushed. Secrets stay on the server only.

---

## Part 2 — DNS setup (before EC2 deploy)

In your domain registrar (where `elevatetrust.in` is managed), add:

| Type | Name | Value | TTL |
|---|---|---|---|
| A | `@` | `<EC2_PUBLIC_IP>` | 300 |
| A | `www` | `<EC2_PUBLIC_IP>` | 300 |
| A | `api` | `<EC2_PUBLIC_IP>` | 300 |

Wait for DNS propagation (usually 5–30 minutes). Verify:

```bash
dig elevatetrust.in +short
dig api.elevatetrust.in +short
```

---

## Part 3 — AWS EC2 setup

### 3.1 Launch instance

1. AWS Console → **EC2** → **Launch instance**
2. **Name:** `elevatetrust-prod`
3. **AMI:** Ubuntu 24.04 LTS
4. **Instance type:** `t3.medium` minimum (recommended for video uploads + Docker)
5. **Key pair:** Create or select an existing `.pem` key
6. **Storage:** 40 GB gp3 minimum

### 3.2 Security Group (industry baseline)

Create a security group with **inbound rules only**:

| Type | Port | Source | Purpose |
|---|---|---|---|
| SSH | 22 | **Your IP only** | Admin access |
| HTTP | 80 | 0.0.0.0/0 | Let's Encrypt + redirect |
| HTTPS | 443 | 0.0.0.0/0 | Public website/API |

**Do not open:** 27017 (MongoDB), 6379 (Redis), 5001, 3000, 5003, 5006, 5010

### 3.3 Connect to the server

```bash
chmod 400 ~/.ssh/your-key.pem
ssh -i ~/.ssh/your-key.pem ubuntu@<EC2_PUBLIC_IP>
```

---

## Part 4 — Server hardening (run on EC2)

### 4.1 System updates

```bash
sudo apt update && sudo apt upgrade -y
sudo timedatectl set-timezone Asia/Kolkata
```

### 4.2 Create deploy user (avoid running app as root)

```bash
sudo adduser deploy
sudo usermod -aG sudo deploy
sudo usermod -aG docker deploy   # after Docker install
```

Copy your SSH key to the deploy user, then use `deploy` for app work.

### 4.3 SSH hardening

```bash
sudo nano /etc/ssh/sshd_config
```

Set:

```
PermitRootLogin no
PasswordAuthentication no
PubkeyAuthentication yes
MaxAuthTries 3
```

```bash
sudo systemctl restart ssh
```

### 4.4 Firewall (UFW)

```bash
sudo ufw default deny incoming
sudo ufw default allow outgoing
sudo ufw allow OpenSSH
sudo ufw allow 80/tcp
sudo ufw allow 443/tcp
sudo ufw enable
sudo ufw status
```

### 4.5 Fail2ban (brute-force protection)

```bash
sudo apt install -y fail2ban
sudo systemctl enable fail2ban
sudo systemctl start fail2ban
```

### 4.6 Install Docker

```bash
curl -fsSL https://get.docker.com | sh
sudo usermod -aG docker $USER
newgrp docker
docker --version
docker compose version
```

---

## Part 5 — Deploy the application

### 5.1 Clone the repo on EC2

```bash
sudo mkdir -p /opt/elevatetrust
sudo chown $USER:$USER /opt/elevatetrust
cd /opt/elevatetrust

git clone git@github.com:YOUR_USERNAME/ET-DeepFake.git .
```

Or use HTTPS if you prefer:

```bash
git clone https://github.com/YOUR_USERNAME/ET-DeepFake.git .
```

### 5.2 Create production environment file

```bash
cp .env.production.example .env
nano .env
```

Fill in **all** values. Generate strong secrets:

```bash
openssl rand -hex 32   # use for JWT_SECRET
openssl rand -hex 32   # use for EMAIL_VERIFY_SECRET
openssl rand -hex 24   # use for MONGO_ROOT_PASSWORD
openssl rand -hex 24   # use for REDIS_PASSWORD
```

Production values to set:

```env
MONGO_ROOT_USER=etadmin
MONGO_ROOT_PASSWORD=<strong-password>
REDIS_PASSWORD=<strong-password>
JWT_SECRET=<openssl-rand-hex-32>
EMAIL_VERIFY_SECRET=<openssl-rand-hex-32>

VIDEO_ANALYSIS_BASE=http://103.22.140.216:5009
AUDIO_ANALYSIS_BASE=http://103.22.140.216:5009

SMTP_HOST=smtp.resend.com
SMTP_PORT=587
SMTP_USER=resend
SMTP_PASS=re_YOUR_FULL_RESEND_API_KEY
SMTP_SECURE=false
EMAIL_FROM=noreply@verify.elevatetrust.in

CERTBOT_EMAIL=you@elevatetrust.in
```

> Resend SMTP password must be the full API key starting with `re_`.

Lock down the env file:

```bash
chmod 600 .env
```

### 5.3 First deploy (HTTP bootstrap)

The repo ships with `nginx/conf.d/elevatetrust.bootstrap.conf` for the initial HTTP-only phase (required before SSL).

```bash
chmod +x scripts/deploy.sh scripts/init-ssl.sh
./scripts/deploy.sh
```

Verify containers:

```bash
docker compose -f docker-compose.prod.yml ps
```

Test (before SSL):

- http://elevatetrust.in
- http://api.elevatetrust.in/api/auth/check-auth (should return 401 — that is OK)

### 5.4 Enable HTTPS (Let's Encrypt)

Once DNS points to the server and HTTP works:

```bash
./scripts/init-ssl.sh
```

This will:

1. Request certificates for `elevatetrust.in`, `www.elevatetrust.in`, `api.elevatetrust.in`
2. Switch nginx to the SSL config
3. Enable auto-renewal via the `certbot` container

Verify HTTPS:

- https://elevatetrust.in
- https://api.elevatetrust.in/api/auth/check-auth

---

## Part 6 — Post-deploy verification checklist

- [ ] Register a new user at https://elevatetrust.in/register/
- [ ] Verification email arrives from `noreply@verify.elevatetrust.in`
- [ ] Login works with secure httpOnly cookie
- [ ] Upload video analysis returns a forensic report
- [ ] MongoDB and Redis are **not** reachable from the public internet
- [ ] HTTP redirects to HTTPS
- [ ] `www.elevatetrust.in` redirects to `elevatetrust.in`

---

## Part 7 — Security measures included

| Layer | Protection |
|---|---|
| Network | AWS Security Group — only 22/80/443 |
| Host | UFW firewall, fail2ban, SSH key-only |
| Transport | TLS 1.2/1.3, HSTS, security headers (nginx) |
| App | Helmet, CORS allowlist, JWT httpOnly cookies, rate limiting |
| Data | MongoDB auth, Redis password, secrets in `.env` only |
| Email | Resend verified sender domain |
| Containers | Internal Docker network — DB/cache not exposed |

### Production cookie settings

The server sets `secure: true` and `sameSite: strict` when `NODE_ENV=production` (configured in `docker-compose.prod.yml`).

---

## Part 8 — Updates and redeploy

After pushing changes to GitHub, on EC2:

```bash
cd /opt/elevatetrust
git pull origin main
./scripts/deploy.sh
```

To view logs:

```bash
docker compose -f docker-compose.prod.yml logs -f server
docker compose -f docker-compose.prod.yml logs -f nginx
```

---

## Part 9 — Backups (recommended)

Daily MongoDB backup cron on EC2:

```bash
mkdir -p /opt/elevatetrust/backups

cat <<'EOF' | crontab -
0 2 * * * docker exec $(docker ps -qf name=mongodb) mongodump --uri="mongodb://etadmin:YOUR_MONGO_PASSWORD@localhost:27017/et-deepfake?authSource=admin" --archive=/data/db/backup-$(date +\%F).archive && docker cp $(docker ps -qf name=mongodb):/data/db/backup-$(date +\%F).archive /opt/elevatetrust/backups/
EOF
```

Also snapshot the EC2 EBS volume weekly via AWS Console.

---

## Part 10 — Troubleshooting

### Email not sending

```bash
docker compose -f docker-compose.prod.yml exec server node scripts/check-mail.js
```

Ensure `SMTP_PASS` is the full `re_...` Resend API key.

### 502 Bad Gateway on API

```bash
docker compose -f docker-compose.prod.yml logs server --tail 100
```

Check Mongo/Redis connectivity and `.env` values.

### SSL certificate failed

- Confirm DNS A records point to EC2 IP
- Confirm port 80 is open in Security Group
- Ensure bootstrap nginx config is active (not SSL config yet)

### Video analysis fails

- Confirm ML backend at `http://103.22.140.216:5009` is reachable from EC2 (port **5009**)
- Endpoints: `/predict/video`, `/predict/image`, `/convert`, `/predict`
- Check server logs for upstream proxy errors

---

## Quick reference

| Task | Command |
|---|---|
| Local dev | `docker compose up -d` |
| Production deploy | `./scripts/deploy.sh` |
| Enable SSL | `./scripts/init-ssl.sh` |
| View status | `docker compose -f docker-compose.prod.yml ps` |
| Restart API | `docker compose -f docker-compose.prod.yml restart server` |

---

## Files reference

| File | Purpose |
|---|---|
| `docker-compose.yml` | Local development stack |
| `docker-compose.prod.yml` | Production stack |
| `.env.production.example` | Production env template |
| `nginx/elevatetrust.ssl.conf` | HTTPS nginx template |
| `nginx/conf.d/elevatetrust.bootstrap.conf` | Initial HTTP nginx config |
| `scripts/deploy.sh` | Build and start production containers |
| `scripts/init-ssl.sh` | Issue SSL certs and switch to HTTPS |
