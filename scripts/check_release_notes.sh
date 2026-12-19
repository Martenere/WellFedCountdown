#!/usr/bin/env bash
# Guard for the release notes players see on CurseForge and GitHub. Fails unless:
#   - .pkgmeta uses CHANGELOG.md as a manual changelog (else the packager publishes commit messages),
#   - CHANGELOG.md starts with "# WellFedCountdown <version of this tag>" (written for this release),
#   - it is short and has no commit-message or developer text.
# Runs in the release workflow before the packager, and in the pre-push hook for version tags.
# Usage: scripts/check_release_notes.sh <tag> [commit]   (commit: where to read the files, default HEAD)
set -euo pipefail
cd "$(dirname "$0")/.."

tag="${1:?usage: scripts/check_release_notes.sh <tag> [commit]}"
rev="${2:-HEAD}"
version="${tag#v}"
MAX_LINES=12
MAX_CHARS=1200

fail() {
	echo "release notes: $*" >&2
	echo "Write CHANGELOG.md for players: what changed for them, a few short lines." >&2
	exit 1
}

pkgmeta="$(git show "$rev:.pkgmeta" 2>/dev/null)" || fail "no .pkgmeta in $rev."
grep -q '^manual-changelog:' <<<"$pkgmeta" && grep -Eq '^[[:space:]]+filename: CHANGELOG\.md[[:space:]]*$' <<<"$pkgmeta" ||
	fail ".pkgmeta has no manual-changelog with CHANGELOG.md: the packager would publish the commit messages."

notes="$(git show "$rev:CHANGELOG.md" 2>/dev/null)" || fail "no CHANGELOG.md in $rev."
[[ "$(head -n 1 <<<"$notes")" == "# WellFedCountdown $version" ]] ||
	fail "CHANGELOG.md must start with \"# WellFedCountdown $version\" (the notes of this release)."
(($(grep -c . <<<"$notes") <= MAX_LINES)) || fail "CHANGELOG.md has more than $MAX_LINES lines."
((${#notes} <= MAX_CHARS)) || fail "CHANGELOG.md has more than $MAX_CHARS characters."
if bad="$(grep -Ein 'co-authored-by|^[[:space:]-]*(feat|fix|build|chore|refactor|docs|test|perf|style)(\([^)]*\))?:|\.(lua|sh|xml|toc|md|yml)\b|spec|commit|parser|refactor' <<<"$notes")"; then
	fail "CHANGELOG.md looks like commit messages or developer notes:
$bad"
fi
echo "release notes: CHANGELOG.md is ready for $tag."
