# Skree Custom Keyboard Firmware
#
# Usage:
#   make              Build both halves
#   make right        Build right half (central, trackball)
#   make left         Build left half (peripheral)
#   make pristine     Force clean rebuild of both halves
#   make init         Initialize west workspace (automatic on first build)
#   make clean        Remove build artifacts
#   make distclean    Remove build artifacts and west workspace
#   make flash-left   Copy left firmware to mounted controller
#   make ca-bundle CERT=… Create CA bundle for transparent HTTPS proxy (run once)

# ── Container ─────────────────────────────────────────────
CONTAINER_IMAGE := docker.io/zmkfirmware/zmk-dev-arm:3.5
WORKSPACE       := /workspace

# ── Board & Shield ────────────────────────────────────────
BOARD        := seeeduino_xiao_ble
SHIELD_LEFT  := skreecustom_left
SHIELD_RIGHT := skreecustom_right

# ── Paths (inside container) ──────────────────────────────
ZMK_DIR           := $(WORKSPACE)/zmk
ZMK_APP           := $(ZMK_DIR)/app
ZMK_CONFIG        := $(WORKSPACE)/miryoku_zmk/config
ZMK_EXTRA_MODULES := $(WORKSPACE)/zmk-pmw3610-driver
BUILD_DIR         := $(WORKSPACE)/build

# ── Shield symlink ────────────────────────────────────────
# Makes the skreecustom shield discoverable when ZMK_CONFIG
# points to miryoku_zmk/config. Relative path works on host
# and inside the container regardless of mount point.
SHIELD_LINK     := miryoku_zmk/config/boards/shields/xiao_flex_v4
SHIELD_LINK_REL := ../../../../ZMK-XIAOv4-Std/config/boards/shields/skreecustom

# ── Keymap symlink ────────────────────────────────────────
# ZMK resolves keymap by shield name. The miryoku keymap is
# named xiao_flex_v4.keymap but the shield is skreecustom.
KEYMAP_LINK   := miryoku_zmk/config/skreecustom.keymap
KEYMAP_TARGET := xiao_flex_v4.keymap

# ── Flash target ──────────────────────────────────────────
FLASH_MOUNT := /run/media/$(USER)/XIAO-BOOT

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
.PHONY: all left right pristine clean distclean init \
        flash-left flash-right shell

all: left right
	@echo ""
	@echo "Build complete. Firmware:"
	@echo "  build/left/zephyr/zmk.uf2"
	@echo "  build/right/zephyr/zmk.uf2"

# ── Setup ─────────────────────────────────────────────────

$(SHIELD_LINK):
	mkdir -p $(dir $@)
	ln -s $(SHIELD_LINK_REL) $@

$(KEYMAP_LINK):
	ln -s $(KEYMAP_TARGET) $@

# West workspace lives inside zmk/ (topdir = zmk/, manifest = zmk/app/)
zmk/.west/config:
	$(RUN) west init -l app/

zmk/.west/.update_stamp: zmk/.west/config
	$(RUN) west update
	@touch $@

init: zmk/.west/.update_stamp $(SHIELD_LINK) $(KEYMAP_LINK)

# ── Build ─────────────────────────────────────────────────

right: zmk/.west/.update_stamp $(SHIELD_LINK) $(KEYMAP_LINK)
	$(RUN_APP) west build -d $(BUILD_DIR)/right -b $(BOARD) \
		-- -DSHIELD=$(SHIELD_RIGHT) \
		   -DZMK_CONFIG=$(ZMK_CONFIG) \
		   -DZMK_EXTRA_MODULES=$(ZMK_EXTRA_MODULES) \
		   -DCONFIG_ZMK_POINTING=y

left: zmk/.west/.update_stamp $(SHIELD_LINK) $(KEYMAP_LINK)
	$(RUN_APP) west build -d $(BUILD_DIR)/left -b $(BOARD) \
		-- -DSHIELD=$(SHIELD_LEFT) \
		   -DZMK_CONFIG=$(ZMK_CONFIG)

pristine: zmk/.west/.update_stamp $(SHIELD_LINK) $(KEYMAP_LINK)
	$(RUN_APP) west build -p -d $(BUILD_DIR)/right -b $(BOARD) \
		-- -DSHIELD=$(SHIELD_RIGHT) \
		   -DZMK_CONFIG=$(ZMK_CONFIG) \
		   -DZMK_EXTRA_MODULES=$(ZMK_EXTRA_MODULES) \
		   -DCONFIG_ZMK_POINTING=y
	$(RUN_APP) west build -p -d $(BUILD_DIR)/left -b $(BOARD) \
		-- -DSHIELD=$(SHIELD_LEFT) \
		   -DZMK_CONFIG=$(ZMK_CONFIG)

# ── Flash ─────────────────────────────────────────────────

flash-left: build/left/zephyr/zmk.uf2
	cp $< $(FLASH_MOUNT)/

flash-right: build/right/zephyr/zmk.uf2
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
