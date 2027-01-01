#!/usr/bin/env bash
# The live server's daily database dump (installed by scripts/deploy.sh as /usr/local/sbin/randogeddon-backup, run by
# randogeddon-backup.timer): /srv/backups/randogeddon-<time>-daily.sql.gz, the daily ones older than KEEP_DAYS deleted.
# The dumps before an update (…-before-<tag>.sql.gz, deploy.sh's switch: randogeddon-backup before-<tag>) are kept as long
# as the daily ones; only a daily run deletes. Restoring: .docs/OPERATIONS.md.
# What seldom changes is in dumps of its own: the uploaded APWorlds and tracker packs (some 100 MB) in
# randogeddon-library-<state>.sql.gz, the sessions' files and saves in randogeddon-sessions-<state>.sql.gz. Each is made
# when there is none of its state and kept KEEP_DAYS after its last use; a dump's last line names those that belong to
# it. The packs as prepared are in none: the gateway makes them from the uploaded ones.
set -euo pipefail
# A query that fails in a $(…) ends the run too: it must never count as "no files"
shopt -s inherit_errexit
KEEP_DAYS="${KEEP_DAYS:-14}"
# The end of the dump's name
name="${1:-daily}"
[[ "$name" =~ ^[A-Za-z0-9._-]+$ ]] || { echo "Not a dump's name: '$name'" >&2; exit 1; }
cd /srv/randogeddon
umask 077
mkdir -p /srv/backups
chmod 700 /srv/backups

part=""
# What the panel tells the Administrators of the nightly dump: made_at or failed_at is now
record() {
  if [[ "$name" == daily && -n "$(query "SELECT to_regclass('public.nightly_dump')")" ]]; then
    query "INSERT INTO nightly_dump (id, $1) VALUES (1, extract(epoch FROM now()) * 1000)
      ON CONFLICT (id) DO UPDATE SET $1 = EXCLUDED.$1" >/dev/null
  fi
}
at_end() {
  local status=$?
  if [[ -n "$part" ]]; then rm -f "$part"; fi
  if (( status != 0 )); then record failed_at || true; fi
}
trap at_end EXIT

# What a dump ends with (a comment)
note=""
# dump_to <file> <pg_dump's options>: written under a temporary name, which goes whatever happens; the dump's own name
# only once it is whole. Without owners and rights: the roles and their rights are made at every start, so a restore
# that stops at the first error works on a server whose roles are named otherwise too
dump_to() {
  local dump="$1"
  shift
  part="$dump.part"
  if ! { docker compose exec -T postgres pg_dump -U randogeddon --no-owner --no-privileges "$@" randogeddon </dev/null \
    && if [[ -n "$note" ]]; then echo "$note"; fi; } | gzip > "$part"; then
    echo "The dump failed (pg_dump or gzip): nothing kept" >&2
    exit 1
  fi
  # Whole: a sound gzip, and pg_dump's own last lines are in it (a dump cut off anywhere lacks them)
  if [[ ! -s "$part" ]] || ! gzip -t "$part" \
    || [[ "$(gzip -dc "$part" | tail -n 10)" != *"-- PostgreSQL database dump complete"* ]]; then
    echo "The dump isn't whole: nothing kept" >&2
    exit 1
  fi
  mv "$part" "$dump"
  echo "Dumped to $dump ($(du -h "$dump" | cut -f1))"
}

query() { docker compose exec -T postgres psql -X -U randogeddon -d randogeddon -v ON_ERROR_STOP=1 -tAc "$1" </dev/null; }

# own_dump <library or sessions> <table of files> <its column beside the name>: the name of the dump of their state now;
# nothing for an empty table, or one that isn't there (before 0.27.5, 0.27.3)
own_dump() {
  local table state
  table="$(query "SELECT to_regclass('public.$2')")"
  if [[ -z "$table" ]]; then return; fi
  state="$(query "SELECT left(md5(string_agg($3 || '/' || name || ' ' || hash, ',' ORDER BY $3, name)), 12) FROM $2")"
  if [[ -n "$state" ]]; then echo "randogeddon-$1-$state.sql.gz"; fi
}

# make_own <the dump's name> <its tables>: unless it is there already
make_own() {
  local dump="/srv/backups/$1"
  if [[ -z "$1" ]]; then
    :
  elif [[ -f "$dump" ]]; then
    touch "$dump"
  else
    dump_to "$dump" --data-only --table="$2" --table="$3"
  fi
}

library="$(own_dump library library_files folder)"
sessions="$(own_dump sessions session_files session)"
note="-- Belongs to it: ${library:-(no library)} ${sessions:-(no session files)}"
dump_to "/srv/backups/randogeddon-$(date +%Y%m%d-%H%M%S)-$name.sql.gz" \
  --exclude-table-data=library_files --exclude-table-data=library_file_parts \
  --exclude-table-data=session_files --exclude-table-data=session_file_parts \
  --exclude-table-data=prepared_packs --exclude-table-data=prepared_pack_parts

note=""
make_own "$library" library_files library_file_parts
make_own "$sessions" session_files session_file_parts

record made_at || echo "The panel couldn't be told of this dump" >&2

if [[ "$name" == daily ]]; then
  # A run that was killed outright (no trap) leaves its .part: gone after a day
  find /srv/backups -name 'randogeddon-*.sql.gz.part' -mtime +0 -delete
  find /srv/backups -name 'randogeddon-*.sql.gz' -mtime +"$KEEP_DAYS" -delete
fi
