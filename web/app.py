"""SagaECO account website: players create their own account or change its password.

Writes to the same `login` table the login server reads. Passwords are stored the
way the patched login server expects them (as typed), so tell players not to reuse
a password from anywhere else.
"""
import hmac
import html
import os
import re
import time
import threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs

import pymysql

DB = dict(host=os.environ.get("DB_HOST", "sagaeco-db"), user=os.environ.get("DB_USER", "saga"),
          password=os.environ.get("DB_PASS", ""), database=os.environ.get("DB_NAME", "sagaeco"),
          charset="utf8", connect_timeout=5)
INVITE = os.environ.get("SAGA_INVITE_CODE", "")
GAME_HOST = os.environ.get("SAGA_PUBLIC_HOST", "127.0.0.1")
NAME_RE = re.compile(r"^[A-Za-z0-9_.-]{3,32}$")
TRUST_PROXY = os.environ.get("SAGA_TRUST_PROXY") == "1"   # behind the HTTPS proxy
MAX_TRIES, WINDOW = 10, 600          # per client IP: 10 form posts per 10 minutes
_tries, _lock = {}, threading.Lock()

CSS = """body{font-family:system-ui,'Segoe UI',Tahoma,sans-serif;background:#f4f1ea;color:#222;margin:0}
main{max-width:440px;margin:40px auto;padding:0 16px}h1{font-size:1.5em}h2{font-size:1.15em;margin-top:2em}
form{background:#fff;border:1px solid #ddd;border-radius:8px;padding:16px}
label{display:block;margin:10px 0 4px;font-weight:600}input{width:100%;box-sizing:border-box;padding:8px;font-size:1em;border:1px solid #bbb;border-radius:4px}
button{margin-top:14px;padding:10px 18px;font-size:1em;background:#2f6f4f;color:#fff;border:0;border-radius:4px;cursor:pointer}
.ok{background:#e3f4e8;border:1px solid #8c8;padding:12px;border-radius:6px}.err{background:#fbe5e5;border:1px solid #d88;padding:12px;border-radius:6px}
.hint{color:#666;font-size:.9em}code{background:#eee;padding:1px 4px;border-radius:3px}"""

RULES = ("ใช้ได้เฉพาะตัวอักษรภาษาอังกฤษ ตัวเลข และ _ . - ยาว 3–32 ตัว<br>"
         "Letters, digits and _ . - only, 3–32 characters.")


def page(message=""):
    invite_field = ('<label for="invite">รหัสเชิญ / Invite code</label>'
                    '<input id="invite" name="invite" required autocomplete="off">') if INVITE else ""
    host = html.escape(GAME_HOST)
    return f"""<!doctype html><html lang="th"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1"><title>SagaECO accounts</title>
<style>{CSS}</style></head><body><main>
<h1>สมัครบัญชีเกม SagaECO<br><small>Create a game account</small></h1>
{message}
<form method="post" action="/register">
<label for="u">ชื่อผู้ใช้ / Username</label><input id="u" name="username" required maxlength="32" autocomplete="username">
<label for="p">รหัสผ่าน / Password</label><input id="p" name="password" type="password" required maxlength="32" autocomplete="new-password">
<label for="p2">ยืนยันรหัสผ่าน / Confirm password</label><input id="p2" name="password2" type="password" required maxlength="32" autocomplete="new-password">
{invite_field}
<p class="hint">{RULES}<br>อย่าใช้รหัสผ่านเดียวกับบัญชีอื่น ๆ ของคุณ / Don't reuse a password from another account.</p>
<button>สมัคร / Sign up</button></form>
<h2>เปลี่ยนรหัสผ่าน / Change password</h2>
<form method="post" action="/password">
<label for="cu">ชื่อผู้ใช้ / Username</label><input id="cu" name="username" required maxlength="32" autocomplete="username">
<label for="co">รหัสผ่านเดิม / Current password</label><input id="co" name="old" type="password" required maxlength="32" autocomplete="current-password">
<label for="cn">รหัสผ่านใหม่ / New password</label><input id="cn" name="password" type="password" required maxlength="32" autocomplete="new-password">
<label for="cn2">ยืนยันรหัสผ่านใหม่ / Confirm new password</label><input id="cn2" name="password2" type="password" required maxlength="32" autocomplete="new-password">
<button>เปลี่ยนรหัสผ่าน / Change password</button></form>
<p class="hint">เซิร์ฟเวอร์เกม / Game server: <code>{host}</code> พอร์ต / port <code>12200</code></p>
</main></body></html>"""


def ok(text):
    return f'<p class="ok">{text}</p>'


def err(text):
    return f'<p class="err">{text}</p>'


def rate_limited(ip):
    now = time.time()
    with _lock:
        recent = [t for t in _tries.get(ip, []) if now - t < WINDOW]
        recent.append(now)
        _tries[ip] = recent
        if len(_tries) > 10000:          # forget old visitors
            for k in [k for k, v in _tries.items() if now - v[-1] > WINDOW]:
                del _tries[k]
        return len(recent) > MAX_TRIES


def register(f):
    user, pw, pw2 = f("username"), f("password"), f("password2")
    if INVITE and not hmac.compare_digest(f("invite").encode(), INVITE.encode()):
        return err("รหัสเชิญไม่ถูกต้อง / Wrong invite code.")
    if not NAME_RE.match(user) or not NAME_RE.match(pw):
        return err(RULES)
    if pw != pw2:
        return err("รหัสผ่านสองช่องไม่ตรงกัน / The passwords don't match.")
    conn = pymysql.connect(**DB)
    try:
        with conn.cursor() as cur:
            cur.execute("INSERT INTO login (username,password,deletepass,gmlevel) VALUES (%s,%s,%s,0)",
                        (user, pw, pw))
        conn.commit()
    except pymysql.err.IntegrityError:
        return err("ชื่อนี้มีคนใช้แล้ว / That username is taken.")
    finally:
        conn.close()
    u, h = html.escape(user), html.escape(GAME_HOST)
    return ok(f"สร้างบัญชี <b>{u}</b> แล้ว! ตั้งค่าเกมให้เชื่อมต่อที่ <code>{h}</code> พอร์ต 12200<br>"
              f"Account <b>{u}</b> created! Point the game client at <code>{h}</code> port 12200.<br>"
              "รหัสลบตัวละครคือรหัสผ่านเดียวกัน / Your delete-character password is the same password.")


def change_password(f):
    user, old, pw, pw2 = f("username"), f("old"), f("password"), f("password2")
    if not NAME_RE.match(pw):
        return err(RULES)
    if pw != pw2:
        return err("รหัสผ่านใหม่สองช่องไม่ตรงกัน / The new passwords don't match.")
    conn = pymysql.connect(**DB)
    try:
        with conn.cursor() as cur:
            cur.execute("SELECT password FROM login WHERE username=%s", (user,))
            row = cur.fetchone()
            if not row or not hmac.compare_digest(row[0].encode(), old.encode()):
                return err("ชื่อผู้ใช้หรือรหัสผ่านเดิมไม่ถูกต้อง / Wrong username or current password.")
            cur.execute("UPDATE login SET password=%s, deletepass=%s WHERE username=%s", (pw, pw, user))
        conn.commit()
    finally:
        conn.close()
    return ok("เปลี่ยนรหัสผ่านแล้ว / Password changed.")


class Handler(BaseHTTPRequestHandler):
    server_version = "SagaECO-web"
    sys_version = ""

    def send(self, body, status=200):
        data = body.encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "text/html; charset=utf-8")
        self.send_header("Content-Length", str(len(data)))
        self.send_header("X-Frame-Options", "DENY")
        self.send_header("X-Content-Type-Options", "nosniff")
        self.send_header("Content-Security-Policy",
                         "default-src 'none'; style-src 'unsafe-inline'; form-action 'self'")
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self):
        if self.path in ("/", "/index.html"):
            self.send(page())
        else:
            self.send(page(err("Not found")), 404)

    def do_POST(self):
        actions = {"/register": register, "/password": change_password}
        if self.path not in actions:
            return self.send(page(err("Not found")), 404)
        length = int(self.headers.get("Content-Length") or 0)
        if length > 4096:
            return self.send(page(err("Too large")), 413)
        form = parse_qs(self.rfile.read(length).decode("utf-8", "replace"))
        f = lambda k: form.get(k, [""])[0]
        ip = self.client_address[0]
        if TRUST_PROXY and self.headers.get("X-Forwarded-For"):
            ip = self.headers["X-Forwarded-For"].split(",")[-1].strip()
        if rate_limited(ip):
            return self.send(page(err("ลองบ่อยเกินไป รอสักครู่ / Too many tries, wait a few minutes.")), 429)
        try:
            msg = actions[self.path](f)
        except pymysql.err.MySQLError as e:
            self.log_message("database error: %s", e)
            msg = err("เซิร์ฟเวอร์ยังไม่พร้อม ลองใหม่อีกครั้ง / Server not ready, try again.")
        self.send(page(msg))


if __name__ == "__main__":
    print("account website on :8080, invite code", "required" if INVITE else "not required", flush=True)
    ThreadingHTTPServer(("0.0.0.0", 8080), Handler).serve_forever()
