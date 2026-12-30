#!/usr/bin/env bash
# The live server's daily database dump (installed by scripts/deploy.sh as /usr/local/sbin/randogeddon-backup, run by
# randogeddon-backup.timer): /srv/backups/randogeddon-<time>-daily.sql.gz, the daily ones older than KEEP_DAYS deleted.
# The dumps before an update (…-before-<tag>.sql.gz, deploy.sh's switch: randogeddon-backup before-<tag>) are kept as long
# as the daily ones; only a daily run deletes. Restoring: .docs/OPERATIONS.md.
# The uploaded APWorlds and tracker packs (some 100 MB that seldom change) are in a dump of their own,
# randogeddon-library-<state>.sql.gz: made when there is none of their state, kept KEEP_DAYS after its last use. The
# packs as prepared are in none: the gateway makes them from the uploaded ones.
set -euo pipefail
KEEP_DAYS="${KEEP_DAYS:-14}"
# The end of the dump's name
name="${1:-daily}"
[[ "$name" =~ ^[A-Za-z0-9._-]+$ ]] || { echo "Not a dump's name: '$name'" >&2; exit 1; }
cd /srv/randogeddon
umask 077
mkdir -p /srv/backups
chmod 700 /srv/backups

part=""
trap 'if [[ -n "$part" ]]; then rm -f "$part"; fi' EXIT

# dump_to <file> <pg_dump's options>: written under a temporary name, which goes whatever happens; the dump's own name
# only once it is whole. Without owners and rights: the roles and their rights are made at every start, so a restore
# that stops at the first error works on a server whose roles are named otherwise too
dump_to() {
  local dump="$1"
  shift
  part="$dump.part"
  if ! docker compose exec -T postgres pg_dump -U randogeddon --no-owner --no-privileges "$@" randogeddon </dev/null \
    | gzip > "$part"; then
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

dump_to "/srv/backups/randogeddon-$(date +%Y%m%d-%H%M%S)-$name.sql.gz" \
  --exclude-table-data=library_files --exclude-table-data=library_file_parts \
  --exclude-table-data=prepared_packs --exclude-table-data=prepared_pack_parts

# None before 0.27.5 (schema 35), nor of an empty library
if [[ -n "$(query "SELECT to_regclass('public.library_files')")" ]]; then
  state="$(query "SELECT left(md5(string_agg(folder || '/' || name || ' ' || hash, ',' ORDER BY folder, name)), 12)
    FROM library_files")"
  library="/srv/backups/randogeddon-library-$state.sql.gz"
  if [[ -z "$state" ]]; then
    :
  elif [[ -f "$library" ]]; then
    touch "$library"
  else
    dump_to "$library" --data-only --table=library_files --table=library_file_parts
  fi
fi

if [[ "$name" == daily ]]; then
  # A run that was killed outright (no trap) leaves its .part: gone after a day
  find /srv/backups -name 'randogeddon-*.sql.gz.part' -mtime +0 -delete
  find /srv/backups -name 'randogeddon-*.sql.gz' -mtime +"$KEEP_DAYS" -delete
fi
