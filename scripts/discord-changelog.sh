#!/usr/bin/env bash
# Posts a version's short changelog into Discord: for each language its section of discord/CHANGELOG.<language>.md as
# one message into that language's forum post (a thread of a Discord forum channel), through a webhook of the forum
# channel; run in WSL from the repository (publish-bridge.sh does, for a release, right after it created the GitHub
# release):
#   ./scripts/discord-changelog.sh <version> [--check | --dry-run] [de|en ...]
# Without a language both. --check: only the checks (the version's section there and not empty, its message at most
# 2000 characters); --dry-run: the checks, then what would be posted, nothing sent. A failing check in one language
# posts nothing in any.
# Settings from the environment (set there, even empty), or else from the deploy's ~/.config/randogeddon/deploy.env
# (DEPLOY_SETTINGS):
# - DISCORD_CHANGELOG_WEBHOOK: the forum channel's webhook, https:// (http://127.0.0.1: or http://localhost: for a
#   local stand-in). A secret: never printed and never on a command line (curl reads it from a file of its own).
#   Without it nothing is checked or posted (exit 0).
# - DISCORD_CHANGELOG_POST_DE, DISCORD_CHANGELOG_POST_EN: each language's forum post, its thread ID (digits); a
#   language without one is left out.
# The forum channel's webhook and the two forum posts are made once in Discord by hand; this script never makes a post.
# The files (in DISCORD_CHANGELOG_DIR, default discord): what comes before the first line starting with "## " is the
# file's own note, never posted; a version's section runs from the line "## <version>" to the next line starting with
# "## ", newest first. The message is the line "## Randogeddon <version>" and the section's text as it is (Discord
# markdown; blank lines at its start and end dropped, every \r removed). Nobody is pinged and links don't unfold.
# Needs curl and python3 (the message's characters and the request's JSON).
set -euo pipefail
cd "$(dirname "$0")/.."

version="${1:?the version}"
shift
[[ "$version" =~ ^[0-9A-Za-z.+-]+$ ]] || { echo "$version isn't a version"; exit 1; }
mode="" languages=()
for arg; do
  case "$arg" in
    --check | --dry-run)
      [[ -z "$mode" || "$mode" == "$arg" ]] || { echo "Either --check or --dry-run, not both"; exit 1; }
      mode="$arg"
      ;;
    de | en) [[ " ${languages[*]} " == *" $arg "* ]] || languages+=("$arg") ;;
    *) echo "Unknown argument $arg (--check, --dry-run, de, en)"; exit 1 ;;
  esac
done
[[ ${#languages[@]} -gt 0 ]] || languages=(de en)

# The settings the environment doesn't have from the deploy's settings file; the environment's own win
names=(DISCORD_CHANGELOG_WEBHOOK DISCORD_CHANGELOG_POST_DE DISCORD_CHANGELOG_POST_EN)
declare -A given=()
for name in "${names[@]}"; do [[ -z "${!name+set}" ]] || given[$name]="${!name}"; done
settings="${DEPLOY_SETTINGS:-$HOME/.config/randogeddon/deploy.env}"
if [[ -r "$settings" ]]; then source "$settings"; fi
for name in "${!given[@]}"; do printf -v "$name" '%s' "${given[$name]}"; done
webhook="${DISCORD_CHANGELOG_WEBHOOK:-}"
declare -A posts=([de]="${DISCORD_CHANGELOG_POST_DE:-}" [en]="${DISCORD_CHANGELOG_POST_EN:-}")
dir="${DISCORD_CHANGELOG_DIR:-discord}"

[[ -n "$webhook" ]] || { echo "No DISCORD_CHANGELOG_WEBHOOK: the changelog isn't posted to Discord"; exit 0; }
# The address itself is never printed; it goes into curl's config file in quotes, so nothing that would end them
case "$webhook" in
  https://* | http://127.0.0.1:* | http://localhost:*) ;;
  *) echo "DISCORD_CHANGELOG_WEBHOOK isn't an https:// address: the changelog isn't posted to Discord"; exit 1 ;;
esac
unfit='[[:space:][:cntrl:]"\#]'
[[ ! "$webhook" =~ $unfit ]] \
  || { echo "DISCORD_CHANGELOG_WEBHOOK holds spaces, quotes, backslashes or a #: the changelog isn't posted to Discord"; exit 1; }
command -v python3 >/dev/null || { echo "python3 isn't installed here: the changelog isn't posted to Discord"; exit 1; }
[[ -n "$mode" ]] || command -v curl >/dev/null || { echo "curl isn't installed here: the changelog isn't posted to Discord"; exit 1; }

out="$(mktemp -d)"
trap 'rm -rf "$out"' EXIT

# The version's message from a file: its JSON request into the third argument, its number of characters on stdout;
# exit 3 without the section, 4 with an empty one, 5 if the file isn't UTF-8
message() {
  python3 - "$@" <<'PY'
import json, sys
path, version, target = sys.argv[1:4]
try:
    with open(path, encoding="utf-8-sig", newline="") as file:
        lines = file.read().replace("\r", "").split("\n")
except UnicodeDecodeError:
    sys.exit(5)
start = next((i for i, line in enumerate(lines) if line.rstrip() == "## " + version), None)
if start is None:
    sys.exit(3)
end = next((i for i in range(start + 1, len(lines)) if lines[i].startswith("## ")), len(lines))
section = lines[start + 1:end]
while section and not section[0].strip():
    section.pop(0)
while section and not section[-1].strip():
    section.pop()
if not section:
    sys.exit(4)
text = "## Randogeddon " + version + "\n" + "\n".join(section)
with open(target, "w", encoding="utf-8") as request:
    json.dump({"content": text, "allowed_mentions": {"parse": []}, "flags": 4}, request)
print(len(text))
PY
}

# Every language checked before anything is posted in any
chosen=() failed=""
declare -A counts=()
for language in "${languages[@]}"; do
  post="${posts[$language]}" upper="${language^^}"
  if [[ -z "$post" ]]; then
    echo "No DISCORD_CHANGELOG_POST_$upper: the $language changelog is left out"
    continue
  fi
  [[ "$post" =~ ^[0-9]+$ ]] \
    || { echo "DISCORD_CHANGELOG_POST_$upper isn't a forum post's ID (digits only): the changelog isn't posted to Discord"; exit 1; }
  file="$dir/CHANGELOG.$language.md"
  if [[ ! -r "$file" ]]; then
    echo "$file isn't there: no $language changelog of $version for Discord"
    failed=1
    continue
  fi
  status=0
  count="$(message "$file" "$version" "$out/$language.json")" || status=$?
  case "$status" in
    0)
      if (( count > 2000 )); then
        echo "$file: the message of $version is $count characters, Discord takes at most 2000"
        failed=1
      else
        chosen+=("$language")
        counts[$language]="$count"
      fi
      ;;
    3) echo "$file has no section \"## $version\""; failed=1 ;;
    4) echo "$file's section \"## $version\" is empty"; failed=1 ;;
    5) echo "$file isn't UTF-8"; failed=1 ;;
    *) echo "$file couldn't be read (python3: $status)"; failed=1 ;;
  esac
done
[[ -z "$failed" ]] || { echo "Nothing of $version is posted to Discord"; exit 1; }
if [[ ${#chosen[@]} -eq 0 ]]; then
  echo "No forum post for ${languages[*]}: the changelog of $version isn't posted to Discord"
  exit 0
fi

if [[ "$mode" == --check ]]; then
  for language in "${chosen[@]}"; do echo "the $language changelog of $version for Discord: ${counts[$language]} characters"; done
  exit 0
fi
if [[ "$mode" == --dry-run ]]; then
  for language in "${chosen[@]}"; do
    echo "would post $version into the $language forum post: ${counts[$language]} characters"
  done
  exit 0
fi

# One message a language into its forum post; ?wait=true makes Discord answer with the message or the error
separator="?"
[[ "$webhook" != *\?* ]] || separator="&"
for language in "${chosen[@]}"; do
  (umask 077 && printf 'url = "%s%swait=true&thread_id=%s"\n' "$webhook" "$separator" "${posts[$language]}" > "$out/curl")
  status=0
  code="$(curl -sS --max-time 30 -K "$out/curl" -o "$out/answer" -w '%{http_code}' -H 'Content-Type: application/json' \
    --data-binary @"$out/$language.json" 2> "$out/error")" || status=$?
  rm -f "$out/curl"
  if [[ "$status" -ne 0 ]]; then
    error="$(head -c 300 "$out/error")"
    echo "not posted ($language): curl failed ($status) ${error//"$webhook"/<the webhook>}"
    failed=1
  elif [[ "$code" == 2?? ]]; then
    echo "posted the changelog of $version into its forum post ($language)"
  else
    # Discord's error text, its first 300 characters on one line
    answer="$(python3 -c 'import sys; print(open(sys.argv[1], encoding="utf-8", errors="replace").read()[:300]
      .replace("\n", " "))' "$out/answer")"
    echo "not posted ($language): $code ${answer//"$webhook"/<the webhook>}"
    failed=1
  fi
  rm -f "$out/answer" "$out/error"
done
[[ -z "$failed" ]] || exit 1
