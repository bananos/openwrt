#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
# Copyright (c) 2026 Andrew Druchenko
# Full source build of the ASUS RT-N12 D1 image (brcm47xx/mips74k) with b43, firmware 675.2101
# and LuCI, from this tree.
#
#   [DL=<download dir>] [OUT=<dir>] .github/ci/build-rt-n12-d1.sh
#
# Run from the top of the tree. A local build leaves the image, ready for sysupgrade or the
# router's web UI, at
#   bin/targets/brcm47xx/mips74k/openwrt-brcm47xx-mips74k-asus-rt-n12-d1-squashfs.trx
# and kmod-b43 at bin/targets/brcm47xx/mips74k/packages/kmod-b43_*.ipk, but this script deletes
# bin/ at the end (see below): for a local image, run the same steps by hand, or copy the .trx
# out before the script ends.
#
# Needs an OpenWrt 19.07 build host (python2, e.g. Ubuntu 20.04). It only checks that kmod-b43,
# b43-firmware-wl5110 and the .trx image are produced and then deletes bin/: the firmware package
# and the image contain Broadcom code cut from the ASUS firmware and must never be published (no
# CI artifacts). Only kmod-b43 (b43.ko and /etc/modules.d/b43, GPL code, no firmware) is kept:
# with OUT set it is copied there first, for the workflow to publish.
set -eu

cd "$(dirname "$0")/../.."
# optional: reuse an existing download directory
if [ -n "${DL:-}" ]; then rm -rf dl; ln -s "$DL" dl; fi

./scripts/feeds update -a
./scripts/feeds install -a

cat > .config <<'CFG'
CONFIG_TARGET_brcm47xx=y
CONFIG_TARGET_brcm47xx_mips74k=y
CONFIG_TARGET_brcm47xx_mips74k_DEVICE_asus-rt-n12-d1=y
CONFIG_PACKAGE_luci=y
# CONFIG_PACKAGE_wpad-basic is not set
CONFIG_PACKAGE_wpad-basic-wolfssl=y
CONFIG_PACKAGE_kmod-b43=y
CONFIG_B43_FW_5_110_27=y
CONFIG_PACKAGE_b43-firmware-wl5110=y
CFG
make defconfig >/dev/null

rc=0
for opt in CONFIG_B43_FW_5_110_27=y CONFIG_PACKAGE_b43-firmware-wl5110=y CONFIG_DRIVER_11N_SUPPORT=y \
	CONFIG_PACKAGE_wpad-basic-wolfssl=y; do
	grep -qx "$opt" .config || { echo "not in .config after defconfig: $opt"; rc=1; }
done
[ $rc -eq 0 ] || exit $rc

make download -j8
make -j"$(nproc)" || make -j1 V=s

check() {
	for p in "$@"; do
		if [ -f "$p" ]; then ls -l "$p"; else echo "missing: $p"; rc=1; fi
	done
}
T=bin/targets/brcm47xx/mips74k
check $T/packages/kmod-b43_*.ipk \
	bin/packages/mipsel_74kc/base/b43-firmware-wl5110_*.ipk \
	$T/openwrt-brcm47xx-mips74k-asus-rt-n12-d1-squashfs.trx

for p in $T/packages/kmod-b43_*.ipk; do
	[ -f "$p" ] || continue
	tar -xzOf "$p" ./data.tar.gz | tar -xzO ./etc/modules.d/b43 | grep -qx 'b43 ht=1 ht40=1' ||
		{ echo "kmod-b43 does not load b43 with ht=1 ht40=1"; rc=1; }
done
grep -q 'b43-firmware-wl5110' $T/*rt-n12-d1*.manifest ||
	{ echo "image lacks b43-firmware-wl5110"; rc=1; }

if [ -n "${OUT:-}" ] && [ $rc -eq 0 ]; then
	mkdir -p "$OUT"
	cp $T/packages/kmod-b43_*.ipk "$OUT"/
	ls -l "$OUT"
fi

# never leave the firmware or the image (Broadcom code) behind
rm -rf bin build_dir/target-*/broadcom-wl5110-*
exit $rc
