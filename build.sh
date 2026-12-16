#!/bin/bash
# Build KatoyOS. Needs Linux (or WSL2), Docker, git, and ~15 GB free disk.
set -euo pipefail
cd "$(dirname "$0")"
PI_GEN_REF="${PI_GEN_REF:-2026-10-06-raspios-trixie-armhf}"

command -v docker >/dev/null || { echo "Docker is required." >&2; exit 1; }
if [ ! -d pi-gen ]; then
	git clone --depth 1 --branch "$PI_GEN_REF" https://github.com/RPi-Distro/pi-gen.git
elif [ -d pi-gen/.git ]; then
	current_ref="$(git -C pi-gen describe --tags --exact-match 2>/dev/null || git -C pi-gen rev-parse --abbrev-ref HEAD 2>/dev/null || echo unknown)"
	if [ "$current_ref" != "$PI_GEN_REF" ]; then
		echo "ERROR: existing pi-gen checkout is at '$current_ref', expected '$PI_GEN_REF'." >&2
		echo "Remove pi-gen/ to re-clone or run with PI_GEN_REF=$current_ref." >&2
		exit 1
	fi
fi

rm -rf pi-gen/stage-katoy
cp -r stage-katoy pi-gen/stage-katoy
find pi-gen/stage-katoy -name '*.sh' -exec chmod +x {} +
cp config pi-gen/config

mkdir -p pi-gen/stage2
touch pi-gen/stage2/SKIP_IMAGES      # don't also export a stock "Lite" image

# Patch pi-gen mke2fs inode ratio to prevent "Could not allocate inode" when populating rootfs with desktop packages
PRERUN="pi-gen/export-image/prerun.sh"
if [ ! -f "$PRERUN" ]; then
	echo "ERROR: $PRERUN not found." >&2
	exit 1
fi
if grep -q -- 'mke2fs -q -i 8192 -t ext4' "$PRERUN"; then
	echo "mke2fs inode ratio already patched in $PRERUN."
elif grep -q -- 'mke2fs -q -t ext4' "$PRERUN"; then
	sed -i 's/mke2fs -q -t ext4/mke2fs -q -i 8192 -t ext4/g' "$PRERUN"
	grep -q -- 'mke2fs -q -i 8192 -t ext4' "$PRERUN" || { echo "ERROR: failed to patch mke2fs in $PRERUN." >&2; exit 1; }
else
	echo "ERROR: expected 'mke2fs -q -t ext4' in $PRERUN; upstream pi-gen may have changed." >&2
	exit 1
fi

cd pi-gen
./build-docker.sh
mkdir -p ../out && cp -v deploy/* ../out/
(
	cd ../out
	rm -f SHA256SUMS
	find . -maxdepth 1 -type f ! -name 'SHA256SUMS' -printf '%f\n' | sort | xargs -r sha256sum > SHA256SUMS
)
echo "Done. Image and SHA256SUMS are in ./out - flash with Raspberry Pi Imager (Use custom)."
