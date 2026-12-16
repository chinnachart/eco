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
printf '.git\n.dockerignore\n' > SagaECO/.dockerignore   # keep git history out of the build
docker compose up -d --build
echo "Waiting for the map server to register with the login server (about 1-2 minutes)..."
i=0; until docker compose logs sagaeco-login 2>&1 | grep -q 'requesting configuration'; do
  i=$((i+1)); [ $i -gt 60 ] && { echo "timed out; check: docker compose logs"; exit 1; }; sleep 5; done
# test with a throwaway GM account, so this works whatever the `test` password is
pw=$(tr -dc 'A-Za-z0-9' < /dev/urandom | head -c 16 || true)
sh ./add-account.sh smoketest "$pw" 255 >/dev/null
# (retried: after a restart the servers can need another minute to accept logins)
for try in 1 2 3 4 5 6; do
  sh tools/smoketest/run.sh smoketest "$pw" md5 '!level 1' && break
  [ $try = 6 ] || { echo "(not ready yet, retrying in 20 s)"; sleep 20; }
done
sh ./add-account.sh smoketest "$(tr -dc 'A-Za-z0-9' < /dev/urandom | head -c 16 || true)" 0 >/dev/null
echo "Server is up on ports 12200 (login) and 12201 (map). GM account: test (password test unless you changed it)"
