# One-shot setup for Windows (PowerShell, Docker Desktop running).
# Clones SagaECO at the tested commit, applies the local fixes, builds and starts
# MySQL + login (12200) + map (12201), then runs the end-to-end smoke test.
$ErrorActionPreference = "Stop"
Set-Location $PSScriptRoot
$commit = "ab51ddc63115930a5cc8dc301282cd8df7a3e93f"
if (-not (Test-Path SagaECO)) {
    git clone https://github.com/tarathep/SagaECO.git SagaECO
    git -C SagaECO checkout -q $commit
}
function Run-Py([string[]]$a) {
    if (Get-Command py -ErrorAction SilentlyContinue) { & py -3 @a }
    elseif (Get-Command python -ErrorAction SilentlyContinue) { & python @a }
    else { docker run --rm -v "${PWD}:/w" -w /w python:3-alpine python3 @a }
    if ($LASTEXITCODE -ne 0) { throw "python step failed: $a" }
}
Run-Py @("scripts/fix_item_csv.py", "SagaECO/Configuration/DB/item.csv")
Run-Py @("scripts/patch_sagaeco.py", "SagaECO")
[IO.File]::WriteAllText("$PWD\SagaECO\.dockerignore", ".git`n.dockerignore`n")   # keep git history out of the build
docker compose up -d --build
if ($LASTEXITCODE -ne 0) { throw "docker compose failed" }
Write-Host "Waiting for the map server to register with the login server (about 1-2 minutes)..."
$deadline = (Get-Date).AddMinutes(5)
while (-not ((docker compose logs sagaeco-login 2>&1 | Out-String) -match "requesting configuration")) {
    if ((Get-Date) -gt $deadline) { throw "timed out; check: docker compose logs" }
    Start-Sleep 5
}
docker run --rm --network sagaeco_default -e SAGA_HOST=172.28.0.10 -e SAGA_MAP_HOST=172.28.0.11 `
  --entrypoint sh -v "${PWD}/tools/smoketest:/t" sagaeco-login:local /t/incontainer.sh test test md5 "!level 1"
Write-Host "Server is up: login 127.0.0.1:12200, map 127.0.0.1:12201, GM account test/test"
