#!/usr/bin/env python3
"""Repair the malformed rows in SagaECO's Configuration/DB/item.csv.

Usage: python3 scripts/fix_item_csv.py SagaECO/Configuration/DB/item.csv

Only rows whose *layout* is broken are touched, each identified by item ID and
checked against its expected broken shape before it is changed (the script
refuses to run on an unexpected file). Item data values are never invented,
except for one item type taken from identical neighbouring rows (see below).

Not touched on purpose (well-formed rows the server code can't represent):
  * 273 rows whose item type (EFFECT, ANOTHER_PIECE, SETPARTS_*, FF_*, ...) is
    missing from SagaDB/Item/ItemType.cs (scripts/patch_sagaeco.py adds them);
  * 9 rows whose hand-motion value (256-266) doesn't fit the single byte the
    Saga10 protocol sends.
"""
import sys

COLS = 165  # column count of every well-formed row in the file

ITEMTYPE = set("""NONE POTION FOOD USE PETFOOD PETFOOD_MACHINE PETFOOD_MAGIC_CREATURE
PETFOOD_HUMAN PETFOOD_UNDEAD PETFOOD_INSECT PETFOOD_BIRD PETFOOD_WATER_ANIMAL IRIS_CARD
CSWAR_MARIO BAIT_INSECT BAIT_BIRD BAIT_WATER_ANIMAL BAIT_ANIMAL SEED SCROLL MARIONETTE GOLEM
ACCESORY_HEAD ACCESORY_FACE HELM BOOTS CLAW HAMMER ARMOR_UPPER FULLFACE LONGBOOTS SHIELD
ONEPIECE COSTUME BODYSUIT STAFF SWORD AXE SPEAR BOW HANDBAG GUN ARMOR_LOWER EQ_ALLSLOT
WEDDING OVERALLS FACEBODYSUIT SLACKS SHOES HALFBOOTS ACCESORY_NECK BACKPACK LEFT_HANDBAG
ETC_WEAPON ACCESORY_FINGER SHORT_SWORD RAPIER STRINGS BOOK DUALGUN RIFLE THROW ROPE SOCKS
BULLET ARROW JOINT_SYMBOL BACK_DEMON PET RIDE_PET PET_NEKOMATA PARTS_HEAD PARTS_BODY
PARTS_LEG PARTS_BACK PARTS_BLOW PARTS_SLASH PARTS_STAB PARTS_LONGRANGE DEMIC_CHIP FURNITURE
FREESCROLL SKETCHBOOK TREASURE_BOX CONTAINER TIMBER_BOX ROBOT_GROW_ATKHIT
ROBOT_GROW_MAGSKLHIT ROBOT_GROW_ATKDAM ROBOT_GROW_MAGSKLDAM ROBOT_GROW_CRIHIT
ROBOT_GROW_MEAL MONEY STAMP ITDGN_CREATE CARD FG_GARDEN_MODELHOUSE FG_ROOM_WALL
FG_ROOM_FLOOR FG_GARDEN_FLOOR FG_FLYING_SAIL FG_SEED""".split())

# 1) Name and type fused into one column (missing comma) -> every later column
#    is shifted one place left and the row ends with one extra empty column.
FUSED = ["29002600", "29002800", "29002801", "50023380", "29000800", "29008100",
         "29009700", "29014900", "29015000", "29015100", "29003600", "29003700",
         "29003800"]
# 2) Type column missing entirely (same left shift). Both neighbours, 81302200
#    and 81302400, are PARTS_BACK with the same price/weight/volume layout.
MISSING_TYPE = {"81302300": "PARTS_BACK"}
# 3) Name split by a stray comma ("...Taki,ｩ") -> shifted one place right.
SPLIT_NAME = ["21020006"]
# 4) A kana reading of the name was inserted as an extra column after the name,
#    shifting the row right; the type column after it is empty (type lost
#    upstream), so these load as type NONE.
EXTRA_READING = ["68500186", "68500187", "68500188", "68500189", "68500190",
                 "68500191", "68500202", "68500203", "68500204", "68500205"]
# 5) Leftover second half of a commented-out row whose text contained a line
#    break (the line before it starts with '#'); comment it out too.
FRAGMENT_PREFIX = "? by DEM????,0,0,0,"
# 6) Name is the spreadsheet error "#NAME?"; the loader treats '#' as the start
#    of a comment and drops the rest of the row. The real name is lost upstream.
BAD_NAME = "#NAME?"
PLACEHOLDER_NAME = "(unnamed)"


def split_fused(name_type):
    """'Toga BODYSUIT' -> ('Toga', 'BODYSUIT'); also handles a type glued to
    garbled text ('...ｬHELM') or written in title case ('Shoes')."""
    upper = name_type.upper()
    for t in sorted(ITEMTYPE, key=len, reverse=True):
        if upper.endswith(t) and len(name_type) > len(t):
            return name_type[: -len(t)].rstrip(), t
    raise ValueError(f"no item type at end of {name_type!r}")


def fix(path):
    raw = open(path, "rb").read()
    bom = raw.startswith(b"\xef\xbb\xbf")
    text = raw.decode("utf-8-sig")
    nl = "\r\n" if "\r\n" in text else "\n"
    lines = text.split(nl)
    todo = {*FUSED, *MISSING_TYPE, *SPLIT_NAME, *EXTRA_READING}
    done, changes = set(), []

    for i, line in enumerate(lines):
        if line.startswith(FRAGMENT_PREFIX) and i > 0 and lines[i - 1].startswith("#"):
            lines[i] = "#" + line
            changes.append((i + 1, "-", ["(fragment)"], ["commented out"]))
            continue
        p = line.split(",")
        if line.startswith("#") or len(p) < 5:
            continue
        iid, before = p[0], line
        if iid in todo and iid not in done:
            already = (p[4] == "" and p[10] == "-1") if iid in SPLIT_NAME + EXTRA_READING else p[4] in ITEMTYPE
            if already and len(p) == COLS:
                done.add(iid)  # fixed by an earlier run
            elif iid in EXTRA_READING:
                assert len(p) == COLS and p[5] == "" and p[11] == "-1", (iid, p[:12])
                p = p[:4] + p[5:] + [""]
            elif iid in SPLIT_NAME:
                assert len(p) == COLS and p[4] not in ITEMTYPE, (iid, p[:6])
                p = p[:3] + [p[3] + p[4]] + p[5:] + [""]
            else:
                assert len(p) == COLS and p[-1] == "" and p[4] not in ITEMTYPE, (iid, p[:6])
                if iid in MISSING_TYPE:
                    name, typ = p[3], MISSING_TYPE[iid]
                else:
                    name, typ = split_fused(p[3])
                p = p[:3] + [name, typ] + p[4:-1]
            done.add(iid)
        if p[3] == BAD_NAME:
            p[3] = PLACEHOLDER_NAME
        new = ",".join(p)
        if new != before:
            assert len(p) == COLS, (iid, len(p))
            lines[i] = new
            changes.append((i + 1, iid, before.split(",")[3:5], p[3:5]))

    missing = todo - done
    if missing:
        sys.exit(f"refusing to write: expected rows not found: {sorted(missing)}")
    if not changes:
        print("nothing to fix (already applied)")
        return
    out = nl.join(lines).encode("utf-8")
    open(path, "wb").write((b"\xef\xbb\xbf" if bom else b"") + out)
    for ln, iid, b, a in changes:
        print(f"line {ln:6} item {iid}: {b} -> {a}")
    print(f"{len(changes)} rows fixed")


if __name__ == "__main__":
    fix(sys.argv[1])
