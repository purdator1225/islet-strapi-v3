#!/usr/bin/env bash
# Copies the prod database into strapi_staging (prod is only read).
# Run on the server:  bash ~/apps/strapi-staging/scripts/refresh-staging-db.sh
set -euo pipefail
PROD_ENV="${PROD_ENV:-$HOME/apps/strapi/.env}"
DOCKER="${DOCKER:-docker}"   # e.g. DOCKER="sudo docker"
get() { grep "^$1=" "$PROD_ENV" | cut -d= -f2- | tr -d '"'"'"; }
DB_USER=$(get DATABASE_USERNAME)
PROD_DB=$(get DATABASE_NAME)
STG_DB=strapi_staging
[ "$PROD_DB" != "$STG_DB" ] || { echo "Refusing: prod and staging DB names match"; exit 1; }

echo "Copying $PROD_DB -> $STG_DB"
$DOCKER stop strapi-staging >/dev/null 2>&1 || true
$DOCKER exec strapiDB psql -v ON_ERROR_STOP=1 -U "$DB_USER" -d postgres \
  -c "DROP DATABASE IF EXISTS $STG_DB WITH (FORCE);" \
  -c "CREATE DATABASE $STG_DB OWNER $DB_USER;"
$DOCKER exec strapiDB sh -c "pg_dump -U $DB_USER -Fc $PROD_DB | pg_restore -U $DB_USER -d $STG_DB --no-owner"
# Webhooks were copied from prod: switch on only the staging rebuild hook
# (Vercel "Staging Hook", branch dev) so staging can never rebuild the prod site.
$DOCKER exec strapiDB psql -v ON_ERROR_STOP=1 -U "$DB_USER" -d "$STG_DB" \
  -c "UPDATE strapi_webhooks SET enabled = (name ILIKE '%staging%');"
$DOCKER start strapi-staging >/dev/null 2>&1 || true
echo "Done."
