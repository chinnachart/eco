#!/usr/bin/env python3
"""Small source patches that make a private SagaECO server easier to log in to.

Usage: python3 scripts/patch_sagaeco.py SagaECO

Each patch replaces one exact snippet of upstream code. The script is safe to
re-run, and it refuses to touch a file whose code differs from what it expects.

1. Password check (SagaDB/MySQLAccountDB.cs). The server checks
   SHA1(front + X + back) against what the client sends, where X was the
   stored password. Which X a given ECO client uses (the password itself, or
   its MD5 hex) isn't documented in the repo, so login now also accepts the
   MD5 of the stored value. With the plain password stored in `login.password`,
   both kinds of client can log in. Accounts stored as MD5 hex keep working.
2. Delete password (SagaLogin/.../LoginClient.cs): same idea, plain or MD5.
3. Item types (SagaDB/Item/ItemType.cs): 20 types used by rows of
   DB/item.csv (EFFECT, ANOTHER_PIECE, SETPARTS_*, FF_*, ...) are missing, so
   those 273 items fail to load. They are appended at the end of the enum, so
   no existing value changes (the code treats values 22-70 and 71-78 as
   equipment ranges). The items then load and can be held, traded and given
   with !item, but the server has no behaviour for these types: for example
   SETPARTS_*/EXSWORD/EXGUN/UNION_* aren't in the equipment ranges, so they
   can't be equipped.
4. Equippable new types (SagaDB/Item/ItemFactory.cs): when items load, the
   new weapon/part types are treated as their existing counterparts, so every
   check in the server (equip slots, equipment/parts ranges, attack type,
   weapon-skill requirements, ammo) applies unchanged:
     EXSWORD -> SWORD, EXGUN -> GUN (uses bullets like any gun),
     SETPARTS_BLOW/SLASH/STAB/LONGRANGE -> PARTS_BLOW/SLASH/STAB/LONGRANGE
   (DEM-only two-handed sets, equipped in the weapon hands like those parts).
   The item type isn't sent to the client as a number, so only server rules
   change. UNION_WEAPON/UNION_COSTUME are left alone: those 4 rows are
   talismans with no stats, no image and no race allowed to use them.
5. Character creation (LoginClient.cs) normally *bans the account* when the
   hair style or colour is outside a hard-coded list. GM accounts
   (gmlevel > 0) skip that check, so a client offering other colours can't lock
   out the GM test account. Normal accounts are unchanged.
6. Whole-file overrides (overrides/ in this kit, copied over the same path in
   SagaECO). Used where the fix rewrites most of a file:
     SagaMap/.../Elementaler/AquaWave.cs - Aqua Wave / Tsunami (skill 3301)
     showed two or three waves and didn't push monsters; now one wave that
     carries enemies along. Details in the file's header comment.
   Each override replaces only the upstream version it was written for
   (checked by SHA-256 with LF line endings), so a changed upstream file is never silently lost.
"""
import hashlib
import pathlib
import sys

PATCHES = [
    ("SagaDB/MySQLAccountDB.cs",
     """            string s = string.Format("{0}{1}{2}", (object)frontword, (object)((string)dataRowCollection[0][nameof(password)]).ToLower(), (object)backword);
            byte[] hash = shA1.ComputeHash(Encoding.ASCII.GetBytes(s));
            return password == Conversions.bytes2HexString(hash).ToLower();""",
     """            // [local patch] accept clients that hash the stored password itself or its MD5 hex.
            string stored = (string)dataRowCollection[0][nameof(password)];
            string md5 = Conversions.bytes2HexString(MD5.Create().ComputeHash(Encoding.ASCII.GetBytes(stored))).ToLower();
            foreach (string secret in new string[] { stored.ToLower(), stored, md5 })
            {
                string s = string.Format("{0}{1}{2}", (object)frontword, (object)secret, (object)backword);
                byte[] hash = shA1.ComputeHash(Encoding.ASCII.GetBytes(s));
                if (password == Conversions.bytes2HexString(hash).ToLower())
                    return true;
            }
            return false;"""),
    ("SagaLogin/Network/Client/LoginClient.cs",
     """            if (this.account.DeletePassword.ToLower() == p.DeletePassword.ToLower())""",
     """            // [local patch] accept the delete password itself or its MD5 hex.
            string deletePassMd5 = SagaLib.Conversions.bytes2HexString(System.Security.Cryptography.MD5.Create().ComputeHash(System.Text.Encoding.ASCII.GetBytes(this.account.DeletePassword))).ToLower();
            if (this.account.DeletePassword.ToLower() == p.DeletePassword.ToLower() || deletePassMd5 == p.DeletePassword.ToLower())"""),
    ("SagaLogin/Network/Client/LoginClient.cs",
     """            if (p.Race != PC_RACE.DEM && (!this.checkHairColor(p) || !this.checkHairStyle(p)))""",
     """            // [local patch] GM accounts skip the hair check, which bans the account on failure.
            if (this.account.GMLevel == (byte)0 && p.Race != PC_RACE.DEM && (!this.checkHairColor(p) || !this.checkHairStyle(p)))"""),
    ("SagaDB/Item/ItemType.cs",
     """        FG_SEED,
    }""",
     """        FG_SEED,

        // [local patch] types used in DB/item.csv but missing upstream (appended: existing values unchanged)
        ANOTHER_PIECE,
        EFFECT,
        EXEMOTION,
        EXGUN,
        EXSWORD,
        FACECHANGE,
        FF_ATTRACTION_UNIT,
        FF_BODY,
        FF_BOOTH,
        FF_CASTLE,
        FF_FLOOR,
        FF_ROOM_FLOOR,
        FF_ROOM_WALL,
        PETFOOD_ELEMENT,
        SETPARTS_BLOW,
        SETPARTS_LONGRANGE,
        SETPARTS_SLASH,
        SETPARTS_STAB,
        UNION_COSTUME,
        UNION_WEAPON,
    }"""),
    ("SagaDB/Item/ItemFactory.cs",
     """            item.itemType = (ItemType)Enum.Parse(typeof(ItemType), paras[4]);
""",
     """            item.itemType = (ItemType)Enum.Parse(typeof(ItemType), paras[4]);
            // [local patch] treat newer weapon/part types as their existing counterparts.
            switch (item.itemType)
            {
                case ItemType.EXSWORD: item.itemType = ItemType.SWORD; break;
                case ItemType.EXGUN: item.itemType = ItemType.GUN; break;
                case ItemType.SETPARTS_BLOW: item.itemType = ItemType.PARTS_BLOW; break;
                case ItemType.SETPARTS_SLASH: item.itemType = ItemType.PARTS_SLASH; break;
                case ItemType.SETPARTS_STAB: item.itemType = ItemType.PARTS_STAB; break;
                case ItemType.SETPARTS_LONGRANGE: item.itemType = ItemType.PARTS_LONGRANGE; break;
            }
"""),
]

# (path in SagaECO and in overrides/, SHA-256 of the upstream file it replaces)
OVERRIDES = [
    ("SagaMap/Skill/SkillDefinations/Elementaler/AquaWave.cs",
     "8caafc55daac1671511505552ea7061d8cde2d5aebd35accd266b19859c374ba"),
]


def apply_overrides(root):
    kit = pathlib.Path(__file__).resolve().parent.parent / "overrides"
    for rel, upstream_sha in OVERRIDES:
        path = root / rel
        new = (kit / rel).read_bytes().replace(b"\r\n", b"\n")
        old = path.read_bytes()
        crlf = b"\r\n" in old  # e.g. a Windows checkout with core.autocrlf
        old = old.replace(b"\r\n", b"\n")
        if old == new:
            print(f"already applied: {rel}")
            continue
        if hashlib.sha256(old).hexdigest() != upstream_sha:
            sys.exit(f"refusing to override {rel}: upstream file differs from the tested version")
        path.write_bytes(new.replace(b"\n", b"\r\n") if crlf else new)
        print(f"overridden: {rel}")


def main(root):
    root = pathlib.Path(root)
    apply_overrides(root)
    for rel, old, new in PATCHES:
        path = root / rel
        raw = path.read_bytes()
        bom = raw.startswith(b"\xef\xbb\xbf")
        text = raw.decode("utf-8-sig")
        crlf = "\r\n" in text
        if crlf:
            old, new = old.replace("\n", "\r\n"), new.replace("\n", "\r\n")
        if new in text:
            print(f"already applied: {rel}")
            continue
        if text.count(old) != 1:
            sys.exit(f"refusing to patch {rel}: expected code not found exactly once")
        text = text.replace(old, new)
        path.write_bytes((b"\xef\xbb\xbf" if bom else b"") + text.encode("utf-8"))
        print(f"patched: {rel}")


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "SagaECO")
