#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
# Copyright (c) 2026 Andrew Druchenko
# Get the stock Broadcom wl.ko 5.110.27.20012 out of an ASUS RT-N12 D1 firmware image, for
# b43-fwcutter to cut the b43 firmware 675.2101 from.
#
#   extract-wlko.sh <firmware> <out wl.ko> <sasquatch>
#
# <firmware>: the ASUS download (FW_RT_N12_D1_*.zip), a bare .trx, an mtd1 ("linux") dump,
#             or a full 8 MB flash dump. The TRX is located by its HDR0 magic.
# Only a wl.ko whose SHA-256 is listed below is accepted.
set -eu

FW=$1; OUT=$2; SQ=$3
HERE=$(cd "$(dirname "$0")" && pwd)
die() { echo "b43-firmware-wl5110: $*" >&2; exit 1; }

# wl.ko 5.110.27.20012 of ASUS 3.0.0.4.374.813 (official download) and 3.0.0.4.374_168 (factory
# firmware of some units): both hold the same b43 firmware at the same offsets
WLKO_OK="7aae04ae6175d02ba097cc124e34d0fe5651dd4770c83c5f3b38e6f382cd6e27
87b97bacd3b2cb7d2d2eae8e0f4ab76d518a6af055033f2e7778aaefc21b11e6"

W=$(mktemp -d "${TMPDIR:-/tmp}/b43fw.XXXXXX")
trap 'rm -rf "$W"' EXIT

case "$FW" in
*.zip)	unzip -p "$FW" '*.trx' > "$W/fw.trx" || die "no .trx in $FW" ;;
*)	cp "$FW" "$W/fw.trx" ;;
esac
python3 -B -I "$HERE/trx_rootfs.py" "$W/fw.trx" "$W/rootfs.sqsh" || die "no usable TRX image in $FW"

WLKO=lib/modules/2.6.22.19/kernel/drivers/net/wl.ko
"$SQ" -no-progress -d "$W/root" "$W/rootfs.sqsh" $WLKO >/dev/null 2>&1 || true
[ -f "$W/root/$WLKO" ] || die "wl.ko not found in the firmware's root filesystem"

h=$(sha256sum "$W/root/$WLKO" | cut -d' ' -f1)
echo "$WLKO_OK" | grep -qx "$h" || die "unsupported wl.ko (sha256 $h); supported: ASUS 3.0.0.4.374.813 / 374_168"

cp "$W/root/$WLKO" "$OUT"
