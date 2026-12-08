#
# b43 firmware 675.2101, cut with b43-fwcutter from the Broadcom wl 5.110.27.20012 driver in the
# ASUS RT-N12 D1 firmware download. The firmware is Broadcom's: never distribute the resulting
# ipk or images that contain it.
#
# Copyright (c) 2026 Andrew Druchenko
#
# This is free software, licensed under the GNU General Public License v2.
# See /LICENSE for more information.
#
include $(TOPDIR)/rules.mk

PKG_NAME:=b43-firmware-wl5110
PKG_VERSION:=5.110.27.20012
PKG_RELEASE:=1
PKG_LICENSE:=Proprietary (firmware, extracted at build time) GPL-2.0
PKG_CONFIG_DEPENDS:=CONFIG_B43_FW_SQUASH CONFIG_B43_FW_SQUASH_PHYTYPES CONFIG_B43_FW_SQUASH_COREREVS

# official ASUS download, 3.0.0.4.374.813 (2013-09-27)
PKG_SOURCE:=FW_RT_N12_D1_3004374813.zip
PKG_SOURCE_URL:=https://dlcdnets.asus.com/pub/ASUS/wireless/RT-N12_D1/
PKG_HASH:=15884a068204a9080d80578967928d593bd3d32a452595eecbebf26e3587c764

# LZMA SquashFS extractor for the ASUS root filesystem (GPL-2.0); built for the host in Build/Prepare
SASQUATCH_VER:=b34aa5ef67068a2137ac04e2272915bd45388260
SASQUATCH_FILE:=sasquatch-$(SASQUATCH_VER).tar.xz

include $(INCLUDE_DIR)/package.mk

define Download/sasquatch
  FILE:=$(SASQUATCH_FILE)
  URL:=https://github.com/onekey-sec/sasquatch.git
  PROTO:=git
  VERSION:=$(SASQUATCH_VER)
  SUBDIR:=sasquatch-$(SASQUATCH_VER)
  MIRROR_HASH:=b2eb4f2309360461152457ac95ab67c2e8885f3e7b827dffa69be24bf156c37d
endef
$(eval $(call Download,sasquatch))

define Package/b43-firmware-wl5110
  SECTION:=firmware
  CATEGORY:=Firmware
  TITLE:=b43 firmware 675.2101 from Broadcom driver 5.110.27
  DEPENDS:=@TARGET_brcm47xx
endef

define Package/b43-firmware-wl5110/description
 The b43 microcode and initial values (firmware 675.2101) embedded in the
 Broadcom wl 5.110.27.20012 driver, cut by b43-fwcutter at build time from the
 ASUS RT-N12 D1 firmware download. Selected through "b43 firmware version" in
 kmod-b43, which then installs no firmware of its own; trimmed like kmod-b43's
 firmware ("Remove unnecessary firmware files").
endef

define Build/Prepare
	mkdir -p $(PKG_BUILD_DIR)
	$(TAR) -C $(PKG_BUILD_DIR) -xJf $(DL_DIR)/$(SASQUATCH_FILE)
	+$(MAKE) -C $(PKG_BUILD_DIR)/sasquatch-$(SASQUATCH_VER)/squashfs-tools \
		CC="$(HOSTCC)" CXX="$(HOSTCXX)" \
		XZ_SUPPORT=0 LZO_SUPPORT=0 LZ4_SUPPORT=0 ZSTD_SUPPORT=0 XATTR_SUPPORT=0 \
		sasquatch
	sh ./scripts/extract-wlko.sh $(DL_DIR)/$(PKG_SOURCE) $(PKG_BUILD_DIR)/wl.ko \
		$(PKG_BUILD_DIR)/sasquatch-$(SASQUATCH_VER)/squashfs-tools/sasquatch
	rm -rf $(PKG_BUILD_DIR)/b43fw; mkdir -p $(PKG_BUILD_DIR)/b43fw
	b43-fwcutter -w $(PKG_BUILD_DIR)/b43fw $(PKG_BUILD_DIR)/wl.ko
	$(if $(CONFIG_B43_FW_SQUASH), \
		b43-fwsquash.py "$(CONFIG_B43_FW_SQUASH_PHYTYPES)" "$(CONFIG_B43_FW_SQUASH_COREREVS)" \
			$(PKG_BUILD_DIR)/b43fw/b43)
endef

define Build/Compile
endef

define Package/b43-firmware-wl5110/install
	$(INSTALL_DIR) $(1)/lib/firmware/b43
	$(INSTALL_DATA) $(PKG_BUILD_DIR)/b43fw/b43/*.fw $(1)/lib/firmware/b43/
endef

$(eval $(call BuildPackage,b43-firmware-wl5110))
