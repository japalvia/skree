# Skree Custom Keyboard Firmware
#
# Usage:
#   make                        Build all keyboards (both halves each)
#   make skreecustom            Build both halves of Skree Custom (ZMK-XIAOv4-Std)
#   make skreecustom-right      Build right half of Skree Custom (central, trackball)
#   make skreecustom-left       Build left half of Skree Custom
#   make skreecustom-pristine   Force clean rebuild of Skree Custom
#   make xiao-flex-v2           Build both halves of Xiao Flex v2
#   make xiao-flex-v2-right     Build right half of Xiao Flex v2 (central, trackball)
#   make xiao-flex-v2-left      Build left half of Xiao Flex v2
#   make xiao-flex-v2-pristine  Force clean rebuild of Xiao Flex v2
#   make init                   Initialize west workspace (automatic on first build)
#   make clean                  Remove build artifacts
#   make distclean              Remove build artifacts and west workspace
#   make flash-left             Copy left firmware to mounted controller
#   make flash-right            Copy right firmware to mounted controller
#   make ca-bundle CERT=…       Create CA bundle for transparent HTTPS proxy (run once)

# ── Container ─────────────────────────────────────────────
CONTAINER_IMAGE := docker.io/zmkfirmware/zmk-dev-arm:3.5
WORKSPACE       := /workspace

# ── Board ─────────────────────────────────────────────────
BOARD := seeeduino_xiao_ble

# ── Skreecustom (ZMK-XIAOv4-Std + miryoku) ───────────────
SC_SHIELD_LEFT  := skreecustom_left
SC_SHIELD_RIGHT := skreecustom_right
SC_ZMK_CONFIG   := $(WORKSPACE)/miryoku_zmk/config
SC_BUILD_DIR    := $(WORKSPACE)/build/skreecustom

# ── Xiao Flex v2 (zmk-config-xiao-flex-v2dot2 + miryoku) ─
V2_SHIELD_LEFT  := xiao_flex_v2_left
V2_SHIELD_RIGHT := xiao_flex_v2_right
V2_ZMK_CONFIG   := $(WORKSPACE)/miryoku_zmk/config
V2_BUILD_DIR    := $(WORKSPACE)/build/xiao-flex-v2

# ── Shared modules ────────────────────────────────────────
ZMK_EXTRA_MODULES := $(WORKSPACE)/zmk-pmw3610-driver

# ── Paths (inside container) ──────────────────────────────
ZMK_DIR := $(WORKSPACE)/zmk
ZMK_APP := $(ZMK_DIR)/app

# ── Shield symlinks ───────────────────────────────────────
# Makes out-of-tree shields discoverable when ZMK_CONFIG
# points to miryoku_zmk/config. Relative paths work on host
# and inside the container regardless of mount point.
SC_SHIELD_LINK     := miryoku_zmk/config/boards/shields/xiao_flex_v4
SC_SHIELD_LINK_REL := ../../../../ZMK-XIAOv4-Std/config/boards/shields/skreecustom

V2_SHIELD_LINK     := miryoku_zmk/config/boards/shields/xiao_flex_v2
V2_SHIELD_LINK_REL := ../../../../zmk-config-xiao-flex-v2dot2/config/boards/shields/xiao_flex_v2

# ── Keymap symlink ────────────────────────────────────────
# ZMK resolves keymaps by shield name. The miryoku keymap for
# skreecustom is named xiao_flex_v4.keymap; xiao_flex_v2 already
# matches its shield name so no symlink is needed for v2.
KEYMAP_LINK   := miryoku_zmk/config/skreecustom.keymap
KEYMAP_TARGET := xiao_flex_v4.keymap

# ── Flash target ──────────────────────────────────────────
# Usage: make flash-right KB=skreecustom  (or KB=xiao-flex-v2)
# Defaults to skreecustom.
KB            ?= skreecustom
FLASH_MOUNT   := /run/media/$(USER)/XIAO-SENSE
FLASH_SRC_LEFT  := build/$(KB)/left/zephyr/zmk.uf2
FLASH_SRC_RIGHT := build/$(KB)/right/zephyr/zmk.uf2

# ── CA bundle (optional, for transparent HTTPS proxies) ───
# Run "make ca-bundle CERT=/path/to/proxy-cert.pem" once to
# create .ca-bundle.crt. If it doesn't exist, no extra cert
# is mounted and the container's built-in CAs are used.
CA_BUNDLE     := $(CURDIR)/.ca-bundle.crt
CA_BUNDLE_VOL := $(if $(wildcard $(CA_BUNDLE)),\
	-v $(CA_BUNDLE):/etc/ssl/certs/ca-certificates.crt:ro)

# ── Podman ────────────────────────────────────────────────
PODMAN  = podman run --rm --userns=keep-id \
	-v $(CURDIR):$(WORKSPACE):Z \
	$(CA_BUNDLE_VOL)
RUN     = $(PODMAN) -w $(ZMK_DIR) $(CONTAINER_IMAGE)
RUN_APP = $(PODMAN) -w $(ZMK_APP) $(CONTAINER_IMAGE)

# ── Targets ───────────────────────────────────────────────
.PHONY: all \
        skreecustom skreecustom-left skreecustom-right skreecustom-pristine \
        xiao-flex-v2 xiao-flex-v2-left xiao-flex-v2-right xiao-flex-v2-pristine \
        init clean distclean flash-left flash-right shell ca-bundle

all: skreecustom xiao-flex-v2
	@echo ""
	@echo "Build complete. Firmware:"
	@echo "  build/skreecustom/left/zephyr/zmk.uf2"
	@echo "  build/skreecustom/right/zephyr/zmk.uf2"
	@echo "  build/xiao-flex-v2/left/zephyr/zmk.uf2"
	@echo "  build/xiao-flex-v2/right/zephyr/zmk.uf2"

# ── Setup ─────────────────────────────────────────────────

$(SC_SHIELD_LINK):
	mkdir -p $(dir $@)
	ln -s $(SC_SHIELD_LINK_REL) $@

$(V2_SHIELD_LINK):
	mkdir -p $(dir $@)
	ln -s $(V2_SHIELD_LINK_REL) $@

$(KEYMAP_LINK):
	ln -s $(KEYMAP_TARGET) $@

# West workspace lives inside zmk/ (topdir = zmk/, manifest = zmk/app/)
zmk/.west/config:
	$(RUN) west init -l app/

zmk/.west/.update_stamp: zmk/.west/config
	$(RUN) west update
	@touch $@

init: zmk/.west/.update_stamp $(SC_SHIELD_LINK) $(V2_SHIELD_LINK) $(KEYMAP_LINK)

# ── Skreecustom builds ────────────────────────────────────

skreecustom: skreecustom-left skreecustom-right

skreecustom-right: zmk/.west/.update_stamp $(SC_SHIELD_LINK) $(KEYMAP_LINK)
	$(RUN_APP) west build -d $(SC_BUILD_DIR)/right -b $(BOARD) \
		-- -DSHIELD=$(SC_SHIELD_RIGHT) \
		   -DZMK_CONFIG=$(SC_ZMK_CONFIG) \
		   -DZMK_EXTRA_MODULES=$(ZMK_EXTRA_MODULES) \
		   -DCONFIG_ZMK_POINTING=y

skreecustom-left: zmk/.west/.update_stamp $(SC_SHIELD_LINK) $(KEYMAP_LINK)
	$(RUN_APP) west build -d $(SC_BUILD_DIR)/left -b $(BOARD) \
		-- -DSHIELD=$(SC_SHIELD_LEFT) \
		   -DZMK_CONFIG=$(SC_ZMK_CONFIG)

skreecustom-pristine: zmk/.west/.update_stamp $(SC_SHIELD_LINK) $(KEYMAP_LINK)
	$(RUN_APP) west build -p -d $(SC_BUILD_DIR)/right -b $(BOARD) \
		-- -DSHIELD=$(SC_SHIELD_RIGHT) \
		   -DZMK_CONFIG=$(SC_ZMK_CONFIG) \
		   -DZMK_EXTRA_MODULES=$(ZMK_EXTRA_MODULES) \
		   -DCONFIG_ZMK_POINTING=y
	$(RUN_APP) west build -p -d $(SC_BUILD_DIR)/left -b $(BOARD) \
		-- -DSHIELD=$(SC_SHIELD_LEFT) \
		   -DZMK_CONFIG=$(SC_ZMK_CONFIG)

# ── Xiao Flex v2 builds ───────────────────────────────────

xiao-flex-v2: xiao-flex-v2-left xiao-flex-v2-right

xiao-flex-v2-right: zmk/.west/.update_stamp $(V2_SHIELD_LINK)
	$(RUN_APP) west build -d $(V2_BUILD_DIR)/right -b $(BOARD) \
		-- -DSHIELD=$(V2_SHIELD_RIGHT) \
		   -DZMK_CONFIG=$(V2_ZMK_CONFIG) \
		   -DZMK_EXTRA_MODULES=$(ZMK_EXTRA_MODULES) \
		   -DCONFIG_ZMK_POINTING=y

xiao-flex-v2-left: zmk/.west/.update_stamp $(V2_SHIELD_LINK)
	$(RUN_APP) west build -d $(V2_BUILD_DIR)/left -b $(BOARD) \
		-- -DSHIELD=$(V2_SHIELD_LEFT) \
		   -DZMK_CONFIG=$(V2_ZMK_CONFIG)

xiao-flex-v2-pristine: zmk/.west/.update_stamp $(V2_SHIELD_LINK)
	$(RUN_APP) west build -p -d $(V2_BUILD_DIR)/right -b $(BOARD) \
		-- -DSHIELD=$(V2_SHIELD_RIGHT) \
		   -DZMK_CONFIG=$(V2_ZMK_CONFIG) \
		   -DZMK_EXTRA_MODULES=$(ZMK_EXTRA_MODULES) \
		   -DCONFIG_ZMK_POINTING=y
	$(RUN_APP) west build -p -d $(V2_BUILD_DIR)/left -b $(BOARD) \
		-- -DSHIELD=$(V2_SHIELD_LEFT) \
		   -DZMK_CONFIG=$(V2_ZMK_CONFIG)

# ── Flash ─────────────────────────────────────────────────

flash-left: $(FLASH_SRC_LEFT)
	cp $< $(FLASH_MOUNT)/

flash-right: $(FLASH_SRC_RIGHT)
	cp $< $(FLASH_MOUNT)/

# ── Utility ───────────────────────────────────────────────

shell:
	$(PODMAN) -it -w $(ZMK_APP) $(CONTAINER_IMAGE) /bin/bash

ca-bundle:
ifndef CERT
	$(error Usage: make ca-bundle CERT=/path/to/proxy-cert.pem)
endif
	podman run --rm $(CONTAINER_IMAGE) \
		cat /etc/ssl/certs/ca-certificates.crt > $(CA_BUNDLE)
	cat $(CERT) >> $(CA_BUNDLE)
	@echo "Created $(CA_BUNDLE)"

# ── Clean ─────────────────────────────────────────────────

clean:
	rm -rf build

distclean: clean
	rm -rf zmk/.west zmk/zephyr zmk/modules zmk/tools zmk/bootloader
