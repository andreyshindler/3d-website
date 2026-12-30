#!/usr/bin/env bash
# Self-hosting on a server that already runs nginx. Run as root on the server:
#   deploy/deploy.sh app       build and (re)start the container
#   deploy/deploy.sh web       add the nginx site and a Let's Encrypt certificate
#   deploy/deploy.sh telegram  point the Telegram bot at this server
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

ENV_FILE=.env.production
export APP_PORT="${APP_PORT:-3010}"

die() { echo "ERROR: $*" >&2; exit 1; }

# Value of a KEY=value line, without surrounding quotes.
env_get() {
  local v
  v="$(sed -n "s/^$1=//p" "$ENV_FILE" | tail -n 1 | tr -d '\r')"
  case "$v" in
    \'*\') v="${v#\'}"; v="${v%\'}" ;;
    \"*\") v="${v#\"}"; v="${v%\"}" ;;
  esac
  printf '%s' "$v"
}

[ "$(id -u)" = 0 ] || die "run as root"
[ -f "$ENV_FILE" ] || die "missing $ENV_FILE - copy deploy/env.production.example and fill it in"
chmod 600 "$ENV_FILE"

for key in SITE_URL DATABASE_URL SUPABASE_URL SUPABASE_SERVICE_ROLE_KEY ADMIN_PASSWORD \
           TELEGRAM_BOT_TOKEN TELEGRAM_CHAT_ID; do
  [ -n "$(env_get "$key")" ] || die "$key is empty in $ENV_FILE"
done

SITE_URL="$(env_get SITE_URL)"
export SITE_URL
[[ "$SITE_URL" =~ ^https://[a-zA-Z0-9.-]+$ ]] || die "SITE_URL must look like https://shop.example.com"
DOMAIN="${SITE_URL#https://}"

if [ -z "$(env_get TELEGRAM_WEBHOOK_SECRET)" ]; then
  sed -i '/^TELEGRAM_WEBHOOK_SECRET=/d' "$ENV_FILE"
  printf "\nTELEGRAM_WEBHOOK_SECRET='%s'\n" "$(od -An -N32 -tx1 /dev/urandom | tr -d ' \n')" >> "$ENV_FILE"
fi

cmd_app() {
  docker compose version >/dev/null 2>&1 \
    || die "Docker with Compose is missing. Install it: curl -fsSL https://get.docker.com | sh"
  docker compose up -d --build
  for _ in $(seq 30); do
    # /catalog reads the database, so this checks the connection too.
    if curl -fsS -o /dev/null "http://127.0.0.1:$APP_PORT/catalog" 2>/dev/null; then
      echo "OK: the app answers on 127.0.0.1:$APP_PORT"
      return
    fi
    sleep 2
  done
  docker compose logs --tail 40 web
  die "the app does not answer (see the log above; usually DATABASE_URL)"
}

cmd_web() {
  command -v nginx >/dev/null || die "no nginx on this host (it may run inside a container)"
  command -v certbot >/dev/null \
    || die "certbot is missing. Install it: apt-get install certbot python3-certbot-nginx"
  certbot plugins 2>/dev/null | grep '^\* nginx' >/dev/null \
    || die "certbot has no nginx plugin. Install it: apt-get install python3-certbot-nginx"

  local conf=/etc/nginx/conf.d/kedem-3d-print.conf
  if [ -f "$conf" ]; then
    echo "$conf exists, leaving it as it is"
  else
    nginx -t 2>/dev/null || die "the current nginx config is already broken, see: nginx -t"
    if nginx -T 2>/dev/null | grep -E '^\s*server_name\s' | tr -s ' \t;' '\n' | grep -xF "$DOMAIN" >/dev/null; then
      die "another nginx site already serves $DOMAIN"
    fi
    cat > "$conf" <<NGINX
server {
    listen 80;
    listen [::]:80;
    server_name $DOMAIN;

    client_max_body_size 6m;

    location / {
        proxy_pass http://127.0.0.1:$APP_PORT;
        proxy_http_version 1.1;
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;
    }
}
NGINX
    if ! nginx -t; then
      rm -f "$conf"
      die "nginx rejected the new site; it was removed and nothing was reloaded"
    fi
    nginx -s reload
  fi
  certbot --nginx --redirect -d "$DOMAIN"
  echo "OK: $SITE_URL"
}

cmd_telegram() {
  local token secret
  token="$(env_get TELEGRAM_BOT_TOKEN)"
  secret="$(env_get TELEGRAM_WEBHOOK_SECRET)"
  curl -fsS -o /dev/null "$SITE_URL/catalog" || die "$SITE_URL is not up yet, the bot was not moved"
  # The token goes through stdin so that it does not show in the process list.
  curl -fsS --config - <<CURL
url = "https://api.telegram.org/bot$token/setWebhook"
data-urlencode = "url=$SITE_URL/api/telegram/webhook"
data-urlencode = "secret_token=$secret"
CURL
  echo
}

case "${1:-}" in
  app) cmd_app ;;
  web) cmd_web ;;
  telegram) cmd_telegram ;;
  *) sed -n '2,5s/^# \{0,1\}//p' "$0"; exit 1 ;;
esac
