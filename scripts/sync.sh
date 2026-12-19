#!/usr/bin/env bash
# Copy the addon into the WoW Forever AddOns folder (WOW_DIR in .env).
# A real copy, not a link: WoW under Proton ignores symlinked addon folders.
# Usage: scripts/sync.sh          # sync once
#        scripts/sync.sh --watch  # sync on every change (inotify-tools if installed, else polls)
set -euo pipefail
. "$(dirname "$0")/env.sh"
require_wow
SRC="$ROOT/WellFedCountdown/"
ADDONS="$FOREVER/Interface/AddOns"
[[ -d "$ADDONS" ]] || die "no AddOns folder: $ADDONS (start the game once to make it)."
DEST="$ADDONS/WellFedCountdown/"

sync() {
	if command -v rsync >/dev/null; then
		rsync -a --delete "$SRC" "$DEST"
	else
		rm -rf "$DEST" && cp -R "$SRC" "$DEST"
	fi
	echo "synced $(date +%T)"
}

sync
if [[ "${1:-}" == "--watch" ]]; then
	if command -v inotifywait >/dev/null; then
		while inotifywait -qq -r -e close_write,create,delete,move "$SRC"; do sync; done
	else
		stamp="$(mktemp)"
		trap 'rm -f "$stamp"' EXIT
		while sleep 1; do
			if [[ -n "$(find "$SRC" -newer "$stamp" -print -quit)" ]]; then touch "$stamp"; sync; fi
		done
	fi
fi
