#!/usr/bin/env bash
# Health report for the Hetzner server.
# Run on the server:  bash ~/apps/strapi/scripts/server-status.sh
set -uo pipefail
D="docker"; docker ps >/dev/null 2>&1 || D="sudo docker"
ok()   { printf '  \033[32m✔\033[0m %s\n' "$*"; }
warn() { printf '  \033[33m!\033[0m %s\n' "$*"; }
bad()  { printf '  \033[31m✘\033[0m %s\n' "$*"; }

echo "== Strapi"
for s in "prod|1337" "staging|1338"; do
  name=${s%%|*}; port=${s#*|}
  code=$(curl -s -o /dev/null -w '%{http_code}' --max-time 5 "http://127.0.0.1:$port/_health")
  [ "$code" = 204 ] && ok "$name is responding" || bad "$name is not responding (HTTP $code)"
done

echo "== Containers"
for c in strapi strapiDB strapi-staging; do
  info=$($D inspect -f '{{.State.Status}} {{.RestartCount}} {{.State.StartedAt}}' "$c" 2>/dev/null) || { bad "$c is missing"; continue; }
  read -r state restarts started <<<"$info"
  [ "$state" = running ] && ok "$c running since ${started%%.*}" || bad "$c is $state"
  [ "$restarts" -gt 0 ] && warn "$c crashed and restarted $restarts times. See: $D logs --tail 50 $c"
done
$D exec strapiDB pg_isready -q && ok "Postgres is accepting connections" || bad "Postgres is not ready"

echo "== Resources"
mem=$(free -m | awk '/Mem:/{print int($7*100/$2)}')
[ "$mem" -ge 15 ] && ok "Memory: ${mem}% available" || warn "Memory is low: ${mem}% available"
swap=$(free -m | awk '/Swap:/{print $3}')
[ "$swap" -lt 1000 ] && ok "Swap in use: ${swap} MB" || warn "Swap in use: ${swap} MB (the server is short on memory)"
disk=$(df -P / | awk 'NR==2{print int($5)}')
[ "$disk" -lt 80 ] && ok "Disk: ${disk}% used" || warn "Disk: ${disk}% used. Free space with: $D image prune -af"
$D stats --no-stream --format '    {{.Name}}: CPU {{.CPUPerc}}, memory {{.MemUsage}}' strapi strapiDB strapi-staging

echo "== HTTPS certificates"
for d in admin.isletstudio.com staging-admin.isletstudio.com; do
  end=$(sudo openssl x509 -enddate -noout -in "/etc/letsencrypt/live/$d/fullchain.pem" 2>/dev/null | cut -d= -f2)
  if [ -z "$end" ]; then bad "$d: certificate not found"; continue; fi
  days=$(( ($(date -d "$end" +%s) - $(date +%s)) / 86400 ))
  [ "$days" -gt 14 ] && ok "$d: valid for $days more days" || warn "$d expires in $days days. Run: sudo certbot renew"
done

echo "== Errors in the last 24 hours"
for c in strapi strapi-staging; do
  n=$($D logs --since 24h "$c" 2>&1 | grep -ciE '\berror\b')
  [ "$n" -eq 0 ] && ok "$c: no errors" || warn "$c: $n error lines. See: $D logs --since 24h $c 2>&1 | grep -i error | tail -20"
done

echo "== Deployed code"
for dir in ~/apps/strapi ~/apps/strapi-staging; do
  [ -d "$dir/.git" ] && echo "    $(basename "$dir"): $(git -C "$dir" log -1 --format='%h %s (%cr)')"
done
