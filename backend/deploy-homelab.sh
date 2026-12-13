#!/bin/sh
set -eu

cd "$(dirname "$0")"

compose() {
    docker compose --env-file .env -f compose.deploy.yaml -f compose.homelab.yaml "$@"
}

docker network inspect homelab_proxy >/dev/null
compose config --quiet
compose pull backend
compose up -d --no-build --wait --wait-timeout 120 db backend
compose ps db backend
