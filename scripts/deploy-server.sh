#!/bin/zsh
set -euo pipefail

repo=${0:A:h:h}
host=${SERVER_HOST:-kutluhan@macmini-server}
if ! ssh -o BatchMode=yes -o ConnectTimeout=2 "$host" true >/dev/null 2>&1; then
  host=kutluhan@192.168.1.174
fi
dir=/srv/data/apps/mezun-takip
site=https://mezun-takip.kutluhangil.dev
[[ -f $repo/deploy/tunnel.env ]] || { echo "deploy/tunnel.env missing" >&2; exit 1; }
[[ -f $repo/deploy/.env ]] || { echo "deploy/.env missing" >&2; exit 1; }

ssh "$host" "mkdir -p $dir/src $dir/app $dir/cache"
rsync -az --delete \
  --exclude node_modules --exclude .next --exclude .git \
  --exclude '.env*' --exclude deploy/tunnel.env --exclude deploy/.env \
  "$repo/" "$host:$dir/src/"

ssh "$host" "docker run --rm --user 1000:1000 -e HOME=/tmp -v $dir:/work -w /work/src node:22-alpine sh -c '
  npm ci --no-audit --no-fund &&
  npm run build &&
  rm -rf /work/app/* &&
  cp -a .next/standalone/. /work/app/ &&
  mkdir -p /work/app/.next/cache &&
  cp -a .next/static /work/app/.next/static &&
  if [ -d public ]; then cp -a public /work/app/public; fi &&
  if [ -d db ]; then cp -a db /work/app/db; fi
'"

DOCKER_HOST="ssh://$host" docker compose -f "$repo/deploy/compose.yaml" up -d --force-recreate

for i in {1..20}; do
  if curl -fsS --max-time 5 "$site/" >/dev/null 2>&1; then
    echo "live: $site"
    exit 0
  fi
  sleep 3
done
echo "health check failed" >&2
exit 1
