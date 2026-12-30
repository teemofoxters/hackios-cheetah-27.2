FROM ubuntu:24.04

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates curl gnupg lsb-release software-properties-common wget \
    git gawk flex bison tcsh uuid-dev liblzfse1 libusb-1.0-0-dev lz4 \
    python3 python3-pip python3-venv python3-mako python3-yaml python3-packaging \
    ninja-build meson make cmake pkg-config xz-utils unzip cpio device-tree-compiler \
    autoconf automake libtool m4 perl libssl-dev zlib1g-dev libplist-dev 7zip \
    && curl -fsSL https://apt.llvm.org/llvm-snapshot.gpg.key | gpg --dearmor -o /usr/share/keyrings/llvm.gpg \
    && echo "deb [signed-by=/usr/share/keyrings/llvm.gpg] http://apt.llvm.org/noble/ llvm-toolchain-noble-20 main" \
       > /etc/apt/sources.list.d/llvm-20.list \
    && apt-get update && apt-get install -y --no-install-recommends \
       clang-20 lld-20 llvm-20 clang lld llvm \
    && rm -rf /var/lib/apt/lists/*

RUN git config --global core.autocrlf false

RUN apt-get update && apt-get install -y --no-install-recommends libncurses-dev libxml2-dev patch file xxd && rm -rf /var/lib/apt/lists/* \
    && git clone --depth 1 https://github.com/ProcursusTeam/ldid.git /tmp/ldid \
    && make -C /tmp/ldid CXX=clang++ -j$(nproc) INSTALLPREFIX=/usr/local install \
    && rm -rf /tmp/ldid

ENV LDID=/usr/local/bin/ldid

ENV XNU_CLANG_DIR=/usr/lib/llvm-20/bin
ENV LLVM_DIR=/usr/lib/llvm-20/bin
ENV DARWIN_LLD=1
ENV PATH="/usr/lib/llvm-20/bin:${PATH}"

WORKDIR /work
CMD ["/bin/bash"]
