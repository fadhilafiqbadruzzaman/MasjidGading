# Tes integrasi endpoint FastAPI pakai SQLite sementara biar tidak ganggu DB asli
import os
import sqlite3
import tempfile

# Setup temporary SQLite DB before importing app
db_path = os.path.join(tempfile.gettempdir(), "test_masjid_fastapi.db")
if os.path.exists(db_path):
    os.remove(db_path)

os.environ["DATABASE_URL"] = f"sqlite:///{db_path}"

conn = sqlite3.connect(db_path)
conn.execute(
    "CREATE TABLE Pengguna ("
    "id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT, email TEXT UNIQUE, password TEXT, "
    "phone TEXT, address TEXT, avatar TEXT, role TEXT, is_active INTEGER, "
    "created_at TEXT, updated_at TEXT, deleted_at TEXT)"
)
conn.execute(
    "CREATE TABLE Pengumuman ("
    "id INTEGER PRIMARY KEY AUTOINCREMENT, title TEXT, content TEXT, status TEXT, "
    "published_at TEXT, created_at TEXT, deleted_at TEXT)"
)
conn.execute(
    "INSERT INTO Pengumuman (title, content, status, published_at) "
    "VALUES ('Kajian Subuh', 'Isi kajian rutin', 'published', '2026-12-11')"
)
conn.commit()
conn.close()

from fastapi.testclient import TestClient  # noqa: E402
from Aplikasi.Utama import app  # noqa: E402

client = TestClient(app)


def run_tests():
    # 1. Register & dapatkan JWT token
    r_reg = client.post(
        "/api/register",
        json={
            "name": "Test Jamaah",
            "email": "test@bgc.com",
            "password": "password123",
            "password_confirmation": "password123",
        },
    )
    assert r_reg.status_code == 201 and r_reg.json()["success"] is True, r_reg.text
    token = r_reg.json()["data"]["token"]

    # 2. Login ulang dengan kredensial yang sama
    r_login = client.post(
        "/api/login",
        json={"email": "test@bgc.com", "password": "password123"},
    )
    assert r_login.status_code == 200 and r_login.json()["data"]["token"], r_login.text

    # 3. Akses endpoint terautentikasi (/api/profile)
    r_prof = client.get("/api/profile", headers={"Authorization": f"Bearer {token}"})
    assert r_prof.status_code == 200 and r_prof.json()["data"]["email"] == "test@bgc.com", r_prof.text

    # 4. Token invalid / kedaluwarsa harus mengembalikan 401
    r_401 = client.get("/api/profile", headers={"Authorization": "Bearer invalid_token"})
    assert r_401.status_code == 401 and r_401.json()["success"] is False, r_401.text

    # 5. Endpoint publik (/api/announcements & /api/zakat/calculate-maal)
    r_ann = client.get("/api/announcements")
    assert r_ann.status_code == 200 and len(r_ann.json()["data"]["data"]) == 1, r_ann.text

    r_maal = client.post(
        "/api/zakat/calculate-maal",
        json={"total_wealth": 200000000, "gold_price_per_gram": 1350000},
    )
    assert r_maal.status_code == 200 and r_maal.json()["data"]["is_wajib"] is True, r_maal.text

    print("ALL FASTAPI TESTS PASSED (6/6)!")


if __name__ == "__main__":
    run_tests()

