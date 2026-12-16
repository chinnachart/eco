#!/bin/sh
# Create a game account, or change the password / GM level of an existing one.
#   ./add-account.sh <username> <password> [gmlevel]
# gmlevel: 0 = normal player (default), 255 = full GM.
# Usernames and passwords: letters, digits, _ . - only (3-32 characters).
set -e
cd "$(dirname "$0")"
if [ $# -lt 2 ] || [ $# -gt 3 ]; then
  echo "usage: $0 <username> <password> [gmlevel 0-255]" >&2; exit 2
fi
user=$1; pass=$2; gm=${3:-0}
ok() { printf '%s' "$1" | grep -Eq '^[A-Za-z0-9_.-]{3,32}$'; }
ok "$user" || { echo "username must be 3-32 of: letters digits _ . -" >&2; exit 2; }
ok "$pass" || { echo "password must be 3-32 of: letters digits _ . -" >&2; exit 2; }
printf '%s' "$gm" | grep -Eq '^[0-9]{1,3}$' && [ "$gm" -le 255 ] || { echo "gmlevel must be 0-255" >&2; exit 2; }
docker compose exec -T sagaeco-db mysql -usaga -psaga_local_pw sagaeco 2>/dev/null <<SQL
INSERT INTO login (username,password,deletepass,gmlevel) VALUES ('$user','$pass','$pass',$gm)
  ON DUPLICATE KEY UPDATE password=VALUES(password), deletepass=VALUES(deletepass), gmlevel=VALUES(gmlevel), banned=0;
SQL
echo "account '$user' ready (GM level $gm). Its delete-character password is the same as its password."
