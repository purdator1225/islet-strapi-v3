#!/usr/bin/env bash
# One-time staging setup. Run on the Hetzner server as brian, after DNS for
# staging-admin.isletstudio.com points at this server:
#   curl -fsSL https://raw.githubusercontent.com/purdator1225/islet-strapi-v3/staging/scripts/setup-staging.sh | bash
set -euo pipefail
PROD=~/apps/strapi
STG=~/apps/strapi-staging
DOMAIN=staging-admin.isletstudio.com
REPO=https://github.com/purdator1225/islet-strapi-v3.git

echo "== 1. 2GB swap (so image builds don't run out of memory)"
if ! swapon --show | grep -q /swapfile; then
  sudo fallocate -l 2G /swapfile && sudo chmod 600 /swapfile
  sudo mkswap /swapfile && sudo swapon /swapfile
  grep -q '^/swapfile' /etc/fstab || echo '/swapfile none swap sw 0 0' | sudo tee -a /etc/fstab
fi

echo "== 2. let $USER run docker without sudo (needed by GitHub Actions)"
sudo usermod -aG docker "$USER"

echo "== 3. back up the old untracked Docker files in prod (git now owns them)"
cd "$PROD"
for f in docker-compose.prod.yml Dockerfile.prod .dockerignore; do
  if [ -f "$f" ] && ! git ls-files --error-unmatch "$f" >/dev/null 2>&1; then
    cp "$f" "$f.pre-git.bak"; echo "backed up $f -> $f.pre-git.bak"
  fi
done

echo "== 4. staging checkout"
[ -d "$STG/.git" ] || git clone -b staging "$REPO" "$STG"

echo "== 5. staging .env (copy of prod with its own DB, URL and secrets)"
if [ ! -f "$STG/.env" ]; then
  cp "$PROD/.env" "$STG/.env"
  set_kv() { if grep -q "^$1=" "$STG/.env"; then sed -i "s|^$1=.*|$1=$2|" "$STG/.env"; else echo "$1=$2" >> "$STG/.env"; fi; }
  gen() { openssl rand -base64 32 | tr -d '\n'; }
  set_kv DATABASE_NAME strapi_staging
  set_kv PUBLIC_URL "https://$DOMAIN"
  set_kv MY_HEROKU_URL "https://$DOMAIN"
  set_kv BUNNY_UPLOAD_PATH staging
  set_kv APP_KEYS "$(gen),$(gen),$(gen),$(gen)"
  set_kv API_TOKEN_SALT "$(gen)"
  set_kv ADMIN_JWT_SECRET "$(gen)"
  set_kv JWT_SECRET "$(gen)"
  set_kv TRANSFER_TOKEN_SALT "$(gen)"
  chmod 600 "$STG/.env"
fi

echo "== 6. copy prod DB -> strapi_staging"
PROD_ENV="$PROD/.env" DOCKER="sudo docker" bash "$STG/scripts/refresh-staging-db.sh"

echo "== 7. build and start staging (prod keeps running)"
cd "$STG" && sudo docker compose -f docker-compose.staging.yml up -d --build

echo "== 8. nginx + HTTPS for $DOMAIN"
sudo cp "$STG/deploy/nginx/$DOMAIN.conf" /etc/nginx/sites-available/strapi-staging
sudo ln -sf /etc/nginx/sites-available/strapi-staging /etc/nginx/sites-enabled/strapi-staging
sudo nginx -t && sudo systemctl reload nginx
sudo certbot --nginx -d "$DOMAIN" --redirect --non-interactive

echo "== 9. SSH key for GitHub Actions deploys"
KEY=~/.ssh/github_actions_deploy
if [ ! -f "$KEY" ]; then
  mkdir -p ~/.ssh && chmod 700 ~/.ssh
  ssh-keygen -t ed25519 -f "$KEY" -N "" -C "github-actions-deploy" >/dev/null
  cat "$KEY.pub" >> ~/.ssh/authorized_keys && chmod 600 ~/.ssh/authorized_keys
fi
echo "Add these as repo secrets at https://github.com/purdator1225/islet-strapi-v3/settings/secrets/actions"
echo "  SSH_HOST = $(curl -fsS -4 https://ifconfig.me || hostname -I | cut -d' ' -f1)"
echo "  SSH_USER = $USER"
echo "  SSH_KEY  = output of: cat $KEY"

echo "Staging is up at https://$DOMAIN/admin  (log out and back in to the server so the docker group applies)"
