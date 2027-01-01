#!/bin/bash
# The Archipelago releases of the gateway's image (AP_RELEASES: "<version>@<commit> …"), in the Dockerfile's
# steps. The first one's packages go into the system's Python, the others' into a .venv of their own.
#   install  the release and its packages as locked (archipelago/requirements-<version>.lock, .git.txt), nothing beyond
#            (--no-deps); how the locks are made: .docs/OPERATIONS.md, "Updating Archipelago"
#   check    without network: Archipelago's own updater finds every requirement satisfied and changes nothing
#   newer    what is kept newer on purpose than Archipelago's pin (.newer.lock: the CA bundle)
set -euo pipefail
locks=/tmp/install

packages() { "$python" -m pip --disable-pip-version-check "$@"; }

install() {
  git clone -q --depth 1 --branch "$version" https://github.com/ArchipelagoMW/Archipelago.git "$home"
  cd "$home"
  local head; head="$(git rev-parse HEAD)"
  if [[ -n "$commit" && "$head" != "$commit" ]]; then
    echo "Archipelago $version is $head, not $commit: its commit goes with its version" >&2; exit 1
  fi
  rm -rf .git
  if [[ "$python" != python ]]; then python -m venv .venv; fi
  packages install --no-cache-dir --require-hashes --no-deps -r "$lock.lock"
  if [[ -f "$lock.git.txt" ]]; then
    # These can't carry a hash: named by their commit
    if grep -vE '^[[:space:]]*(#|$)' "$lock.git.txt" | grep -vE '@[0-9a-f]{40}([[:space:]]*(#.*)?)?$'; then
      echo "$lock.git.txt: each line must end in its commit (@ and 40 hex digits)" >&2; exit 1
    fi
    packages install --no-cache-dir --no-deps -r "$lock.git.txt"
  fi
  # Otherwise Archipelago tries to build them at run time
  "$python" -m Cython.Build.Cythonize -b -i _speedups.pyx
}

check() {
  cd "$home"
  packages freeze --all > /tmp/installed.txt
  "$python" -c 'import sys, ModuleUpdate as m
ok = callable(getattr(m, "update_command", None)) and not getattr(m, "update_ran", True)
ok or sys.exit("ModuleUpdate.py is not as this check expects (update_command, update_ran): look at it again")
m.update_command = lambda *a, **k: sys.exit("The lock misses a requirement of Archipelago or of a world")
m.update(yes=True)'
  packages freeze --all | diff /tmp/installed.txt -
}

newer() {
  if [[ -f "$lock.newer.lock" ]]; then
    packages install --no-cache-dir --require-hashes --no-deps -r "$lock.newer.lock"
  fi
}

python=
for release in $AP_RELEASES; do
  version="${release%%@*}" commit="${release#"${release%%@*}"}"; commit="${commit#@}"
  home="/opt/archipelago/$version" lock="$locks/requirements-$version"
  if [[ -z "$python" ]]; then python=python; else python="$home/.venv/bin/python"; fi
  echo "== $1: Archipelago $version"
  [[ -f "$lock.lock" ]] || { echo "archipelago/requirements-$version.lock is missing" >&2; exit 1; }
  ( "$1" )
done
