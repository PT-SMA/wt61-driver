#!/usr/bin/env bash
#
# Runs scripts/build-deb.ts inside a container, so the host needs only podman
# or docker (no Bun, no node_modules).
#
#   scripts/build-deb-container.sh          # amd64 and arm64 into dist/
#   scripts/build-deb-container.sh arm64    # one of them
#
# The source is mounted read-only and built from a copy. Bun's download cache is
# the named volume wt61-driver-deb-cache; remove it to start clean.

set -euo pipefail

# Pinned: this Bun is also the runtime embedded in the amd64 and arm64 binaries.
IMAGE=docker.io/oven/bun:1.5.0

ROOT=$(cd "$(dirname "$(realpath "${BASH_SOURCE[0]}")")/.." && pwd)

if command -v podman > /dev/null 2>&1; then
	RT=podman
elif command -v docker > /dev/null 2>&1; then
	RT=docker
else
	echo "build-deb-container: needs podman or docker" >&2
	exit 1
fi

# Rootless podman maps the container's root to you; otherwise hand the .deb back.
OWNER="$(id -u):$(id -g)"
[[ $RT == podman && $(podman info --format '{{.Host.Security.Rootless}}') == true ]] && OWNER=0:0

mkdir -p "$ROOT/dist"
# label=disable: SELinux hosts would otherwise deny the bind mounts
"$RT" run --rm --user 0:0 --security-opt label=disable \
	-v "$ROOT:/repo:ro" \
	-v "$ROOT/dist:/out" \
	-v wt61-driver-deb-cache:/root/.bun/install/cache \
	-e OWNER="$OWNER" \
	"$IMAGE" bash -euc '
		mkdir /build
		(cd /repo && cp -r package.json bun.lock tsconfig.json index.ts src etc packaging scripts /build)
		cd /build
		bun install --frozen-lockfile --production
		bun run package:deb "$@"
		chown "$OWNER" dist/*.deb
		cp -p dist/*.deb /out/
	' build-deb "$@"
