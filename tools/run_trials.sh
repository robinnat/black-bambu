#!/bin/bash
# Runs the trials of App/Trials.swift one after the other, against the fake printer of this folder. About eight minutes, nothing is shown on the screen.
# No real printer is needed, and a debug build has its own identifier: it cannot open the data of an installed app.
# Usage: tools/run_trials.sh                 # all of them
#        tools/run_trials.sh spool light     # only these
# Not in this list, because they open the panel for a moment: --opening, and --demo print-compact --check-panel.
# Not in this list either, because it listens to the network and macOS asks for the right to do so: --connect, with fake_printer.py --announce.
set -uo pipefail
cd "$(dirname "$0")/.."
app="build/dd/Build/Products/Debug/Black Bambu.app/Contents/MacOS/Black Bambu"
xcodebuild -project BlackBambu.xcodeproj -scheme BlackBambu -configuration Debug -derivedDataPath build/dd build -quiet || exit 1
work="$(mktemp -d)"; server=""; failed=0
trap '[ -n "$server" ] && kill "$server" 2>/dev/null' EXIT

serve() { # starts a fake server and waits until it is ready
    python3 "$@" > "$work/server.txt" 2>&1 & server=$!
    for _ in $(seq 50); do grep -q '^ready' "$work/server.txt" && return; sleep 0.2; done
    echo "the fake server did not start:"; cat "$work/server.txt"; exit 1
}
trial() { # name, options of the fake printer (empty: none), options of the app
    local name="$1" printer="$2"; shift 2
    echo "== $name"
    if [ -n "$printer" ]; then eval "serve tools/fake_printer.py $printer"; fi
    "$app" "$@" > "$work/$name.txt" 2>&1; local code=$?
    if [ -n "$server" ]; then kill "$server"; wait "$server" 2>/dev/null; server=""; fi
    cat "$work/$name.txt"
    if [ $code -ne 0 ] || grep -q FAILED "$work/$name.txt"; then echo "== $name FAILED"; failed=1; fi
    # What the app sent. Only two things may leave: the request for the state, and the light.
    if [ -n "$printer" ] && grep '^PUBLISH' "$work/server.txt" | grep -v -e '"pushall"' -e '"ledctrl"'; then echo "== $name FAILED: something else was sent"; failed=1; fi
}
run() {
    case "$1" in
        keychain) trial keychain "" --keychain ;;
        price) trial price "" --price ;;
        scroll) trial scroll "" --scroll ;;
        ending) trial ending '--end 4 --next 45' --ending; trial ending-failed '--end 4 --fail' --ending ;;
        spool) trial spool '--end 16' --spool ;;
        library) trial library '--steps "3=FILAMENT:PLA:000000FF:GFA00 22=FILAMENT:PETG:000000FF:GFG00 26=FILAMENT:PETG:C8102EFF:GFG00 50=FILAMENT:PLA:000000FF:GFA00 72=FILAMENT:PETG:FFFFFFFF:GFG00 95=FILAMENT:PLA:000000FF:GFA00"' --library ;;
        slots) trial slots '--scenario tools/scenarios/slots.json' --slots ;;
        pauses) trial pauses '--steps "4=PAUSE:03008004 14=RUNNING:0 18=PAUSE"' --pauses 40 ;;
        light) trial light '--light "ok ok refused silent"' --light ;;
        camera) sips -s format jpeg docs/screenshots/print.png --out "$work/camera.jpg" > /dev/null; trial camera "--camera '$work/camera.jpg' --camera-frames 3" --camera ;;
        files)
            for option in "" --no-seek; do
                serve tools/fake_files.py $option
                trial "files$option" "" --files 12345678 "$(awk '/^ready/ { print $2 }' "$work/server.txt")"
            done ;;
        *) echo "unknown trial: $1"; exit 2 ;;
    esac
}
for name in ${@:-keychain price scroll ending spool library slots pauses light camera files}; do run "$name"; done
[ $failed -eq 0 ] && echo "every trial is ok"
exit $failed
