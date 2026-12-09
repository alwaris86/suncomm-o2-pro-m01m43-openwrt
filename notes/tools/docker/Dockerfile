FROM debian:bookworm-slim
RUN apt-get update && apt-get install -y --no-install-recommends \
        binwalk device-tree-compiler nmap cpp git ca-certificates curl \
        squashfs-tools mtd-utils python3 python3-pip python3-venv file \
        e2fsprogs lz4 lzop p7zip-full unar xz-utils zstd libmagic1 \
    && rm -rf /var/lib/apt/lists/*
RUN python3 -m venv /opt/unblob && /opt/unblob/bin/pip install --no-cache-dir unblob
ENV PATH="/opt/unblob/bin:${PATH}"
WORKDIR /work
