#!/bin/sh
# The gateway's start in its image (Dockerfile, target gateway): the Elixir gateway's release (/app/gateway,
# since 0.26.11), under tini (process 1, the image's ENTRYPOINT). docker-compose.yml starts it as root holding only
# CAP_SETUID, CAP_SETGID and CAP_KILL, with no-new-privileges. It becomes the gateway's own user (randogeddon, in
# Archipelago's group too) at once and keeps just those three, as ambient capabilities: the gateway starts each of
# Archipelago's processes as Archipelago's own user (archipelago: AP_RUN_AS) with every capability dropped (setpriv),
# and ends and pauses them across the two users (CAP_KILL). Another user can't read the gateway's environment (the
# database login, the internal token) or its memory. Started as any other user (docker run --user), the gateway runs as
# that one, and Archipelago's processes with it, as before.
# Without arguments the release starts in the foreground (`bin/gateway start`); with them, they are the release's own
# command (e.g. `version`). Every start is an exec: tini's signals (docker stop's SIGTERM) reach the gateway itself.
set -eu

# What the gateway makes is its own and its group's: nobody else's, Archipelago's user's only where the gateway
# gives it (its group's folders, setgid)
umask 0007

if [ "$#" -eq 0 ]; then
  set -- start
fi

if [ "$(id -u)" != 0 ]; then
  exec /app/gateway/bin/gateway "$@"
fi

# Root without the three (a compose file of before, without cap_add): it couldn't become the gateway's user
caps=$(sed -n 's/^CapEff:[[:space:]]*//p' /proc/self/status)
# CAP_KILL (5), CAP_SETGID (6), CAP_SETUID (7)
if [ $((0x$caps & 0xe0)) -ne $((0xe0)) ]; then
  echo "The gateway's container needs cap_add: [SETUID, SETGID, KILL] (see docker-compose.yml)" >&2
  exit 1
fi

# /tmp is a volume, so what a stopped gateway left there is still in it: each user's own is that user's to delete, in
# the gateway's folder once Archipelago's user may (no process of theirs runs yet; find follows no link)
as() { user=$1; shift; setpriv --reuid="$user" --regid="$user" --init-groups --inh-caps=-all -- "$@" || true; }
as randogeddon find /tmp/randogeddon -type d -user randogeddon -exec chmod g+rwx {} + 2>/dev/null
as archipelago find /tmp -mindepth 1 -delete 2>/dev/null
as randogeddon find /tmp -mindepth 1 -delete 2>/dev/null

# No crash dump of the Erlang runtime: it would be the gateway's memory, its secrets with it
export AP_RUN_AS=archipelago HOME=/home/randogeddon ERL_CRASH_DUMP_SECONDS=0
exec setpriv --reuid=randogeddon --regid=randogeddon --init-groups \
  --inh-caps=-all,+setuid,+setgid,+kill --ambient-caps=-all,+setuid,+setgid,+kill \
  -- /app/gateway/bin/gateway "$@"
