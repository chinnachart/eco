# SagaECO private server kit

Runs the [SagaECO](https://github.com/tarathep/SagaECO) Emil Chronicle Online
server emulator on your own PC: MySQL 5.7 + login server (port 12200) + map
server (port 12201) in Docker, built from source, reachable only from this PC.

**GM account: `test` / `test`** (GM level 255, every GM command allowed).

## Quick start

You need **Docker Desktop** (running) and **Git**. Python 3 is optional; without it
the scripts run in a small `python:3-alpine` container.

Windows (PowerShell, in this folder):
```powershell
powershell -ExecutionPolicy Bypass -File .\setup.ps1
```
Linux / macOS:
```sh
./setup.sh
```
The setup script:
1. Clones SagaECO at the tested commit `ab51ddc` into `./SagaECO`.
2. Repairs `item.csv` and applies the login patches (both described below).
3. Builds and starts the containers. The first build takes a few minutes, and the
   map server needs another 1–2 minutes to load.
4. Runs a client-like end-to-end test. The last lines should all be `[ OK ]`.

Every day after that:
```sh
docker compose up -d        # start
docker compose down         # stop (keeps accounts/characters)
docker compose logs -f sagaeco-login sagaeco-map
docker compose down -v      # stop AND wipe the database
```

## Checking it works without a game client

`tools/smoketest` is a small test client built on the server's own network
library. It does what the game client does:

1. Logs in.
2. Creates a character if slot 0 is empty.
3. Selects it and moves to the map server.
4. Enters the world.
5. Types a GM command.

```sh
sh tools/smoketest/run.sh test test md5 "!level 50"    # client sends MD5 of the password
sh tools/smoketest/run.sh test test plain "!go"        # client sends the password itself
# give and equip items (comma-separated IDs); "dem" uses a DEM character in slot 1
sh tools/smoketest/run.sh test test md5 "" "60088000,60087700,10025900" emil
sh tools/smoketest/run.sh test test md5 "!level 110" "81800000,81800600" dem
```
GM commands that run are recorded in the database `log` table:
```sh
docker compose exec sagaeco-db mysql -usaga -psaga_local_pw sagaeco -e "SELECT name,lv FROM \`char\`; SELECT detail FROM log;"
```

## Connecting a game client

- The client isn't included. The server speaks the **`Saga10`** packet protocol
  (`<Version>` in `config/SagaMap.xml`). It logs the client's version string but
  doesn't check it. The repo doesn't name an exact client build or patch.
- Point the client at **127.0.0.1:12200**. How you set the server address depends
  on your client build.
- The login server tells the client where the map server is (`SAGA_PUBLIC_HOST`,
  default `127.0.0.1`). Leave it if the client runs on the same PC; for other PCs see
  [Playing online with friends](#playing-online-with-friends).
- New characters start at map 30204000 (DEM: 30203003). Both are hosted.

## Playing online with friends

The server runs on one PC (the host). Friends run only the game client and connect to it.

**1. Put everyone on a private network (recommended: Tailscale).**
Install [Tailscale](https://tailscale.com) (free) on the host and on each friend's PC, sign in,
and invite your friends to your tailnet (or share just the host machine with them). This works
wherever each person is, over the internet; nobody needs to be on your home network. The free
Personal plan allows 6 users per tailnet (you + 5 friends); share the host machine instead to go
beyond that. The host
gets an address like `100.101.102.103`: on the host run `tailscale ip -4` to see it.
ZeroTier or Radmin VPN work the same way. Without a VPN you'd have to forward TCP 12200 and
12201 on your router to the host and give out your public IP. That exposes an old,
unaudited server to the whole internet, so prefer the VPN.

**2. Tell the server that address.** In the folder with `docker-compose.yml`:
```powershell
copy .env.example .env
notepad .env
```
Set (using your own VPN IP):
```
SAGA_BIND=0.0.0.0
SAGA_PUBLIC_HOST=100.101.102.103
```
then `docker compose up -d`. `SAGA_PUBLIC_HOST` must be an IP that **every** player can
reach, the host included, so the host's own client also uses this address, not 127.0.0.1.
On a home network (everyone on the same Wi-Fi) use the host's LAN IP (`ipconfig`) instead.

**3. Allow the ports through the Windows firewall** (on the host, PowerShell as administrator):
```powershell
New-NetFirewallRule -DisplayName "SagaECO" -Direction Inbound -Protocol TCP -LocalPort 12200,12201 -Action Allow
```

**4. Make an account for each friend** (see [Adding accounts](#adding-accounts)). One account
can only be logged in once at a time.

**5. Secure the GM account.** `test`/`test` has full GM rights (`!kick`, `!raw` …). Change it
before anyone else can reach the server:
```powershell
docker compose exec sagaeco-db mysql -usaga -psaga_local_pw sagaeco -e "UPDATE login SET password='NEW_PASSWORD', deletepass='NEW_PASSWORD' WHERE username='test';"
```

**6. Everyone connects** with the same Saga10 client pointed at `<SAGA_PUBLIC_HOST>:12200`.

The host PC (and Docker Desktop) must stay on while people play. The server uses about
1 GB of RAM. To go back to local-only, delete `.env` and run `docker compose up -d`.

## Running it on a rented server (VPS)

A VPS runs 24/7, so your own PC can be off. Friends anywhere connect through Tailscale.

1. **Make a free Tailscale account** at tailscale.com and install Tailscale on your PC.
2. **Rent a VPS:** Ubuntu 24.04, x86-64 (not ARM), **Singapore** region (low lag from Thailand),
   **2 GB RAM or more** (4 GB is more comfortable), 25 GB disk. DigitalOcean, Vultr, Linode
   and Hetzner all offer this. The provider gives you its public IP and a root password or SSH key.
3. **Log in to it** from PowerShell on your PC: `ssh root@<VPS public IP>`
4. **Run the installer** (one line):
   ```sh
   curl -fsSL https://raw.githubusercontent.com/chinnachart/eco/claude/adoring-ride-sqgy7f/vps-install.sh | sh
   ```
   It prints a Tailscale login link: open it and sign in with **your** Tailscale account.
   The first build takes 5–15 minutes. At the end it prints the server address (`100.x.y.z`)
   and a random password for the GM account `test`. **Write the password down.**
   Want a password you choose? Put `GM_PASSWORD=yourpassword ` before `sh` at the end of the line.
5. **Invite your friends:** in the Tailscale admin console, invite each friend (free plan: you + 5),
   or share just the VPS machine with them. Each friend installs Tailscale and signs in.
6. **Friends make their own accounts** on the sign-up website `http://100.x.y.z:8080`,
   using the invite code the installer printed (Thai/English page; they can also change their
   password there). You can still make accounts by hand on the VPS:
   `cd /opt/sagaeco && ./add-account.sh somchai pass123`
7. **Everyone points the game client at `100.x.y.z`, port 12200.**

![Sign-up website](docs/signup-website.png)

The game ports and the website listen only on the Tailscale address, so people outside your Tailscale
network can't reach them. The server restarts by itself after the VPS reboots. To update the
kit later, run the installer line again; it keeps the database.

Useful commands on the VPS (in `/opt/sagaeco`):
`docker compose logs -f sagaeco-map` (live log), `docker compose restart` (restart),
`./add-account.sh <name> <password> 255` (make a GM).

### Public mode: anyone can sign up and play, no Tailscale

Install with `PUBLIC=1`:
```sh
curl -fsSL https://raw.githubusercontent.com/chinnachart/eco/claude/adoring-ride-sqgy7f/vps-install.sh | PUBLIC=1 sh
```
- Game ports 12200/12201 are open to the internet. Players point the client at the VPS's
  public IP, port 12200.
- The sign-up website runs on HTTPS at `https://<ip-with-dashes>.sslip.io` (e.g.
  `https://203-0-113-5.sslip.io`) with a free Let's Encrypt certificate. If you own a domain,
  point a DNS A record (e.g. `play.example.com`) at the VPS and add `WEB_DOMAIN=play.example.com`
  before `sh`.
- Sign-up still needs the invite code. Share it only with people you want; anyone who has it can
  make accounts. To change it: re-run the installer with `INVITE_CODE=newcode` before `sh`.
- **Put the sign-up form on your own website:** the installer writes
  `/opt/sagaeco/signup-snippet.html` with your server's address filled in. Paste that block into
  any page (Vercel, Netlify, WordPress "Custom HTML" block, …). Submitting it creates the account
  on the VPS and shows the result in a new tab.

  ![Sign-up form on another website](docs/signup-snippet.png)
- Re-running the installer keeps public mode; `PUBLIC=0` switches back to Tailscale-only.
- **Risk:** the game server is old code that was never security-reviewed, and strangers and bots
  can reach it. Keep backups (`docker compose exec sagaeco-db mysqldump -usaga -psaga_local_pw sagaeco > backup.sql`)
  and keep the GM password private.

## GM commands (account `test`, level 255)

Type them in normal chat. Commands starting with `!` need GM level; `/` commands are for everyone.

| Command | Level |
|---|---|
| `!warp` `!heal` `!go` `!speed` `!hair*` `!event` `!info` `!ch` | 20 |
| `!level` `!joblv` `!job` `!gold` `!statpoints` `!skillpoints` `!hide` | 60 |
| `!revive` `!effect` `!skill` `!skillclear` | 100 |
| `!item` `!shoppoint` `!gmob` `!who` `!who2` `!who3` `!mode` | 200 |
| `!commandlist` `!announce` `!kick` `!recall` `!jump` `!mob` `!summon` `!spawn` `!reloadscript` `!raw` … | 255 |

Levels come from `SagaECO/Configuration/Config/GMCommand.csv`. `!commandlist` lists them in game.

## Adding accounts

Nothing creates accounts automatically. On Linux/VPS: `./add-account.sh <name> <password> [gmlevel]`.
On Windows, insert them yourself (`gmlevel` 0 = normal player):
```sh
docker compose exec sagaeco-db mysql -usaga -psaga_local_pw sagaeco -e \
  "INSERT INTO login (username,password,deletepass,gmlevel) VALUES ('alice','secret','secret',0);"
```
Passwords are stored in plain text in the database (they aren't sent in clear over the network;
the client sends a salted hash). Tell friends not to reuse a real password.
The delete password is what the client asks for when you delete a character.

## What's in this kit

| Path | Purpose |
|---|---|
| `setup.ps1`, `setup.sh` | One-shot setup (see Quick start). |
| `docker-compose.yml` | MySQL + login + map. Ports are bound to 127.0.0.1 unless `.env` says otherwise. Login/map have fixed IPs 172.28.0.10/.11. |
| `vps-install.sh` | One-command install on a Linux VPS (Docker, Tailscale, start on boot). |
| `web/` | Sign-up / change-password website (port 8080, invite code from `.env`). |
| `add-account.sh` | Create an account or change its password / GM level. |
| `.env.example` | Settings for letting friends connect (copy to `.env`). |
| `docker/Dockerfile` | Builds SagaLogin/SagaMap from source with Mono. Adds the NuGet restore that upstream lacks. |
| `config/SagaLogin.xml`, `config/SagaMap.xml` | Upstream templates with the placeholders filled in. |
| `sql/01-schema.sql` | MySQL schema (upstream ships none), derived from the server's data-access code. |
| `sql/02-test-account.sql` | The `test`/`test` GM account. It only runs when the database is first created. |
| `scripts/fix_item_csv.py` | Repairs 31 malformed rows in upstream `DB/item.csv`. |
| `scripts/patch_sagaeco.py` | Login patches and the missing item types (below). |
| `tools/smoketest/` | Client-like end-to-end test. |

### Source patches (`scripts/patch_sagaeco.py`)
- **Password check.** The server compares the client's `SHA1(front + X + back)` against the
  stored password. Some clients use the password itself as X and others use its MD5. The patch accepts both,
  so `test`/`test` works either way. Both were tested with the test client.
- **Delete password.** It's accepted as plain text or as MD5.
- **Missing item types.** 20 item types used in `item.csv` aren't in
  `ItemType.cs`: `EFFECT`, `ANOTHER_PIECE`, `FACECHANGE`, `EXEMOTION`, `EXSWORD`,
  `EXGUN`, `SETPARTS_*`, `UNION_*`, `FF_*` and `PETFOOD_ELEMENT`. Without them,
  273 items fail to load. They're added at the end of the list, so existing values
  don't move. These items now load and can be held, traded, saved and given with
  `!item`.
- **Equippable new types.** When items load, the newer weapon and part types are
  treated as their existing counterparts. All the server's rules (slots, race/level/job
  checks, attack type, weapon-skill requirements, ammo) then apply unchanged:
  - `EXSWORD` → `SWORD` (Striker-unit swords, mermaid tails).
  - `EXGUN` → `GUN`. Striker-unit guns need bullets, like any gun.
  - `SETPARTS_BLOW/SLASH/STAB/LONGRANGE` → `PARTS_BLOW/SLASH/STAB/LONGRANGE`. These are
    DEM-only sets held in the weapon hands, like the matching parts. They don't occupy
    head, body, leg or back part slots.

  `UNION_WEAPON` and `UNION_COSTUME` are not equippable. Those 4 items are talismans with no
  stats or image, and no race is allowed to use them. `EFFECT`, `ANOTHER_PIECE`,
  `FACECHANGE`, `EXEMOTION`, `FF_*` and `PETFOOD_ELEMENT` items load but have no
  behaviour.
- **Character creation.** Upstream *bans the account* if the hair style or colour isn't in a
  hard-coded list. GM accounts skip that check, so the GM account can't be
  locked out. Normal accounts behave as upstream.

### Data fixes (`scripts/fix_item_csv.py`)
313 `item.csv` rows failed to load upstream. Now all but 9 load (33,465 items):
- **273 rows** used the missing item types. The source patch above fixes them.
- **31 malformed rows** are repaired:
  - 13 had the name and type fused into one column.
  - 1 had no type.
  - 1 had a name split by a comma.
  - 10 had an extra kana-reading column. Their original type is lost, so they load as `NONE`.
  - 5 had `#NAME?` as their name. The loader reads `#` as a comment.
  - 1 was a stray fragment of a commented-out row; it's now commented out too.
- **9 rows are left as they are.** Their hand-motion value (256–266) doesn't fit in the
  single byte the Saga10 protocol sends.

The map server also logs 185 entries from `DB/ECOShop.xml` whose IDs start with `#`
(apparently disabled shop entries).

## Troubleshooting
- **Login says the account is blocked or banned:**
  `docker compose exec sagaeco-db mysql -usaga -psaga_local_pw sagaeco -e "UPDATE login SET banned=0 WHERE username='test';"`
- **Login refused right after starting:** the login server refuses logins until the map server has
  registered. Wait for `Mapserver:... is requesting configuration` in the login log.
- **Changed `sql/*.sql` but nothing happened:** those files only run on an empty database.
  Run `docker compose down -v` to wipe it and start over.
- **"Already logged in" (result -5) after a crash or disconnect:** the login server still holds the
  old session. Run `docker compose restart sagaeco-login sagaeco-map`.
- **Friends can't connect, but it works on the host:** check that `.env` is set as in
  [Playing online with friends](#playing-online-with-friends), the firewall rule exists, and the friend
  can reach the host (`ping <host VPN IP>` / `Test-NetConnection <host VPN IP> -Port 12200`).
  If login works but entering the world hangs, `SAGA_PUBLIC_HOST` is wrong (check with
  `docker compose exec sagaeco-map grep Host Config/SagaMap.xml`).
- **Changed `config/*.xml`:** run `docker compose restart sagaeco-login sagaeco-map`.
- `loginHost` in SagaMap.xml must be an IP address, not a hostname.
- **Behind a TLS-inspecting proxy only:** builds need `--network host`, proxy build args, and the
  proxy's CA as the `extra_ca` build secret.
