#!/usr/bin/env bash
# Experimental incremental production deploy. Operates on the installed Compose project.
set -Eeuo pipefail

run="$1"
asset="$2"
asset_hash="$3"
[[ "$run" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{6}$ ]]
[[ "$asset" =~ ^index-[A-Za-z0-9_-]+\.js$ ]]
[[ "$asset_hash" =~ ^[0-9a-f]{64}$ ]]

base=/opt/urbanmanagement
stage="/tmp/um-admin-deploy/$run"
image=urbanmanagement-admin
live_tag="$image:latest"
rollback_tag="$image:rollback-$run"
replace_started=no

mark() { printf '@@ %s=%s\n' "$1" "$2"; }
dc() { sudo -n docker compose --project-directory "$base" -f "$base/compose.yaml" "$@"; }
container_image() { sudo -n docker inspect --format '{{.Image}}' "$1"; }
ready() { curl -fsS --max-time 3 -o /dev/null http://127.0.0.1:5233/health/ready; }

wait_ready() {
  for _ in {1..30}; do
    if ready; then return 0; fi
    sleep 2
  done
  return 1
}

other_containers() {
  sudo -n docker ps -a --filter label=com.docker.compose.project=urbanmanagement --format '{{.Names}}' |
    while IFS= read -r name; do
      [[ "$name" != urbanmanagement-um-admin-1 ]] || continue
      sudo -n docker inspect --format '{{.Id}} {{.State.StartedAt}}' "$name"
    done | sort
}

finish() {
  local status=$?
  if [[ "$status" != 0 && "$replace_started" = yes ]]; then
    if sudo -n docker tag "$rollback_tag" "$live_tag" &&
       dc up -d --no-deps --force-recreate --no-build --pull never um-admin &&
       wait_ready && [[ "$(container_image "$(dc ps -q um-admin)")" = "$previous_image" ]]; then
      mark ROLLBACK pass
    else
      mark ROLLBACK fail
    fi
  fi
  rm -rf -- "$stage" || true
  exit "$status"
}
trap finish EXIT

configured_image="$(dc config --format json | python3 -c 'import json,sys; print(json.load(sys.stdin)["services"]["um-admin"]["image"])')"
[[ "$configured_image" = "$live_tag" ]]
previous_container="$(dc ps -q um-admin)"
[[ -n "$previous_container" ]]
previous_image="$(container_image "$previous_container")"
others_before="$(other_containers)"
[[ -n "$others_before" ]]
mark BASELINE checked

tar -xzf "$stage/bundle.tgz" -C "$stage"
sudo -n docker build --target service --build-arg SERVICE=Admin -t "$image:$run" "$stage"
new_image="$(sudo -n docker image inspect --format '{{.Id}}' "$image:$run")"

[[ "$(dc ps -q um-admin)" = "$previous_container" ]]
sudo -n docker tag "$previous_image" "$rollback_tag"
replace_started=yes
sudo -n docker tag "$image:$run" "$live_tag"
dc up -d --no-deps --force-recreate --no-build --pull never um-admin

wait_ready
new_container="$(dc ps -q um-admin)"
[[ "$new_container" != "$previous_container" && "$(container_image "$new_container")" = "$new_image" ]]
actual_hash="$(sudo -n docker exec "$new_container" sha256sum "/app/wwwroot/assets/$asset")"
[[ "${actual_hash%% *}" = "$asset_hash" ]]
[[ "$(other_containers)" = "$others_before" ]]
mark ADMIN_READY 200
mark ADMIN_ASSET_SHA256 "$asset_hash"
mark OTHER_CONTAINERS_UNCHANGED yes
mark ROLLBACK_IMAGE "$rollback_tag"
