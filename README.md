# hackios-cheetah-27.2 — iOS 27.2 / Darwin 27 on Google Pixel 7 Pro (`cheetah`)

Port of **HakiOS Darwin 27** (`xnu-12377.121.6`) + **iOS 27.2** (`24B119`, `iPhone12,1`) to **Google Pixel 7 Pro (`cheetah`, Tensor G2 / `gs201`)**, adapted from [`qkuz/hackios-lynx-27.2`](https://github.com/qkuz/hackios-lynx-27.2) (Pixel 7a).

**RAM-boot only via `fastboot boot`** — Android on flash is never modified. Rebooting the phone returns straight to Android.

## Verified Hardware Status (Pixel 7 Pro / `cheetah`)

| Subsystem | Hardware on `cheetah` | Status |
|---|---|---|
| **SoC / CPU** | Google Tensor G2 (`gs201`), 7 active cores | **Working** |
| **RAM** | 12 GB LPDDR5 (`6.25 GiB` XNU window for optimal KVA/GPU headroom) | **Working** |
| **Display & Backlight** | Samsung `S6E3HC4` OLED `1440×3120`, Exynos `DSIM0` DCS `0x51` backlight | **Working** |
| **Touchscreen** | Synaptics `S3908` (`S3908GA1B0-15.0`, `synaptics,tcm-spi`, TCM v1 @ 6.14 MHz, `LDO26M=3.3 V`) | **Working** |
| **GPU / Metal** | ARM Mali-G710 v10 (`HakiosMetal.bundle`, Mesa 26.2.6 Panfrost/AIR) | **Working** |
| **Audio** | Dual Cirrus Logic CS35L41 (`spi_7`, 30 uF boost cap `K1=0x32, K2=0x49`) + AoC (`aoc.bin`) | **Working** |
| **Battery / Charging** | MAX77759 (`hsi2c_13`, `0x36`/`0x69`) | **Working** |
| **Buttons & USB** | Power, Volume Up/Down, `usbmux`, live USB serial console | **Working** |
| **Wi-Fi / Bluetooth** | Broadcom BCM4389 | Not yet ported (`wifi=0`) |
| **Cellular Modem** | Exynos 5300 | Not supported |

## Key Changes from `lynx` (Pixel 7a) → `cheetah` (Pixel 7 Pro)

- **Board DTS (`dts/cheetah/`):** Added `cheetah` board definition for `gs201` (`darwin-board="cheetah"`).
- **Loader (`lynxld/lynxld.c`):**
  - Dynamic `/memory` FDT parser supporting `#address-cells = <2>, #size-cells = <1>` (12-byte tuples on 12 GB `cheetah`).
  - `WIN_SIZE_MAX = 0x190000000` (`6.25 GiB`) to avoid XNU compressor starving `kmem_data_shared_range` / Mali GPU BO allocations.
  - Dynamic `DPP0_DMA` (`0x1C0B0000`) framebuffer probing (`1440×3120 @ 0xfac00000`).
- **Touchscreen (`lynxld/touch_up.c`, `lynxld/acpm/acpm_lynx_cfg.h`, `drivers/board/lynx_touch.c`):**
  - Raised `LDO26M` rail to `3.3 V` (`vsel = 60`), 20 ms reset + 200 ms boot delay, SPI clock divided to `6.144 MHz` (`<= 10 MHz` DTS limit).
  - Implemented Synaptics TCM v1 SPI driver (`0xFF` MOSI idle reads, single-transfer 64-byte reads, `CMD_SET_TOUCH_REPORT_CONFIG = 0x26`, `APP_INFO` `max_x`/`max_y` at offsets `32..35`).
- **Display Backlight (`patches/hakios-darwin27-lynx.patch`):** Enabled Exynos GS201 `DSIM0` DCS `0x51` backlight for `"cheetah"`.
- **Audio (`drivers/board/lynx_amp.c`):** Updated CS35L41 boost coefficients for cheetah's 30 uF boost capacitor (`K1=0x32, K2=0x49`).
- **LLVM `ld64.lld` Linux-build compatibility (`patches/libmini-lc-main.patch`, `patches/xnu-executable-boothash-fallback.patch`):**
  - Fixed `libmini` (`start.S` / `mini.c`) to accept `LC_MAIN` (`x0=argc, x1=argv, x2=envp`) as well as `LC_UNIXTHREAD`.
  - Added fallback `executable_boothash=` generation in `bsd/kern/kern_exec.c` when `ubc_cs_getcdhash()` fails on `ld64.lld`-linked binaries.

## Building

> This repository contains **only open-source port code, patches, DTS, and build scripts** — no Apple IPSW files, SDKs, or Google proprietary firmware blobs are included.

### Prerequisites
- Docker (see [`Dockerfile`](Dockerfile) and [`scripts/docker-shell.sh`](scripts/docker-shell.sh))
- Stock Pixel 7 Pro `boot.img`, `mali_csffw-r54p3.bin`, and `aoc.bin` (from your Pixel 7 Pro or official Google factory image)
- Apple `iPhone12,1` iOS 27.2 (`24B119`) IPSW + `iPhoneOS16.5.sdk`

### Quick Build Steps (inside Docker)
```bash
# 1. Clone upstream HakiOS kernel at base commit e72c3ed and apply cheetah overlay
git clone https://github.com/oosexgang/hakios-xnu-kernel.git
git -C hakios-xnu-kernel checkout e72c3ed
./hackios-cheetah-27.2/scripts/apply-to-hakios.sh ./hakios-xnu-kernel

# 2. Place cheetah firmware blobs:
#    - mali_csffw-r54p3.bin -> hakios-xnu-kernel/firmware/cheetah/fw/ (and lynx/fw/)
#    - aoc.bin              -> fw-cheetah/
#    - stock boot.img       -> cheetah-boot.img
#    And unpack iPhone12,1 iOS 27.2 (24B119) IPSW into ./ios27

# 3. Assemble XNU, apply boothash fallback patch, and build kernel + GSPE
cd hakios-xnu-kernel
bash kernel/assemble.sh ../xnu-12377-hakios
git -C ../xnu-12377-hakios apply ../hackios-cheetah-27.2/patches/xnu-executable-boothash-fallback.patch
bash kernel/build.sh
python3 ../hackios-cheetah-27.2/mkpe-manifest.py \
  < ../xnu-12377-hakios/BUILD/obj/mach.development.bcm2837 > ../kernel.gspe
python3 ../hackios-cheetah-27.2/tools/check-gspe.py ../kernel.gspe

# 4. Build Mali Metal bundle, userland dylibs, ramdisk, and system27.apfs
bash darwin/userland/metal.sh
bash darwin/userland/inj26.sh
BOARD=cheetah bash darwin/userland/root26-darwin.sh
METAL=1 LAUNCHDAEMONS=../ios27/jobs26 EXTRA_FW=../fw-cheetah \
  python3 darwin/tools/mkimage26.py --prune ../system27.apfs

# 5. Build loader & pack cheetah-darwin27.img
cd ..
python3 hakios-xnu-kernel/arch/arm64/boot/mkidentity.py \
  ios27/DeviceTree.n104ap.im4p > hackios-cheetah-27.2/lynxld/identity.h
HAKIOS="$PWD/hakios-xnu-kernel" FW="$PWD/fw-cheetah" \
  sh hackios-cheetah-27.2/lynxld/build.sh
python3 hackios-cheetah-27.2/tools/mkimg-lynx.py \
  cheetah-boot.img auto \
  hackios-cheetah-27.2/lynxld/out/lynxld.bin \
  cheetah-darwin27.img \
  --gspe kernel.gspe \
  --rd ios27/root26-darwin.apfs \
  --cmd "$(cat hackios-cheetah-27.2/configs/cheetah-darwin27.args)"
```

## Booting on Pixel 7 Pro

```bash
# 1. Put Pixel 7 Pro into Fastboot Mode (Power + Volume Down)
fastboot boot cheetah-darwin27.img && sudo ./lynxrun system27.apfs bootlog
```

## Credits
- **HakiOS** (`oosexgang/hakios-xnu-kernel`)
- **`qkuz/hackios-lynx-27.2`** — original Pixel 7a (`lynx`) port that this Pixel 7 Pro (`cheetah`) port is based on
