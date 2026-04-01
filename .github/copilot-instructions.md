# Skree Custom Keyboard Firmware

ZMK firmware workspace for the "Skree Custom" — a split ergonomic keyboard (3x5 + 3 thumb keys per side) using Seeeduino XIAO BLE (nRF52840) controllers with a PMW3610 trackball on the right half.

## Architecture

Multi-repo workspace orchestrated by a root-level Makefile. Each subdirectory is an independent git repository:

| Directory | Repo | Purpose |
|---|---|---|
| `ZMK-XIAOv4-Std/` | `japalvia/ZMK-XIAOv4-Std` | Shield definition (`skreecustom`) — overlays, Kconfig, CI workflow |
| `miryoku_zmk/` | `japalvia/miryoku_zmk` | Miryoku layout — provides `ZMK_CONFIG` with keymaps and layout mappings |
| `zmk-pmw3610-driver/` | `japalvia/zmk-pmw3610-driver` | PMW3610 trackball sensor driver (Zephyr module) |
| `zmk/` | `zmkfirmware/zmk` (upstream, `v0.3-branch`) | ZMK firmware source |

### How the pieces connect

The shield hardware definition lives in `ZMK-XIAOv4-Std/config/boards/shields/skreecustom/` but the keymap comes from miryoku_zmk. A symlink bridges the two:

```
miryoku_zmk/config/boards/shields/xiao_flex_v4 → ZMK-XIAOv4-Std/config/boards/shields/skreecustom
miryoku_zmk/config/skreecustom.keymap → xiao_flex_v4.keymap
```

This lets `west build` with `-DZMK_CONFIG=miryoku_zmk/config` discover both the shield definition (via the directory symlink) and the miryoku keymap (via the keymap symlink). The symlinks are relative and work identically on the host and inside the build container.

## Build Commands

Builds use `podman` with the ZMK ARM toolchain container. The Makefile handles container execution, west workspace initialization, symlink setup, and compilation.

```sh
make              # Build both halves
make right        # Build right half (central, trackball)
make left         # Build left half (peripheral)
make pristine     # Force clean rebuild of both halves
make clone        # Clone all sub-repos defined in repos.yml (first-time setup)
make pull         # Pull latest from each sub-repo's tracked branch
make init         # Initialize west workspace only (automatic on first build)
make clean        # Remove build artifacts
make distclean    # Remove build artifacts + west workspace (zephyr, modules, etc.)
make shell        # Interactive shell in the build container
make flash-left   # Copy left UF2 to mounted controller
make flash-right  # Copy right UF2 to mounted controller
```

First-time setup on a new machine:
```sh
git clone --recurse-submodules <this-repo>
make right    # triggers west init + west update, then builds
```

### Flashing

Double-press the reset button on the target half (it mounts as `XIAO-SENSE`), then:

```sh
make flash-left   # or flash-right
```

### CI

`ZMK-XIAOv4-Std` has a GitHub Actions workflow using ZMK's reusable `build-user-config.yml`. The build matrix in `build.yaml` covers `skreecustom_left`, `skreecustom_right`, and `settings_reset`.

## Shield Structure (skreecustom)

The shield definition lives in `ZMK-XIAOv4-Std/config/boards/shields/skreecustom/`:

- `skreecustom.dtsi` — Shared matrix transform (10 cols × 4 rows) and kscan GPIO matrix
- `skreecustom_left.overlay` — Left-half column GPIOs
- `skreecustom_right.overlay` — Right-half column GPIOs with col-offset=5, SPI pinctrl for PMW3610, input listener
- `skreecustom_right.conf` — PMW3610 driver config (CPI, orientation, scroll)
- `Kconfig.defconfig` — Right half is central, split enabled for both

The miryoku keymap is at `miryoku_zmk/config/xiao_flex_v4.keymap` with layout mapping at `miryoku_zmk/miryoku/mapping/36/xiao_flex_v4.h`.

## Key Conventions

- **Right half is central**: `ZMK_SPLIT_ROLE_CENTRAL` — has the trackball and USB connection
- **Trackball on right only**: PMW3610 via SPI1, `scroll-layers = <4>` for scroll mode on layer 4
- **RGB underglow**: WS2812 strip (60 LEDs) via SPI3, configured in board overlay
- **NFC pin reclaim**: `CONFIG_NFCT_PINS_AS_GPIOS=y` must be set once per board, then commented out
- **Ghosting fix**: `CONFIG_ZMK_KSCAN_MATRIX_WAIT_BETWEEN_OUTPUTS=1` for polyimide PCB
- **Out-of-tree shield**: The shield is custom hardware, never found in ZMK's in-tree boards. It's always provided via `ZMK_CONFIG` + symlink
- **Build container**: `podman run --rm` per command — no persistent container state. The host workspace is mounted at `/workspace`
