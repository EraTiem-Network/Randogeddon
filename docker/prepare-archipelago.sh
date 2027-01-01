#!/bin/bash
# Each Archipelago release of the gateway's image as the gateway runs it (the Dockerfile's gateway stage, as root; the
# repository's archipelago/ and apworlds/ under /tmp/ours).
#
# The container's root is read-only. Archipelago, which would move to the home directory where it can't write its own,
# is told that it can (Utils.user_path); what it does write is outside: logs/ and custom_worlds/ lead to
# /var/lib/archipelago, a volume. custom_worlds/ is the gateway's to fill, its group's to read (setgid); the logs of
# other sessions its processes may not read. An added file can't stand in for a module either: the gateway runs Python
# with PYTHONSAFEPATH, and randogeddon.pth puts the working directory last
set -euo pipefail
ours=/tmp/ours

site() {
  install -m 644 "$ours/archipelago/confine.py" "$1/"
  echo 'import os, sys; sys.flags.safe_path and sys.path.append(os.getcwd())' > "$1/randogeddon.pth"
}
site /usr/local/lib/python3.12/site-packages

for home in /opt/archipelago/*/; do
  cd "$home"
  python=python
  if [[ -d .venv ]]; then python="$PWD/.venv/bin/python"; site .venv/lib/python3.12/site-packages; fi
  worlds=/var/lib/archipelago/worlds/$(basename "$home")
  install -d -o randogeddon -g archipelago -m 2750 "$worlds"
  rm -rf custom_worlds
  ln -s "$worlds" custom_worlds
  ln -s /var/lib/archipelago/logs logs
  touch host.yaml
  # The same line in every release; another one is to be looked at
  grep -c 'elif os.access(local_path(), os.W_OK) and' Utils.py | grep -qx 1
  sed -i 's/elif os.access(local_path(), os.W_OK) and/elif True and/' Utils.py
  for script in serve room_info list_games game_guides spoiler_run logic_run seed_info pack_sprites generate_run \
      own_worlds zygote; do
    install -m 644 "$ours/archipelago/$script.py" .
  done
  # Our own worlds next to the bundled ones: Lockageddon, and World Locks as a sealed .apworld
  cp -R "$ours/apworlds/lockageddon" worlds/ && chmod -R u=rwX,go=rX worlds/lockageddon
  "$python" -m zipfile -c worlds/world_locks.apworld "$ours/apworlds/world_locks"
  "$python" -m compileall -q -j 0 .
done
