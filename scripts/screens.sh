#!/usr/bin/env bash
# README pictures from the real client. In game: /wfc selftest cutouts, then reload when asked.
# Writes to screens/:
#   <style>.png   the bar mid-countdown, cut out with real transparency
#   summary.png   the styles side by side, on the game from the same run
# The self-test shoots each bar over black and over white; a pixel over black is a*c, over white
# a*c + (1 - a), which gives its alpha and colour (scripts/screens.ps1).
set -euo pipefail
. "$(dirname "$0")/env.sh"
require_wow
report="$("$ROOT/scripts/selftest.sh" | tr -d '\r')" # Lua on Windows ends lines with CR LF
mapfile -t files < <(grep -E '\.(png|jpg|tga)$' <<<"$report")
mapfile -t shots < <(grep -E '^Screenshot [0-9]+: ' <<<"$report" | sed -E 's/^Screenshot [0-9]+: //')
[[ ${#shots[@]} -gt 0 && "${shots[0]}" == background ]] || die "the newest self-test took no cut-outs: run /wfc selftest cutouts in game"
offset=$((${#files[@]} - ${#shots[@]}))
win() { cygpath -w "$1"; }

args=(-Out "$(win "$ROOT/screens")" -Background "$(win "${files[$offset]}")")
for ((i = 1; i < ${#shots[@]}; i += 2)); do
	# "<style> black (rect x,y,w,h)", then "<style> white (...)"
	[[ "${shots[$i]}" =~ ^([a-z]+)\ black\ \(rect\ ([0-9,]+)\)$ ]] || die "unexpected shot: ${shots[$i]}"
	args+=("${BASH_REMATCH[1]}|$(win "${files[$((offset + i))]}")|$(win "${files[$((offset + i + 1))]}")|${BASH_REMATCH[2]}")
done
mkdir -p "$ROOT/screens"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$(win "$ROOT/scripts/screens.ps1")" "${args[@]}"
