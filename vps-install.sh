#!/bin/sh
# One-command install of the SagaECO server on a fresh Linux VPS
# (Ubuntu 22.04/24.04 or Debian 12, x86-64, 2 GB RAM or more). Run as root:
#
#   curl -fsSL https://raw.githubusercontent.com/chinnachart/eco/claude/adoring-ride-sqgy7f/vps-install.sh | sh
#
# What it does:
#   1. installs git, python3, Docker and Tailscale (skips anything already installed)
#   2. adds a 2 GB swap file on small servers so the build doesn't run out of memory
#   3. joins this server to your Tailscale network (prints a login link the first time)
#   4. downloads this kit to /opt/sagaeco, builds and starts the server
#   5. makes the game ports listen ONLY on the Tailscale address, so only people in
#      your Tailscale network can reach them (the public internet can't)
#   6. gives the GM account `test` a random password and prints it
#   7. starts the sign-up website on port 8080 (needs an invite code you give friends)
#   8. starts the server automatically after a reboot
#
# Options (environment variables):
#   GM_PASSWORD=...     use this GM password instead of a random one
#   INVITE_CODE=...     invite code for the sign-up website (default: random, kept on re-runs)
#   TS_AUTHKEY=tskey-.. join Tailscale with an auth key instead of the login link
#   SAGA_HOST_IP=1.2.3.4  skip Tailscale and serve on this IP instead (e.g. the VPS's
#                         public IP: then ANYONE on the internet can reach the server)
#   SAGA_DIR=/opt/sagaeco  install folder
set -e
REPO=https://github.com/chinnachart/eco.git
BRANCH=claude/adoring-ride-sqgy7f
SAGA_DIR=${SAGA_DIR:-/opt/sagaeco}
say() { printf '\n==> %s\n' "$*"; }
[ "$(id -u)" = 0 ] || { echo "run this as root (e.g. sudo sh vps-install.sh)"; exit 1; }

say "Installing base tools"
need=""
for c in git python3 curl; do command -v $c >/dev/null 2>&1 || need="$need $c"; done
if [ -n "$need" ]; then
  apt-get update -q
  DEBIAN_FRONTEND=noninteractive apt-get install -y -q $need ca-certificates
fi
if ! command -v docker >/dev/null 2>&1; then
  say "Installing Docker (official get.docker.com script)"
  curl -fsSL https://get.docker.com | sh
fi
docker compose version >/dev/null 2>&1 || { echo "docker compose plugin missing"; exit 1; }

mem_mb=$(awk '/MemTotal/ {print int($2/1024)}' /proc/meminfo)
if [ "$mem_mb" -lt 3500 ] && ! swapon --show 2>/dev/null | grep -q .; then
  say "Adding a 2 GB swap file (this server has ${mem_mb} MB RAM)"
  if fallocate -l 2G /swapfile 2>/dev/null && chmod 600 /swapfile && mkswap /swapfile >/dev/null && swapon /swapfile; then
    grep -q '^/swapfile' /etc/fstab || echo '/swapfile none swap sw 0 0' >> /etc/fstab
  else
    rm -f /swapfile; echo "(could not add swap; continuing)"
  fi
fi

if [ -n "$SAGA_HOST_IP" ]; then
  IP=$SAGA_HOST_IP
  say "Serving on $IP (Tailscale skipped)"
else
  if ! command -v tailscale >/dev/null 2>&1; then
    say "Installing Tailscale"
    curl -fsSL https://tailscale.com/install.sh | sh
  fi
  if ! tailscale ip -4 >/dev/null 2>&1; then
    say "Joining your Tailscale network"
    if [ -n "$TS_AUTHKEY" ]; then tailscale up --authkey "$TS_AUTHKEY"
    else echo "Open the link below in your browser and sign in with your Tailscale account:"; tailscale up; fi
  fi
  IP=$(tailscale ip -4 | head -1)
  say "This server's Tailscale address is $IP"
fi

say "Downloading the server kit to $SAGA_DIR"
if [ -d "$SAGA_DIR/.git" ]; then
  git -C "$SAGA_DIR" pull -q --ff-only
else
  git clone -q -b "$BRANCH" "$REPO" "$SAGA_DIR"
fi
cd "$SAGA_DIR"
# keep the invite code across re-runs
if [ -z "$INVITE_CODE" ] && [ -f .env ]; then
  INVITE_CODE=$(sed -n 's/^SAGA_INVITE_CODE=//p' .env)
fi
[ -n "$INVITE_CODE" ] || INVITE_CODE=$(tr -dc 'a-z0-9' < /dev/urandom | head -c 8 || true)
printf 'SAGA_BIND=%s\nSAGA_PUBLIC_HOST=%s\nSAGA_INVITE_CODE=%s\n' "$IP" "$IP" "$INVITE_CODE" > .env

say "Building and starting the server (first time: 5-15 minutes)"
sh ./setup.sh

# Replace the default test/test GM password on the first install (or when GM_PASSWORD is given);
# later re-runs keep whatever password `test` has.
cur=$(docker compose exec -T sagaeco-db mysql -N -usaga -psaga_local_pw sagaeco \
      -e "SELECT password FROM login WHERE username='test'" 2>/dev/null || true)
if [ -n "$GM_PASSWORD" ] || [ "$cur" = test ]; then
  [ -n "$GM_PASSWORD" ] || GM_PASSWORD=$(tr -dc 'A-Za-z0-9' < /dev/urandom | head -c 12 || true)
  sh ./add-account.sh test "$GM_PASSWORD" 255 >/dev/null
  GM_LINE="test / $GM_PASSWORD   (write this down)"
else
  GM_LINE="test / (unchanged; set a new one with: ./add-account.sh test <password> 255)"
fi

if [ -d /run/systemd/system ]; then
  say "Enabling start on boot"
  cat > /etc/systemd/system/sagaeco.service <<UNIT
[Unit]
Description=SagaECO server (docker compose in $SAGA_DIR)
Requires=docker.service
After=docker.service network-online.target tailscaled.service
Wants=network-online.target

[Service]
Type=oneshot
RemainAfterExit=yes
WorkingDirectory=$SAGA_DIR
# the game ports listen on $IP, so wait until that address exists
ExecStartPre=/bin/sh -c 'for i in \$(seq 1 120); do ip -4 addr | grep -q " $IP/" && exit 0; sleep 1; done; exit 1'
ExecStart=/usr/bin/docker compose up -d
ExecStop=/usr/bin/docker compose stop

[Install]
WantedBy=multi-user.target
UNIT
  systemctl daemon-reload
  systemctl enable -q sagaeco.service
fi

cat <<DONE

==================================================================
 SagaECO is running.
   Server address for the game client: $IP  port 12200
   Sign-up website for friends:  http://$IP:8080   invite code: $INVITE_CODE
   GM account:  $GM_LINE
 Add a friend by hand:  cd $SAGA_DIR && ./add-account.sh <name> <password>
 Logs:          cd $SAGA_DIR && docker compose logs -f sagaeco-map
 Update kit:    re-run this installer
==================================================================
DONE
