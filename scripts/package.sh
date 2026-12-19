#!/usr/bin/env bash
# Build a release zip locally: .release/WellFedCountdown-<version>.zip with one top folder,
# WellFedCountdown/, and the TOC's @project-version@ replaced by the version. Only that folder goes in
# the zip, without the development tools: dev/ and the @debug@ blocks of the TOC, as the BigWigs packager
# drops them (.pkgmeta; .github/workflows/release.yml builds and uploads the real release).
# Usage: scripts/package.sh            # version from git: the tag (v1.0.0 -> 1.0.0), else the commit
#        scripts/package.sh 1.0.0      # this version
set -euo pipefail
cd "$(dirname "$0")/.."

ADDON=WellFedCountdown
version="${1:-$(git describe --tags --always --dirty)}"
version="${version#v}"
if [[ "$version" == *dirty* ]]; then
	echo "package: the working tree has uncommitted changes; commit first or pass a version." >&2
	exit 1
fi

scripts/test.sh

out="$PWD/.release"
stage="$(mktemp -d)"
trap 'rm -rf "$stage"' EXIT
mkdir -p "$out"
# Only committed files, so editor leftovers never ship.
git archive HEAD "$ADDON" | tar -x -C "$stage"
sed -i "s/@project-version@/$version/g" "$stage/$ADDON/$ADDON.toc"
if grep -rq "@project-version@" "$stage/$ADDON"; then
	echo "package: @project-version@ is still in the package." >&2
	exit 1
fi
rm -rf "${stage:?}/${ADDON:?}/dev"
sed -i -e '/#@debug@/,/#@end-debug@/d' -e '/#@non-debug@/,/#@end-non-debug@/s/^#[[:blank:]]\{1,\}//' \
	-e '/#@\(end-\)\{0,1\}non-debug@/d' "$stage/$ADDON/$ADDON.toc"
if grep -q -e 'dev\\' -e WellFedCountdownSelfTest "$stage/$ADDON/$ADDON.toc"; then
	echo "package: the development tools are still in the package." >&2
	exit 1
fi

zip_path="$out/$ADDON-$version.zip"
rm -f "$zip_path"
if command -v zip >/dev/null; then
	(cd "$stage" && zip -qr "$zip_path" "$ADDON")
else # Windows without zip: its own tar (bsdtar) writes zips; PowerShell's writes backslashes
	(cd "$stage" && "$SYSTEMROOT/System32/tar.exe" -a -c -f "$(cygpath -w "$zip_path")" "$ADDON")
fi
echo "packaged $zip_path"
unzip -l "$zip_path" | tail -n 1
