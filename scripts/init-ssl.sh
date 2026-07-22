#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

if [[ ! -f .env ]]; then
  echo "Missing .env file."
  exit 1
fi

set -a
source .env
set +a

EMAIL="${CERTBOT_EMAIL:?Set CERTBOT_EMAIL in .env}"
EMAIL="${EMAIL//\"/}"
EMAIL="${EMAIL//\'}"
EMAIL="$(echo "$EMAIL" | tr -d '[:space:]')"

if [[ ! "$EMAIL" =~ ^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$ ]]; then
  echo "Invalid CERTBOT_EMAIL in .env: '$EMAIL'"
  echo "Use a real email address, e.g. CERTBOT_EMAIL=yourname@gmail.com"
  exit 1
fi

# Always use HTTP bootstrap config before requesting certificates.
if [[ -f nginx/conf.d/elevatetrust.conf ]]; then
  rm -f nginx/conf.d/elevatetrust.conf
fi
if [[ ! -f nginx/conf.d/elevatetrust.bootstrap.conf ]]; then
  echo "Missing nginx/conf.d/elevatetrust.bootstrap.conf"
  exit 1
fi

docker compose -f docker-compose.prod.yml up -d nginx
sleep 2

if ! curl -fsS -o /dev/null -H "Host: elevatetrust.in" http://127.0.0.1/; then
  echo "Nginx is not responding on port 80. Fix nginx before running certbot."
  docker compose -f docker-compose.prod.yml logs nginx --tail 30
  exit 1
fi

docker compose -f docker-compose.prod.yml run --rm --entrypoint certbot certbot certonly \
  --webroot \
  --webroot-path /var/www/certbot \
  --email "$EMAIL" \
  --agree-tos \
  --no-eff-email \
  -d elevatetrust.in \
  -d www.elevatetrust.in \
  -d api.elevatetrust.in

if [[ -f nginx/elevatetrust.ssl.conf ]]; then
  cp nginx/elevatetrust.ssl.conf nginx/conf.d/elevatetrust.conf
  rm -f nginx/conf.d/elevatetrust.bootstrap.conf
fi

docker compose -f docker-compose.prod.yml up -d certbot-renew

docker compose -f docker-compose.prod.yml exec nginx nginx -s reload || \
  docker compose -f docker-compose.prod.yml restart nginx

echo "SSL certificate installed. Site should now be available over HTTPS."
