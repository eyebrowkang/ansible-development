#!/usr/bin/env bash
# Move the arm64 scenario's cloud image (both templates) to Debian's latest trixie build.
# Renovate can't do it: the URL and its SHA512 have to change together, and no datasource
# carries the checksum. Run it before a scaffold release, then `make test-arm64` in a role
# generated with include_arm64.
#
# Usage: scripts/bump-arm64-image.sh
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

base=https://cloud.debian.org/images/cloud/trixie
build=$(curl -fsSL "$base/" | grep -oE '[0-9]{8}-[0-9]+/' | tr -d / | sort -uV | tail -n 1)
[ -n "$build" ] || { echo "no build found at $base/" >&2; exit 1; }
image=debian-13-genericcloud-arm64-$build.qcow2
sha=$(curl -fsSL "$base/$build/SHA512SUMS" | awk -v f="$image" '$2 == f { print $1 }')
[[ $sha =~ ^[0-9a-f]{128}$ ]] || { echo "no SHA512 for $image" >&2; exit 1; }

mapfile -d '' files < <(grep -rlZ '^    image_sha512: ' templates --include=molecule.yml.jinja)
[ "${#files[@]}" -eq 2 ] || { echo "expected 2 templates with image_sha512, found ${#files[@]}" >&2; exit 1; }
sed -i -E -e "s|^(    image_url: ).*|\1$base/$build/$image|" -e "s|^(    image_sha512: ).*|\1$sha|" "${files[@]}"
echo "$image"
git diff --stat -- "${files[@]}"
