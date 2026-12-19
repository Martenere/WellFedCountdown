#!/usr/bin/env bash
# Read the addon's self-test report from the game's saved variables (see WellFedCountdown/dev/SelfTest.lua).
# In game, "/wfc selftest" reloads, runs the checks and reloads again, which writes the report to disk.
#
# Usage: scripts/selftest.sh                   # the newest report
#        scripts/selftest.sh --wait [seconds]  # wait for a newer report (default 600 s), then print it
#        scripts/selftest.sh --check NAME      # one check's data in full
#        scripts/selftest.sh --full            # every check's data
#        scripts/selftest.sh --path            # the saved variables file
# With "/wfc selftest shots" the report ends with the screenshot files, newest last.
# Exit code: 0 all checks passed, 1 a check failed, 2 no report or timed out.
# Needs WOW_DIR (and Lua 5.1, see LUA) in .env; WOW_ACCOUNT picks the account folder.
set -euo pipefail
. "$(dirname "$0")/env.sh"
require_wow
REPORT="$ROOT/scripts/selftest_report.lua"

# The newest WellFedCountdown.lua in the account folders (or in WOW_ACCOUNT's).
saved_file() {
	local accounts="$FOREVER/WTF/Account"
	if [[ -n "${WOW_ACCOUNT:-}" ]]; then
		echo "$accounts/$WOW_ACCOUNT/SavedVariables/WellFedCountdown.lua"
	else
		ls -t "$accounts"/*/SavedVariables/WellFedCountdown.lua 2>/dev/null | head -n 1 || true
	fi
}

run_id() {
	local file
	file="$(saved_file)"
	if [[ -n "$file" && -f "$file" ]]; then lua51 "$REPORT" "$file" run; else echo 0; fi
}

# A path the agent's file tools can open (C:/... on Windows).
native() {
	if command -v cygpath >/dev/null; then cygpath -m "$1"; else echo "$1"; fi
}

case "${1:-}" in
--wait)
	timeout="${2:-600}"
	before="$(run_id)"
	echo "Waiting up to ${timeout}s for self-test run $((before + 1)). In game, type: /wfc selftest (or /wfc selftest shots)"
	end=$((SECONDS + timeout))
	until (($(run_id) > before)); do
		((SECONDS < end)) || {
			echo "No new report after ${timeout}s."
			exit 2
		}
		sleep 2
	done
	;;
--path)
	file="$(saved_file)"
	[[ -n "$file" ]] || { echo "No saved variables yet." >&2; exit 2; }
	native "$file"
	exit 0
	;;
esac

file="$(saved_file)"
if [[ -z "$file" || ! -f "$file" ]]; then
	echo "No saved variables yet. Run scripts/sync.sh, start the game (a new addon needs a restart), log in, then type /wfc selftest."
	exit 2
fi

status=0
case "${1:-}" in
--check) lua51 "$REPORT" "$file" check "${2:?--check needs a check name}" || status=$? ;;
--full) lua51 "$REPORT" "$file" full || status=$? ;;
*) lua51 "$REPORT" "$file" || status=$? ;;
esac

shots="$(lua51 "$REPORT" "$file" shots)"
if ((shots > 0)); then
	echo
	echo "Screenshot files, newest last:"
	ls -tr "$FOREVER"/Screenshots/* 2>/dev/null | tail -n "$shots" | while IFS= read -r shot; do native "$shot"; done
fi
exit "$status"
