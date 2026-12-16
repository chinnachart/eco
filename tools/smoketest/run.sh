#!/bin/sh
# End-to-end check of the running stack, acting like a game client.
# Usage: tools/smoketest/run.sh [user] [password] [md5|plain] [gm-command]
cd "$(dirname "$0")"
exec docker run --rm --network sagaeco_default -e SAGA_HOST=172.28.0.10 -e SAGA_MAP_HOST=172.28.0.11 \
  --entrypoint sh -v "$PWD":/t sagaeco-login:local /t/incontainer.sh "$@"
