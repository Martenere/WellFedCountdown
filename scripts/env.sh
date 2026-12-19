# Machine-specific settings for the scripts. Source it: . "$(dirname "$0")/env.sh"
#
# Reads .env in the repo root (copy .env.example). A variable already set in the environment wins
# over .env, so one-off overrides work: WOW_DIR=/other/path scripts/sync.sh
# Sets ROOT (the repo root) and these helpers:
#   require_wow     fail unless WOW_DIR points at a World of Warcraft folder with _forever_ in it;
#                   then sets FOREVER (the _forever_ folder)
#   lua51           run Lua 5.1 (LUA from .env, else lua5.1 on PATH)

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

die() {
	echo "$(basename "$0"): $*" >&2
	exit 1
}

if [[ -f "$ROOT/.env" ]]; then
	while IFS= read -r line || [[ -n "$line" ]]; do
		line="${line%$'\r'}"
		[[ "$line" =~ ^[[:space:]]*(#|$) ]] && continue
		[[ "$line" =~ ^[[:space:]]*(export[[:space:]]+)?([A-Za-z_][A-Za-z0-9_]*)=(.*)$ ]] ||
			die ".env: cannot read the line: $line"
		key="${BASH_REMATCH[2]}" value="${BASH_REMATCH[3]}"
		# Strip one pair of surrounding quotes; nothing is expanded.
		if [[ "$value" =~ ^\"(.*)\"$ || "$value" =~ ^\'(.*)\'$ ]]; then value="${BASH_REMATCH[1]}"; fi
		[[ -z "${!key:-}" ]] && export "$key=$value"
	done <"$ROOT/.env"
fi

require_wow() {
	if [[ -z "${WOW_DIR:-}" ]]; then
		if [[ -f "$ROOT/.env" ]]; then die "WOW_DIR is not set in .env (see .env.example)."; fi
		die "no .env: copy .env.example to .env and set WOW_DIR."
	fi
	[[ -d "$WOW_DIR" ]] || die "WOW_DIR is not a folder: $WOW_DIR (set it in .env)."
	FOREVER="$WOW_DIR/_forever_"
	[[ -d "$FOREVER" ]] || die "no _forever_ folder in WOW_DIR: $WOW_DIR (WOW_DIR is the World of Warcraft folder)."
}

lua51() {
	local lua="${LUA:-lua5.1}"
	if [[ -n "${LUA:-}" && "$lua" != /* && "$lua" != [A-Za-z]:* ]]; then lua="$ROOT/$lua"; fi
	command -v "$lua" >/dev/null 2>&1 ||
		die "Lua 5.1 not found ($lua). Install lua5.1, or set LUA in .env (see .env.example)."
	"$lua" "$@"
}
