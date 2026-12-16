#!/bin/sh
# One-shot setup for Linux/macOS (Windows: use setup.ps1).
# Clones SagaECO at the tested commit, applies the local fixes, builds and starts
# MySQL + login (12200) + map (12201), then runs the end-to-end smoke test.
set -e
cd "$(dirname "$0")"
COMMIT=ab51ddc63115930a5cc8dc301282cd8df7a3e93f
if [ ! -d SagaECO ]; then
  git clone https://github.com/tarathep/SagaECO.git SagaECO
  git -C SagaECO checkout -q "$COMMIT"
fi
if command -v python3 >/dev/null 2>&1; then PY="python3"
else PY="docker run --rm -v $PWD:/w -w /w python:3-alpine python3"; fi
$PY scripts/fix_item_csv.py SagaECO/Configuration/DB/item.csv
$PY scripts/patch_sagaeco.py SagaECO
docker compose up -d --build
echo "Waiting for the map server to register with the login server (about 1-2 minutes)..."
i=0; until docker compose logs sagaeco-login 2>&1 | grep -q 'requesting configuration'; do
  i=$((i+1)); [ $i -gt 60 ] && { echo "timed out; check: docker compose logs"; exit 1; }; sleep 5; done
sh tools/smoketest/run.sh test test md5 '!level 1' || true
echo "Server is up: login 127.0.0.1:12200, map 127.0.0.1:12201, GM account test/test"
