#!/usr/bin/env bash
# PopTracker spike (2026-12-03): runs a pinned PopTracker without a screen on a copy of a pack, with one of the spike's
# Lua files put in front of the pack's own scripts/init.lua (renamed scripts/rg_pack_init.lua), and sums up its
# RG-STATE lines (AccessibilityLevel: 0 none, 1 partial, 3 inspect, 5 sequence break, 6 normal, 7 cleared).
#
#   run.sh <poptracker dir> <pack dir> <items|archipelago> <seconds> [poptracker args...]
#
# PopTracker: the release poptracker_0-36-0_ubuntu-22-04-x86_64.tar.xz (sha256 497c0e18…0954). Its SDL2, SDL2_image and
# SDL2_ttf libraries from Debian's packages, their folder in LD_LIBRARY_PATH. Example with the stand-in server:
#   python3 fake_ap.py "Ship of Harkinian" 1,2,3 12,13 45 &
#   run.sh ~/poptracker ~/packs/soh archipelago 35 --ap-host ws://127.0.0.1:38281 --ap-slot Tester --ap-password x
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
poptracker=$(cd "$1" && pwd); src=$2; mode=$3; seconds=$4; shift 4
work=$(mktemp -d); pack="$work/pack"; home="$work/home"
cp -r "$src" "$pack"
mv "$pack/scripts/init.lua" "$pack/scripts/rg_pack_init.lua"
cp "$here/$mode.lua" "$pack/scripts/init.lua"
# No question about update checks on the first start (a settings file of its own, no autosave from an earlier run)
mkdir -p "$home/.config/PopTracker"
echo '{"check_for_updates": false, "format_version": 1}' > "$home/.config/PopTracker/PopTracker.json"
cd "$poptracker"
HOME="$home" SDL_VIDEODRIVER=dummy SDL_AUDIODRIVER=dummy timeout "$seconds" ./poptracker "$@" "$pack" > "$work/out.txt" 2>&1 || true
grep -o "RG-FILES.*" "$work/out.txt" | cut -c1-400 || true
grep "^RG-STATE" "$work/out.txt" | python3 -I -c '
import collections, json, sys
for line in sys.stdin:
    _, tag, states = line.split(" ", 2)
    d = json.loads(states)
    print(tag, len(d), "sections", sorted(collections.Counter(v[0] for v in d.values()).items()))'
echo "log: $work/out.txt"
