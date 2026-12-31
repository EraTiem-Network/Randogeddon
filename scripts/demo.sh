#!/usr/bin/env bash
# Runs two demo sessions at once locally, to look at the dashboard:
#   ./scripts/demo.sh        start the stack, create the sessions of demo/a and demo/b through the admin API, start
#                            the simulated players of both
#   ./scripts/demo.sh loop   the same over and over: when every slot of a session is done (100 %), it finishes 2 minutes
#                            later by itself; once both are, a new round starts after a pause (with new session IDs;
#                            the round before stays as finished sessions, older demo rounds are deleted; a new start
#                            deletes every earlier demo session)
#   ./scripts/demo.sh stop   stop the simulated players (the stack keeps running; `docker compose down` stops it)
#
# The images are built here. Lighter, for looking at a change to the web app alone:
#   DEMO_IMAGES=<version or commit> ./scripts/demo.sh
# takes that version's published images (from IMAGES, as scripts/deploy.sh has it; an edge build by its 12-digit
# commit) and builds only the web app, here with npm (Node), and mounts it over the tracker's. Right only
# while the tracker and the gateway are as that version has them (0.27.12 and later: with the avatars'
# moderator; docker-compose.web.yml). The stack keeps the database: going between
# DEMO_IMAGES and a local build may need `docker compose down -v` first (a tracker older than the database's schema
# doesn't start).
#
# Everything is published on this machine's loopback address alone (docker-compose.local.yml).
# Dashboard: http://localhost:8000. The simulated players connect through the gateway with their slot passwords, like
# real ones (ws://gateway:38281/<session>), and finish in about DEMO_MINUTES (default 15). Alice is the demo's admin:
# her password is printed once, when her login is made, and kept in output/demo/admin.password for the next runs. The
# other logins (Bob, Carol, Dave, Erin) are made the same way (no invitations in the demo) and printed once.
#
# For the loop, keep it running in the background:  nohup ./scripts/demo.sh loop > output/demo/loop.log 2>&1 &
set -euo pipefail
cd "$(dirname "$0")/.."
export COMPOSE_FILE=docker-compose.yml:docker-compose.local.yml
# Lets the build read the bridge's signing key (BRIDGE_SIGNING_KEY, a file) outside the build context
# without asking (see .docs/OPERATIONS.md, setup)
export BUILDX_BAKE_ENTITLEMENTS_FS=0
# A local demo needs no secret database password or internal token; a real .env sets its own
if [[ -z "${POSTGRES_PASSWORD:-}" ]] && ! grep -qs '^POSTGRES_PASSWORD=.' .env; then export POSTGRES_PASSWORD=demo; fi
if [[ -z "${INTERNAL_TOKEN:-}" ]] && ! grep -qs '^INTERNAL_TOKEN=.' .env; then export INTERNAL_TOKEN=demo-internal; fi
# The avatars' moderator: checked as on a server
if [[ -z "${MODERATOR_KEY:-}" ]] && ! grep -qs '^MODERATOR_KEY=.' .env; then export MODERATOR_KEY=demo-moderator; fi
# The two-factor secrets' key: base64 of 32 bytes
if [[ -z "${TOTP_KEY:-}" ]] && ! grep -qs '^TOTP_KEY=.' .env; then
  TOTP_KEY="$(printf 'demo-only-two-factor-key-32bytes' | base64)" && export TOTP_KEY
fi
# The Archipelago release the compose file names, as it tags the gateway's image
ap_default="$(sed -n 's/^ *AP_VERSION: \${AP_VERSION:-\([^}]*\)}$/\1/p' docker-compose.yml)"
AP_VERSION="${AP_VERSION:-$ap_default}"
: "${AP_VERSION:?docker-compose.yml names no AP_VERSION}"
SIM=randogeddon-demo-sim
GROUPS_=(a b)
PAUSE=240 # seconds between the end of a round (100 %) and the next one: it finishes after 120, then shows that
ADMIN=Alice
PASSWORD_FILE=output/demo/admin.password
for group in "${GROUPS_[@]}"; do docker rm -f "$SIM-$group" >/dev/null 2>&1 || true; done
[[ "${1:-}" == "stop" ]] && { echo "Simulated players stopped."; exit 0; }
# The admin's password, two-factor secret and login, and the sessions' slot passwords: this user's alone
mkdir -p output/demo
chmod 700 output/demo

if [[ -n "${DEMO_IMAGES:-}" ]]; then
  # A published version's images, and this checkout's web app over the tracker's
  settings="${DEPLOY_SETTINGS:-$HOME/.config/randogeddon/deploy.env}"
  if [[ -z "${IMAGES:-}" && -f "$settings" ]]; then IMAGES="$(sed -n 's/^IMAGES=//p' "$settings" | tail -1 | tr -d "\"'")"; fi
  : "${IMAGES:?set IMAGES (the registry and path of the images) for DEMO_IMAGES}"
  export TRACKER_IMAGE="$IMAGES/tracker" GATEWAY_IMAGE="$IMAGES/gateway" MINECRAFT_IMAGE="$IMAGES/$(sed -nE 's/^ *image: \$\{MINECRAFT_IMAGE:-randogeddon-([a-z0-9._-]+)\}:.*/\1/p' docker-compose.yml | head -1)"
  export MODERATOR_IMAGE="$IMAGES/moderator"
  export IMAGE_TAG="$DEMO_IMAGES" GATEWAY_TAG="$DEMO_IMAGES"
  # An edge build's gateway is tagged with the Archipelago release in front of the commit (scripts/deploy.sh)
  if [[ "$DEMO_IMAGES" =~ ^[0-9a-f]{12}$ ]]; then GATEWAY_TAG="$AP_VERSION-$DEMO_IMAGES"; fi
  export COMPOSE_FILE="$COMPOSE_FILE:docker-compose.web.yml"
  docker compose pull -q tracker gateway minecraft moderator
  (cd web && npm ci --ignore-scripts --no-audit --no-fund && npm run build)
  image="$GATEWAY_IMAGE:$GATEWAY_TAG"
else
  # The gateway image has Archipelago (and Python, for the simulated players and the admin calls)
  image="randogeddon-gateway:$AP_VERSION"
  # Minutes the first time, then cached; one after the other, they share most stages
  docker compose build tracker
  docker compose build gateway
  docker compose build minecraft
  docker compose build moderator
fi
# The minecraft service's folder, beside the data folder (it mounts it alone): made here, as this user, or Docker makes
# it as root
mkdir -p minecraft
docker compose up -d
echo "Waiting for the tracker…"
up=""
for _ in $(seq 1 90); do
  if curl -sf http://localhost:8000/healthz >/dev/null 2>&1; then up=1; break; fi
  sleep 2
done
if [[ -z "$up" ]]; then
  echo "The tracker didn't come up in 3 minutes. The end of database-roles' and its log:" >&2
  docker compose logs --tail 20 database-roles tracker >&2 || true
  echo "(after DEMO_IMAGES, or a newer build, the database's schema may be newer than this tracker: docker compose down -v)" >&2
  exit 1
fi

# Alice's login as an admin: made once; if she exists already (an earlier demo) without a kept password, a new one
admin_password() {
  [[ -s "$PASSWORD_FILE" ]] && return 0
  local out
  if ! out="$(docker compose exec -T tracker randogeddon admins --create "$ADMIN" 2>/dev/null)"; then
    out="$(docker compose exec -T tracker randogeddon logins --reset "$ADMIN")"
    docker compose exec -T tracker randogeddon admins --grant "$ADMIN" >/dev/null
  fi
  (umask 077; echo "$out" | awk -v name="$ADMIN" '$1 == name { print $2; exit }' > "$PASSWORD_FILE")
  chmod 600 "$PASSWORD_FILE"
  echo "Admin login: $ADMIN / $(cat "$PASSWORD_FILE")"
}

# The demo's admin calls (demo/admin.py), in the compose network; as the image's uid 1000 (the image itself starts as
# root), so what it writes into output/demo/ stays this user's. It reads the password from output/demo/ (/out), not
# from its command line
admin() {
  docker run --rm --network randogeddon_default -v "$PWD/demo:/demo:ro" -v "$PWD/output/demo:/out" --user randogeddon \
    -e DEMO_ADMIN="$ADMIN" --entrypoint python "$image" /demo/admin.py "$@"
}

admin_password
# A kept password that no longer works (the database was reset): a new one
if ! admin check >/dev/null 2>&1; then
  rm -f "$PASSWORD_FILE" output/demo/admin.totp output/demo/admin.cookies
  admin_password
  # Her two-factor login too: admin.py sets it up again
  docker compose exec -T tracker randogeddon admins --reset-2fa "$ADMIN" >/dev/null
fi

# The players of demo/*/session.json get a login (once; their passwords are printed then). Real players are invited
# by e-mail in the admin panel instead
for name in $(grep -oh '"users": *\[[^]]*\]' demo/*/session.json | grep -o '"[^"]*"' | tr -d '"' | grep -vx users | sort -u); do
  if out="$(docker compose exec -T tracker randogeddon logins --create "$name" 2>/dev/null)"; then echo "$out" | head -2; fi
done

# A new session of a group (admin.py tries another seed when one can't be generated)
create() {
  admin create "$1" "$2" || { echo "No session $1." >&2; return 1; }
}

# The simulated players of session $1 (group $2), with its slot passwords
simulate() {
  local id="$1" group="$2" finisher
  # The gateway writes room.json when the game server starts; the slot passwords follow
  rm -f "output/demo/$id.json"
  for _ in $(seq 1 60); do
    docker compose exec -T tracker randogeddon slots --json "$id" > "output/demo/$id.json" 2>/dev/null \
      && grep -qE '"(Lockageddon|Locks)"' "output/demo/$id.json" && break
    sleep 2
  done
  finisher="$(sed -n 's/.*"finisher": *"\([^"]*\)".*/\1/p' "demo/$group/session.json")"
  docker rm -f "$SIM-$group" >/dev/null 2>&1 || true
  docker run -d --name "$SIM-$group" --network randogeddon_default -e DEMO_MINUTES="${DEMO_MINUTES:-15}" \
    -e DEMO_FINISHER="$finisher" -v "$PWD/demo:/demo:ro" -v "$PWD/output/demo:/slots:ro" \
    --user randogeddon --entrypoint python "$image" /demo/simulate.py "ws://gateway:38281/$id" "/slots/$id.json" >/dev/null
}

# One round: the older demo rounds deleted (the round before stays, as finished sessions; on the first round every
# earlier demo session goes, also one left running), a new session per group, the simulated players started
previous=()
round() {
  local stamp ids=()
  admin prune "${previous[@]}" || true
  stamp="$(date +%m%d-%H%M)"
  for group in "${GROUPS_[@]}"; do
    create "demo-$group-$stamp" "$group" || return 1
    ids+=("demo-$group-$stamp")
  done
  for i in "${!GROUPS_[@]}"; do simulate "${ids[$i]}" "${GROUPS_[$i]}"; done
  previous=("${ids[@]}")
}

round
echo
echo "Demo running: http://localhost:8000 as $ADMIN (password in $PASSWORD_FILE); stop the players with ./scripts/demo.sh stop"

if [[ "${1:-}" == "loop" ]]; then
  while true; do
    # A simulator exits when every slot of its session is done (or when it crashes; the round goes on all the same)
    for group in "${GROUPS_[@]}"; do
      code="$(docker wait "$SIM-$group" 2>/dev/null || echo 1)"
      echo "$(date '+%F %T') Session of group $group over (simulator exit $code)"
    done
    echo "$(date '+%F %T') Round over; next one in $((PAUSE / 60)) minutes"
    sleep "$PAUSE"
    round || { echo "$(date '+%F %T') Round failed; trying again in a minute"; sleep 60; }
  done
fi
