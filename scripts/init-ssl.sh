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

docker compose -f docker-compose.prod.yml up -d nginx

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
