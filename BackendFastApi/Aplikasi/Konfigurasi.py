# Ambil setting dari .env buat nama aplikasi, koneksi DB, dan JWT
import os
from dotenv import load_dotenv

load_dotenv()

APP_NAME = os.getenv("APP_NAME", "Masjid Gading FastAPI")
DATABASE_URL = os.getenv(
    "DATABASE_URL",
    "mysql+pymysql://masjid_user:masjid_password_2024@127.0.0.1:3306/masjid_bgc",
)
JWT_SECRET_KEY = os.getenv(
    "JWT_SECRET_KEY",
    "masjid_bgc_super_secret_jwt_key_change_in_production",
)
JWT_ALGORITHM = os.getenv("JWT_ALGORITHM", "HS256")
ACCESS_TOKEN_EXPIRE_MINUTES = int(os.getenv("ACCESS_TOKEN_EXPIRE_MINUTES", "1440"))
GOOGLE_CLIENT_ID = os.getenv("GOOGLE_CLIENT_ID", "")
MIDTRANS_SERVER_KEY = os.getenv("MIDTRANS_SERVER_KEY", "")
MIDTRANS_CLIENT_KEY = os.getenv("MIDTRANS_CLIENT_KEY", "")

