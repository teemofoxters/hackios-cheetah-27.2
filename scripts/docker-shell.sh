#!/usr/bin/env bash
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
IMAGE="hackios-cheetah-builder"

if ! docker image inspect "$IMAGE" >/dev/null 2>&1; then
    echo "Building Docker image $IMAGE (Ubuntu 24.04 + LLVM 20)..."
    docker build -t "$IMAGE" "$HERE"
fi

echo "Starting interactive build shell with $HERE mounted at /work/hackios-cheetah-27.2..."
exec docker run --rm -it \
    -v "$HERE:/work/hackios-cheetah-27.2" \
    -v "$HERE/..:/work/workspace" \
    -w /work/workspace \
    "$IMAGE" "$@"
