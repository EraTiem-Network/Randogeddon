#!/usr/bin/env bash
# Publishes Randogeddon Bridge's builds of a release, exactly as its tracker image serves them; run in WSL from the
# repository (deploy.sh does, for a release):
#   ./scripts/publish-bridge.sh <version> <tracker image> [--dry-run | --check]
# First, always: the image's builds are the version's, all in its checksums, and the checksums signed with the key of
# this checkout's bridge/signing-key.pub (ssh-keygen); else nothing is published.
# - Artifact Keeper at BRIDGE_REGISTRY (https:// only, e.g. https://registry.example.org; deploy.sh passes it on from
#   its settings), the generic repository `randogeddon-bridge`, as <version>/<file> with SHA256SUMS. The token of an
#   account that may write there is read from ~/.config/randogeddon/bridge-publish.token (BRIDGE_TOKEN_FILE); without it
#   or without BRIDGE_REGISTRY, nothing is published there.
# - A GitHub release v<version> (gh, logged in, needed for every version), its notes the version's section of
#   CHANGELOG.md (without one nothing is published); left alone if it exists. From 1.0.0 on a release with the same
#   files; before, a pre-release without files.
# - A release v<version> on the forge (Forgejo) at FORGE_URL (https:// only), in FORGE_REPOSITORY (owner/name), its
#   title and notes the version's of CHANGELOG.md, with files as on GitHub; left alone if it exists. The token of an
#   account that may write releases is read from ~/.config/randogeddon/forge-release.token (FORGE_TOKEN_FILE); without
#   one of the three there is none.
# The GitHub repository is the forge's mirror: a tag that isn't there yet is waited for (5 min).
# The version's short changelog for Discord (.docs/discord/CHANGELOG.<de|en>.md) is checked with the notes before
# anything is published (scripts/discord-changelog.sh <version> --check, its settings DISCORD_CHANGELOG_*; without the
# webhook nothing to check), and never posted here: Discord is told when live runs the version (deploy.sh, a full deploy
# or --switch, with ./scripts/discord-changelog.sh --live <version>).
# A file already in Artifact Keeper is compared with this build's: another build's stops the publishing.
# --dry-run: says what would be uploaded and created, and does neither.
# --check: only the checks (deploy.sh, before it pushes a release's images).
set -euo pipefail
cd "$(dirname "$0")/.."

version="${1:?the version}" image="${2:?the tracker image}" mode="${3:-}"
case "$mode" in
  "" | --dry-run | --check) ;;
  *) echo "Unknown option $mode (--dry-run, --check)"; exit 1 ;;
esac
dry=""
[[ "$mode" != --dry-run ]] || dry=1
REGISTRY="${BRIDGE_REGISTRY:-}"
# The publishing token goes there: never over plain http
[[ -z "$REGISTRY" || "$REGISTRY" == https://* ]] || { echo "BRIDGE_REGISTRY isn't an https:// address: not publishing there"; exit 1; }
command -v ssh-keygen >/dev/null || { echo "ssh-keygen isn't installed here (openssh-client): the builds' signature can't be checked"; exit 1; }
FORGE="${FORGE_URL:-}"
FORGE="${FORGE%/}"
[[ -z "$FORGE" || "$FORGE" == https://* ]] || { echo "FORGE_URL isn't an https:// address: not publishing"; exit 1; }
[[ -z "$FORGE" || "${FORGE_REPOSITORY:-}" =~ ^[A-Za-z0-9._-]+/[A-Za-z0-9._-]+$ ]] \
  || { echo "FORGE_REPOSITORY isn't owner/name: not publishing"; exit 1; }
FORGE_TOKEN="${FORGE_TOKEN_FILE:-$HOME/.config/randogeddon/forge-release.token}"
REPOSITORY="${BRIDGE_REPOSITORY:-randogeddon-bridge}"
TOKEN_FILE="${BRIDGE_TOKEN_FILE:-$HOME/.config/randogeddon/bridge-publish.token}"
# The GitHub repository by name: the deploy's clone (~/rg-deploy) has a local path as its remote, which gh can't place
export GH_REPO="${GH_REPO:-EraTiem-Network/Randogeddon}"

out="$(mktemp -d)" container=""
trap 'rm -rf "$out"; [[ -z "$container" ]] || docker rm -f "$container" >/dev/null 2>&1 || true' EXIT
mkdir "$out/files"
container="$(docker create "$image")"
docker cp "$container:/app/bridge/." "$out/files/" >/dev/null
docker rm "$container" >/dev/null
container=""
built="$(cat "$out/files/VERSION" 2>/dev/null || true)"
[[ "$built" == "$version" ]] || { echo "The image's bridge is ${built:-missing}, not $version"; exit 1; }
rm "$out/files/VERSION"
# The image brings its builds, their checksums, the checksums' signature and the public key; every build in the
# checksums, and the signature checked against this checkout's key (the image's own would prove nothing)
compgen -G "$out/files/randogeddon-bridge-*" >/dev/null || { echo "The image has no builds of the bridge"; exit 1; }
[[ -s "$out/files/SHA256SUMS" ]] || { echo "The image has no checksums of the bridge's builds"; exit 1; }
(cd "$out/files" && sha256sum --quiet -c SHA256SUMS) || { echo "The image's checksums don't match its builds"; exit 1; }
for file in "$out"/files/randogeddon-bridge-*; do
  awk '{ sub(/^\*/, "", $2); print $2 }' "$out/files/SHA256SUMS" | grep -xF "$(basename "$file")" >/dev/null \
    || { echo "$(basename "$file") isn't in the image's checksums"; exit 1; }
done
[[ -s "$out/files/SHA256SUMS.sig" ]] \
  || { echo "The image's checksums aren't signed (built without the signing key): not publishing $version"; exit 1; }
ssh-keygen -Y verify -q -f bridge/signing-key.pub -I bridge@randogeddon -n randogeddon-bridge \
  -s "$out/files/SHA256SUMS.sig" < "$out/files/SHA256SUMS" >/dev/null \
  || { echo "The image's signature doesn't check out against bridge/signing-key.pub: not publishing $version"; exit 1; }
cmp -s "$out/files/signing-key.pub" bridge/signing-key.pub \
  || { echo "The image's signing-key.pub isn't bridge/signing-key.pub: not publishing $version"; exit 1; }
echo "== The bridge's builds of $version are signed with the key of bridge/signing-key.pub"
# The version's part of the changelog, the GitHub release's notes: from its heading to the next one. Checked before
# anything is published (and with --check, before a release's images are pushed)
awk -v heading="### $version:" '
  index($0, heading) == 1 { found = 1; next }
  found && (/^### / || /^## /) { exit }
  found { print }
' CHANGELOG.md > "$out/notes"
grep -q '[^[:space:]]' "$out/notes" || { echo "CHANGELOG.md has no section \"### $version:\" (or it is empty): no notes for its release; not publishing $version"; exit 1; }
# And its short changelog for Discord, in each language with a forum post (nothing to check without the webhook)
./scripts/discord-changelog.sh "$version" --check || { echo "Not publishing $version"; exit 1; }
[[ "$mode" != --check ]] || exit 0
files=("$out"/files/*)
# The GitHub release is made with gh, for every version: without it nothing is published, not half
if [[ -z "$dry" ]] && ! command -v gh >/dev/null; then
  echo "gh isn't installed here: no GitHub release v$version, so nothing is published (install and log in, then run this script again)"
  exit 1
fi

echo "== The bridge's builds to $REGISTRY ($REPOSITORY/$version/)"
if [[ -n "$dry" ]]; then
  for file in "${files[@]}"; do echo "would upload $(basename "$file") ($(stat -c %s "$file") bytes)"; done
elif [[ -z "$REGISTRY" ]]; then
  echo "No BRIDGE_REGISTRY: not published there"
elif [[ -r "$TOKEN_FILE" ]]; then
  # The token in a header file (never on a command line, where other processes could see it)
  (umask 077 && printf 'Authorization: Bearer %s\n' "$(tr -d '\r\n' < "$TOKEN_FILE")" > "$out/auth")
  for file in "${files[@]}"; do
    url="$REGISTRY/api/v1/repositories/$REPOSITORY/artifacts/$version/$(basename "$file")"
    status="$(curl -sS -o "$out/answer" -w '%{http_code}' -H @"$out/auth" -H 'Content-Type: application/octet-stream' \
      -T "$file" "$url")"
    case "$status" in
      2??) echo "uploaded $(basename "$file")" ;;
      409)
        # There already: this build's file, or another build's (the version published before from another image),
        # which would leave the checksums and the builds from different builds
        there="$(curl -sS -o "$out/there" -w '%{http_code}' -H @"$out/auth" "$url" || true)"
        if [[ "$there" == 2?? ]] && cmp -s "$out/there" "$file"; then
          echo "$(basename "$file") is there already, the same"
        elif [[ "$there" == 2?? ]]; then
          echo "$(basename "$file") is there already, but another one: sha256 $(sha256sum < "$out/there" | cut -d' ' -f1) there, $(sha256sum < "$file" | cut -d' ' -f1) here; not publishing over it"
          exit 1
        else
          echo "$(basename "$file") is there already; it couldn't be fetched to compare ($there): check it by hand"
        fi
        ;;
      *) echo "$(basename "$file"): $status $(head -c 300 "$out/answer")"; exit 1 ;;
    esac
  done
else
  echo "No token in $TOKEN_FILE: not published there"
fi

# Before 1.0.0 a pre-release, without the files
pre=""
[[ "${version%%.*}" -ge 1 ]] || pre="pre-"

# forge_call <method> <path> <curl's options>: the forge's answer in $out/answer, its status printed
forge_call() {
  local method="$1" path="$2"
  shift 2
  curl -sS -o "$out/answer" -w '%{http_code}' -H @"$out/forge-auth" -X "$method" "$@" \
    "$FORGE/api/v1/repos/$FORGE_REPOSITORY/$path"
}

if [[ -z "$FORGE" ]]; then
  echo "== No FORGE_URL: no release on the forge"
elif [[ ! -r "$FORGE_TOKEN" ]]; then
  echo "== No token in $FORGE_TOKEN: no release on the forge"
elif [[ -n "$dry" ]]; then
  echo "== would create the forge's ${pre}release v$version"
else
  (umask 077 && printf 'Authorization: token %s\n' "$(tr -d '\r\n' < "$FORGE_TOKEN")" > "$out/forge-auth")
  # A release of a tag that isn't there would make one
  status="$(forge_call GET "tags/v$version")"
  [[ "$status" == 200 ]] || { echo "The tag v$version isn't on the forge ($status): push it first"; exit 1; }
  title="$(grep -m1 -F "### $version:" CHANGELOG.md | tr -d '\r')"
  python3 - "v$version" "${title#\#\#\# }" "$out/notes" "${pre:+1}" > "$out/release.json" <<'PY'
import json, sys
tag, title, notes, pre = sys.argv[1:]
body = open(notes, encoding="utf-8", newline="").read().replace("\r", "").strip()
print(json.dumps({"tag_name": tag, "name": title, "body": body, "prerelease": bool(pre)}))
PY
  status="$(forge_call POST releases -H 'Content-Type: application/json' --data-binary @"$out/release.json")"
  case "$status" in
    201)
      echo "== The forge's ${pre}release v$version"
      if [[ -z "$pre" ]]; then
        id="$(python3 -c 'import json, sys; print(json.load(open(sys.argv[1]))["id"])' "$out/answer")"
        for file in "${files[@]}"; do
          status="$(forge_call POST "releases/$id/assets?name=$(basename "$file")" -F "attachment=@$file")"
          [[ "$status" == 201 ]] || { echo "$(basename "$file") on the forge: $status"; exit 1; }
        done
      fi
      ;;
    409) echo "== The forge's release v$version is there already" ;;
    *) echo "The forge's release v$version: $status $(head -c 300 "$out/answer")"; exit 1 ;;
  esac
fi

# The forge's push mirror brings the tag to GitHub
if [[ -z "$dry" ]]; then
  for try in {1..30}; do
    if gh api "repos/$GH_REPO/git/ref/tags/v$version" >/dev/null 2>&1; then break; fi
    (( try < 30 )) || { echo "The tag v$version isn't on GitHub (the forge's push mirror brings it): run this again once it is"; exit 1; }
    (( try > 1 )) || echo "Waiting for the tag v$version on GitHub"
    sleep 10
  done
fi
if ! command -v gh >/dev/null; then
  echo "== gh isn't installed here: no GitHub release v$version (install and log in, then run this script again)"
  [[ -n "$dry" ]] || exit 1
elif gh release view "v$version" >/dev/null 2>&1; then
  echo "== The GitHub ${pre}release v$version is there already"
elif [[ -n "$pre" ]]; then
  if [[ -n "$dry" ]]; then
    echo "== would create the GitHub pre-release v$version: $(wc -l < "$out/notes") lines of notes, no files"
  else
    echo "== The GitHub pre-release v$version"
    gh release create "v$version" --verify-tag --prerelease --title "Randogeddon $version" --notes-file "$out/notes"
  fi
elif [[ -n "$dry" ]]; then
  echo "== would create the GitHub release v$version: $(wc -l < "$out/notes") lines of notes, ${#files[@]} files"
else
  echo "== The GitHub release v$version"
  gh release create "v$version" --verify-tag --title "Randogeddon $version" --notes-file "$out/notes" "${files[@]}"
fi
