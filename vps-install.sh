#!/bin/sh
# One-command install of the SagaECO server on a fresh Linux VPS
# (Ubuntu 22.04/24.04 or Debian 12, x86-64, 2 GB RAM or more). Run as root.
#
# Public server (anyone with the address can sign up and play, no Tailscale):
#   curl -fsSL https://raw.githubusercontent.com/chinnachart/eco/claude/adoring-ride-sqgy7f/vps-install.sh | PUBLIC=1 sh
# Private server (only people in your Tailscale network):
#   curl -fsSL https://raw.githubusercontent.com/chinnachart/eco/claude/adoring-ride-sqgy7f/vps-install.sh | sh
#
# What it does:
#   1. installs git, python3, Docker (and Tailscale in private mode)
#   2. adds a 2 GB swap file on small servers so the build doesn't run out of memory
#   3. downloads this kit to /opt/sagaeco, builds and starts the server
#   4. public mode: game ports open to the internet, sign-up website on HTTPS at
#      https://<ip-with-dashes>.sslip.io (or WEB_DOMAIN) with a free certificate
#      private mode: game ports and website (port 8080) only on the Tailscale address
#   5. gives the GM account `test` a random password on the first install and prints it
#   6. the sign-up website needs an invite code (random, kept on re-runs)
#   7. starts the server automatically after a reboot
# Re-running it updates the kit and keeps the database, mode, invite code and GM password.
#
# Options (environment variables):
#   PUBLIC=1            public mode (remembered on re-runs; PUBLIC=0 switches back)
#   WEB_DOMAIN=...      public mode: your own domain for the website, e.g. play.example.com
#                       (point its DNS A record at this server first)
#   GM_PASSWORD=...     set the GM password (otherwise random on first install, then kept)
#   INVITE_CODE=...     invite code for the sign-up website
#   TS_AUTHKEY=tskey-.. private mode: join Tailscale with an auth key instead of a login link
#   SAGA_HOST_IP=...    serve on this IP (public mode: the address players use)
#   SAGA_DIR=/opt/sagaeco  install folder
set -e
REPO=https://github.com/chinnachart/eco.git
BRANCH=claude/adoring-ride-sqgy7f
SAGA_DIR=${SAGA_DIR:-/opt/sagaeco}
say() { printf '\n==> %s\n' "$*"; }
old() { [ -f "$SAGA_DIR/.env" ] && sed -n "s/^$1=//p" "$SAGA_DIR/.env" | tail -1; }
[ "$(id -u)" = 0 ] || { echo "run this as root (e.g. sudo sh vps-install.sh)"; exit 1; }

case "$PUBLIC" in
  1|yes|true) MODE=public ;;
  0|no|false) MODE=tailscale ;;
  *) MODE=$(old SAGA_MODE || true); [ -n "$MODE" ] || MODE=tailscale ;;
esac
[ -n "$SAGA_HOST_IP" ] && [ "$MODE" = tailscale ] && MODE=ip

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

case $MODE in
public)
  IP=${SAGA_HOST_IP:-$(curl -4 -fsS --max-time 10 https://api.ipify.org || true)}
  [ -n "$IP" ] || IP=$(old SAGA_PUBLIC_HOST || true)
  [ -n "$IP" ] || { echo "could not find this server's public IP; run again with SAGA_HOST_IP=<ip>"; exit 1; }
  WEB_DOMAIN=${WEB_DOMAIN:-$(old SAGA_WEB_DOMAIN || true)}
  [ -n "$WEB_DOMAIN" ] || WEB_DOMAIN=$(echo "$IP" | tr . -).sslip.io
  say "Public mode: game on $IP, website on https://$WEB_DOMAIN"
  ;;
ip)
  IP=$SAGA_HOST_IP
  say "Serving on $IP (Tailscale skipped)"
  ;;
tailscale)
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
  ;;
esac

INVITE_CODE=${INVITE_CODE:-$(old SAGA_INVITE_CODE || true)}
[ -n "$INVITE_CODE" ] || INVITE_CODE=$(tr -dc 'a-z0-9' < /dev/urandom | head -c 8 || true)

say "Downloading the server kit to $SAGA_DIR"
if [ -d "$SAGA_DIR/.git" ]; then
  git -C "$SAGA_DIR" pull -q --ff-only
else
  git clone -q -b "$BRANCH" "$REPO" "$SAGA_DIR"
fi
cd "$SAGA_DIR"
if [ $MODE = public ]; then
  cat > .env <<ENV
SAGA_MODE=public
SAGA_BIND=0.0.0.0
SAGA_PUBLIC_HOST=$IP
SAGA_INVITE_CODE=$INVITE_CODE
# the website is reached through the HTTPS proxy only
SAGA_WEB_BIND=127.0.0.1
SAGA_TRUST_PROXY=1
SAGA_WEB_DOMAIN=$WEB_DOMAIN
COMPOSE_PROFILES=public
ENV
  WEB_URL=https://$WEB_DOMAIN
else
  printf 'SAGA_MODE=%s\nSAGA_BIND=%s\nSAGA_PUBLIC_HOST=%s\nSAGA_INVITE_CODE=%s\n' \
    "$MODE" "$IP" "$IP" "$INVITE_CODE" > .env
  WEB_URL=http://$IP:8080
fi

say "Building and starting the server (first time: 5-15 minutes)"
sh ./setup.sh

# Ready-to-paste sign-up form for another website, with this server's address filled in
sed "s#__SIGNUP_URL__#$WEB_URL#g" web/snippet.html > signup-snippet.html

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
  if [ $MODE = public ]; then WAIT=true
  else WAIT="for i in \$\$(seq 1 120); do ip -4 addr | grep -q ' $IP/' && exit 0; sleep 1; done; exit 1"; fi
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
# private mode: the ports listen on $IP, so wait until that address exists
ExecStartPre=/bin/sh -c "$WAIT"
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
 SagaECO is running ($MODE mode).
   Game client server address:  $IP  port 12200
   Sign-up website:             $WEB_URL
   Invite code for sign-up:     $INVITE_CODE
   GM account:  $GM_LINE
 Sign-up form for your own website: $SAGA_DIR/signup-snippet.html
   (show it with: cat $SAGA_DIR/signup-snippet.html)
 Add an account by hand:  cd $SAGA_DIR && ./add-account.sh <name> <password>
 Logs:          cd $SAGA_DIR && docker compose logs -f sagaeco-map
 Update kit:    re-run this installer
==================================================================
DONE
