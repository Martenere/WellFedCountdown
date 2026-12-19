#!/usr/bin/env bash
# Run all specs on Lua 5.1 (lua5.1 on PATH, or LUA in .env).
set -euo pipefail
. "$(dirname "$0")/env.sh"
cd "$ROOT"
mapfile -t specs < <(find tests -name '*_spec.lua' | sort)
lua51 tests/run.lua "${specs[@]}"
