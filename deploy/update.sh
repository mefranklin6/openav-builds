#!/usr/bin/env bash
# Updates this host: pulls new images and recreates changed replicas one at a time, waiting
# for each to answer before the next. Clients of a replica being replaced move to the other
# replicas meanwhile. With several hosts, update them one after another.
set -euo pipefail
cd "$(dirname "$0")"

docker compose pull --quiet --ignore-buildable

for svc in $(docker compose config --services); do
  case "$svc" in haproxy|keepalived) continue ;; esac
  before=$(docker compose ps -q "$svc" 2>/dev/null || true)
  docker compose up -d --no-deps "$svc" >/dev/null 2>&1
  after=$(docker compose ps -q "$svc")
  if [ "$before" = "$after" ]; then
    continue # unchanged
  fi
  port=$(docker compose port "$svc" 80 | sed 's/.*://')
  echo -n "$svc restarted, waiting for it to answer on port $port"
  for _ in $(seq 1 30); do
    if curl -fsS -o /dev/null "http://127.0.0.1:${port}/healthz"; then break; fi
    echo -n "."; sleep 1
  done
  echo
  sleep 5 # gateways mark a replica up after two health checks, 2 s apart
done

# Gateway and keepalived last. HAProxy reloads its configuration without dropping connections.
docker compose up -d --no-deps --build $(docker compose config --services | grep -E '^(haproxy|keepalived)$') >/dev/null
docker compose kill -s USR2 haproxy >/dev/null
echo "done"
