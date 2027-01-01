#!/bin/bash
# Each Archipelago release of the gateway's image as the gateway runs it (the Dockerfile's gateway stage, as root; the
# repository's archipelago/ and apworlds/ under /tmp/ours).
#
# Archipelago moves to the home directory where it can't write its own. So that is its group's to write, but root's and
# sticky (1775): its user can add files (host.yaml's rewrite) but not replace what is root's (the code, the scripts).
# An added file can't stand in for a module either: the gateway runs Python with PYTHONSAFEPATH, and randogeddon.pth
# puts the working directory last. custom_worlds/ is the gateway's to fill, its group's to read (setgid). logs/ is
# outside /opt, which all of its processes read: the logs of other sessions they may not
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
  mkdir -p custom_worlds
  ln -s /var/log/archipelago logs
  touch host.yaml
  chown root:archipelago . && chmod 1775 .
  chown randogeddon:archipelago custom_worlds && chmod 2750 custom_worlds
  for script in serve room_info list_games game_guides spoiler_run logic_run seed_info pack_sprites generate_run \
      own_worlds zygote; do
    install -m 644 "$ours/archipelago/$script.py" .
  done
  # Our own worlds next to the bundled ones: Lockageddon, and World Locks as a sealed .apworld
  cp -R "$ours/apworlds/lockageddon" worlds/ && chmod -R u=rwX,go=rX worlds/lockageddon
  "$python" -m zipfile -c worlds/world_locks.apworld "$ours/apworlds/world_locks"
  "$python" -m compileall -q -j 0 .
done
