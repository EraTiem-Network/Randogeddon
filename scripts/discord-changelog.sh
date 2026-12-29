#!/usr/bin/env bash
# Posts the short changelog into Discord: for each language a version's section of .docs/discord/CHANGELOG.<language>.md
# as one message into that language's forum post (a thread of a Discord forum channel), through a webhook of the forum
# channel; run in WSL from the repository. Discord is told when live is updated: deploy.sh runs the --live form once the
# server runs a release and passed the switch's check (a full deploy and --switch); publish-bridge.sh only runs --check,
# before a release is published.
#   ./scripts/discord-changelog.sh --live <version> [--dry-run] [de|en ...]
#   ./scripts/discord-changelog.sh <version> [--check | --dry-run] [de|en ...]
# --live: for each language every version with a section in its file that is newer than the last one posted in that
# language and not newer than <version>, oldest first, each as its own message (so versions live skipped are told
# too); without a last one posted in a language only <version> itself, never the file's history. Without --live the
# version alone. Without a language both. --check: only the checks (the version's section there and not empty, its
# message at most 2000 characters); --dry-run: the checks, then what would be posted, nothing sent. Everything to be
# posted is checked first: a failing check in one language posts nothing in any.
# What was posted last is kept a language in a state file (DISCORD_CHANGELOG_STATE, default
# ~/.config/randogeddon/discord-posted; lines like de=0.24.18), written after each message Discord took; a version
# posted without --live is recorded there too if it is newer than what is there. Versions are compared as versions
# (sort -V: 0.24.9 before 0.24.10, 0.8.2 before 0.8.2.1). A message that fails stops its language's later ones (they
# are sent with the next --live); the other language goes on.
# Settings from the environment (set there, even empty), or else from the deploy's ~/.config/randogeddon/deploy.env
# (DEPLOY_SETTINGS):
# - DISCORD_CHANGELOG_WEBHOOK: the forum channel's webhook, https:// (http://127.0.0.1: or http://localhost: for a
#   local stand-in). A secret: never printed and never on a command line (curl reads it from a file of its own).
#   Without it nothing is checked or posted (exit 0).
# - DISCORD_CHANGELOG_POST_DE, DISCORD_CHANGELOG_POST_EN: each language's forum post, its thread ID (digits); a
#   language without one is left out.
# - DISCORD_CHANGELOG_DIR (default .docs/discord) and DISCORD_CHANGELOG_STATE: where the files and the state file are.
# The forum channel's webhook and the two forum posts are made once in Discord by hand; this script never makes a post.
# The files: what comes before the first line starting with "## " is the file's own note, never posted; a version's
# section runs from the line "## <version>" to the next line starting with "## ", newest first. The message is the line
# "## Randogeddon <version>" and the section's text as it is (Discord markdown; blank lines at its start and end
# dropped, every \r removed). Nobody is pinged and links don't unfold.
# Needs curl and python3 (the message's characters and the request's JSON).
set -euo pipefail
cd "$(dirname "$0")/.."

live=""
if [[ "${1:-}" == --live ]]; then
  live=1
  shift
fi
version="${1:?the version}"
shift
version_form='^[0-9][0-9A-Za-z.+-]*$'
[[ "$version" =~ $version_form ]] || { echo "$version isn't a version"; exit 1; }
mode="" languages=()
for arg; do
  case "$arg" in
    --check | --dry-run)
      [[ -z "$live" || "$arg" == --dry-run ]] || { echo "--live takes --dry-run, not --check"; exit 1; }
      [[ -z "$mode" || "$mode" == "$arg" ]] || { echo "Either --check or --dry-run, not both"; exit 1; }
      mode="$arg"
      ;;
    de | en) [[ " ${languages[*]} " == *" $arg "* ]] || languages+=("$arg") ;;
    *) echo "Unknown argument $arg (--live first, then the version; --check, --dry-run, de, en)"; exit 1 ;;
  esac
done
[[ ${#languages[@]} -gt 0 ]] || languages=(de en)

# The settings the environment doesn't have from the deploy's settings file; the environment's own win
names=(DISCORD_CHANGELOG_WEBHOOK DISCORD_CHANGELOG_POST_DE DISCORD_CHANGELOG_POST_EN DISCORD_CHANGELOG_DIR
  DISCORD_CHANGELOG_STATE)
declare -A given=()
for name in "${names[@]}"; do [[ -z "${!name+set}" ]] || given[$name]="${!name}"; done
settings="${DEPLOY_SETTINGS:-$HOME/.config/randogeddon/deploy.env}"
if [[ -r "$settings" ]]; then source "$settings"; fi
for name in "${!given[@]}"; do printf -v "$name" '%s' "${given[$name]}"; done
webhook="${DISCORD_CHANGELOG_WEBHOOK:-}"
declare -A posts=([de]="${DISCORD_CHANGELOG_POST_DE:-}" [en]="${DISCORD_CHANGELOG_POST_EN:-}")
dir="${DISCORD_CHANGELOG_DIR:-.docs/discord}"
state="${DISCORD_CHANGELOG_STATE:-$HOME/.config/randogeddon/discord-posted}"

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

# Whether the first version is newer than the second, as versions
newer() { [[ "$1" != "$2" && "$(printf '%s\n%s\n' "$1" "$2" | sort -V | tail -1)" == "$1" ]]; }

# The version last posted in a language from the state file (empty: none)
posted() {
  [[ -r "$state" ]] || return 0
  { grep -E "^$1=" "$state" || true; } | tail -1 | cut -d= -f2- | tr -d '\r'
}

# A language's version as the last posted: the state file written anew beside it, then moved in place
record() {
  local next="$state.$$"
  mkdir -p "$(dirname "$state")" || return 1
  { if [[ -r "$state" ]]; then grep -vE "^$1=" "$state" || true; fi; printf '%s=%s\n' "$1" "$2"; } > "$next" \
    || { rm -f "$next"; return 1; }
  mv -f "$next" "$state" || { rm -f "$next"; return 1; }
}

# The versions of a file, one a line: what follows "## " on each line starting with it; exit 5 if it isn't UTF-8
versions() {
  python3 - "$@" <<'PY'
import sys
try:
    with open(sys.argv[1], encoding="utf-8-sig", newline="") as file:
        lines = file.read().replace("\r", "").split("\n")
except UnicodeDecodeError:
    sys.exit(5)
for line in lines:
    if line.startswith("## "):
        print(line.rstrip()[3:])
PY
}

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

# Every language's messages made and checked before anything is posted in any. due: a language's versions to post,
# oldest first; last: its last posted one
chosen=() failed="" quiet=()
declare -A due=() last=() counts=()
for language in "${languages[@]}"; do
  post="${posts[$language]}" upper="${language^^}"
  if [[ -z "$post" ]]; then
    echo "No DISCORD_CHANGELOG_POST_$upper: the $language changelog is left out"
    continue
  fi
  [[ "$post" =~ ^[0-9]+$ ]] \
    || { echo "DISCORD_CHANGELOG_POST_$upper isn't a forum post's ID (digits only): the changelog isn't posted to Discord"; exit 1; }
  # The state isn't needed for the plain check (publish-bridge.sh's): a broken state file never stops a release
  last[$language]=""
  [[ -z "$live" && "$mode" == --check ]] || last[$language]="$(posted "$language")"
  if [[ -n "${last[$language]}" && ! "${last[$language]}" =~ $version_form ]]; then
    echo "$state: the line $language= isn't a version (${last[$language]}): put the version last posted in $language there, or remove the line"
    exit 1
  fi
  file="$dir/CHANGELOG.$language.md"
  if [[ ! -r "$file" ]]; then
    echo "$file isn't there: no $language changelog of $version for Discord"
    failed=1
    continue
  fi
  list=()
  if [[ -n "$live" ]]; then
    # The file's versions between the last posted and this one; this one itself whenever it is newer than the last
    # posted (or none is known), so a missing section of it fails the check
    if [[ -n "${last[$language]}" ]]; then
      status=0
      versions "$file" > "$out/versions" || status=$?
      if [[ "$status" -ne 0 ]]; then
        if [[ "$status" -eq 5 ]]; then echo "$file isn't UTF-8"; else echo "$file couldn't be read (python3: $status)"; fi
        failed=1
        continue
      fi
      while IFS= read -r found; do
        [[ "$found" =~ $version_form && "$found" != "$version" ]] || continue
        if newer "$found" "${last[$language]}" && newer "$version" "$found"; then list+=("$found"); fi
      done < "$out/versions"
    fi
    if [[ -z "${last[$language]}" ]] || newer "$version" "${last[$language]}"; then list+=("$version"); fi
    if [[ ${#list[@]} -eq 0 ]]; then
      quiet+=("$language")
      continue
    fi
    mapfile -t list < <(printf '%s\n' "${list[@]}" | sort -V -u)
  else
    list=("$version")
  fi
  good=()
  for item in "${list[@]}"; do
    status=0
    count="$(message "$file" "$item" "$out/$language.$item.json")" || status=$?
    case "$status" in
      0)
        if (( count > 2000 )); then
          echo "$file: the message of $item is $count characters, Discord takes at most 2000"
          failed=1
        else
          good+=("$item")
          counts[$language/$item]="$count"
        fi
        ;;
      3) echo "$file has no section \"## $item\""; failed=1 ;;
      4) echo "$file's section \"## $item\" is empty"; failed=1 ;;
      5) echo "$file isn't UTF-8"; failed=1 ;;
      *) echo "$file couldn't be read (python3: $status)"; failed=1 ;;
    esac
  done
  if [[ ${#good[@]} -eq ${#list[@]} ]]; then
    chosen+=("$language")
    due[$language]="${good[*]}"
  fi
done
if [[ -n "$failed" ]]; then
  if [[ -n "$live" ]]; then echo "Nothing up to $version is posted to Discord"; else echo "Nothing of $version is posted to Discord"; fi
  exit 1
fi
if [[ -n "$live" && ${#quiet[@]} -gt 0 ]]; then
  for language in "${quiet[@]}"; do
    echo "Nothing new up to $version for the $language forum post: ${last[$language]} was posted there last"
  done
fi
if [[ ${#chosen[@]} -eq 0 ]]; then
  if [[ -z "$live" ]]; then
    echo "No forum post for ${languages[*]}: the changelog of $version isn't posted to Discord"
  elif [[ ${#quiet[@]} -eq 0 ]]; then
    echo "No forum post for ${languages[*]}: the changelog up to $version isn't posted to Discord"
  fi
  exit 0
fi

if [[ "$mode" == --check ]]; then
  for language in "${chosen[@]}"; do
    read -ra items <<<"${due[$language]}"
    for item in "${items[@]}"; do
      echo "the $language changelog of $item for Discord: ${counts[$language/$item]} characters"
    done
  done
  exit 0
fi
if [[ "$mode" == --dry-run ]]; then
  for language in "${chosen[@]}"; do
    read -ra items <<<"${due[$language]}"
    for item in "${items[@]}"; do
      echo "would post $item into the $language forum post: ${counts[$language/$item]} characters"
    done
    newest="${items[${#items[@]}-1]}"
    if [[ -z "${last[$language]}" ]] || newer "$newest" "${last[$language]}"; then
      echo "would record $language=$newest in $state"
    fi
  done
  exit 0
fi

# One message a version into its language's forum post, oldest first; ?wait=true makes Discord answer with the
# message or the error. Each one Discord took is recorded at once; a failing one stops its language's later ones
separator="?"
[[ "$webhook" != *\?* ]] || separator="&"
for language in "${chosen[@]}"; do
  read -ra items <<<"${due[$language]}"
  for i in "${!items[@]}"; do
    item="${items[$i]}"
    (umask 077 && printf 'url = "%s%swait=true&thread_id=%s"\n' "$webhook" "$separator" "${posts[$language]}" > "$out/curl")
    status=0
    code="$(curl -sS --max-time 30 -K "$out/curl" -o "$out/answer" -w '%{http_code}' -H 'Content-Type: application/json' \
      --data-binary @"$out/$language.$item.json" 2> "$out/error")" || status=$?
    rm -f "$out/curl"
    sent=""
    if [[ "$status" -ne 0 ]]; then
      error="$(head -c 300 "$out/error")"
      echo "not posted ($language, $item): curl failed ($status) ${error//"$webhook"/<the webhook>}"
    elif [[ "$code" == 2?? ]]; then
      echo "posted the changelog of $item into its forum post ($language)"
      sent=1
    else
      # Discord's error text, its first 300 characters on one line
      answer="$(python3 -c 'import sys; print(open(sys.argv[1], encoding="utf-8", errors="replace").read()[:300]
        .replace("\n", " "))' "$out/answer")"
      echo "not posted ($language, $item): $code ${answer//"$webhook"/<the webhook>}"
    fi
    rm -f "$out/answer" "$out/error"
    if [[ -z "$sent" ]]; then
      (( i + 1 == ${#items[@]} )) || echo "  nor what follows it in $language: ${items[*]:i+1}"
      failed=1
      break
    fi
    # Recorded as the last posted unless a newer one was posted before (a version posted again without --live)
    if [[ -z "${last[$language]}" ]] || newer "$item" "${last[$language]}"; then
      if record "$language" "$item"; then
        last[$language]="$item"
      else
        echo "  $item couldn't be recorded in $state (above): the next --live posts it again in $language unless it is put there by hand ($language=$item)"
        failed=1
        break
      fi
    fi
  done
done
[[ -z "$failed" ]] || exit 1
