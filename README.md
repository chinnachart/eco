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
- The login server tells the client where the map server is, using `<Host>` in
  `config/SagaMap.xml` (`127.0.0.1`). Leave it if the client runs on the same PC.
  Otherwise set it to the server PC's LAN IP, and change the `127.0.0.1:` port
  bindings in `docker-compose.yml`.
- New characters start at map 30204000 (DEM: 30203003). Both are hosted.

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

Nothing creates accounts automatically. Insert them yourself (`gmlevel` 0 = normal player):
```sh
docker compose exec sagaeco-db mysql -usaga -psaga_local_pw sagaeco -e \
  "INSERT INTO login (username,password,deletepass,gmlevel) VALUES ('alice','secret','secret',0);"
```
Passwords are stored in plain text, which is fine for a private local server.
The delete password is what the client asks for when you delete a character.

## What's in this kit

| Path | Purpose |
|---|---|
| `setup.ps1`, `setup.sh` | One-shot setup (see Quick start). |
| `docker-compose.yml` | MySQL + login + map. Ports are bound to 127.0.0.1. Login/map have fixed IPs 172.28.0.10/.11. |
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
- **Changed `config/*.xml`:** run `docker compose restart sagaeco-login sagaeco-map`.
- `loginHost` in SagaMap.xml must be an IP address, not a hostname.
- **Behind a TLS-inspecting proxy only:** builds need `--network host`, proxy build args, and the
  proxy's CA as the `extra_ca` build secret.
