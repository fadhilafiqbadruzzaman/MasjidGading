# Tes integrasi endpoint FastAPI pakai SQLite sementara + ASGI langsung (tanpa ganggu DB asli)
import asyncio
import json
import os
import sqlite3
import tempfile

db_path = os.path.join(tempfile.gettempdir(), "test_masjid_fastapi.db")
if os.path.exists(db_path):
    os.remove(db_path)

os.environ["DATABASE_URL"] = f"sqlite:///{db_path}"

conn = sqlite3.connect(db_path)
conn.execute(
    "CREATE TABLE Pengguna ("
    "id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT, email TEXT UNIQUE, google_id TEXT, "
    "email_verified_at TEXT, password TEXT, phone TEXT, address TEXT, avatar TEXT, "
    "role TEXT, is_active INTEGER DEFAULT 1, banned_until TEXT, "
    "created_at TEXT, updated_at TEXT, deleted_at TEXT)"
)
conn.execute(
    "CREATE TABLE LogAktivitas ("
    "id INTEGER PRIMARY KEY AUTOINCREMENT, user_id INTEGER, action TEXT, "
    "model_type TEXT, model_id INTEGER, description TEXT, created_at TEXT, updated_at TEXT)"
)
conn.execute(
    "CREATE TABLE Pengumuman ("
    "id INTEGER PRIMARY KEY AUTOINCREMENT, title TEXT, content TEXT, status TEXT, "
    "is_pinned INTEGER DEFAULT 0, expires_at TEXT, "
    "published_at TEXT, created_at TEXT, updated_at TEXT, deleted_at TEXT)"
)
conn.execute(
    "CREATE TABLE AlokasiProgram ("
    "id INTEGER PRIMARY KEY AUTOINCREMENT, title TEXT, description TEXT, "
    "total_allocated REAL, campaign_id INTEGER, status TEXT, is_published INTEGER, "
    "published_at TEXT, admin_id INTEGER, created_at TEXT, updated_at TEXT)"
)
conn.execute(
    "CREATE TABLE RealisasiProgram ("
    "id INTEGER PRIMARY KEY AUTOINCREMENT, allocation_id INTEGER, description TEXT, "
    "amount_used REAL, realization_date TEXT, notes TEXT, admin_id INTEGER)"
)
conn.execute(
    "CREATE TABLE KampanyeDonasi ("
    "id INTEGER PRIMARY KEY AUTOINCREMENT, title TEXT, deleted_at TEXT)"
)
conn.execute(
    "INSERT INTO Pengumuman (title, content, status, is_pinned, published_at) "
    "VALUES ('Kajian Subuh', 'Isi kajian rutin', 'published', 0, '2026-12-11')"
)
conn.execute(
    "INSERT INTO AlokasiProgram (id, title, description, total_allocated, status, is_published, admin_id) "
    "VALUES (1, 'Renovasi Tempat Wudhu', 'Perbaikan keran', 5000000, 'active', 1, 1)"
)
conn.execute(
    "INSERT INTO RealisasiProgram (allocation_id, description, amount_used, realization_date, admin_id) "
    "VALUES (1, 'Beli keran stainless', 1500000, '2026-12-15', 1)"
)
conn.commit()
conn.close()

from Aplikasi.Utama import app  # noqa: E402


async def asgi_call(method: str, path: str, json_body=None, headers: dict = None):
    body_bytes = json.dumps(json_body).encode("utf-8") if json_body is not None else b""
    raw_headers = [(b"host", b"testserver")]
    if json_body is not None:
        raw_headers.append((b"content-type", b"application/json"))
    for k, v in (headers or {}).items():
        raw_headers.append((k.lower().encode(), v.encode()))

    scope = {
        "type": "http",
        "asgi": {"version": "3.0"},
        "http_version": "1.1",
        "method": method.upper(),
        "scheme": "http",
        "path": path.split("?")[0],
        "query_string": (path.split("?", 1)[1] if "?" in path else "").encode(),
        "headers": raw_headers,
        "client": ("127.0.0.1", 50000),
        "server": ("testserver", 80),
    }
    sent = False
    status_code = 500
    chunks = []

    async def receive():
        nonlocal sent
        if not sent:
            sent = True
            return {"type": "http.request", "body": body_bytes, "more_body": False}
        return {"type": "http.disconnect"}

    async def send(message):
        nonlocal status_code
        if message["type"] == "http.response.start":
            status_code = message["status"]
        elif message["type"] == "http.response.body":
            chunks.append(message.get("body", b""))

    await app(scope, receive, send)
    raw = b"".join(chunks)
    return status_code, json.loads(raw.decode("utf-8"))


async def run_tests():
    # 1. Validasi registrasi menolak password lemah & nomor HP bukan 08...
    st_bad, b_bad = await asgi_call(
        "POST",
        "/api/register",
        {"name": "Bad", "email": "bad@bgc.com", "phone": "628123", "password": "weak", "password_confirmation": "weak", "address": ""},
    )
    assert st_bad == 422 and "phone" in b_bad["errors"] and "password" in b_bad["errors"], b_bad

    # 2. Register valid & dapatkan JWT token
    st_reg, b_reg = await asgi_call(
        "POST",
        "/api/register",
        {
            "name": "Test Jamaah",
            "email": "test@bgc.com",
            "phone": "081234567890",
            "password": "Password123!",
            "password_confirmation": "Password123!",
            "address": "Cisoka Blok A1",
        },
    )
    assert st_reg == 201 and b_reg["success"] is True, b_reg
    token = b_reg["data"]["token"]

    # 3. Login ulang dengan kredensial yang sama
    st_login, b_login = await asgi_call(
        "POST",
        "/api/login",
        {"email": "test@bgc.com", "password": "Password123!"},
    )
    assert st_login == 200 and b_login["data"]["token"], b_login

    # 4. Akses endpoint terautentikasi (/api/profile)
    st_prof, b_prof = await asgi_call("GET", "/api/profile", headers={"Authorization": f"Bearer {token}"})
    assert st_prof == 200 and b_prof["data"]["email"] == "test@bgc.com", b_prof

    # 5. Token invalid harus mengembalikan 401
    st_401, b_401 = await asgi_call("GET", "/api/profile", headers={"Authorization": "Bearer invalid_token"})
    assert st_401 == 401 and b_401["success"] is False, b_401

    # 6. Endpoint publik (/api/announcements, /api/transparency, /api/zakat/calculate-maal)
    st_ann, b_ann = await asgi_call("GET", "/api/announcements")
    assert st_ann == 200 and len(b_ann["data"]["data"]) == 1, b_ann

    st_tr, b_tr = await asgi_call("GET", "/api/transparency")
    assert st_tr == 200 and b_tr["data"][0]["remaining_balance"] == 3500000.0, b_tr

    st_maal, b_maal = await asgi_call(
        "POST",
        "/api/zakat/calculate-maal",
        {"total_wealth": 200000000, "gold_price_per_gram": 1350000},
    )
    assert st_maal == 200 and b_maal["data"]["is_wajib"] is True, b_maal

    # 7. Proteksi keamanan /api/reports/export/pdf menolak akses tanpa token & role jamaah
    st_sec1, _ = await asgi_call("GET", "/api/reports/export/pdf")
    assert st_sec1 == 401, st_sec1
    st_sec2, _ = await asgi_call("GET", "/api/reports/export/pdf", headers={"Authorization": f"Bearer {token}"})
    assert st_sec2 == 403, st_sec2

    print("ALL ISOLATED FASTAPI TESTS PASSED (10/10)!")


if __name__ == "__main__":
    asyncio.run(run_tests())
