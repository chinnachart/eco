# SagaECO local setup kit

Runs the [SagaECO](https://github.com/tarathep/SagaECO) Emil Chronicle Online
server emulator privately on one machine: MySQL 5.7 + login server (12200) +
map server (12201), all in Docker, built from source. Ports bind to 127.0.0.1 only.

Tested against upstream commit `ab51ddc` (2021-10-17).

## What's here
| Path | Purpose |
|---|---|
| `docker/Dockerfile` | Builds SagaLogin/SagaMap from source (Mono). Adds the `nuget restore` the upstream dockerfiles lack. |
| `docker-compose.yml` | MySQL + login + map. |
| `config/SagaLogin.xml`, `config/SagaMap.xml` | Upstream templates with the `DBHOST`/`PORT`/... placeholders filled in. |
| `sql/01-schema.sql` | MySQL schema. Upstream has none; it was derived from the C# data-access code. |
| `sql/02-test-account.sql` | Account `test` / `test`, GM level 255. |
| `scripts/fix_item_csv.py` | Repairs the 20 malformed rows in upstream `DB/item.csv` (safe to re-run). |

## Run (Windows/macOS/Linux with Docker Desktop or Docker Engine)
```sh
git clone https://github.com/tarathep/SagaECO.git SagaECO
python3 scripts/fix_item_csv.py SagaECO/Configuration/DB/item.csv
docker compose build
docker compose up -d
docker compose logs -f sagaeco-login sagaeco-map   # wait for "Accepting clients." in both
```
Map startup takes about a minute (it spawns about 17k mobs). The login server refuses
logins until the map server has registered ("maps registered for MapServer").

Stop: `docker compose down`. Wipe the DB as well: `docker compose down -v`.

## Notes / gotchas found during setup
- `loginHost` in SagaMap.xml must be a literal IP (it goes through `IPAddress.Parse`),
  so compose pins the login container to `172.28.0.10`.
- `<Host>` in SagaMap.xml (127.0.0.1) is the map address given to the game
  client. Change it if the client runs on another machine.
- No accounts are created automatically. Add rows to `login` by hand
  (see `sql/02-test-account.sql`). The server checks
  `SHA1(frontword + lower(login.password) + backword)` against what the client
  sends. Storing `MD5(password)` follows the usual ECO-client convention, but
  nothing in this repo confirms it: if `test`/`test` is rejected, try the plaintext password.
- `DB/item.csv`: 313 rows failed to load upstream. `scripts/fix_item_csv.py` repairs
  the 20 that are actually malformed:
  - 13 have the name and type fused into one column (missing comma).
  - 1 has no type column (set to `PARTS_BACK`, like its identical neighbours).
  - 1 has a name split by a stray comma.
  - 5 have the Excel error `#NAME?` as their name. The loader treats `#` as the start of a
    comment, so it drops the rest of the row; these get the name `(unnamed)`.
  
  The other 293 are well-formed but can't be represented by this server code,
  so they're left as-is and still logged:
  - 281 use item types missing from `ItemType.cs` (EFFECT, ANOTHER_PIECE, SETPARTS_*, FF_*, ...).
  - 12 have a hand-motion value of 256 or more, which doesn't fit the single byte the
    Saga10 protocol sends.
- `DB/ECOShop.xml`: the map server logs 185 entries whose IDs start with `#`
  (apparently disabled shop entries). They're skipped. Not touched here.
- Behind a TLS-intercepting proxy only: pass `--network host`, the proxy build args, and
  `--secret id=extra_ca,src=<ca.pem>` to `docker build`. Not needed on a normal PC.

## Game client
Not included. The server uses the **`Saga10`** packet protocol (`<Version>` in
SagaMap.xml; Saga6/9/9_2/9_Iris are also supported). It logs the client's version
but does not check it. The repo doesn't name an exact client build or patch.
Point a compatible client's server list or hosts file at 127.0.0.1:12200.
