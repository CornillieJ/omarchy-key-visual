#!/usr/bin/env bash
# Checks that the helper's writes replace files instead of writing through
# symlinks, and that overlapping saves never leave a broken state file.
set -u
here=$(cd "$(dirname "$0")" && pwd)
helper="$here/../bin/key-visual"
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
fails=0
check() { if eval "$2"; then echo "ok - $1"; else echo "not ok - $1"; fails=$((fails + 1)); fi; }

export XDG_STATE_HOME="$work/state" PATH="$work/bin:$PATH"
state="$XDG_STATE_HOME/key-visual"
mkdir -p "$state" "$work/bin"
printf '#!/bin/sh\nexit 0\n' > "$work/bin/omarchy-shell"
printf '#!/bin/sh\necho "$PICKED"\n' > "$work/bin/omarchy-file-select"
chmod +x "$work/bin/"*

echo "precious" > "$work/victim"
ln -s "$work/victim" "$state/state.json"
"$helper" save-state '{"board":"std"}'
check "save-state leaves a symlink target alone" '[[ $(cat "$work/victim") == precious ]]'
check "save-state writes the state" '[[ $(jq -r .board "$state/state.json") == std ]]'

ln -sf "$work/victim" "$state/custom.keymap"
echo "keymap body" > "$work/mine.keymap"
PICKED="$work/mine.keymap" "$helper" pick corne
check "pick leaves a symlink target alone" '[[ $(cat "$work/victim") == precious ]]'
check "pick copies the keymap" '[[ $(cat "$state/custom.keymap") == "keymap body" && ! -L $state/custom.keymap ]]'
check "pick keeps earlier state" '[[ $(jq -r .board "$state/state.json") == custom && $(jq -r .custom.layout "$state/state.json") == corne ]]'

ln -sf "$work/victim" "$state/custom.keymap"
"$helper" reload
check "reload leaves a symlink target alone" '[[ $(cat "$work/victim") == precious ]]'

"$helper" save-state 'not json'
check "save-state refuses anything but a JSON object" '[[ $(jq -r .board "$state/state.json") == custom ]]'

for i in $(seq 1 40); do "$helper" save-state "{\"n\":$i,\"pad\":\"$(head -c 4000 /dev/zero | tr '\0' x)\"}" & done
wait
check "overlapping saves leave valid JSON" 'jq -e .n "$state/state.json" >/dev/null'
check "no temporary files are left" '[[ -z $(find "$state" -name ".*" -type f ! -name .lock) ]]'

"$helper" save-state '{"board":"std","twinMode":"a"}'
"$helper" save-state '{"twinMode":"b"}'
check "save-state merges a change into the saved state" '[[ $(jq -r .board "$state/state.json") == std && $(jq -r .twinMode "$state/state.json") == b ]]'

for i in $(seq 1 30); do "$helper" save-state "{\"k$i\":$i}" & done
wait
check "overlapping saves of different settings all survive" '[[ $(jq "[to_entries[] | select(.key | startswith(\"k\"))] | length" "$state/state.json") == 30 ]]'

for i in $(seq 1 12); do head -c 20000 /dev/urandom | base64 > "$work/k$i.keymap"; echo "end $i" >> "$work/k$i.keymap"; done
for i in $(seq 1 12); do PICKED="$work/k$i.keymap" "$helper" pick corne & done
wait
check "overlapping picks keep the copy and its source together" 'cmp -s "$state/custom.keymap" "$(jq -r .custom.source "$state/state.json")"'

exit $((fails > 0))
