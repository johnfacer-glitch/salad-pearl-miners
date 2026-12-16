# syntax=docker/dockerfile:1

# ==============================================================================
# SaladCloud Pre-Baked Public Miner Image (linux/amd64)
# Base: python:3.11-slim (100% drop-in compatible with salad_sniper.py)
# Strictly public miner release binaries + standard Debian runtime deps.
# ZERO secrets, ZERO wallets, ZERO private config.
# ==============================================================================

FROM --platform=linux/amd64 python:3.11-slim AS builder

ARG WILDRIG_URL="https://github.com/andru-kun/wildrig-ng/releases/download/1.0.11/wildrig-ng-linux-1.0.11.tar.gz"
ARG ONEZEROMINER_URL="https://github.com/OneZeroMiner/onezerominer/releases/download/v1.8.7/onezerominer-linux-1.8.7.tar.gz"
ARG OPMINER_URL="https://gitlab.com/-/project/88652413/uploads/b906ad24a179c53d96bd256ad69436da/opminer-linux-1.0.5.tar.gz"
ARG SRBMINER_URL="https://github.com/doktor83/SRBMiner-Multi/releases/download/3.9.5/SRBMiner-Multi-3-9-5-Linux.tar.gz"
ARG XMRIG_URL="https://github.com/xmrig/xmrig/releases/download/v6.27.0/xmrig-6.27.0-linux-static-x64.tar.gz"

RUN python3 - <<'PY'
import os
import shutil
import tarfile
import time
import urllib.request

MINERS = [
    ("wildrig-ng", os.environ["WILDRIG_URL"]),
    ("onezerominer", os.environ["ONEZEROMINER_URL"]),
    ("opminer", os.environ["OPMINER_URL"]),
    ("SRBMiner-MULTI", os.environ["SRBMINER_URL"]),
    ("xmrig", os.environ["XMRIG_URL"]),
]

os.makedirs("/out", exist_ok=True)

for bin_name, url in MINERS:
    dest = f"/out/{bin_name}"
    last_err = None
    for attempt in range(1, 4):
        try:
            print(f"=== [{attempt}/3] Downloading {bin_name} from {url} ===", flush=True)
            req = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0"})
            found = False
            members_seen = []
            with urllib.request.urlopen(req, timeout=120) as resp:
                with tarfile.open(fileobj=resp, mode="r|gz") as tf:
                    for m in tf:
                        members_seen.append((m.name, m.size, m.isfile()))
                        if m.isfile() and os.path.basename(m.name) == bin_name:
                            mf = tf.extractfile(m)
                            if mf is not None:
                                with open(dest, "wb") as out_f:
                                    shutil.copyfileobj(mf, out_f, 262144)
                                os.chmod(dest, 0o755)
                                found = True
            if not found:
                raise RuntimeError(f"{bin_name} not found in archive")
            so_files = [n for n, _, isf in members_seen if isf and ".so" in os.path.basename(n)]
            print(
                f"Extracted {dest} ({os.path.getsize(dest):,} bytes); "
                f"archive entries={len(members_seen)}, .so entries={so_files}",
                flush=True,
            )
            last_err = None
            break
        except Exception as exc:
            last_err = exc
            print(f"Attempt {attempt} failed for {bin_name}: {exc}", flush=True)
            time.sleep(3)
    if last_err is not None:
        raise last_err
PY

FROM --platform=linux/amd64 python:3.11-slim

LABEL org.opencontainers.image.source="https://github.com/johnfacer-glitch/salad-pearl-miners" \
      org.opencontainers.image.description="Pre-baked public miner binaries (wildrig-ng 1.0.11, onezerominer 1.8.7, opminer 1.0.5, SRBMiner-Multi 3.9.5, xmrig 6.27.0) on python:3.11-slim" \
      org.opencontainers.image.title="salad-pearl-miners" \
      org.opencontainers.image.version="v1"

RUN set -eux; \
    apt-get update; \
    apt-get install -y --no-install-recommends \
        ca-certificates \
        curl \
        wget \
        libgomp1; \
    rm -rf /var/lib/apt/lists/* /var/cache/apt/archives/* /tmp/*

COPY --from=builder --chmod=0755 /out/ /opt/miners/

ENV PATH="/opt/miners:${PATH}"
