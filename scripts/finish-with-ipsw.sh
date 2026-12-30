#!/usr/bin/env bash
# One-shot finalizer once you have iPhone12,1 iOS 27.2 (24B119) IPSW on disk:
#   ./scripts/finish-with-ipsw.sh /path/to/iPhone12,1_27.2_24B119_Restore.ipsw
#
# Optional env:
#   RETURN_AFTER=45   auto-return to Android with kernel log + framebuffer after 45s (recommended for 1st boot test)
set -euo pipefail

IPSW_HOST="${1:?Usage: $0 /path/to/iPhone12,1_..._Restore.ipsw}"
[ -f "$IPSW_HOST" ] || { echo "IPSW not found: $IPSW_HOST" >&2; exit 1; }

IPSW_DIR="$(cd "$(dirname "$IPSW_HOST")" && pwd)"
IPSW_BASE="$(basename "$IPSW_HOST")"
SCRATCH="${WORK_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}"
RET_ENV=""
[ -z "${RETURN_AFTER:-}" ] || RET_ENV="-e RETURN_AFTER=${RETURN_AFTER}"

docker run --rm \
    -v "$SCRATCH:/work" \
    -v "$IPSW_DIR:/ipsw:ro" \
    -w /work/hakios-xnu-kernel \
    -e XNU_CLANG_DIR=/usr/lib/llvm-20/bin \
    -e LLVM_DIR=/usr/lib/llvm-20/bin \
    -e DARWIN_SDK=/work/sdks/iPhoneOS16.5.sdk \
    -e DARWIN_LLD=1 \
    -e LDID=/work/xnu-12377-hakios-deps/host/bin/ldid \
    $RET_ENV \
    hackios-cheetah-builder bash -c "
set -euo pipefail
if [ -x /work/xnu-12377-hakios-deps/host/bin/ipsw ]; then
    ln -sf /work/xnu-12377-hakios-deps/host/bin/ipsw /usr/local/bin/ipsw
elif ! command -v ipsw >/dev/null 2>&1; then
    echo 'Installing blacktop/ipsw CLI...'
    ARCH=\$(dpkg --print-architecture)
    IPSW_URL=\$(curl -fsSL https://api.github.com/repos/blacktop/ipsw/releases/latest | python3 -c \"import sys,json; a=json.load(sys.stdin)['assets']; print(next(x['browser_download_url'] for x in a if x['name'].startswith('ipsw_') and x['name'].endswith('linux_' + '\$ARCH' + '.tar.gz')))\")
    mkdir -p /tmp/ipsw-dl
    curl -fsSL \"\$IPSW_URL\" | tar -xz -C /tmp/ipsw-dl
    IPSW_BIN=\$(find /tmp/ipsw-dl -type f -name ipsw | head -n 1)
    cp \"\$IPSW_BIN\" /work/xnu-12377-hakios-deps/host/bin/ipsw
    chmod +x /work/xnu-12377-hakios-deps/host/bin/ipsw
    ln -sf /work/xnu-12377-hakios-deps/host/bin/ipsw /usr/local/bin/ipsw
    rm -rf /tmp/ipsw-dl
fi
if [ ! -f /work/ios27/BuildManifest.plist ]; then
    echo 'Unpacking IPSW into /work/ios27...'
    bash darwin/tools/unpack.sh \"/ipsw/$IPSW_BASE\" /work/ios27
fi
echo 'Building userland dylibs + cheetah ramdisk...'
bash darwin/userland/inj26.sh
BOARD=cheetah bash darwin/userland/root26-darwin.sh
echo 'Building system27.apfs...'
METAL=1 LAUNCHDAEMONS=/work/ios27/jobs26 EXTRA_FW=/work/fw-cheetah \
    python3 darwin/tools/mkimage26.py --prune /work/system27.apfs
echo 'Generating identity.h and building cheetahld (lynxld.bin)...'
DT_FILE=\$(ls /work/ios27/DeviceTree.*.im4p /work/ios27/DeviceTree.bin 2>/dev/null | head -n 1)
python3 arch/arm64/boot/mkidentity.py \"\$DT_FILE\" > /work/hackios-cheetah-27.2/lynxld/identity.h
HAKIOS=/work/hakios-xnu-kernel FW=/work/fw-cheetah \
    sh /work/hackios-cheetah-27.2/lynxld/build.sh
echo 'Packing cheetah-darwin27.img...'
RD_FILE=\$(find /work/hakios-xnu-kernel /work/xnu-12377-hakios-deps -name 'root26-darwin.apfs' | head -n 1)
rm -f /work/cheetah-darwin27.img
python3 /work/hackios-cheetah-27.2/tools/mkimg-lynx.py \
    /work/cheetah-boot.img auto \
    /work/hackios-cheetah-27.2/lynxld/out/lynxld.bin \
    /work/cheetah-darwin27.img \
    --gspe /work/kernel.gspe \
    --rd \"\$RD_FILE\" \
    --cmd \"\$(cat /work/hackios-cheetah-27.2/configs/cheetah-darwin27.args)\"
ls -lh /work/cheetah-darwin27.img /work/system27.apfs
echo '=== READY TO BOOT ==='
echo "1. fastboot boot ${SCRATCH}/cheetah-darwin27.img"
echo "2. sudo ./lynxrun ${SCRATCH}/system27.apfs bootlog"
"
