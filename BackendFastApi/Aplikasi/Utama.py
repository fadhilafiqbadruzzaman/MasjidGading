# Entry point FastAPI: atur CORS, handler error, dan seluruh endpoint API
from datetime import datetime, timedelta
import base64
import io
import os
import re
import uuid
from typing import Optional
import jwt
from fastapi import APIRouter, Depends, FastAPI, File, Form, HTTPException, Query, Request, UploadFile, status
from fastapi.encoders import jsonable_encoder
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse, StreamingResponse
from fastapi.staticfiles import StaticFiles
from pydantic import BaseModel, EmailStr, Field
from sqlalchemy import text
from sqlalchemy.orm import Session

import requests as http_requests
from google.auth.transport import requests as google_requests
from google.oauth2 import id_token as google_id_token
from .Autentikasi import create_access_token, get_current_user, hash_password, verify_password
from .Konfigurasi import APP_NAME, CORS_ALLOW_ORIGINS, GOOGLE_CLIENT_ID, JWT_ALGORITHM, JWT_SECRET_KEY, MIDTRANS_SERVER_KEY
from .BasisData import SessionLocal, get_db

app = FastAPI(
    title=APP_NAME,
    description="REST API Python (FastAPI) berautentikasi JWT untuk Aplikasi Mobile Masjid Gading (Masjid BGC).",
    version="1.0.0",
)

api = APIRouter(prefix="/api")

STORAGE_DIR = os.path.join(os.path.dirname(os.path.dirname(__file__)), "storage")
for _sub in ("avatars", "reports", "zakat", "programs"):
    os.makedirs(os.path.join(STORAGE_DIR, _sub), exist_ok=True)
app.mount("/storage", StaticFiles(directory=STORAGE_DIR), name="storage")


def _dep_super_admin(current_user: dict = Depends(get_current_user)) -> dict:
    if current_user.get("role") != "super_admin":
        raise HTTPException(status_code=403, detail="Akses ditolak.")
    return current_user


def _dep_admin_or_marbot(current_user: dict = Depends(get_current_user)) -> dict:
    if current_user.get("role") not in ("super_admin", "marbot"):
        raise HTTPException(status_code=403, detail="Akses ditolak.")
    return current_user

app.add_middleware(
    CORSMiddleware,
    allow_origins=CORS_ALLOW_ORIGINS,
    allow_credentials="*" not in CORS_ALLOW_ORIGINS,
    allow_methods=["*"],
    allow_headers=["*"],
)


@app.on_event("startup")
def _ensure_runtime_schema():
    db = SessionLocal()
    try:
        for ddl in (
            "ALTER TABLE PendaftaranKegiatan MODIFY COLUMN status ENUM('registered','attended','cancelled') NOT NULL DEFAULT 'registered'",
            "ALTER TABLE PengajuanSosial MODIFY COLUMN status ENUM('pending','approved','rejected','distributed') NOT NULL DEFAULT 'pending'",
            "UPDATE Donasi SET midtrans_order_id = CONCAT('DON-MANUAL-', id) WHERE midtrans_order_id IS NULL OR TRIM(midtrans_order_id) = ''",
        ):
            try:
                db.execute(text(ddl))
                db.commit()
            except Exception:
                db.rollback()
    finally:
        db.close()


@app.exception_handler(HTTPException)
async def custom_http_exception_handler(request: Request, exc: HTTPException):
    return JSONResponse(
        status_code=exc.status_code,
        content={
            "success": False,
            "message": exc.detail if isinstance(exc.detail, str) else "Terjadi kesalahan.",
        },
    )


@app.exception_handler(Exception)
async def custom_unhandled_exception_handler(request: Request, exc: Exception):
    import traceback
    traceback.print_exc()
    return JSONResponse(
        status_code=500,
        content={
            "success": False,
            "message": "Terjadi kesalahan internal pada server. Silakan coba beberapa saat lagi.",
        },
    )


def ok(data=None, message: Optional[str] = None, status_code: int = 200):
    payload = {"success": True}
    if message:
        payload["message"] = message
    if data is not None:
        payload["data"] = jsonable_encoder(data)
    return JSONResponse(status_code=status_code, content=payload)


# ─── Schemas ──────────────────────────────────────────────────────────────────

class LoginRequest(BaseModel):
    email: Optional[str] = None
    password: Optional[str] = None


class RegisterRequest(BaseModel):
    name: Optional[str] = None
    email: Optional[str] = None
    password: Optional[str] = None
    password_confirmation: Optional[str] = None
    phone: Optional[str] = None
    address: Optional[str] = None


class GoogleAuthRequest(BaseModel):
    id_token: Optional[str] = None
    access_token: Optional[str] = None


class GoogleLinkRequest(BaseModel):
    link_ticket: str
    password: str
    consent: bool = False


class ProfileUpdateRequest(BaseModel):
    name: Optional[str] = None
    phone: Optional[str] = None
    address: Optional[str] = None
    avatar: Optional[str] = None


class MaalCalcRequest(BaseModel):
    total_wealth: float = Field(..., ge=0)
    debt: float = Field(default=0, ge=0)
    gold_price_per_gram: float = Field(default=1500000, gt=0)
    maal_type: str = "harta"
    haul_fulfilled: bool = True


class SocialApplyRequest(BaseModel):
    applicant_name: str
    phone: Optional[str] = None
    address: Optional[str] = None
    reason: str
    requested_amount: float = 0


class FacilityReportRequest(BaseModel):
    title: str
    description: str
    location: str
    condition: str = "needs_repair"
    priority: Optional[str] = None


class FacilityReportStatusRequest(BaseModel):
    status: str
    notes: Optional[str] = None
    after_image_path: Optional[str] = None


class TaskStatusRequest(BaseModel):
    status: str


class SocialProgramRequest(BaseModel):
    title: str = Field(..., min_length=1, max_length=255)
    description: str = Field(..., min_length=1)
    budget: float = 0
    status: str = "active"
    end_date: Optional[str] = None


class SocialReviewRequest(BaseModel):
    status: str
    notes: Optional[str] = None


class AnnouncementAdminRequest(BaseModel):
    title: str
    content: str
    status: str = "published"
    is_pinned: bool = False
    expires_at: Optional[str] = None

class EventAdminRequest(BaseModel):
    title: str
    description: str
    location: str = "Masjid BGC"
    event_date: str
    event_time: str = "08:00:00"
    organizer: str = "DKM Masjid BGC"
    capacity: Optional[int] = None
    status: str = "planned"
    is_registration_open: bool = True

class CampaignAdminRequest(BaseModel):
    title: str
    description: str
    target_amount: float
    start_date: str
    end_date: Optional[str] = None
    status: str = "active"

class TransactionAdminRequest(BaseModel):
    type: str
    category_id: int
    description: str
    amount: float
    transaction_date: str
    notes: Optional[str] = None

class TaskAdminRequest(BaseModel):
    title: str
    description: str
    location: Optional[str] = None
    priority: str = "medium"
    assigned_to: Optional[int] = None
    due_date: Optional[str] = None

class UserRoleAdminRequest(BaseModel):
    role: str

class UserBanAdminRequest(BaseModel):
    days: int = 0
    reason: Optional[str] = None


class QurbanRegisterRequest(BaseModel):
    qurban_package_id: int
    participant_name: str
    phone: Optional[str] = None
    address: Optional[str] = None
    shares_count: int = Field(default=1, ge=1)
    payment_method: str = "midtrans"
    notes: Optional[str] = None


class QurbanAssignAnimalRequest(BaseModel):
    animal_id: int

class QurbanPackageAdminRequest(BaseModel):
    name: str
    animal_type: str = "kambing"
    price: float = 0
    quota: int = 10
    max_shares: int = 1
    description: Optional[str] = None


class QurbanAnimalAdminRequest(BaseModel):
    package_id: Optional[int] = None
    animal_type: str = "kambing"
    tag_number: str
    weight_kg: float = 0
    health_status: str = "sehat"
    status: str = "tersedia"
    notes: Optional[str] = None


class QurbanDistributionAdminRequest(BaseModel):
    animal_id: int
    recipient_name: str
    recipient_address: Optional[str] = None
    weight_kg: float = 1.5
    package_count: int = 1
    distributed_at: str
    officer_name: str = "Panitia Qurban Masjid BGC"
    notes: Optional[str] = None


@app.get("/")
def root():
    return {"success": True, "message": f"{APP_NAME} is running", "docs": "/docs"}


# ─── Auth Endpoints (JWT) ─────────────────────────────────────────────────────

@api.post("/login")
def login(body: LoginRequest, db: Session = Depends(get_db)):
    email = (body.email or "").strip().lower()
    password = body.password or ""

    errors: dict[str, str] = {}
    if not email:
        errors["email"] = "Email wajib diisi."
    elif not _EMAIL_RE.match(email):
        errors["email"] = "Format email tidak valid."
    if not password:
        errors["password"] = "Kata sandi wajib diisi."
    if errors:
        return _validation_error(errors, next(iter(errors.values())))

    row = db.execute(
        text(
            "SELECT id, name, email, password, phone, address, avatar, role, is_active, banned_until, google_id "
            "FROM Pengguna WHERE LOWER(email) = :email AND deleted_at IS NULL LIMIT 1"
        ),
        {"email": email},
    ).mappings().first()

    if row and not row["password"] and row["google_id"]:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Akun ini terdaftar menggunakan Google. Silakan klik tombol Masuk dengan Google.",
        )

    if not row or not verify_password(password, row["password"]):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Email atau kata sandi salah.",
        )

    if not row["is_active"]:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Akun Anda dinonaktifkan. Silakan hubungi pengurus masjid.",
        )
    if row["banned_until"] and row["banned_until"] > datetime.utcnow():
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail=f"Akun Anda diblokir sementara hingga {row['banned_until'].strftime('%Y-%m-%d %H:%M')}.",
        )

    user = {
        "id": row["id"],
        "name": row["name"],
        "email": row["email"],
        "phone": row["phone"],
        "address": row["address"],
        "avatar": row["avatar"],
        "role": row["role"],
        "is_active": bool(row["is_active"]),
    }
    token = create_access_token({"sub": str(row["id"]), "role": row["role"]})
    _log_activity(db, row["id"], row["name"], "login", "Pengguna", row["id"], f"{row['name']} masuk ke sistem.")
    return ok(
        {"user": user, "token": token, "needs_profile_completion": _is_profile_incomplete(user)},
        message="Login berhasil.",
    )


_EMAIL_RE = re.compile(r"^[^@\s]+@[^@\s]+\.[^@\s]+$")
_PHONE_08_RE = re.compile(r"^08\d{8,13}$")


def _validate_password_errors(pw: str) -> list[str]:
    errs = []
    if len(pw) < 8:
        errs.append("Minimal 8 karakter")
    if not re.search(r"[A-Z]", pw):
        errs.append("Mengandung huruf besar")
    if not re.search(r"[a-z]", pw):
        errs.append("Mengandung huruf kecil")
    if not re.search(r"\d", pw):
        errs.append("Mengandung angka")
    if not re.search(r"[^A-Za-z0-9\s]", pw):
        errs.append("Mengandung simbol")
    return errs


def _is_profile_incomplete(user_row) -> bool:
    phone = str((user_row.get("phone") if isinstance(user_row, dict) else user_row["phone"]) or "").strip()
    address = str((user_row.get("address") if isinstance(user_row, dict) else user_row["address"]) or "").strip()
    return (not _PHONE_08_RE.match(phone)) or (len(address) == 0)


def _validation_error(errors: dict, message: str = "Data pendaftaran belum valid."):
    return JSONResponse(
        status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
        content={"success": False, "message": message, "errors": errors},
    )


@api.post("/register")
def register(body: RegisterRequest, db: Session = Depends(get_db)):
    name = (body.name or "").strip()
    email = (body.email or "").strip().lower()
    phone = (body.phone or "").strip()
    address = (body.address or "").strip()
    password = body.password or ""
    password_confirmation = body.password_confirmation if body.password_confirmation is not None else ""

    errors: dict[str, str] = {}
    if not name:
        errors["name"] = "Nama lengkap wajib diisi."
    elif len(name) > 255:
        errors["name"] = "Nama lengkap maksimal 255 karakter."

    if not email:
        errors["email"] = "Email wajib diisi."
    elif not _EMAIL_RE.match(email):
        errors["email"] = "Format email tidak valid."
    else:
        existing = db.execute(
            text("SELECT id FROM Pengguna WHERE LOWER(email) = :email LIMIT 1"),
            {"email": email},
        ).first()
        if existing:
            errors["email"] = "Email sudah digunakan. Silakan masuk atau gunakan email lain."

    if not phone:
        errors["phone"] = "Nomor HP / WhatsApp wajib diisi."
    elif not _PHONE_08_RE.match(phone):
        errors["phone"] = "Nomor HP harus diawali 08 dan terdiri dari 10-15 digit angka."

    pw_missing = _validate_password_errors(password)
    if not password:
        errors["password"] = "Password wajib diisi."
    elif pw_missing:
        errors["password"] = "Password belum memenuhi persyaratan: " + ", ".join(pw_missing) + "."

    if not password_confirmation:
        errors["password_confirmation"] = "Konfirmasi password wajib diisi."
    elif password != password_confirmation:
        errors["password_confirmation"] = "Konfirmasi password tidak sama dengan password."

    if not address:
        errors["address"] = "Alamat domisili wajib diisi."

    if errors:
        return _validation_error(errors, next(iter(errors.values())))

    now = datetime.utcnow()
    hashed = hash_password(password)
    res = db.execute(
        text(
            "INSERT INTO Pengguna (name, email, password, phone, address, role, is_active, created_at, updated_at) "
            "VALUES (:name, :email, :password, :phone, :address, 'jamaah', 1, :now, :now)"
        ),
        {
            "name": name,
            "email": email,
            "password": hashed,
            "phone": phone,
            "address": address,
            "now": now,
        },
    )
    db.commit()
    user_id = res.lastrowid

    user = {
        "id": user_id,
        "name": name,
        "email": email,
        "phone": phone,
        "address": address,
        "avatar": None,
        "role": "jamaah",
        "is_active": True,
    }
    token = create_access_token({"sub": str(user_id), "role": "jamaah"})
    return ok(
        {"user": user, "token": token, "needs_profile_completion": False},
        message="Pendaftaran berhasil sebagai Jamaah.",
        status_code=201,
    )


def _verify_google_credentials(body: GoogleAuthRequest) -> dict:
    """Verifikasi id_token (mobile) atau access_token (web) ke Google."""
    if not body.id_token and not body.access_token:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            detail="Token Google (id_token atau access_token) wajib diisi.",
        )

    if body.id_token:
        if not GOOGLE_CLIENT_ID:
            raise HTTPException(
                status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
                detail="GOOGLE_CLIENT_ID belum dikonfigurasi di server.",
            )
        try:
            info = google_id_token.verify_oauth2_token(
                body.id_token,
                google_requests.Request(),
                GOOGLE_CLIENT_ID,
            )
        except Exception as exc:
            # Fallback ke Google tokeninfo jika jam sistem lokal/Docker berbeda dari waktu Google
            try:
                resp = http_requests.get(
                    "https://oauth2.googleapis.com/tokeninfo",
                    params={"id_token": body.id_token},
                    timeout=10,
                )
                if resp.status_code != 200:
                    print(f"Google token verify error: {exc} | tokeninfo={resp.status_code}")
                    raise HTTPException(
                        status_code=status.HTTP_401_UNAUTHORIZED,
                        detail="Token Google tidak valid atau sudah kedaluwarsa.",
                    )
                info = resp.json()
                if info.get("aud") != GOOGLE_CLIENT_ID:
                    raise HTTPException(
                        status_code=status.HTTP_401_UNAUTHORIZED,
                        detail="Client ID Google tidak cocok.",
                    )
            except HTTPException:
                raise
            except Exception as fallback_exc:
                print(f"Google token verify fallback error: {exc} | {fallback_exc}")
                raise HTTPException(
                    status_code=status.HTTP_401_UNAUTHORIZED,
                    detail="Token Google tidak valid atau sudah kedaluwarsa.",
                )
    else:
        try:
            resp = http_requests.get(
                "https://www.googleapis.com/oauth2/v3/userinfo",
                headers={"Authorization": f"Bearer {body.access_token}"},
                timeout=10,
            )
            if resp.status_code != 200:
                raise HTTPException(
                    status_code=status.HTTP_401_UNAUTHORIZED,
                    detail="Access token Google tidak valid.",
                )
            info = resp.json()
        except HTTPException:
            raise
        except Exception:
            raise HTTPException(
                status_code=status.HTTP_502_BAD_GATEWAY,
                detail="Gagal memverifikasi akun Google.",
            )

    email = info.get("email")
    google_sub = info.get("sub")
    email_verified = info.get("email_verified")
    is_verified = email_verified is True or str(email_verified).lower() == "true"
    if not email or not google_sub or not is_verified:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Akun Google belum memiliki email terverifikasi.",
        )

    return {
        "google_id": str(google_sub),
        "email": str(email),
        "name": str(info.get("name") or email.split("@")[0]),
        "avatar": info.get("picture"),
    }


@api.post("/auth/google")
def auth_google(body: GoogleAuthRequest, db: Session = Depends(get_db)):
    guser = _verify_google_credentials(body)
    now = datetime.utcnow()

    # 1. Cek apakah google_id sudah tertaut ke akun yang ada
    linked_row = db.execute(
        text(
            "SELECT id, name, email, google_id, phone, address, avatar, role, is_active, banned_until, deleted_at "
            "FROM Pengguna WHERE google_id = :google_id LIMIT 1"
        ),
        {"google_id": guser["google_id"]},
    ).mappings().first()

    if linked_row:
        if linked_row["deleted_at"] is not None:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Akun Anda telah dihapus.",
            )
        if not linked_row["is_active"]:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Akun Anda dinonaktifkan. Silakan hubungi pengurus masjid.",
            )
        if linked_row["banned_until"] and linked_row["banned_until"] > datetime.utcnow():
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail=f"Akun Anda diblokir sementara hingga {linked_row['banned_until'].strftime('%Y-%m-%d %H:%M')}.",
            )

        avatar = linked_row["avatar"] or guser["avatar"]
        if not linked_row["avatar"] and guser["avatar"]:
            db.execute(
                text("UPDATE Pengguna SET avatar = :avatar, updated_at = :now WHERE id = :id"),
                {"avatar": guser["avatar"], "now": now, "id": linked_row["id"]},
            )
            db.commit()

        user = {
            "id": linked_row["id"],
            "name": linked_row["name"],
            "email": linked_row["email"],
            "phone": linked_row["phone"],
            "address": linked_row["address"],
            "avatar": avatar,
            "role": linked_row["role"],
            "is_active": bool(linked_row["is_active"]),
        }
        token = create_access_token({"sub": str(linked_row["id"]), "role": linked_row["role"]})
        return ok(
            {"user": user, "token": token, "needs_profile_completion": _is_profile_incomplete(user)},
            message="Login dengan Google berhasil.",
        )

    # 2. Cek apakah email sudah terdaftar secara manual — JANGAN auto-link!
    email_row = db.execute(
        text(
            "SELECT id, name, email, google_id, is_active, banned_until, deleted_at "
            "FROM Pengguna WHERE LOWER(email) = :email LIMIT 1"
        ),
        {"email": guser["email"].lower()},
    ).mappings().first()

    if email_row:
        if email_row["deleted_at"] is not None:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Email ini terhubung dengan akun yang telah dihapus.",
            )
        if not email_row["is_active"]:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Akun Anda dinonaktifkan. Silakan hubungi pengurus masjid.",
            )
        if email_row["banned_until"] and email_row["banned_until"] > datetime.utcnow():
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail=f"Akun Anda diblokir sementara hingga {email_row['banned_until'].strftime('%Y-%m-%d %H:%M')}.",
            )

        link_ticket = create_access_token(
            {
                "purpose": "google_link",
                "google_id": guser["google_id"],
                "email": guser["email"].lower(),
                "name": guser["name"],
                "avatar": guser["avatar"],
            },
            expires_delta=timedelta(minutes=10),
        )
        return JSONResponse(
            status_code=status.HTTP_409_CONFLICT,
            content={
                "success": False,
                "code": "ACCOUNT_LINK_REQUIRED",
                "message": "Email ini sudah terdaftar secara manual. Silakan masuk dengan kata sandi akun lama Anda dan setujui pengaitan akun Google.",
                "data": {
                    "email": email_row["email"],
                    "account_name": email_row["name"],
                    "google_name": guser["name"],
                    "link_ticket": link_ticket,
                },
            },
        )

    # 3. Email baru -> buat akun Jamaah baru tanpa password
    res = db.execute(
        text(
            "INSERT INTO Pengguna "
            "(name, email, google_id, email_verified_at, password, avatar, role, is_active, created_at, updated_at) "
            "VALUES (:name, :email, :google_id, :now, NULL, :avatar, 'jamaah', 1, :now, :now)"
        ),
        {
            "name": guser["name"],
            "email": guser["email"].lower(),
            "google_id": guser["google_id"],
            "avatar": guser["avatar"],
            "now": now,
        },
    )
    db.commit()
    user_id = res.lastrowid

    user = {
        "id": user_id,
        "name": guser["name"],
        "email": guser["email"].lower(),
        "phone": None,
        "address": None,
        "avatar": guser["avatar"],
        "role": "jamaah",
        "is_active": True,
    }
    token = create_access_token({"sub": str(user_id), "role": "jamaah"})
    return ok(
        {"user": user, "token": token, "needs_profile_completion": True},
        message="Pendaftaran dengan Google berhasil. Silakan lengkapi profil Anda.",
        status_code=201,
    )


@api.post("/auth/google/link")
def link_google_account(body: GoogleLinkRequest, db: Session = Depends(get_db)):
    if not body.consent:
        return _validation_error(
            {"consent": "Anda wajib menyetujui pengaitan akun Google."},
            "Harap centang persetujuan pengaitan akun Google.",
        )
    if not body.password:
        return _validation_error(
            {"password": "Kata sandi akun lama wajib diisi."},
            "Kata sandi akun lama wajib diisi.",
        )

    try:
        ticket = jwt.decode(body.link_ticket, JWT_SECRET_KEY, algorithms=[JWT_ALGORITHM])
    except jwt.ExpiredSignatureError:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Sesi verifikasi Google sudah kedaluwarsa. Silakan ulangi login dengan Google.",
        )
    except jwt.PyJWTError:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Tiket verifikasi Google tidak valid.",
        )

    if ticket.get("purpose") != "google_link" or not ticket.get("google_id") or not ticket.get("email"):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Tiket verifikasi Google tidak valid.",
        )

    row = db.execute(
        text(
            "SELECT id, name, email, password, google_id, phone, address, avatar, role, is_active, banned_until, deleted_at "
            "FROM Pengguna WHERE LOWER(email) = :email AND deleted_at IS NULL LIMIT 1"
        ),
        {"email": str(ticket["email"]).lower()},
    ).mappings().first()

    if not row:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Akun tidak ditemukan.")
    if not row["is_active"]:
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Akun Anda dinonaktifkan.")
    if not row["password"]:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            detail="Akun ini tidak memiliki kata sandi manual.",
        )
    if not verify_password(body.password, row["password"]):
        return _validation_error(
            {"password": "Kata sandi akun lama tidak cocok."},
            "Kata sandi akun lama tidak cocok.",
        )

    # Pastikan google_id belum terhubung ke akun lain
    other = db.execute(
        text("SELECT id FROM Pengguna WHERE google_id = :gid AND id != :uid LIMIT 1"),
        {"gid": str(ticket["google_id"]), "uid": row["id"]},
    ).first()
    if other:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="Akun Google ini sudah terhubung dengan akun pengguna lain.",
        )

    now = datetime.utcnow()
    avatar = row["avatar"] or ticket.get("avatar")
    db.execute(
        text(
            "UPDATE Pengguna "
            "SET google_id = :gid, email_verified_at = COALESCE(email_verified_at, :now), "
            "avatar = COALESCE(avatar, :avatar), updated_at = :now "
            "WHERE id = :id"
        ),
        {"gid": str(ticket["google_id"]), "avatar": ticket.get("avatar"), "now": now, "id": row["id"]},
    )
    db.commit()

    user = {
        "id": row["id"],
        "name": row["name"],
        "email": row["email"],
        "phone": row["phone"],
        "address": row["address"],
        "avatar": avatar,
        "role": row["role"],
        "is_active": bool(row["is_active"]),
    }
    token = create_access_token({"sub": str(row["id"]), "role": row["role"]})
    _log_activity(db, row["id"], row["name"], "link_google", "Pengguna", row["id"], f"{row['name']} mengaitkan akun Google.")
    return ok(
        {"user": user, "token": token, "needs_profile_completion": _is_profile_incomplete(user)},
        message="Akun Google berhasil dikaitkan.",
    )


@api.post("/logout")
def logout(current_user: dict = Depends(get_current_user)):
    return ok(message="Logout berhasil.")


@api.get("/profile")
def profile(current_user: dict = Depends(get_current_user)):
    return ok(current_user)


@api.put("/profile")
def update_profile(
    body: ProfileUpdateRequest,
    current_user: dict = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    errors: dict[str, str] = {}
    name_val = None
    phone_val = None
    address_val = None
    if body.name is not None:
        name_val = body.name.strip()
        if not name_val:
            errors["name"] = "Nama lengkap wajib diisi."
    if body.phone is not None:
        phone_val = body.phone.strip()
        if not phone_val:
            errors["phone"] = "Nomor HP / WhatsApp wajib diisi."
        elif not _PHONE_08_RE.match(phone_val):
            errors["phone"] = "Nomor HP harus diawali 08 dan terdiri dari 10-15 digit angka."
    if body.address is not None:
        address_val = body.address.strip()
        if not address_val:
            errors["address"] = "Alamat domisili wajib diisi."
    if errors:
        return _validation_error(errors, next(iter(errors.values())))

    db.execute(
        text(
            "UPDATE Pengguna SET name = COALESCE(:name, name), "
            "phone = COALESCE(:phone, phone), "
            "address = COALESCE(:address, address), "
            "avatar = COALESCE(:avatar, avatar), "
            "updated_at = :now WHERE id = :id"
        ),
        {
            "name": name_val,
            "phone": phone_val,
            "address": address_val,
            "avatar": body.avatar,
            "now": datetime.utcnow(),
            "id": current_user["id"],
        },
    )
    db.commit()
    updated = db.execute(
        text("SELECT id, name, email, phone, address, avatar, role, is_active FROM Pengguna WHERE id = :id"),
        {"id": current_user["id"]},
    ).mappings().first()
    return ok(dict(updated), message="Profil berhasil diperbarui.")


@api.post("/profile/avatar")
async def upload_profile_avatar(
    photo: UploadFile = File(...),
    current_user: dict = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    ext = os.path.splitext(photo.filename or "")[1].lower()
    if ext not in (".jpg", ".jpeg", ".png", ".webp", ".gif"):
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            detail="Format gambar harus JPG, PNG, WEBP, atau GIF.",
        )

    content = await photo.read()
    if len(content) > 5 * 1024 * 1024:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            detail="Ukuran gambar maksimal 5 MB.",
        )

    filename = f"{uuid.uuid4().hex}{ext}"
    avatar_dir = os.path.join(STORAGE_DIR, "avatars")
    os.makedirs(avatar_dir, exist_ok=True)
    with open(os.path.join(avatar_dir, filename), "wb") as f:
        f.write(content)

    avatar_url = f"/storage/avatars/{filename}"
    db.execute(
        text("UPDATE Pengguna SET avatar = :avatar, updated_at = :now WHERE id = :id"),
        {"avatar": avatar_url, "now": datetime.utcnow(), "id": current_user["id"]},
    )
    db.commit()
    return ok({"avatar": avatar_url}, message="Foto profil berhasil diunggah.")


# ─── Public Masjid Endpoints ──────────────────────────────────────────────────

def _sync_expired_announcements(db: Session):
    today_wib = datetime.now().strftime("%Y-%m-%d")
    db.execute(
        text(
            "UPDATE Pengumuman SET status = 'completed', updated_at = :now "
            "WHERE status = 'published' AND expires_at IS NOT NULL AND expires_at < :today AND deleted_at IS NULL"
        ),
        {"today": today_wib, "now": datetime.utcnow()},
    )
    db.commit()


@api.get("/announcements")
def list_announcements(per_page: int = Query(15, ge=1, le=100), db: Session = Depends(get_db)):
    _sync_expired_announcements(db)
    rows = db.execute(
        text(
            "SELECT id, title, content, status, is_pinned, expires_at, published_at, created_at "
            "FROM Pengumuman WHERE status = 'published' AND deleted_at IS NULL "
            "ORDER BY is_pinned DESC, published_at DESC, id DESC LIMIT :limit"
        ),
        {"limit": per_page},
    ).mappings().all()
    return ok({"data": [dict(r) for r in rows]})


@api.get("/announcements/{announcement_id}")
def show_announcement(announcement_id: int, db: Session = Depends(get_db)):
    row = db.execute(
        text("SELECT id, title, content, status, is_pinned, expires_at, published_at, created_at FROM Pengumuman WHERE id = :id AND deleted_at IS NULL"),
        {"id": announcement_id},
    ).mappings().first()
    if not row:
        raise HTTPException(status_code=404, detail="Pengumuman tidak ditemukan.")
    return ok(dict(row))


def _optional_user_id(request: Request) -> Optional[int]:
    auth = (request.headers.get("authorization") or "").strip()
    if not auth.lower().startswith("bearer "):
        return None
    tok = auth[7:].strip()
    if not tok:
        return None
    try:
        payload = jwt.decode(tok, JWT_SECRET_KEY, algorithms=[JWT_ALGORITHM])
        sub = payload.get("sub")
        return int(sub) if sub is not None else None
    except Exception:
        return None


@api.get("/events")
def list_events(
    request: Request,
    per_page: int = Query(15, ge=1, le=100),
    include_past: bool = Query(False),
    db: Session = Depends(get_db),
):
    uid = _optional_user_id(request)
    registered_ids: set[int] = set()
    if uid:
        reg_rows = db.execute(
            text(
                "SELECT event_id FROM PendaftaranKegiatan "
                "WHERE user_id = :uid AND status != 'cancelled'"
            ),
            {"uid": uid},
        ).fetchall()
        registered_ids = {int(r[0]) for r in reg_rows}

    rows = db.execute(
        text(
            "SELECT e.id, e.title, e.description, e.location, e.event_date, "
            "TIME_FORMAT(e.event_time, '%H:%i:%s') AS event_time, "
            "e.organizer, e.capacity, e.before_image_path, e.after_image_path, "
            "CASE WHEN TIMESTAMP(e.event_date, COALESCE(e.event_time, '23:59:59')) < NOW() THEN 0 ELSE e.is_registration_open END AS is_registration_open, "
            "CASE WHEN TIMESTAMP(e.event_date, COALESCE(e.event_time, '23:59:59')) < NOW() AND e.status IN ('planned','ongoing') THEN 'completed' ELSE e.status END AS status, "
            "(SELECT COUNT(*) FROM PendaftaranKegiatan er WHERE er.event_id = e.id AND er.status IN ('registered', 'attended')) AS active_registrations_count "
            "FROM Kegiatan e WHERE e.deleted_at IS NULL ORDER BY e.event_date DESC, e.id DESC LIMIT :limit"
        ),
        {"limit": per_page},
    ).mappings().all()
    items = []
    for r in rows:
        d = dict(r)
        is_full = d["capacity"] is not None and int(d["active_registrations_count"] or 0) >= int(d["capacity"])
        is_done = d["status"] in ("completed", "cancelled") or is_full
        d["is_completed"] = bool(is_done)
        d["is_registered"] = int(d["id"]) in registered_ids
        if not include_past and is_done:
            continue
        items.append(d)
    return ok({"data": items})


@api.get("/events/{event_id}")
def show_event(event_id: int, request: Request, db: Session = Depends(get_db)):
    row = db.execute(
        text(
            "SELECT e.id, e.title, e.description, e.location, e.event_date, "
            "TIME_FORMAT(e.event_time, '%H:%i:%s') AS event_time, "
            "e.organizer, e.capacity, e.is_registration_open, e.status, e.before_image_path, e.after_image_path, "
            "(SELECT COUNT(*) FROM PendaftaranKegiatan er WHERE er.event_id = e.id AND er.status IN ('registered', 'attended')) AS active_registrations_count "
            "FROM Kegiatan e WHERE e.id = :id AND e.deleted_at IS NULL"
        ),
        {"id": event_id},
    ).mappings().first()
    if not row:
        raise HTTPException(status_code=404, detail="Kegiatan tidak ditemukan.")
    d = dict(row)
    uid = _optional_user_id(request)
    is_reg = False
    if uid:
        is_reg = bool(
            db.execute(
                text(
                    "SELECT 1 FROM PendaftaranKegiatan "
                    "WHERE event_id = :eid AND user_id = :uid AND status != 'cancelled' LIMIT 1"
                ),
                {"eid": event_id, "uid": uid},
            ).first()
        )
    d["is_registered"] = is_reg
    return ok(d)


@api.post("/events/{event_id}/register")
def register_event(
    event_id: int,
    current_user: dict = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    event = db.execute(
        text("SELECT id, status, is_registration_open, capacity FROM Kegiatan WHERE id = :id AND deleted_at IS NULL"),
        {"id": event_id},
    ).mappings().first()
    if not event:
        raise HTTPException(status_code=404, detail="Kegiatan tidak ditemukan.")
    if str(event.get("status") or "").lower() in ("cancelled", "completed"):
        raise HTTPException(status_code=422, detail="Pendaftaran ditutup karena kegiatan telah selesai atau dibatalkan.")
    if not event["is_registration_open"]:
        raise HTTPException(status_code=422, detail="Pendaftaran kegiatan belum dibuka atau sudah ditutup.")

    active_count = db.execute(
        text("SELECT COUNT(*) FROM PendaftaranKegiatan WHERE event_id = :eid AND status IN ('registered', 'attended')"),
        {"eid": event_id},
    ).scalar() or 0
    if event["capacity"] is not None and active_count >= int(event["capacity"]):
        raise HTTPException(status_code=422, detail="Maaf, kuota pendaftaran kegiatan sudah penuh.")

    existing = db.execute(
        text("SELECT id FROM PendaftaranKegiatan WHERE event_id = :eid AND user_id = :uid"),
        {"eid": event_id, "uid": current_user["id"]},
    ).first()
    if existing:
        raise HTTPException(status_code=422, detail="Anda sudah terdaftar pada kegiatan ini.")

    now = datetime.utcnow()
    db.execute(
        text(
            "INSERT INTO PendaftaranKegiatan (event_id, user_id, status, registered_at, created_at, updated_at) "
            "VALUES (:eid, :uid, 'registered', :now, :now, :now)"
        ),
        {"eid": event_id, "uid": current_user["id"], "now": now},
    )
    db.commit()
    return ok({"active_count": active_count + 1}, message="Pendaftaran kegiatan berhasil.")


@api.get("/my-events")
def my_events(current_user: dict = Depends(get_current_user), db: Session = Depends(get_db)):
    rows = db.execute(
        text(
            "SELECT er.*, e.title, e.event_date, TIME_FORMAT(e.event_time, '%H:%i:%s') AS event_time, e.location, "
            "CASE WHEN TIMESTAMP(e.event_date, COALESCE(e.event_time, '23:59:59')) < NOW() OR e.status = 'completed' "
            "THEN 'completed' ELSE er.status END AS effective_status "
            "FROM PendaftaranKegiatan er JOIN Kegiatan e ON e.id = er.event_id "
            "WHERE er.user_id = :uid ORDER BY er.id DESC"
        ),
        {"uid": current_user["id"]},
    ).mappings().all()
    return ok([dict(r) for r in rows])


@api.get("/donation-campaigns")
def list_campaigns(
    per_page: int = Query(15, ge=1, le=100),
    include_completed: bool = Query(False),
    db: Session = Depends(get_db),
):
    rows = db.execute(
        text(
            "SELECT c.id, c.title, c.description, c.target_amount, c.collected_amount, c.start_date, c.end_date, c.image_path, "
            "c.before_image_path, c.after_image_path, c.admin_id, c.created_at, c.updated_at, "
            "CASE WHEN (c.end_date IS NOT NULL AND c.end_date < CURDATE()) OR c.collected_amount >= c.target_amount THEN 'completed' ELSE c.status END AS status, "
            "COALESCE((SELECT SUM(r.amount_used) FROM RealisasiProgram r JOIN AlokasiProgram a ON a.id = r.allocation_id WHERE a.campaign_id = c.id), 0) AS disbursed_amount "
            "FROM KampanyeDonasi c WHERE c.deleted_at IS NULL "
            "ORDER BY c.id DESC LIMIT :limit"
        ),
        {"limit": per_page},
    ).mappings().all()
    items = []
    for r in rows:
        d = dict(r)
        collected = float(d.get("collected_amount") or 0)
        disbursed = float(d.get("disbursed_amount") or 0)
        d["disbursed_amount"] = disbursed
        d["remaining_amount"] = max(0.0, collected - disbursed)
        is_done = d["status"] != "active" or collected >= float(d["target_amount"] or 1)
        d["is_completed"] = bool(is_done)
        if not include_completed and is_done:
            continue
        items.append(d)
    return ok({"data": items})


@api.get("/campaign-distributions")
def list_campaign_distributions(
    campaign_id: Optional[int] = Query(None),
    db: Session = Depends(get_db),
):
    where = "WHERE a.campaign_id = :cid" if campaign_id else ""
    params = {"cid": campaign_id} if campaign_id else {}
    rows = db.execute(
        text(
            f"SELECT r.id, r.allocation_id, a.campaign_id, c.title AS campaign_title, "
            f"r.description, r.amount_used, r.realization_date, r.notes, r.created_at "
            f"FROM RealisasiProgram r "
            f"JOIN AlokasiProgram a ON a.id = r.allocation_id "
            f"LEFT JOIN KampanyeDonasi c ON c.id = a.campaign_id "
            f"{where} ORDER BY r.realization_date DESC, r.id DESC LIMIT 100"
        ),
        params,
    ).mappings().all()
    return ok([dict(r) for r in rows])


@api.post("/admin/campaign-distributions", dependencies=[Depends(_dep_super_admin)])
def admin_create_campaign_distribution(
    payload: dict,
    current_user: dict = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    cid = int(payload.get("campaign_id") or 0)
    try:
        amount_used = float(payload.get("amount_used") or 0)
    except (TypeError, ValueError):
        amount_used = 0.0
    desc = str(payload.get("description") or "").strip()
    notes = str(payload.get("notes") or "").strip() or None
    rdate = _normalize_date_str(payload.get("realization_date")) or datetime.now().strftime("%Y-%m-%d")

    if cid <= 0:
        raise HTTPException(status_code=422, detail="Kampanye donasi wajib dipilih.")
    if amount_used <= 0:
        raise HTTPException(status_code=422, detail="Nominal penyaluran harus lebih dari Rp 0.")
    if not desc:
        raise HTTPException(status_code=422, detail="Keterangan penyaluran wajib diisi.")

    camp = db.execute(
        text("SELECT id, title, description, collected_amount FROM KampanyeDonasi WHERE id = :id AND deleted_at IS NULL LIMIT 1"),
        {"id": cid},
    ).mappings().first()
    if not camp:
        raise HTTPException(status_code=404, detail="Kampanye donasi tidak ditemukan.")

    collected = float(camp["collected_amount"] or 0)
    already_used = float(
        db.execute(
            text(
                "SELECT COALESCE(SUM(r.amount_used), 0) FROM RealisasiProgram r "
                "JOIN AlokasiProgram a ON a.id = r.allocation_id WHERE a.campaign_id = :cid"
            ),
            {"cid": cid},
        ).scalar()
        or 0
    )
    remaining = max(0.0, collected - already_used)
    if amount_used > remaining + 0.01:
        raise HTTPException(
            status_code=422,
            detail=f"Nominal penyaluran (Rp {amount_used:,.0f}) melebihi sisa dana kampanye (Rp {remaining:,.0f}).",
        )

    now = datetime.utcnow()
    alloc = db.execute(
        text("SELECT id FROM AlokasiProgram WHERE campaign_id = :cid ORDER BY id ASC LIMIT 1"),
        {"cid": cid},
    ).mappings().first()
    if alloc:
        alloc_id = int(alloc["id"])
        db.execute(
            text("UPDATE AlokasiProgram SET total_allocated = :tot, updated_at = :now WHERE id = :id"),
            {"tot": collected, "now": now, "id": alloc_id},
        )
    else:
        res_a = db.execute(
            text(
                "INSERT INTO AlokasiProgram (title, description, total_allocated, campaign_id, status, is_published, published_by, published_at, admin_id, created_at, updated_at) "
                "VALUES (:title, :desc, :tot, :cid, 'active', 1, :uid, :now, :uid, :now, :now)"
            ),
            {
                "title": camp["title"],
                "desc": camp.get("description") or camp["title"],
                "tot": collected,
                "cid": cid,
                "uid": current_user["id"],
                "now": now,
            },
        )
        alloc_id = int(res_a.lastrowid)

    res_r = db.execute(
        text(
            "INSERT INTO RealisasiProgram (allocation_id, description, amount_used, realization_date, notes, admin_id, created_at, updated_at) "
            "VALUES (:aid, :desc, :amt, :rdate, :notes, :uid, :now, :now)"
        ),
        {
            "aid": alloc_id,
            "desc": desc,
            "amt": amount_used,
            "rdate": rdate,
            "notes": notes,
            "uid": current_user["id"],
            "now": now,
        },
    )
    db.commit()
    return ok({"id": res_r.lastrowid, "allocation_id": alloc_id}, message="Penyaluran dana kampanye berhasil dicatat.", status_code=201)


@api.delete("/admin/campaign-distributions/{real_id}", dependencies=[Depends(_dep_super_admin)])
def admin_delete_campaign_distribution(
    real_id: int,
    current_user: dict = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    db.execute(text("DELETE FROM RealisasiProgram WHERE id = :id"), {"id": real_id})
    db.commit()
    return ok(None, message="Data penyaluran kampanye berhasil dihapus.")


@api.get("/donations/my-donations")
def my_donations(current_user: dict = Depends(get_current_user), db: Session = Depends(get_db)):
    rows = db.execute(
        text(
            "SELECT d.*, dc.title AS campaign_title "
            "FROM Donasi d LEFT JOIN KampanyeDonasi dc ON dc.id = d.campaign_id "
            "WHERE d.user_id = :uid ORDER BY d.id DESC"
        ),
        {"uid": current_user["id"]},
    ).mappings().all()
    return ok([dict(r) for r in rows])


def _recalc_campaign_collected(db: Session, campaign_id: int) -> None:
    db.execute(
        text(
            "UPDATE KampanyeDonasi SET collected_amount = ("
            "SELECT COALESCE(SUM(amount), 0) FROM Donasi "
            "WHERE campaign_id = :cid AND payment_status = 'success'"
            "), updated_at = :now WHERE id = :cid"
        ),
        {"cid": campaign_id, "now": datetime.utcnow()},
    )


def _create_midtrans_snap(order_id: str, amount: float, item_name: str, customer: dict, finish_url: str) -> dict:
    if not MIDTRANS_SERVER_KEY:
        return {"ok": False, "error": "MIDTRANS_SERVER_KEY belum dikonfigurasi."}
    is_sandbox = MIDTRANS_SERVER_KEY.startswith("SB-")
    snap_url = (
        "https://app.sandbox.midtrans.com/snap/v1/transactions"
        if is_sandbox
        else "https://app.midtrans.com/snap/v1/transactions"
    )
    payload = {
        "transaction_details": {
            "order_id": order_id,
            "gross_amount": int(round(amount)),
        },
        "item_details": [
            {
                "id": order_id[:32],
                "price": int(round(amount)),
                "quantity": 1,
                "name": str(item_name)[:50],
            }
        ],
        "customer_details": {
            "first_name": str(customer.get("name") or "Jamaah")[:50],
            "email": str(customer.get("email") or "jamaah@masjid-bgc.com"),
            "phone": str(customer.get("phone") or ""),
        },
        "callbacks": {"finish": finish_url},
    }
    try:
        resp = http_requests.post(
            snap_url,
            json=payload,
            auth=(MIDTRANS_SERVER_KEY, ""),
            headers={"Accept": "application/json", "Content-Type": "application/json"},
            timeout=15,
        )
        data = resp.json() if resp.content else {}
        if resp.status_code in (200, 201) and data.get("redirect_url"):
            return {"ok": True, "snap_token": data.get("token"), "redirect_url": data.get("redirect_url")}
        return {"ok": False, "error": str(data.get("error_messages") or resp.text)[:200]}
    except Exception as exc:
        return {"ok": False, "error": str(exc)[:200]}


@api.post("/donations/initiate")
def initiate_donation(
    payload: dict,
    current_user: dict = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    campaign_id = int(payload.get("campaign_id") or 0)
    try:
        amount = float(payload.get("amount") or 0)
    except (TypeError, ValueError):
        amount = 0.0
    notes = str(payload.get("notes") or "").strip() or None

    if campaign_id <= 0:
        raise HTTPException(status_code=422, detail="Kampanye donasi tidak valid.")
    if amount < 1000:
        raise HTTPException(status_code=422, detail="Nominal donasi minimal Rp 1.000.")

    campaign = db.execute(
        text("SELECT id, title, status FROM KampanyeDonasi WHERE id = :id AND deleted_at IS NULL LIMIT 1"),
        {"id": campaign_id},
    ).mappings().first()
    if not campaign:
        raise HTTPException(status_code=404, detail="Kampanye donasi tidak ditemukan.")
    if str(campaign.get("status") or "").lower() in ("completed", "closed", "cancelled", "draft"):
        raise HTTPException(status_code=422, detail="Kampanye donasi ini sudah ditutup atau belum aktif.")

    order_id = f"DON-{datetime.now().strftime('%Y%m%d%H%M%S')}-{uuid.uuid4().hex[:6].upper()}"
    now = datetime.utcnow()
    finish_url = f"http://localhost:8088/index.php?page=payment_finish&kind=donation&order_id={order_id}"
    snap = _create_midtrans_snap(order_id, amount, f"Donasi: {campaign['title']}", current_user, finish_url)

    if snap.get("ok"):
        db.execute(
            text(
                "INSERT INTO Donasi (campaign_id, user_id, amount, payment_method, midtrans_order_id, payment_status, payment_url, notes, created_at, updated_at) "
                "VALUES (:cid, :uid, :amt, 'midtrans', :oid, 'pending', :purl, :notes, :now, :now)"
            ),
            {
                "cid": campaign_id,
                "uid": current_user["id"],
                "amt": amount,
                "oid": order_id,
                "purl": snap["redirect_url"],
                "notes": notes,
                "now": now,
            },
        )
        db.commit()
        _log_activity(db, current_user["id"], current_user["name"], "donate_initiate", "Donasi", None, f"{current_user['name']} memulai donasi Rp {amount:,.0f} ({order_id}).")
        return ok(
            {
                "order_id": order_id,
                "snap_token": snap.get("snap_token"),
                "redirect_url": snap["redirect_url"],
                "invoice_url": f"/api/donations/{order_id}/invoice",
                "sandbox_direct": False,
            },
            message="Silakan lanjutkan pembayaran donasi melalui Midtrans.",
            status_code=201,
        )

    # Fallback jika Midtrans tidak terjangkau / gagal
    db.execute(
        text(
            "INSERT INTO Donasi (campaign_id, user_id, amount, payment_method, midtrans_order_id, payment_status, paid_at, notes, created_at, updated_at) "
            "VALUES (:cid, :uid, :amt, 'manual_sandbox', :oid, 'success', :now, :notes, :now, :now)"
        ),
        {
            "cid": campaign_id,
            "uid": current_user["id"],
            "amt": amount,
            "oid": order_id,
            "notes": notes,
            "now": now,
        },
    )
    _recalc_campaign_collected(db, campaign_id)
    db.commit()
    return ok(
        {
            "order_id": order_id,
            "invoice_url": f"/api/donations/{order_id}/invoice",
            "sandbox_direct": True,
            "midtrans_note": snap.get("error"),
        },
        message="Donasi berhasil dicatat.",
        status_code=201,
    )


@api.post("/donations/{order_id}/sync-status")
def sync_donation_status(
    order_id: str,
    current_user: dict = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    row = db.execute(
        text("SELECT * FROM Donasi WHERE midtrans_order_id = :oid LIMIT 1"),
        {"oid": order_id},
    ).mappings().first()
    if not row:
        raise HTTPException(status_code=404, detail="Transaksi donasi tidak ditemukan.")
    if row["user_id"] != current_user["id"] and current_user.get("role") != "super_admin":
        raise HTTPException(status_code=403, detail="Akses ditolak.")

    new_status = row["payment_status"]
    tx_id = row["midtrans_transaction_id"]
    if MIDTRANS_SERVER_KEY:
        is_sandbox = MIDTRANS_SERVER_KEY.startswith("SB-")
        base = "https://api.sandbox.midtrans.com" if is_sandbox else "https://api.midtrans.com"
        try:
            resp = http_requests.get(
                f"{base}/v2/{order_id}/status",
                auth=(MIDTRANS_SERVER_KEY, ""),
                headers={"Accept": "application/json"},
                timeout=12,
            )
            if resp.status_code == 200:
                data = resp.json()
                tx_st = str(data.get("transaction_status") or "").lower()
                tx_id = data.get("transaction_id") or tx_id
                if tx_st in ("settlement", "capture"):
                    new_status = "success"
                elif tx_st == "expire":
                    new_status = "expired"
                elif tx_st in ("cancel", "deny"):
                    new_status = "cancelled"
                elif tx_st == "pending":
                    new_status = "pending"
        except Exception:
            pass

    now = datetime.utcnow()
    db.execute(
        text(
            "UPDATE Donasi SET payment_status = :st, midtrans_transaction_id = :tid, "
            "paid_at = CASE WHEN :st = 'success' THEN COALESCE(paid_at, :now) ELSE paid_at END, "
            "updated_at = :now WHERE id = :id"
        ),
        {"st": new_status, "tid": tx_id, "now": now, "id": row["id"]},
    )
    _recalc_campaign_collected(db, int(row["campaign_id"]))
    db.commit()
    return ok({"order_id": order_id, "payment_status": new_status}, message="Status donasi diperbarui.")


@api.post("/donations/{order_id}/cancel")
def cancel_donation(
    order_id: str,
    current_user: dict = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    row = db.execute(
        text("SELECT * FROM Donasi WHERE midtrans_order_id = :oid LIMIT 1"),
        {"oid": order_id},
    ).mappings().first()
    if not row:
        raise HTTPException(status_code=404, detail="Transaksi donasi tidak ditemukan.")
    if row["user_id"] != current_user["id"] and current_user.get("role") != "super_admin":
        raise HTTPException(status_code=403, detail="Akses ditolak.")
    if str(row["payment_status"]).lower() in ("success", "paid"):
        raise HTTPException(status_code=400, detail="Transaksi yang sudah dibayar tidak dapat dibatalkan.")
    db.execute(
        text("UPDATE Donasi SET payment_status = 'cancelled', updated_at = :now WHERE id = :id"),
        {"now": datetime.utcnow(), "id": row["id"]},
    )
    _recalc_campaign_collected(db, int(row["campaign_id"]))
    db.commit()
    return ok({"order_id": order_id, "payment_status": "cancelled"}, message="Transaksi donasi berhasil dibatalkan.")


def _terbilang_id(n: int) -> str:
    satuan = ["", "Satu", "Dua", "Tiga", "Empat", "Lima", "Enam", "Tujuh", "Delapan", "Sembilan", "Sepuluh", "Sebelas"]
    n = int(n)
    if n == 0:
        return "Nol"
    if n < 12:
        return satuan[n]
    if n < 20:
        return _terbilang_id(n - 10) + " Belas"
    if n < 100:
        return _terbilang_id(n // 10) + " Puluh" + (" " + _terbilang_id(n % 10) if n % 10 else "")
    if n < 200:
        return "Seratus" + (" " + _terbilang_id(n - 100) if n % 100 else "")
    if n < 1000:
        return _terbilang_id(n // 100) + " Ratus" + (" " + _terbilang_id(n % 100) if n % 100 else "")
    if n < 2000:
        return "Seribu" + (" " + _terbilang_id(n - 1000) if n % 1000 else "")
    if n < 1_000_000:
        return _terbilang_id(n // 1000) + " Ribu" + (" " + _terbilang_id(n % 1000) if n % 1000 else "")
    if n < 1_000_000_000:
        return _terbilang_id(n // 1_000_000) + " Juta" + (" " + _terbilang_id(n % 1_000_000) if n % 1_000_000 else "")
    return _terbilang_id(n // 1_000_000_000) + " Miliar" + (" " + _terbilang_id(n % 1_000_000_000) if n % 1_000_000_000 else "")


def _build_commercial_invoice_pdf(
    *,
    order_id: str,
    inv_date_raw,
    payment_term: str,
    payment_status: str,
    customer_name: str,
    customer_phone: str,
    customer_email: str,
    line_items: list[dict],
    remark: str,
    filename: str,
    salesman: str = "DKM MASJID BGC",
    currency: str = "IDR",
):
    from fpdf import FPDF

    def safe(v):
        return str(v if v is not None else "-").encode("latin-1", "replace").decode("latin-1")

    def fmt_num(val):
        return f"{float(val or 0):,.2f}".replace(",", "X").replace(".", ",").replace("X", ".")

    if isinstance(inv_date_raw, datetime):
        inv_date = inv_date_raw.strftime("%d %B %Y")
    elif inv_date_raw:
        s_dt = str(inv_date_raw).strip()
        try:
            inv_date = datetime.fromisoformat(s_dt.replace("Z", "")).strftime("%d %B %Y")
        except Exception:
            inv_date = s_dt[:19]
    else:
        inv_date = datetime.now().strftime("%d %B %Y")

    gross_total = sum(float(it.get("gross", 0) or 0) for it in line_items)
    disc_total = sum(float(it.get("disc_amt", 0) or 0) for it in line_items)
    net_total = gross_total - disc_total
    inword_val = int(round(net_total))
    inword_text = f"{_terbilang_id(inword_val)} Rupiah" if inword_val > 0 else "Nol Rupiah"

    pdf = FPDF(orientation="P", unit="mm", format="A4")
    pdf.set_auto_page_break(auto=True, margin=14)
    pdf.add_page()

    # ── Top Header: Left (Organization), Center (I N V O I C E), Right (Meta) ──
    y_top = 12.0
    pdf.set_xy(10, y_top)
    pdf.set_font("Times", "B", 9.5)
    pdf.cell(70, 4.3, "MASJID BUKIT GADING CISOKA", new_x="LMARGIN", new_y="NEXT")
    pdf.set_font("Times", "", 8.5)
    for addr_line in (
        "Komp. Perumahan Bukit Gading Cisoka",
        "Jl. Raya Cisoka, Kab. Tangerang 15730",
        "Phone  : (021) 5990-0000 (Sekretariat)",
        "Email  : dkm@masjidbgc.id",
    ):
        pdf.set_x(10)
        pdf.cell(70, 4.0, safe(addr_line), new_x="LMARGIN", new_y="NEXT")
    y_left_end = pdf.get_y()

    # Center Title: I N V O I C E
    pdf.set_xy(78, y_top + 0.5)
    pdf.set_font("Times", "B", 15)
    pdf.cell(50, 7, "I N V O I C E", align="C")

    # Right Metadata Block
    p_term_clean = (payment_term or "Cash/Tunai").replace("_", " ").upper()
    if p_term_clean in ("MANUAL CASH", "CASH"):
        p_term_clean = "Cash/Tunai"
    elif p_term_clean == "MIDTRANS":
        p_term_clean = "Midtrans / QRIS"

    meta_rows = [
        ("Number", order_id),
        ("Inv. Date", inv_date),
        ("Payment Term", p_term_clean),
        ("Due Date", inv_date),
        ("Petugas", salesman),
        ("Currency", currency),
    ]
    y_meta = y_top
    pdf.set_font("Times", "", 8.5)
    for mk, mv in meta_rows:
        pdf.set_xy(130, y_meta)
        pdf.cell(22, 4.0, safe(mk))
        pdf.cell(3, 4.0, ":")
        pdf.cell(45, 4.0, safe(mv)[:28])
        y_meta += 4.0

    # ── Customer / Donatur Section ──
    y_cust = max(y_left_end, y_meta) + 3.0
    pdf.set_xy(10, y_cust)
    pdf.set_font("Times", "", 8.5)
    pdf.cell(21, 4.3, "Customer")
    pdf.cell(3, 4.3, ":")
    pdf.set_font("Times", "B", 8.8)
    pdf.cell(95, 4.3, safe((customer_name or "Hamba Allah").upper()), new_x="LMARGIN", new_y="NEXT")
    pdf.set_font("Times", "", 8.5)
    pdf.set_x(34)
    c_phone = customer_phone if customer_phone and str(customer_phone).strip() else "-"
    c_email = customer_email if customer_email and str(customer_email).strip() else "-"
    pdf.cell(120, 4.2, safe(f"Phone : {c_phone}   Email : {c_email}"), new_x="LMARGIN", new_y="NEXT")

    # ── Table Header with Dashed Borders (2-Row Discount Detail like Reference) ──
    y_tbl = pdf.get_y() + 3.5
    pdf.set_dash_pattern(dash=0.9, gap=0.9)
    pdf.line(10, y_tbl, 200, y_tbl)

    # Column X coordinates (Total = 190mm from x=10 to x=200):
    # No.(10) | Product Description(62) | Quantity UOM(22) | Unit Price(24) | Gross Amt.(24) | Discount Detail(24 -> % 10 + Amount 14) | Net Amount(24)
    y_hdr1 = y_tbl + 1.2
    pdf.set_font("Times", "", 8.5)
    pdf.set_xy(10, y_hdr1 + 2.0)
    pdf.cell(10, 4.5, "No.", align="L")
    pdf.set_xy(20, y_hdr1 + 2.0)
    pdf.cell(62, 4.5, "Product Description", align="L")
    pdf.set_xy(82, y_hdr1 + 2.0)
    pdf.cell(22, 4.5, "Quantity UOM", align="C")
    pdf.set_xy(104, y_hdr1 + 2.0)
    pdf.cell(24, 4.5, "Unit Price", align="R")
    pdf.set_xy(128, y_hdr1 + 2.0)
    pdf.cell(24, 4.5, "Gross Amt.", align="R")

    # Two-tier Discount Detail header
    pdf.set_xy(152, y_hdr1)
    pdf.cell(24, 3.8, "Discount Detail", align="C")
    pdf.line(153, y_hdr1 + 4.1, 176, y_hdr1 + 4.1)
    pdf.set_xy(152, y_hdr1 + 4.4)
    pdf.cell(9, 3.8, "%", align="C")
    pdf.cell(15, 3.8, "Amount", align="R")

    pdf.set_xy(176, y_hdr1 + 2.0)
    pdf.cell(24, 4.5, "Net Amount", align="R")

    y_hdr_end = y_hdr1 + 8.8
    pdf.line(10, y_hdr_end, 200, y_hdr_end)

    # ── Table Body Rows ──
    y_row = y_hdr_end + 1.8
    pdf.set_font("Times", "", 8.5)
    for idx, it in enumerate(line_items, start=1):
        desc = safe(it.get("description") or "-")[:42]
        qty_uom = safe(it.get("qty_uom") or "1 Pkt")
        u_price = fmt_num(it.get("unit_price", 0))
        g_amt = fmt_num(it.get("gross", 0))
        d_pct = safe(it.get("disc_pct") or "0%")
        d_amt = "0" if float(it.get("disc_amt", 0) or 0) == 0 else fmt_num(it.get("disc_amt", 0))
        n_amt = fmt_num(float(it.get("gross", 0) or 0) - float(it.get("disc_amt", 0) or 0))

        pdf.set_xy(10, y_row)
        pdf.cell(10, 4.8, str(idx), align="C")
        pdf.cell(62, 4.8, desc, align="L")
        pdf.cell(22, 4.8, qty_uom, align="C")
        pdf.cell(24, 4.8, u_price, align="R")
        pdf.cell(24, 4.8, g_amt, align="R")
        pdf.cell(9, 4.8, d_pct, align="C")
        pdf.cell(15, 4.8, d_amt, align="R")
        pdf.cell(24, 4.8, n_amt, align="R")
        y_row += 5.0

    # Keep clean commercial invoice table height (minimum 20mm body area)
    y_tbl_end = max(y_row + 2.0, y_hdr_end + 20.0)
    pdf.line(10, y_tbl_end, 200, y_tbl_end)
    pdf.set_dash_pattern()

    # ── Bottom 3-Column Section: Left (Inword/Remark/Transfer), Center (Sincerely), Right (Totals) ──
    y_bot = y_tbl_end + 2.2

    # Left column: Inword, Remark, TRANSFER VIA
    pdf.set_font("Times", "", 8.5)
    pdf.set_xy(10, y_bot)
    pdf.cell(14, 4.3, "Inword :")
    pdf.set_xy(24, y_bot)
    pdf.multi_cell(66, 4.3, safe(inword_text))

    y_rem = max(pdf.get_y(), y_bot + 8.6) + 0.8
    st_upper = str(payment_status or "pending").upper()
    st_human = "LUNAS (PAID)" if st_upper in ("SUCCESS", "PAID", "SETTLEMENT") else st_upper
    clean_remark = remark.strip() if remark and str(remark).strip() not in ("", "-") else ""
    full_remark = f"Status: {st_human}" + (f" | {clean_remark}" if clean_remark else "")
    pdf.set_xy(10, y_rem)
    pdf.cell(14, 4.3, "Remark :")
    pdf.set_xy(24, y_rem)
    pdf.multi_cell(66, 4.3, safe(full_remark))

    y_trf = max(pdf.get_y(), y_rem + 5.5) + 3.0
    pdf.set_xy(10, y_trf)
    pdf.set_font("Times", "U", 8.5)
    pdf.cell(50, 4.3, "TRANSFER VIA", new_x="LMARGIN", new_y="NEXT")
    pdf.set_font("Times", "", 8.5)
    for t_line in (
        "BSI-IDR / MIDTRANS GATEWAY",
        "A/C : 7123-456-789",
        "A/N : DKM MASJID BUKIT GADING CISOKA",
    ):
        pdf.set_x(10)
        pdf.cell(75, 4.1, t_line, new_x="LMARGIN", new_y="NEXT")
    y_left_bot_end = pdf.get_y()

    # Center column: Sincerely & Signature
    pdf.set_xy(92, y_bot + 0.5)
    pdf.set_font("Times", "", 8.8)
    pdf.cell(42, 4.5, "Sincerely,", align="C")
    pdf.set_xy(92, y_bot + 22.0)
    pdf.set_font("Times", "BU", 9.0)
    pdf.cell(42, 4.5, "DKM Masjid BGC", align="C")

    # Right column: Gross Total, Discount Total, Down Payment, Tax, Freight Charge, Net Total
    y_tot = y_bot
    pdf.set_font("Times", "", 8.5)
    right_rows_top = [
        ("Gross Total", fmt_num(gross_total)),
        ("Discount Total", fmt_num(disc_total)),
        ("Down Payment", "0,00"),
    ]
    for rk, rv in right_rows_top:
        pdf.set_xy(136, y_tot)
        pdf.cell(30, 4.3, rk, align="R")
        pdf.cell(34, 4.3, rv, align="R")
        y_tot += 4.3

    pdf.set_dash_pattern(dash=0.9, gap=0.9)
    pdf.line(169, y_tot + 0.4, 200, y_tot + 0.4)
    pdf.set_dash_pattern()
    y_tot += 1.2

    right_rows_mid = [
        ("Tax", "0,00"),
        ("Admin Charge", "0,00"),
    ]
    for rk, rv in right_rows_mid:
        pdf.set_xy(136, y_tot)
        pdf.cell(30, 4.3, rk, align="R")
        pdf.cell(34, 4.3, rv, align="R")
        y_tot += 4.3

    pdf.set_dash_pattern(dash=0.9, gap=0.9)
    pdf.line(169, y_tot + 0.4, 200, y_tot + 0.4)
    pdf.set_dash_pattern()
    y_tot += 1.4

    pdf.set_font("Times", "B", 9.0)
    pdf.set_xy(136, y_tot)
    pdf.cell(30, 4.8, "Net Total", align="R")
    pdf.cell(34, 4.8, fmt_num(net_total), align="R")
    y_tot += 5.3

    # Double dashed underline (:::::::) under Net Total just like reference invoice
    pdf.set_dash_pattern(dash=0.8, gap=0.8)
    pdf.line(169, y_tot, 200, y_tot)
    pdf.line(169, y_tot + 1.0, 200, y_tot + 1.0)
    pdf.set_dash_pattern()

    # ── Bottom Centered Notice ──
    y_footer = max(y_left_bot_end, y_tot) + 10.0
    pdf.set_xy(10, y_footer)
    pdf.set_font("Times", "", 7.5)
    pdf.cell(
        190,
        4.5,
        "PEMBAYARAN DENGAN TRANSFER/QRIS DIANGGAP LUNAS, APABILA SUDAH TERVERIFIKASI SISTEM MASJID BGC",
        align="C",
    )

    buf = io.BytesIO(bytes(pdf.output()))
    return StreamingResponse(
        buf,
        media_type="application/pdf",
        headers={
            "Content-Disposition": f"inline; filename={filename}",
            "Cache-Control": "no-store, no-cache, must-revalidate, max-age=0",
        },
    )


@api.get("/donations/{order_id}/invoice")
def donation_invoice_pdf(order_id: str, db: Session = Depends(get_db)):
    row = db.execute(
        text(
            "SELECT d.*, COALESCE(NULLIF(d.midtrans_order_id, ''), CONCAT('DON-MANUAL-', d.id)) AS resolved_order_id, "
            "c.title AS campaign_title, u.name AS donor_name, u.email AS donor_email, u.phone AS donor_phone "
            "FROM Donasi d "
            "LEFT JOIN KampanyeDonasi c ON c.id = d.campaign_id "
            "LEFT JOIN Pengguna u ON u.id = d.user_id "
            "WHERE d.midtrans_order_id = :oid OR CONCAT('DON-MANUAL-', d.id) = :oid LIMIT 1"
        ),
        {"oid": order_id},
    ).mappings().first()
    if not row:
        raise HTTPException(status_code=404, detail="Invoice donasi tidak ditemukan.")

    amount_val = float(row["amount"] or 0)
    resolved_oid = str(row["resolved_order_id"] or order_id)
    return _build_commercial_invoice_pdf(
        order_id=resolved_oid,
        inv_date_raw=row["paid_at"] or row["created_at"],
        payment_term=str(row["payment_method"] or "Midtrans"),
        payment_status=str(row["payment_status"] or "pending"),
        customer_name=row["donor_name"] or "Hamba Allah",
        customer_phone=row["donor_phone"] or "-",
        customer_email=row["donor_email"] or "-",
        line_items=[
            {
                "description": f"DONASI - {(row['campaign_title'] or 'Infaq Masjid').upper()}",
                "qty_uom": "1 Pkt",
                "unit_price": amount_val,
                "gross": amount_val,
                "disc_pct": "0%",
                "disc_amt": 0,
            }
        ],
        remark=str(row["notes"] or ""),
        filename=f"Invoice_{resolved_oid}.pdf",
    )


@api.get("/invoices/{order_id}/pdf")
def universal_invoice_pdf(order_id: str, db: Session = Depends(get_db)):
    oid_upper = (order_id or "").strip().upper()
    if oid_upper.startswith("ZKT-"):
        return zakat_invoice_pdf(order_id=order_id, db=db)
    if oid_upper.startswith("QRB-"):
        return qurban_invoice_pdf(order_id=order_id, db=db)
    return donation_invoice_pdf(order_id=order_id, db=db)


@api.get("/transparency")
def list_transparency_programs(db: Session = Depends(get_db)):
    allocs = db.execute(
        text(
            "SELECT ap.*, kd.title AS campaign_title "
            "FROM AlokasiProgram ap "
            "LEFT JOIN KampanyeDonasi kd ON kd.id = ap.campaign_id "
            "WHERE ap.is_published = 1 "
            "ORDER BY ap.id DESC"
        )
    ).mappings().all()
    items = []
    for a in allocs:
        d = dict(a)
        reals = db.execute(
            text(
                "SELECT id, description, amount_used, realization_date, notes "
                "FROM RealisasiProgram WHERE allocation_id = :aid "
                "ORDER BY realization_date DESC, id DESC"
            ),
            {"aid": d["id"]},
        ).mappings().all()
        real_list = []
        total_realized = 0.0
        for r in reals:
            rd = dict(r)
            amt = float(rd.get("amount_used") or 0)
            rd["amount_used"] = amt
            rd["realization_date"] = str(rd.get("realization_date") or "")[:10]
            total_realized += amt
            real_list.append(rd)
        allocated = float(d.get("total_allocated") or 0)
        d["total_allocated"] = allocated
        d["total_realized"] = total_realized
        d["remaining_balance"] = allocated - total_realized
        d["realizations"] = real_list
        items.append(d)
    return ok(items)


@api.get("/finance/summary")
def finance_summary(db: Session = Depends(get_db)):
    rows = db.execute(
        text("SELECT * FROM RingkasanKeuangan WHERE is_published = 1 ORDER BY period_start DESC LIMIT 12")
    ).mappings().all()
    return ok([dict(r) for r in rows])


def _normalize_date_str(val: Optional[str]) -> Optional[str]:
    if not val:
        return None
    s = str(val).strip()[:10]
    try:
        datetime.strptime(s, "%Y-%m-%d")
        return s
    except ValueError:
        return None


def _format_id_date(dt: datetime) -> str:
    months = [
        "", "Januari", "Februari", "Maret", "April", "Mei", "Juni",
        "Juli", "Agustus", "September", "Oktober", "November", "Desember",
    ]
    return f"{dt.day} {months[dt.month]} {dt.year}"


def _collect_finance_report(
    db: Session,
    tx_type: Optional[str] = None,
    date_from: Optional[str] = None,
    date_to: Optional[str] = None,
    q: Optional[str] = None,
    limit: Optional[int] = None,
) -> dict:
    norm_type = (tx_type or "").strip().lower()
    if norm_type not in ("income", "expense"):
        norm_type = None
    d_from = _normalize_date_str(date_from)
    d_to = _normalize_date_str(date_to)
    search_q = (q or "").strip()

    summary = db.execute(
        text("SELECT * FROM RingkasanKeuangan WHERE is_published = 1 ORDER BY period_start DESC LIMIT 1")
    ).mappings().first()
    base_opening = float(summary["opening_balance"] or 0) if summary else 0.0

    # Hitung saldo awal efektif sebelum date_from (jika filter tanggal mulai dipasang)
    opening_balance = base_opening
    if d_from:
        prev = db.execute(
            text(
                "SELECT "
                "COALESCE(SUM(CASE WHEN type = 'income' THEN amount ELSE 0 END), 0) AS prev_in, "
                "COALESCE(SUM(CASE WHEN type = 'expense' THEN amount ELSE 0 END), 0) AS prev_out "
                "FROM Transaksi "
                "WHERE deleted_at IS NULL AND status = 'verified' AND transaction_date < :d_from"
            ),
            {"d_from": d_from},
        ).mappings().first()
        opening_balance = base_opening + float(prev["prev_in"] or 0) - float(prev["prev_out"] or 0)

    where_parts = ["t.deleted_at IS NULL", "t.status = 'verified'"]
    params: dict = {}
    if norm_type:
        where_parts.append("t.type = :tx_type")
        params["tx_type"] = norm_type
    if d_from:
        where_parts.append("t.transaction_date >= :d_from")
        params["d_from"] = d_from
    if d_to:
        where_parts.append("t.transaction_date <= :d_to")
        params["d_to"] = d_to
    if search_q:
        where_parts.append("(LOWER(COALESCE(t.description, '')) LIKE :q OR LOWER(COALESCE(k.name, '')) LIKE :q)")
        params["q"] = f"%{search_q.lower()}%"

    where_sql = " AND ".join(where_parts)
    rows_asc = db.execute(
        text(
            "SELECT t.id, t.type, t.category_id, COALESCE(k.name, '-') AS category, "
            "COALESCE(k.name, '-') AS category_name, t.description, t.amount, "
            "t.transaction_date, t.status, t.notes, t.created_at "
            "FROM Transaksi t "
            "LEFT JOIN KategoriTransaksi k ON k.id = t.category_id "
            f"WHERE {where_sql} "
            "ORDER BY t.transaction_date ASC, t.id ASC"
        ),
        params,
    ).mappings().all()

    running = opening_balance
    total_income = 0.0
    total_expense = 0.0
    cat_map: dict[tuple[str, str], dict] = {}
    tx_asc: list[dict] = []

    for r in rows_asc:
        item = dict(r)
        amt = float(item.get("amount") or 0)
        item["amount"] = amt
        item["transaction_date"] = str(item.get("transaction_date") or "")[:10]
        if item["type"] == "income":
            total_income += amt
            running += amt
        else:
            total_expense += amt
            running -= amt
        item["running_balance"] = running
        tx_asc.append(item)

        ckey = (item["type"], str(item["category_name"] or "-"))
        if ckey not in cat_map:
            cat_map[ckey] = {"type": item["type"], "category": ckey[1], "count": 0, "total": 0.0}
        cat_map[ckey]["count"] += 1
        cat_map[ckey]["total"] += amt

    ending_balance = opening_balance + total_income - total_expense
    tx_desc = list(reversed(tx_asc))
    if limit is not None and limit > 0:
        tx_desc = tx_desc[:limit]

    category_summary = sorted(
        cat_map.values(),
        key=lambda x: (0 if x["type"] == "income" else 1, -x["total"], x["category"]),
    )

    # Rekap Dana Terikat (Amanah) — terpisah dari Kas Operasional Masjid (ISAK 35)
    camp_row = db.execute(
        text(
            "SELECT COUNT(*) AS campaign_count, "
            "COALESCE(SUM(target_amount), 0) AS total_target, "
            "COALESCE(SUM(collected_amount), 0) AS total_collected "
            "FROM KampanyeDonasi WHERE deleted_at IS NULL"
        )
    ).mappings().first()

    don_where = ["payment_status IN ('success', 'paid')"]
    don_params: dict = {}
    if d_from:
        don_where.append("DATE(COALESCE(paid_at, created_at)) >= :d_from")
        don_params["d_from"] = d_from
    if d_to:
        don_where.append("DATE(COALESCE(paid_at, created_at)) <= :d_to")
        don_params["d_to"] = d_to
    don_period = db.execute(
        text(
            f"SELECT COUNT(*) AS tx_count, COALESCE(SUM(amount), 0) AS total_amount "
            f"FROM Donasi WHERE {' AND '.join(don_where)}"
        ),
        don_params,
    ).mappings().first()

    zakat_in_where = ["payment_status = 'paid'"]
    zakat_in_params: dict = {}
    if d_from:
        zakat_in_where.append("DATE(COALESCE(paid_at, created_at)) >= :d_from")
        zakat_in_params["d_from"] = d_from
    if d_to:
        zakat_in_where.append("DATE(COALESCE(paid_at, created_at)) <= :d_to")
        zakat_in_params["d_to"] = d_to
    zakat_in = db.execute(
        text(
            f"SELECT COUNT(*) AS tx_count, COALESCE(SUM(total_amount), 0) AS total_amount, "
            f"COALESCE(SUM(total_rice_kg), 0) AS total_rice_kg "
            f"FROM TransaksiZakat WHERE {' AND '.join(zakat_in_where)}"
        ),
        zakat_in_params,
    ).mappings().first()

    zakat_out_where = ["1=1"]
    zakat_out_params: dict = {}
    if d_from:
        zakat_out_where.append("distributed_at >= :d_from")
        zakat_out_params["d_from"] = d_from
    if d_to:
        zakat_out_where.append("distributed_at <= :d_to")
        zakat_out_params["d_to"] = d_to
    zakat_out = db.execute(
        text(
            f"SELECT COUNT(*) AS dist_count, COALESCE(SUM(amount), 0) AS total_amount, "
            f"COALESCE(SUM(rice_kg), 0) AS total_rice_kg "
            f"FROM DistribusiZakatKomprehensif WHERE {' AND '.join(zakat_out_where)}"
        ),
        zakat_out_params,
    ).mappings().first()

    qurban_where = ["payment_status = 'paid'"]
    qurban_params: dict = {}
    if d_from:
        qurban_where.append("DATE(COALESCE(paid_at, created_at)) >= :d_from")
        qurban_params["d_from"] = d_from
    if d_to:
        qurban_where.append("DATE(COALESCE(paid_at, created_at)) <= :d_to")
        qurban_params["d_to"] = d_to
    qurban_in = db.execute(
        text(
            f"SELECT COUNT(*) AS participants_count, COALESCE(SUM(shares_count), 0) AS total_shares, "
            f"COALESCE(SUM(total_amount), 0) AS total_amount "
            f"FROM PesertaQurbanKomprehensif WHERE {' AND '.join(qurban_where)}"
        ),
        qurban_params,
    ).mappings().first()

    qurban_out_where = ["1=1"]
    qurban_out_params: dict = {}
    if d_from:
        qurban_out_where.append("DATE(distributed_at) >= :d_from")
        qurban_out_params["d_from"] = d_from
    if d_to:
        qurban_out_where.append("DATE(distributed_at) <= :d_to")
        qurban_out_params["d_to"] = d_to
    qurban_out = db.execute(
        text(
            f"SELECT COUNT(*) AS dist_count, "
            f"COALESCE(SUM(weight_kg), 0) AS total_weight_kg, "
            f"COALESCE(SUM(package_count), 0) AS total_packages "
            f"FROM DistribusiQurbanKomprehensif WHERE {' AND '.join(qurban_out_where)}"
        ),
        qurban_out_params,
    ).mappings().first()

    qurban_dist_rows = db.execute(
        text(
            f"SELECT dq.recipient_name, dq.recipient_address, dq.weight_kg, dq.package_count, dq.distributed_at "
            f"FROM DistribusiQurbanKomprehensif dq WHERE {' AND '.join(qurban_out_where)} "
            f"ORDER BY dq.distributed_at DESC, dq.id DESC LIMIT 100"
        ),
        qurban_out_params,
    ).mappings().all()

    campaign_breakdown_rows = db.execute(
        text(
            "SELECT c.id, c.title, c.target_amount, c.collected_amount, c.status, "
            "COALESCE((SELECT SUM(r.amount_used) FROM RealisasiProgram r JOIN AlokasiProgram a ON a.id = r.allocation_id WHERE a.campaign_id = c.id), 0) AS disbursed_amount "
            "FROM KampanyeDonasi c WHERE c.deleted_at IS NULL ORDER BY c.id ASC"
        )
    ).mappings().all()

    camp_dist_where = ["1=1"]
    camp_dist_params: dict = {}
    if d_from:
        camp_dist_where.append("r.realization_date >= :d_from")
        camp_dist_params["d_from"] = d_from
    if d_to:
        camp_dist_where.append("r.realization_date <= :d_to")
        camp_dist_params["d_to"] = d_to
    camp_dist_rows = db.execute(
        text(
            f"SELECT r.id, c.title AS campaign_title, r.description, r.amount_used, r.realization_date, r.notes "
            f"FROM RealisasiProgram r "
            f"JOIN AlokasiProgram a ON a.id = r.allocation_id "
            f"LEFT JOIN KampanyeDonasi c ON c.id = a.campaign_id "
            f"WHERE {' AND '.join(camp_dist_where)} "
            f"ORDER BY r.realization_date DESC, r.id DESC LIMIT 100"
        ),
        camp_dist_params,
    ).mappings().all()

    qurban_animals_agg = db.execute(
        text("SELECT COUNT(*) AS animal_count, COALESCE(SUM(weight_kg), 0) AS total_meat_kg FROM HewanQurban")
    ).mappings().first()

    zakat_dist_rows = db.execute(
        text(
            f"SELECT mustahik_name, asnaf_category, amount, rice_kg, distributed_at "
            f"FROM DistribusiZakatKomprehensif WHERE {' AND '.join(zakat_out_where)} "
            f"ORDER BY distributed_at DESC, id DESC LIMIT 100"
        ),
        zakat_out_params,
    ).mappings().all()

    don_collected = float(don_period["total_amount"] or 0)
    if not d_from and not d_to and don_collected == 0:
        don_collected = float(camp_row["total_collected"] or 0)
    don_distributed = sum(float(r["amount_used"] or 0) for r in camp_dist_rows)

    zakat_collected = float(zakat_in["total_amount"] or 0)
    zakat_distributed = float(zakat_out["total_amount"] or 0)
    zakat_rice_in = float(zakat_in["total_rice_kg"] or 0)
    zakat_rice_out = float(zakat_out["total_rice_kg"] or 0)
    zakat_rice_rem = max(0.0, zakat_rice_in - zakat_rice_out)
    qurban_collected = float(qurban_in["total_amount"] or 0)
    qurban_animal_count = int((qurban_animals_agg or {}).get("animal_count") or 0)
    qurban_total_meat_kg = float((qurban_animals_agg or {}).get("total_meat_kg") or 0)
    qurban_dist_kg = float(qurban_out["total_weight_kg"] or 0)
    qurban_rem_meat_kg = max(0.0, qurban_total_meat_kg - qurban_dist_kg)
    qurban_dist_pkgs = int(qurban_out["total_packages"] or 0)
    qurban_dist_count = int(qurban_out["dist_count"] or 0)

    if d_from and d_to:
        period_label = f"{d_from} s/d {d_to}"
    elif d_from:
        period_label = f"Mulai {d_from}"
    elif d_to:
        period_label = f"Sampai {d_to}"
    else:
        period_label = "Semua Periode"

    return {
        "period_label": period_label,
        "filters": {
            "type": norm_type or "all",
            "date_from": d_from or "",
            "date_to": d_to or "",
            "q": search_q,
        },
        "opening_balance": opening_balance,
        "total_income": total_income,
        "total_expense": total_expense,
        "net_change": total_income - total_expense,
        "ending_balance": ending_balance,
        "transaction_count": len(tx_asc),
        "transactions": tx_desc,
        "transactions_asc": tx_asc,
        "category_summary": category_summary,
        "restricted_funds": {
            "donations": {
                "campaign_count": int(camp_row["campaign_count"] or 0),
                "tx_count": int(don_period["tx_count"] or 0),
                "total_target": float(camp_row["total_target"] or 0),
                "total_collected": don_collected,
                "total_distributed": don_distributed,
                "remaining_amount": max(0.0, don_collected - don_distributed),
                "campaigns": [
                    {
                        "id": int(c["id"]),
                        "title": c["title"],
                        "target_amount": float(c["target_amount"] or 0),
                        "collected_amount": float(c["collected_amount"] or 0),
                        "disbursed_amount": float(c["disbursed_amount"] or 0),
                        "remaining_amount": max(0.0, float(c["collected_amount"] or 0) - float(c["disbursed_amount"] or 0)),
                        "status": c["status"],
                    }
                    for c in campaign_breakdown_rows
                ],
                "distributions": [
                    {
                        "id": int(r["id"]),
                        "campaign_title": r["campaign_title"] or "-",
                        "description": r["description"] or "-",
                        "amount_used": float(r["amount_used"] or 0),
                        "realization_date": str(r["realization_date"] or "")[:10],
                        "notes": r["notes"] or "",
                    }
                    for r in camp_dist_rows
                ],
            },
            "zakat": {
                "tx_count": int(zakat_in["tx_count"] or 0),
                "dist_count": int(zakat_out["dist_count"] or 0),
                "total_collected": zakat_collected,
                "total_distributed": zakat_distributed,
                "remaining_amount": zakat_collected - zakat_distributed,
                "rice_collected_kg": zakat_rice_in,
                "rice_distributed_kg": zakat_rice_out,
                "rice_remaining_kg": zakat_rice_rem,
                "distributions": [
                    {
                        "mustahik_name": r["mustahik_name"] or "-",
                        "asnaf_category": r["asnaf_category"] or "-",
                        "amount": float(r["amount"] or 0),
                        "rice_kg": float(r["rice_kg"] or 0),
                        "distributed_at": str(r["distributed_at"] or "")[:10],
                    }
                    for r in zakat_dist_rows
                ],
            },
            "qurban": {
                "participants_count": int(qurban_in["participants_count"] or 0),
                "total_shares": int(qurban_in["total_shares"] or 0),
                "total_collected": qurban_collected,
                "animal_count": qurban_animal_count,
                "total_meat_kg": qurban_total_meat_kg,
                "dist_count": qurban_dist_count,
                "total_distributed_kg": qurban_dist_kg,
                "remaining_meat_kg": qurban_rem_meat_kg,
                "total_packages": qurban_dist_pkgs,
                "distributions": [
                    {
                        "recipient_name": r["recipient_name"] or "-",
                        "recipient_address": r["recipient_address"] or "-",
                        "weight_kg": float(r["weight_kg"] or 0),
                        "package_count": int(r["package_count"] or 0),
                        "distributed_at": str(r["distributed_at"] or "")[:10],
                    }
                    for r in qurban_dist_rows
                ],
            },
        },
    }


@api.get("/finance/live")
def finance_live(
    type: Optional[str] = Query(None),
    date_from: Optional[str] = Query(None),
    date_to: Optional[str] = Query(None),
    q: Optional[str] = Query(None),
    limit: int = Query(100, ge=1, le=500),
    db: Session = Depends(get_db),
):
    report = _collect_finance_report(db, tx_type=type, date_from=date_from, date_to=date_to, q=q, limit=limit)
    report.pop("transactions_asc", None)
    return ok(report)


@api.get("/zakat/periods")
def zakat_periods(db: Session = Depends(get_db)):
    rows = db.execute(text("SELECT * FROM PeriodeZakat ORDER BY id DESC")).mappings().all()
    return ok([dict(r) for r in rows])


@api.post("/admin/zakat-periods")
def admin_create_zakat_period(payload: dict, current_user: dict = Depends(get_current_user), db: Session = Depends(get_db)):
    _require_roles(current_user, ("super_admin",))
    db.execute(
        text(
            "INSERT INTO PeriodeZakat (year, hijri_year, fitrah_rice_kg, fitrah_cash, notes, is_active) "
            "VALUES (:year, :hijri, :rice, :fitrah, :notes, 1)"
        ),
        {
            "year": int(payload.get("year") or 2026),
            "hijri": payload.get("name") or payload.get("title") or "1447 H",
            "rice": float(payload.get("rice_kg") or payload.get("fitrah_rice_kg") or 2.5),
            "fitrah": float(payload.get("fitrah_amount") or payload.get("fitrah_cash") or 45000),
            "notes": payload.get("description") or payload.get("notes") or (payload.get("name") or ""),
        },
    )
    db.commit()
    return ok(None, "Periode zakat berhasil dibuat.")


@api.put("/admin/zakat-periods/{period_id}")
def admin_update_zakat_period(period_id: int, payload: dict, current_user: dict = Depends(get_current_user), db: Session = Depends(get_db)):
    _require_roles(current_user, ("super_admin",))
    db.execute(
        text(
            "UPDATE PeriodeZakat SET year=:year, hijri_year=:hijri, fitrah_rice_kg=:rice, "
            "fitrah_cash=:fitrah, notes=:notes WHERE id=:id"
        ),
        {
            "id": period_id,
            "year": int(payload.get("year") or 2026),
            "hijri": payload.get("name") or payload.get("title") or "1447 H",
            "rice": float(payload.get("rice_kg") or payload.get("fitrah_rice_kg") or 2.5),
            "fitrah": float(payload.get("fitrah_amount") or payload.get("fitrah_cash") or 45000),
            "notes": payload.get("description") or payload.get("notes") or (payload.get("name") or ""),
        },
    )
    db.commit()
    return ok(None, "Periode zakat berhasil diperbarui.")


@api.delete("/admin/zakat-periods/{period_id}")
def admin_delete_zakat_period(period_id: int, current_user: dict = Depends(get_current_user), db: Session = Depends(get_db)):
    _require_roles(current_user, ("super_admin",))
    db.execute(text("DELETE FROM DistribusiZakatKomprehensif WHERE zakat_period_id=:id"), {"id": period_id})
    db.execute(text("DELETE FROM PeriodeZakat WHERE id=:id"), {"id": period_id})
    db.commit()
    return ok(None, "Periode zakat berhasil dihapus.")


@api.post("/zakat/calculate-maal")
def calculate_maal(body: MaalCalcRequest):
    net_wealth = max(0.0, float(body.total_wealth) - float(body.debt or 0))
    nisab_yearly = 85.0 * float(body.gold_price_per_gram)
    mtype = (body.maal_type or "harta").strip().lower()
    if mtype == "profesi":
        nisab = round(nisab_yearly / 12.0, 2)
        haul_ok = True
        syariat_note = (
            f"Zakat Profesi/Penghasilan (BAZNAS): Nisab bulanan = 85 gr emas / 12 bulan "
            f"(Rp {nisab:,.0f}/bln). Kadar zakat 2,5% tanpa syarat haul."
        )
    else:
        nisab = round(nisab_yearly, 2)
        haul_ok = bool(body.haul_fulfilled)
        syariat_note = (
            f"Zakat Maal (BAZNAS): Nisab = 85 gr emas (Rp {nisab:,.0f}/thn), "
            f"haul genap 1 tahun hijriah, kadar zakat 2,5% dari harta bersih."
        )
    is_wajib = net_wealth >= nisab and haul_ok
    zakat_amount = round(net_wealth * 0.025, 2) if is_wajib else 0.0
    return ok({
        "total_wealth": float(body.total_wealth),
        "debt": float(body.debt or 0),
        "net_wealth": net_wealth,
        "gold_price_per_gram": float(body.gold_price_per_gram),
        "maal_type": mtype,
        "haul_fulfilled": haul_ok,
        "nisab": nisab,
        "nisab_yearly": nisab_yearly,
        "rate_percent": 2.5,
        "is_wajib": is_wajib,
        "zakat_amount": zakat_amount,
        "explanation": syariat_note,
    })


@api.get("/zakat/distributions")
def list_zakat_distributions(db: Session = Depends(get_db)):
    rows = db.execute(
        text(
            "SELECT dz.*, COALESCE(dz.mustahik_name, m.name) AS recipient_name, pz.year AS zakat_year "
            "FROM DistribusiZakatKomprehensif dz "
            "LEFT JOIN Mustahik m ON m.id = dz.mustahik_id "
            "LEFT JOIN PeriodeZakat pz ON pz.id = dz.zakat_period_id "
            "ORDER BY dz.id DESC"
        )
    ).mappings().all()
    return ok([dict(r) for r in rows])


@api.post("/admin/zakat-distributions")
async def admin_create_zakat_distribution(
    request: Request,
    current_user: dict = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    _require_roles(current_user, ("super_admin",))
    ctype = (request.headers.get("content-type") or "").lower()
    proof_file = None
    if "application/json" in ctype:
        payload = await request.json()
    else:
        form = await request.form()
        payload = dict(form)
        if "proof_image" in form and hasattr(form["proof_image"], "filename"):
            proof_file = form["proof_image"]

    mustahik_name = str(payload.get("mustahik_name") or "").strip()
    if not mustahik_name:
        raise HTTPException(status_code=422, detail="Nama penerima (mustahik) wajib diisi.")

    asnaf = str(payload.get("asnaf_category") or "fakir").strip().lower()
    allowed_asnaf = ("fakir", "miskin", "amil", "mualaf", "riqab", "gharimin", "fisabilillah", "ibnu_sabil")
    if asnaf not in allowed_asnaf:
        asnaf = "fakir"

    try:
        amount = max(0.0, float(payload.get("amount") or 0))
    except (TypeError, ValueError):
        amount = 0.0
    try:
        rice_kg = max(0.0, float(payload.get("rice_kg") or 0))
    except (TypeError, ValueError):
        rice_kg = 0.0

    dist_date = _normalize_date_str(str(payload.get("distributed_at") or "")) or datetime.now().strftime("%Y-%m-%d")
    officer = str(payload.get("officer_name") or current_user.get("name") or "Amil Masjid BGC").strip()
    notes = str(payload.get("notes") or "").strip() or None

    period_id = db.execute(text("SELECT id FROM PeriodeZakat ORDER BY is_active DESC, id DESC LIMIT 1")).scalar()
    if not period_id:
        now_y = datetime.now().year
        res_p = db.execute(
            text(
                "INSERT INTO PeriodeZakat (year, hijri_year, fitrah_rice_kg, fitrah_cash, is_active, created_at, updated_at) "
                "VALUES (:yr, '1447 H', 2.5, 45000, 1, NOW(), NOW())"
            ),
            {"yr": now_y},
        )
        db.commit()
        period_id = res_p.lastrowid

    doc_url = None
    if proof_file and (getattr(proof_file, "filename", "") or getattr(proof_file, "content_type", "")):
        ext = os.path.splitext(getattr(proof_file, "filename", "") or "")[1].lower()
        if not ext:
            ct = (getattr(proof_file, "content_type", "") or "").lower()
            ext = {"image/jpeg": ".jpg", "image/png": ".png", "image/webp": ".webp", "image/gif": ".gif"}.get(ct, ".jpg")
        if ext not in (".jpg", ".jpeg", ".png", ".webp", ".gif", ".jfif", ".bmp", ".heic", ".heif"):
            raise HTTPException(status_code=422, detail="Format bukti foto harus JPG, PNG, WEBP, atau GIF.")
        raw = await proof_file.read()
        if len(raw) > 15 * 1024 * 1024:
            raise HTTPException(status_code=422, detail="Ukuran foto bukti maksimal 15 MB.")
        if len(raw) > 0:
            fname = f"zakat_dist_{uuid.uuid4().hex[:10]}{ext}"
            zdir = os.path.join(STORAGE_DIR, "zakat")
            os.makedirs(zdir, exist_ok=True)
            with open(os.path.join(zdir, fname), "wb") as f:
                f.write(raw)
            doc_url = f"/storage/zakat/{fname}"

    now = datetime.utcnow()
    res = db.execute(
        text(
            "INSERT INTO DistribusiZakatKomprehensif "
            "(zakat_period_id, mustahik_name, asnaf_category, amount, rice_kg, distributed_at, officer_name, documentation_url, notes, created_at, updated_at) "
            "VALUES (:pid, :mname, :asnaf, :amt, :rice, :ddate, :officer, :doc, :notes, :now, :now)"
        ),
        {
            "pid": period_id,
            "mname": mustahik_name,
            "asnaf": asnaf,
            "amt": amount,
            "rice": rice_kg,
            "ddate": dist_date,
            "officer": officer,
            "doc": doc_url,
            "notes": notes,
            "now": now,
        },
    )
    dist_id = res.lastrowid
    db.commit()
    _log_activity(db, current_user["id"], current_user["name"], "create_zakat_distribution", "DistribusiZakatKomprehensif", dist_id, f"Penyaluran zakat kepada {mustahik_name} ({asnaf}).")
    return ok({"id": dist_id, "documentation_url": doc_url}, message="Penyaluran zakat berhasil dicatat.", status_code=201)


@api.put("/admin/zakat-transactions/{tx_id}/status")
def admin_update_zakat_transaction_status(
    tx_id: int,
    status: Optional[str] = Query(None),
    payload: Optional[dict] = None,
    current_user: dict = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    _require_roles(current_user, ("super_admin",))
    st = str(status or (payload or {}).get("status") or "").strip().lower()
    if st == "success":
        st = "paid"
    if st not in ("pending", "paid", "failed", "expired", "cancelled"):
        raise HTTPException(status_code=422, detail="Status transaksi zakat tidak valid.")
    row = db.execute(text("SELECT id FROM TransaksiZakat WHERE id = :id"), {"id": tx_id}).first()
    if not row:
        raise HTTPException(status_code=404, detail="Transaksi zakat tidak ditemukan.")
    now = datetime.utcnow()
    db.execute(
        text(
            "UPDATE TransaksiZakat SET payment_status = :st, "
            "paid_at = CASE WHEN :st = 'paid' THEN COALESCE(paid_at, :now) ELSE paid_at END, "
            "updated_at = :now WHERE id = :id"
        ),
        {"st": st, "now": now, "id": tx_id},
    )
    db.commit()
    return ok({"id": tx_id, "payment_status": st}, message="Status transaksi zakat berhasil diperbarui.")


@api.post("/admin/zakat-distributions/{dist_id}/photo", dependencies=[Depends(_dep_super_admin)])
async def admin_upload_zakat_distribution_photo(
    dist_id: int,
    proof_image: UploadFile = File(...),
    current_user: dict = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    _require_roles(current_user, ("super_admin",))
    row = db.execute(text("SELECT id, mustahik_name FROM DistribusiZakatKomprehensif WHERE id = :id"), {"id": dist_id}).mappings().first()
    if not row:
        raise HTTPException(status_code=404, detail="Data penyaluran zakat tidak ditemukan.")
    ext = os.path.splitext(proof_image.filename or "")[1].lower()
    if not ext:
        ct = (proof_image.content_type or "").lower()
        ext = {"image/jpeg": ".jpg", "image/png": ".png", "image/webp": ".webp", "image/gif": ".gif"}.get(ct, ".jpg")
    if ext not in (".jpg", ".jpeg", ".png", ".webp", ".gif", ".jfif", ".bmp", ".heic", ".heif"):
        raise HTTPException(status_code=422, detail="Format bukti foto harus JPG, PNG, WEBP, atau GIF.")
    raw = await proof_image.read()
    if not raw:
        raise HTTPException(status_code=422, detail="File foto kosong.")
    if len(raw) > 15 * 1024 * 1024:
        raise HTTPException(status_code=422, detail="Ukuran foto bukti maksimal 15 MB.")
    fname = f"zakat_dist_{dist_id}_{uuid.uuid4().hex[:8]}{ext}"
    zdir = os.path.join(STORAGE_DIR, "zakat")
    os.makedirs(zdir, exist_ok=True)
    with open(os.path.join(zdir, fname), "wb") as f:
        f.write(raw)
    doc_url = f"/storage/zakat/{fname}"
    db.execute(
        text("UPDATE DistribusiZakatKomprehensif SET documentation_url = :doc, updated_at = :now WHERE id = :id"),
        {"doc": doc_url, "now": datetime.utcnow(), "id": dist_id},
    )
    db.commit()
    return ok({"id": dist_id, "documentation_url": doc_url}, message="Foto bukti penyaluran zakat berhasil diunggah.")


@api.delete("/admin/zakat-distributions/{dist_id}")
def admin_delete_zakat_distribution(dist_id: int, current_user: dict = Depends(get_current_user), db: Session = Depends(get_db)):
    _require_roles(current_user, ("super_admin",))
    db.execute(text("UPDATE Transaksi SET deleted_at=:now, updated_at=:now WHERE notes=:ref AND deleted_at IS NULL"), {"now": datetime.utcnow(), "ref": f"ZAKAT_DIST_{dist_id}"})
    db.execute(text("DELETE FROM DistribusiZakatKomprehensif WHERE id=:id"), {"id": dist_id})
    db.commit()
    return ok(None, "Penyaluran zakat berhasil dihapus.")


@api.get("/admin/zakat-transactions")
def admin_list_zakat_transactions(current_user: dict = Depends(get_current_user), db: Session = Depends(get_db)):
    _require_roles(current_user, ("super_admin",))
    rows = db.execute(
        text(
            "SELECT tz.*, u.name AS user_name, pz.year AS zakat_year "
            "FROM TransaksiZakat tz "
            "LEFT JOIN Pengguna u ON u.id = tz.user_id "
            "LEFT JOIN PeriodeZakat pz ON pz.id = tz.zakat_period_id "
            "ORDER BY tz.id DESC"
        )
    ).mappings().all()
    return ok([dict(r) for r in rows])


@api.get("/zakat/transactions")
def my_zakat_transactions(current_user: dict = Depends(get_current_user), db: Session = Depends(get_db)):
    rows = db.execute(
        text("SELECT * FROM TransaksiZakat WHERE user_id = :uid ORDER BY id DESC"),
        {"uid": current_user["id"]},
    ).mappings().all()
    return ok([dict(r) for r in rows])


def _fetch_midtrans_tx(order_id: str) -> tuple[Optional[str], Optional[str]]:
    if not MIDTRANS_SERVER_KEY:
        return None, None
    is_sandbox = MIDTRANS_SERVER_KEY.startswith("SB-")
    base = "https://api.sandbox.midtrans.com" if is_sandbox else "https://api.midtrans.com"
    try:
        resp = http_requests.get(
            f"{base}/v2/{order_id}/status",
            auth=(MIDTRANS_SERVER_KEY, ""),
            headers={"Accept": "application/json"},
            timeout=12,
        )
        if resp.status_code == 200:
            data = resp.json()
            tx_st = str(data.get("transaction_status") or "").lower()
            tx_id = data.get("transaction_id")
            if tx_st in ("settlement", "capture"):
                return "paid", tx_id
            if tx_st == "expire":
                return "expired", tx_id
            if tx_st in ("cancel", "deny"):
                return "cancelled", tx_id
            if tx_st == "pending":
                return "pending", tx_id
    except Exception:
        pass
    return None, None


def _build_simple_invoice_pdf(title: str, items: list[tuple[str, str]], footer: str, filename: str):
    from fpdf import FPDF

    def safe(v):
        return str(v if v is not None else "-").encode("latin-1", "replace").decode("latin-1")

    pdf = FPDF()
    pdf.add_page()
    pdf.set_font("Times", "B", 14)
    pdf.cell(0, 8, safe(title), align="C", new_x="LMARGIN", new_y="NEXT")
    pdf.set_font("Times", "", 10)
    pdf.cell(0, 6, f"Dicetak: {datetime.now().strftime('%d-%m-%Y %H:%M WIB')}", align="C", new_x="LMARGIN", new_y="NEXT")
    pdf.ln(4)
    pdf.line(pdf.l_margin, pdf.get_y(), pdf.w - pdf.r_margin, pdf.get_y())
    pdf.ln(6)
    for k, v in items:
        pdf.set_font("Times", "B", 10)
        pdf.cell(55, 7, safe(k), border=1)
        pdf.set_font("Times", "", 10)
        pdf.cell(0, 7, safe(v), border=1, new_x="LMARGIN", new_y="NEXT")
    pdf.ln(10)
    pdf.set_font("Times", "I", 10)
    pdf.cell(0, 6, safe(footer), align="C", new_x="LMARGIN", new_y="NEXT")
    buf = io.BytesIO(bytes(pdf.output()))
    return StreamingResponse(
        buf,
        media_type="application/pdf",
        headers={"Content-Disposition": f"inline; filename={filename}"},
    )


@api.post("/zakat/initiate")
def initiate_zakat(
    payload: dict,
    current_user: dict = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    raw_ztype = payload.get("type")
    if raw_ztype is not None and str(raw_ztype).strip().lower() not in ("fitrah", "maal"):
        raise HTTPException(status_code=422, detail="Jenis zakat harus 'fitrah' atau 'maal'.")
    ztype = str(raw_ztype or "fitrah").strip().lower()
    fitrah_type = str(payload.get("fitrah_type") or "cash").lower() if ztype == "fitrah" else None
    if fitrah_type and fitrah_type not in ("cash", "rice"):
        fitrah_type = "cash"
    souls = max(1, int(payload.get("number_of_souls") or 1))
    maal_cat = str(payload.get("maal_category") or "tabungan_kas").lower() if ztype == "maal" else None
    if maal_cat and maal_cat not in ("emas_perak", "tabungan_kas", "perdagangan", "profesi", "pertanian"):
        maal_cat = "tabungan_kas"
    pmethod = str(payload.get("payment_method") or "midtrans").lower()
    if pmethod not in ("midtrans", "manual_cash", "manual_rice"):
        pmethod = "midtrans"
    notes = str(payload.get("notes") or "").strip() or None

    period_id = payload.get("zakat_period_id")
    period = None
    if period_id:
        period = db.execute(text("SELECT * FROM PeriodeZakat WHERE id = :id"), {"id": int(period_id)}).mappings().first()
    if not period:
        period = db.execute(text("SELECT * FROM PeriodeZakat WHERE is_active = 1 ORDER BY id DESC LIMIT 1")).mappings().first()
    zakat_period_id = int(period["id"]) if period else None

    try:
        total_amount = float(payload.get("total_amount") or 0)
    except (TypeError, ValueError):
        total_amount = 0.0
    if total_amount < 0:
        raise HTTPException(status_code=422, detail="Nominal zakat tidak boleh negatif.")
    try:
        total_rice = float(payload.get("total_rice_kg") or 0)
    except (TypeError, ValueError):
        total_rice = 0.0
    if total_rice < 0:
        raise HTTPException(status_code=422, detail="Jumlah beras zakat tidak boleh negatif.")

    if ztype == "fitrah":
        default_cash = float(period["fitrah_cash"]) if period and period.get("fitrah_cash") else 45000.0
        default_rice = float(period["fitrah_rice_kg"]) if period and period.get("fitrah_rice_kg") else 2.5
        if fitrah_type == "rice":
            total_rice = total_rice if total_rice > 0 else round(default_rice * souls, 2)
            total_amount = 0.0
            pmethod = "manual_rice"
        else:
            total_amount = total_amount if total_amount > 0 else round(default_cash * souls, 0)
            total_rice = 0.0
    else:
        if total_amount < 1000:
            raise HTTPException(status_code=422, detail="Nominal zakat maal minimal Rp 1.000.")

    order_id = f"ZKT-{datetime.now().strftime('%Y%m%d%H%M%S')}-{uuid.uuid4().hex[:6].upper()}"
    now = datetime.utcnow()
    snap_token = None
    redirect_url = None
    pstatus = "pending"

    if pmethod == "midtrans" and total_amount >= 1000:
        finish_url = f"http://localhost:8088/index.php?page=payment_finish&kind=zakat&order_id={order_id}"
        label = f"Zakat {'Fitrah' if ztype == 'fitrah' else 'Maal'}"
        snap = _create_midtrans_snap(order_id, total_amount, label, current_user, finish_url)
        if snap.get("ok"):
            snap_token = snap.get("snap_token")
            redirect_url = snap.get("redirect_url")

    db.execute(
        text(
            "INSERT INTO TransaksiZakat "
            "(order_id, user_id, zakat_period_id, payer_name, payer_phone, payer_email, type, fitrah_type, "
            "number_of_souls, maal_category, wealth_amount, nisab_amount, total_amount, total_rice_kg, "
            "payment_method, payment_status, snap_token, notes, created_at, updated_at) "
            "VALUES (:oid, :uid, :pid, :pname, :pphone, :pemail, :ztype, :ftype, "
            ":souls, :mcat, :wealth, :nisab, :amt, :rice, "
            ":pmethod, :pstatus, :stoken, :notes, :now, :now)"
        ),
        {
            "oid": order_id,
            "uid": current_user["id"],
            "pid": zakat_period_id,
            "pname": current_user.get("name") or "Muzakki",
            "pphone": current_user.get("phone"),
            "pemail": current_user.get("email"),
            "ztype": ztype,
            "ftype": fitrah_type,
            "souls": souls,
            "mcat": maal_cat,
            "wealth": float(payload.get("wealth_amount") or 0) if ztype == "maal" else None,
            "nisab": float(payload.get("nisab_amount") or 0) if ztype == "maal" else None,
            "amt": total_amount,
            "rice": total_rice,
            "pmethod": pmethod,
            "pstatus": pstatus,
            "stoken": snap_token,
            "notes": notes,
            "now": now,
        },
    )
    db.commit()
    return ok(
        {
            "order_id": order_id,
            "snap_token": snap_token,
            "redirect_url": redirect_url,
            "invoice_url": f"/api/zakat/{order_id}/invoice",
        },
        message="Silakan lanjutkan pembayaran zakat melalui Midtrans." if redirect_url else "Transaksi zakat berhasil dicatat.",
        status_code=201,
    )


@api.post("/zakat/{order_id}/sync-status")
def sync_zakat_status(order_id: str, current_user: dict = Depends(get_current_user), db: Session = Depends(get_db)):
    row = db.execute(text("SELECT * FROM TransaksiZakat WHERE order_id = :oid LIMIT 1"), {"oid": order_id}).mappings().first()
    if not row:
        raise HTTPException(status_code=404, detail="Transaksi zakat tidak ditemukan.")
    if row["user_id"] != current_user["id"] and current_user.get("role") != "super_admin":
        raise HTTPException(status_code=403, detail="Akses ditolak.")
    st, tx_id = _fetch_midtrans_tx(order_id)
    new_status = st or row["payment_status"]
    db.execute(
        text(
            "UPDATE TransaksiZakat SET payment_status = :st, midtrans_transaction_id = COALESCE(:tid, midtrans_transaction_id), "
            "paid_at = CASE WHEN :st = 'paid' THEN COALESCE(paid_at, :now) ELSE paid_at END, updated_at = :now WHERE id = :id"
        ),
        {"st": new_status, "tid": tx_id, "now": datetime.utcnow(), "id": row["id"]},
    )
    db.commit()
    return ok({"order_id": order_id, "payment_status": new_status}, message="Status zakat diperbarui.")


@api.post("/zakat/{order_id}/cancel")
def cancel_zakat(order_id: str, current_user: dict = Depends(get_current_user), db: Session = Depends(get_db)):
    row = db.execute(text("SELECT * FROM TransaksiZakat WHERE order_id = :oid LIMIT 1"), {"oid": order_id}).mappings().first()
    if not row:
        raise HTTPException(status_code=404, detail="Transaksi zakat tidak ditemukan.")
    if row["user_id"] != current_user["id"] and current_user.get("role") != "super_admin":
        raise HTTPException(status_code=403, detail="Akses ditolak.")
    if str(row["payment_status"]).lower() in ("paid", "success"):
        raise HTTPException(status_code=400, detail="Transaksi zakat yang sudah dibayar tidak dapat dibatalkan.")
    db.execute(
        text("UPDATE TransaksiZakat SET payment_status = 'cancelled', updated_at = :now WHERE id = :id"),
        {"now": datetime.utcnow(), "id": row["id"]},
    )
    db.commit()
    return ok({"order_id": order_id, "payment_status": "cancelled"}, message="Transaksi zakat berhasil dibatalkan.")


@api.get("/zakat/{order_id}/invoice")
def zakat_invoice_pdf(order_id: str, db: Session = Depends(get_db)):
    row = db.execute(text("SELECT * FROM TransaksiZakat WHERE order_id = :oid LIMIT 1"), {"oid": order_id}).mappings().first()
    if not row:
        raise HTTPException(status_code=404, detail="Invoice zakat tidak ditemukan.")
    souls = max(1, int(row["number_of_souls"] or 1))
    total_amt = float(row["total_amount"] or 0)
    rice_kg = float(row["total_rice_kg"] or 0)
    ztype = str(row["type"] or "fitrah").upper()
    if ztype == "FITRAH" and rice_kg > 0 and total_amt == 0:
        qty_uom = f"{rice_kg:.1f} Kg"
        unit_price = 0.0
        desc = f"ZAKAT FITRAH BERAS ({souls} JIWA)"
        extra_rem = f"Setoran Beras {rice_kg:.1f} Kg ({souls} Jiwa)"
    else:
        qty_uom = f"{souls} Jiwa" if ztype == "FITRAH" else "1 Pkt"
        unit_price = (total_amt / souls) if (ztype == "FITRAH" and souls > 0) else total_amt
        desc = f"PEMBAYARAN ZAKAT {ztype}"
        extra_rem = str(row["notes"] or "")
    return _build_commercial_invoice_pdf(
        order_id=str(row["order_id"]),
        inv_date_raw=row["paid_at"] or row["created_at"],
        payment_term=str(row["payment_method"] or "Midtrans"),
        payment_status=str(row["payment_status"] or "pending"),
        customer_name=row["payer_name"] or "Muzakki",
        customer_phone=row["payer_phone"] or "-",
        customer_email=row["payer_email"] or "-",
        line_items=[
            {
                "description": desc,
                "qty_uom": qty_uom,
                "unit_price": unit_price,
                "gross": total_amt,
                "disc_pct": "0%",
                "disc_amt": 0,
            }
        ],
        remark=extra_rem,
        filename=f"Invoice_{order_id}.pdf",
    )


@api.post("/qurban/register")
def register_qurban(
    payload: dict,
    current_user: dict = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    pkg_id = int(payload.get("qurban_package_id") or 0)
    pkg = db.execute(text("SELECT * FROM PaketQurban WHERE id = :id LIMIT 1"), {"id": pkg_id}).mappings().first()
    if not pkg:
        raise HTTPException(status_code=404, detail="Paket qurban tidak ditemukan.")
    shares = max(1, int(payload.get("shares_count") or 1))
    max_shares = max(1, int(pkg.get("max_shares") or 1))
    if shares > max_shares:
        raise HTTPException(status_code=422, detail=f"Maksimal {max_shares} bagian per pendaftaran untuk paket ini.")

    unit_price = float(pkg.get("price") or 0)
    total_amount = unit_price * shares
    pmethod = str(payload.get("payment_method") or "midtrans").lower()
    if pmethod not in ("midtrans", "manual_cash"):
        pmethod = "midtrans"
    participant_name = str(payload.get("participant_name") or current_user.get("name") or "").strip()
    phone = str(payload.get("phone") or current_user.get("phone") or "081234567890").strip()
    address = str(payload.get("address") or current_user.get("address") or "").strip() or None
    notes = str(payload.get("notes") or "").strip() or None
    if not participant_name:
        raise HTTPException(status_code=422, detail="Nama shohibul qurban wajib diisi.")

    order_id = f"QRB-{datetime.now().strftime('%Y%m%d%H%M%S')}-{uuid.uuid4().hex[:6].upper()}"
    snap_token = None
    redirect_url = None
    if pmethod == "midtrans" and total_amount >= 1000:
        finish_url = f"http://localhost:8088/index.php?page=payment_finish&kind=qurban&order_id={order_id}"
        snap = _create_midtrans_snap(order_id, total_amount, f"Qurban: {pkg['name']}", current_user, finish_url)
        if snap.get("ok"):
            snap_token = snap.get("snap_token")
            redirect_url = snap.get("redirect_url")

    now = datetime.utcnow()
    db.execute(
        text(
            "INSERT INTO PesertaQurbanKomprehensif "
            "(order_id, user_id, qurban_period_id, qurban_package_id, participant_name, phone, address, "
            "shares_count, unit_price_snapshot, total_amount, payment_method, payment_status, snap_token, notes, created_at, updated_at) "
            "VALUES (:oid, :uid, :pid, :pkg, :name, :phone, :addr, :shares, :uprice, :total, :pmethod, 'pending', :stoken, :notes, :now, :now)"
        ),
        {
            "oid": order_id,
            "uid": current_user["id"],
            "pid": pkg["qurban_period_id"],
            "pkg": pkg_id,
            "name": participant_name,
            "phone": phone,
            "addr": address,
            "shares": shares,
            "uprice": unit_price,
            "total": total_amount,
            "pmethod": pmethod,
            "stoken": snap_token,
            "notes": notes,
            "now": now,
        },
    )
    db.commit()
    return ok(
        {
            "order_id": order_id,
            "snap_token": snap_token,
            "redirect_url": redirect_url,
            "invoice_url": f"/api/qurban/{order_id}/invoice",
        },
        message="Silakan lanjutkan pembayaran qurban melalui Midtrans." if redirect_url else "Pendaftaran qurban berhasil dibuat.",
        status_code=201,
    )


@api.post("/qurban/{order_id}/sync-status")
def sync_qurban_status(order_id: str, current_user: dict = Depends(get_current_user), db: Session = Depends(get_db)):
    row = db.execute(text("SELECT * FROM PesertaQurbanKomprehensif WHERE order_id = :oid LIMIT 1"), {"oid": order_id}).mappings().first()
    if not row:
        raise HTTPException(status_code=404, detail="Pendaftaran qurban tidak ditemukan.")
    if row["user_id"] != current_user["id"] and current_user.get("role") != "super_admin":
        raise HTTPException(status_code=403, detail="Akses ditolak.")
    st, tx_id = _fetch_midtrans_tx(order_id)
    new_status = st or row["payment_status"]
    db.execute(
        text(
            "UPDATE PesertaQurbanKomprehensif SET payment_status = :st, midtrans_transaction_id = COALESCE(:tid, midtrans_transaction_id), "
            "paid_at = CASE WHEN :st = 'paid' THEN COALESCE(paid_at, :now) ELSE paid_at END, updated_at = :now WHERE id = :id"
        ),
        {"st": new_status, "tid": tx_id, "now": datetime.utcnow(), "id": row["id"]},
    )
    db.commit()
    return ok({"order_id": order_id, "payment_status": new_status}, message="Status qurban diperbarui.")


@api.post("/qurban/{order_id}/cancel")
def cancel_qurban(order_id: str, current_user: dict = Depends(get_current_user), db: Session = Depends(get_db)):
    row = db.execute(text("SELECT * FROM PesertaQurbanKomprehensif WHERE order_id = :oid LIMIT 1"), {"oid": order_id}).mappings().first()
    if not row:
        raise HTTPException(status_code=404, detail="Pendaftaran qurban tidak ditemukan.")
    if row["user_id"] != current_user["id"] and current_user.get("role") != "super_admin":
        raise HTTPException(status_code=403, detail="Akses ditolak.")
    if str(row["payment_status"]).lower() in ("paid", "success"):
        raise HTTPException(status_code=400, detail="Pendaftaran qurban yang sudah dibayar tidak dapat dibatalkan.")
    db.execute(
        text("UPDATE PesertaQurbanKomprehensif SET payment_status = 'cancelled', updated_at = :now WHERE id = :id"),
        {"now": datetime.utcnow(), "id": row["id"]},
    )
    db.commit()
    return ok({"order_id": order_id, "payment_status": "cancelled"}, message="Pendaftaran qurban berhasil dibatalkan.")


@api.get("/qurban/{order_id}/invoice")
def qurban_invoice_pdf(order_id: str, db: Session = Depends(get_db)):
    row = db.execute(
        text(
            "SELECT ps.*, pk.name AS package_name, u.email AS user_email FROM PesertaQurbanKomprehensif ps "
            "LEFT JOIN PaketQurban pk ON pk.id = ps.qurban_package_id "
            "LEFT JOIN Pengguna u ON u.id = ps.user_id "
            "WHERE ps.order_id = :oid LIMIT 1"
        ),
        {"oid": order_id},
    ).mappings().first()
    if not row:
        raise HTTPException(status_code=404, detail="Invoice qurban tidak ditemukan.")
    shares = max(1, int(row["shares_count"] or 1))
    total_amt = float(row["total_amount"] or 0)
    unit_price = float(row["unit_price_snapshot"] or (total_amt / shares))
    return _build_commercial_invoice_pdf(
        order_id=str(row["order_id"]),
        inv_date_raw=row["paid_at"] or row["created_at"],
        payment_term=str(row["payment_method"] or "Midtrans"),
        payment_status=str(row["payment_status"] or "pending"),
        customer_name=row["participant_name"] or "Shohibul Qurban",
        customer_phone=row["phone"] or "-",
        customer_email=row["user_email"] or "-",
        line_items=[
            {
                "description": f"QURBAN - {(row['package_name'] or 'Paket Qurban').upper()}",
                "qty_uom": f"{shares} Bagian",
                "unit_price": unit_price,
                "gross": total_amt,
                "disc_pct": "0%",
                "disc_amt": 0,
            }
        ],
        remark=str(row["notes"] or ""),
        filename=f"Invoice_{order_id}.pdf",
    )


@api.post("/social-programs/{program_id}/apply")
def apply_social_program(
    program_id: int,
    body: SocialApplyRequest,
    current_user: dict = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    prog = db.execute(text("SELECT id, title, status FROM ProgramSosial WHERE id = :id LIMIT 1"), {"id": program_id}).mappings().first()
    if not prog:
        raise HTTPException(status_code=404, detail="Program sosial tidak ditemukan.")
    if str(prog.get("status") or "").lower() in ("completed", "cancelled"):
        raise HTTPException(status_code=422, detail="Program sosial ini sudah selesai atau dibatalkan.")
    applicant = (body.applicant_name or "").strip()
    reason = (body.reason or "").strip()
    if not applicant or not reason:
        raise HTTPException(status_code=422, detail="Nama pemohon dan alasan pengajuan wajib diisi.")
    dup_app = db.execute(
        text(
            "SELECT id FROM PengajuanSosial "
            "WHERE program_id = :pid AND user_id = :uid AND status IN ('pending', 'approved') LIMIT 1"
        ),
        {"pid": program_id, "uid": current_user["id"]},
    ).first()
    if dup_app:
        raise HTTPException(status_code=422, detail="Anda sudah memiliki pengajuan aktif pada program sosial ini.")
    now = datetime.utcnow()
    res = db.execute(
        text(
            "INSERT INTO PengajuanSosial (program_id, user_id, applicant_name, phone, address, reason, requested_amount, status, created_at, updated_at) "
            "VALUES (:pid, :uid, :name, :phone, :addr, :reason, :amt, 'pending', :now, :now)"
        ),
        {
            "pid": program_id,
            "uid": current_user["id"],
            "name": applicant,
            "phone": (body.phone or "").strip() or None,
            "addr": (body.address or "").strip() or None,
            "reason": reason,
            "amt": max(0.0, float(body.requested_amount or 0)),
            "now": now,
        },
    )
    db.commit()
    return ok({"id": res.lastrowid}, message="Permohonan bantuan sosial berhasil dikirim.", status_code=201)


@api.get("/my-social-applications")
def my_social_applications(current_user: dict = Depends(get_current_user), db: Session = Depends(get_db)):
    rows = db.execute(
        text(
            "SELECT ps.*, pr.title AS program_name FROM PengajuanSosial ps "
            "LEFT JOIN ProgramSosial pr ON pr.id = ps.program_id "
            "WHERE ps.user_id = :uid ORDER BY ps.id DESC"
        ),
        {"uid": current_user["id"]},
    ).mappings().all()
    return ok([dict(r) for r in rows])


@api.get("/qurban/periods")
def qurban_periods(db: Session = Depends(get_db)):
    rows = db.execute(text("SELECT * FROM PeriodeQurbanKomprehensif ORDER BY id DESC")).mappings().all()
    return ok([dict(r) for r in rows])


@api.get("/qurban/packages")
def qurban_packages(include_completed: bool = Query(False), db: Session = Depends(get_db)):
    rows = db.execute(
        text(
            "SELECT pk.*, pr.registration_end, pr.is_active AS period_active, "
            "(SELECT COALESCE(SUM(ps.shares_count), 0) FROM PesertaQurbanKomprehensif ps "
            " WHERE ps.qurban_package_id = pk.id AND ps.payment_status != 'cancelled') AS registered_shares "
            "FROM PaketQurban pk "
            "LEFT JOIN PeriodeQurbanKomprehensif pr ON pr.id = pk.qurban_period_id "
            "ORDER BY pk.id DESC"
        )
    ).mappings().all()
    items = []
    for r in rows:
        d = dict(r)
        taken_shares = int(d.get("registered_shares") or 0)
        quota = int(d.get("quota") or 0)
        d["taken_shares"] = taken_shares
        d["remaining_quota"] = max(0, quota - taken_shares)
        d["shares_remaining"] = max(0, quota - taken_shares)
        quota_full = taken_shares >= quota
        is_done = (d.get("is_available") == 0) or (d.get("period_active") == 0) or quota_full
        d["is_completed"] = bool(is_done)
        if not include_completed and is_done:
            continue
        items.append(d)
    return ok(items)


def require_admin(current_user: dict = Depends(get_current_user)):
    _require_roles(current_user, ("super_admin",))
    return current_user


@api.post("/admin/qurban-packages")
def admin_create_qurban_package(payload: dict, user: dict = Depends(require_admin), db: Session = Depends(get_db)):
    period = db.execute(text("SELECT id FROM PeriodeQurbanKomprehensif ORDER BY id DESC LIMIT 1")).scalar()
    if not period:
        db.execute(
            text(
                "INSERT INTO PeriodeQurbanKomprehensif (name, hijri_year, registration_start, registration_end, is_active, created_at, updated_at) "
                "VALUES ('Qurban 1447H', '1447H', CURDATE(), DATE_ADD(CURDATE(), INTERVAL 180 DAY), 1, NOW(), NOW())"
            )
        )
        db.commit()
        period = db.execute(text("SELECT id FROM PeriodeQurbanKomprehensif ORDER BY id DESC LIMIT 1")).scalar()
    db.execute(
        text(
            "INSERT INTO PaketQurban (qurban_period_id, name, animal_type, price, quota, max_shares, description, is_available) "
            "VALUES (:pid, :name, :atype, :price, :quota, :mshares, :desc, 1)"
        ),
        {
            "pid": period,
            "name": payload.get("name", ""),
            "atype": payload.get("animal_type", "kambing"),
            "price": float(payload.get("price") or 0),
            "quota": int(payload.get("quota") or 10),
            "mshares": int(payload.get("max_shares") or 1),
            "desc": payload.get("description", ""),
        },
    )
    db.commit()
    return ok(None, "Paket qurban berhasil dibuat.")


@api.put("/admin/qurban-packages/{pkg_id}")
def admin_update_qurban_package(pkg_id: int, payload: dict, user: dict = Depends(require_admin), db: Session = Depends(get_db)):
    db.execute(
        text(
            "UPDATE PaketQurban SET name=:name, animal_type=:atype, price=:price, quota=:quota, "
            "max_shares=:mshares, description=:desc WHERE id=:id"
        ),
        {
            "id": pkg_id,
            "name": payload.get("name", ""),
            "atype": payload.get("animal_type", "kambing"),
            "price": float(payload.get("price") or 0),
            "quota": int(payload.get("quota") or 10),
            "mshares": int(payload.get("max_shares") or 1),
            "desc": payload.get("description", ""),
        },
    )
    db.commit()
    return ok(None, "Paket qurban berhasil diperbarui.")


@api.delete("/admin/qurban-packages/{pkg_id}")
def admin_delete_qurban_package(pkg_id: int, user: dict = Depends(require_admin), db: Session = Depends(get_db)):
    db.execute(text("DELETE FROM PesertaQurbanKomprehensif WHERE qurban_package_id=:id"), {"id": pkg_id})
    db.execute(text("DELETE FROM PaketQurban WHERE id=:id"), {"id": pkg_id})
    db.commit()
    return ok(None, "Paket qurban berhasil dihapus.")


@api.get("/qurban/animals")
def qurban_animals(db: Session = Depends(get_db)):
    rows = db.execute(
        text(
            "SELECT h.*, pk.name AS package_name, COALESCE(pk.max_shares, CASE WHEN h.animal_type='sapi' THEN 7 ELSE 1 END) AS max_shares, "
            "(SELECT COALESCE(SUM(ps.shares_count), 0) FROM PesertaQurbanKomprehensif ps WHERE ps.animal_id = h.id AND ps.payment_status != 'cancelled') AS assigned_shares, "
            "(SELECT COALESCE(SUM(dq.weight_kg), 0) FROM DistribusiQurbanKomprehensif dq WHERE dq.animal_id = h.id) AS distributed_kg "
            "FROM HewanQurban h "
            "LEFT JOIN PaketQurban pk ON pk.id = h.package_id "
            "ORDER BY h.id DESC"
        )
    ).mappings().all()
    items = []
    for r in rows:
        d = dict(r)
        w = float(d.get("weight_kg") or 0)
        dist = float(d.get("distributed_kg") or 0)
        d["distributed_kg"] = dist
        d["remaining_kg"] = round(max(0.0, w - dist), 2)
        items.append(d)
    return ok(items)


@api.post("/admin/qurban-animals")
def admin_create_qurban_animal(payload: dict, user: dict = Depends(require_admin), db: Session = Depends(get_db)):
    period = db.execute(text("SELECT id FROM PeriodeQurbanKomprehensif ORDER BY id DESC LIMIT 1")).scalar()
    if not period:
        db.execute(
            text(
                "INSERT INTO PeriodeQurbanKomprehensif (name, hijri_year, registration_start, registration_end, is_active, created_at, updated_at) "
                "VALUES ('Qurban 1447H', '1447H', CURDATE(), DATE_ADD(CURDATE(), INTERVAL 180 DAY), 1, NOW(), NOW())"
            )
        )
        db.commit()
        period = db.execute(text("SELECT id FROM PeriodeQurbanKomprehensif ORDER BY id DESC LIMIT 1")).scalar()
    pkg_id = int(payload["package_id"]) if payload.get("package_id") else None
    db.execute(
        text(
            "INSERT INTO HewanQurban (qurban_period_id, package_id, animal_type, tag_number, weight_kg, health_status, status, notes) "
            "VALUES (:pid, :pkg, :atype, :tag, :weight, :health, :status, :notes)"
        ),
        {
            "pid": period,
            "pkg": pkg_id,
            "atype": payload.get("animal_type", "kambing"),
            "tag": payload.get("tag_number", ""),
            "weight": float(payload.get("weight_kg") or 0),
            "health": payload.get("health_status", "sehat"),
            "status": payload.get("status", "tersedia"),
            "notes": payload.get("notes", ""),
        },
    )
    db.commit()
    return ok(None, "Hewan qurban berhasil ditambahkan.")


@api.put("/admin/qurban-animals/{animal_id}")
def admin_update_qurban_animal(animal_id: int, payload: dict, user: dict = Depends(require_admin), db: Session = Depends(get_db)):
    pkg_id = int(payload["package_id"]) if payload.get("package_id") else None
    db.execute(
        text(
            "UPDATE HewanQurban SET package_id=:pkg, animal_type=:atype, tag_number=:tag, weight_kg=:weight, "
            "health_status=:health, status=:status, notes=:notes WHERE id=:id"
        ),
        {
            "id": animal_id,
            "pkg": pkg_id,
            "atype": payload.get("animal_type", "kambing"),
            "tag": payload.get("tag_number", ""),
            "weight": float(payload.get("weight_kg") or 0),
            "health": payload.get("health_status", "sehat"),
            "status": payload.get("status", "tersedia"),
            "notes": payload.get("notes", ""),
        },
    )
    db.commit()
    return ok(None, "Hewan qurban berhasil diperbarui.")


@api.delete("/admin/qurban-animals/{animal_id}")
def admin_delete_qurban_animal(animal_id: int, user: dict = Depends(require_admin), db: Session = Depends(get_db)):
    db.execute(text("DELETE FROM HewanQurban WHERE id=:id"), {"id": animal_id})
    db.commit()
    return ok(None, "Hewan qurban berhasil dihapus.")


@api.get("/qurban/distributions")
def qurban_distributions(db: Session = Depends(get_db)):
    rows = db.execute(
        text(
            "SELECT dq.*, COALESCE(dq.animal_id, ps.qurban_animal_id) AS animal_id, "
            "h.tag_number AS animal_tag_number, h.animal_type AS animal_type, "
            "h.weight_kg AS animal_weight_kg, h.status AS animal_status "
            "FROM DistribusiQurbanKomprehensif dq "
            "LEFT JOIN PenyembelihanQurban ps ON ps.id = dq.qurban_slaughter_id "
            "LEFT JOIN HewanQurban h ON h.id = COALESCE(dq.animal_id, ps.qurban_animal_id) "
            "ORDER BY dq.id DESC"
        )
    ).mappings().all()
    items = []
    for r in rows:
        d = dict(r)
        aid = d.get("animal_id")
        if aid:
            parts = db.execute(
                text(
                    "SELECT id, participant_name, shares_count, payment_status "
                    "FROM PesertaQurbanKomprehensif WHERE animal_id=:aid AND payment_status != 'cancelled'"
                ),
                {"aid": aid},
            ).mappings().all()
            d["participants"] = [dict(p) for p in parts]
        else:
            d["participants"] = []
        items.append(d)
    return ok(items)


@api.put("/admin/qurban-participants/{part_id}/assign-animal")
@api.post("/admin/qurban-participants/{part_id}/assign-animal")
def admin_assign_qurban_animal(part_id: int, payload: dict, user: dict = Depends(require_admin), db: Session = Depends(get_db)):
    part = db.execute(
        text(
            "SELECT ps.id, ps.qurban_package_id, pk.animal_type AS pkg_animal_type, pk.name AS pkg_name "
            "FROM PesertaQurbanKomprehensif ps "
            "LEFT JOIN PaketQurban pk ON pk.id = ps.qurban_package_id "
            "WHERE ps.id = :id LIMIT 1"
        ),
        {"id": part_id},
    ).mappings().first()
    if not part:
        raise HTTPException(status_code=404, detail="Peserta qurban tidak ditemukan.")
    aid = int(payload["animal_id"]) if payload.get("animal_id") else None
    if aid is not None:
        animal = db.execute(
            text("SELECT id, package_id, animal_type, tag_number FROM HewanQurban WHERE id = :id LIMIT 1"),
            {"id": aid},
        ).mappings().first()
        if not animal:
            raise HTTPException(status_code=404, detail="Hewan qurban tidak ditemukan.")
        pkg_id = part.get("qurban_package_id")
        an_pkg_id = animal.get("package_id")
        if an_pkg_id is not None and pkg_id is not None and int(an_pkg_id) != int(pkg_id):
            raise HTTPException(
                status_code=422,
                detail=f"Hewan {animal.get('tag_number') or aid} tidak sesuai dengan paket {part.get('pkg_name') or pkg_id}.",
            )
        p_type = str(part.get("pkg_animal_type") or "").lower()
        a_type = str(animal.get("animal_type") or "").lower()
        if p_type and a_type and p_type != a_type:
            raise HTTPException(
                status_code=422,
                detail=f"Jenis hewan ({a_type}) tidak cocok dengan jenis paket ({p_type}).",
            )
    db.execute(text("UPDATE PesertaQurbanKomprehensif SET animal_id=:aid WHERE id=:id"), {"aid": aid, "id": part_id})
    db.commit()
    return ok(None, "Hewan qurban peserta berhasil ditetapkan.")


def _validate_qurban_meat_quota(db: Session, animal_id: Optional[int], weight_kg: float, exclude_dist_id: Optional[int] = None) -> None:
    if weight_kg <= 0:
        raise HTTPException(status_code=422, detail="Berat daging distribusi harus lebih dari 0 kg.")
    if animal_id is None:
        return
    animal = db.execute(
        text("SELECT id, tag_number, weight_kg FROM HewanQurban WHERE id = :id LIMIT 1"),
        {"id": animal_id},
    ).mappings().first()
    if not animal:
        raise HTTPException(status_code=404, detail="Hewan qurban tidak ditemukan.")
    total_w = float(animal.get("weight_kg") or 0)
    if exclude_dist_id:
        used_w = float(
            db.execute(
                text("SELECT COALESCE(SUM(weight_kg), 0) FROM DistribusiQurbanKomprehensif WHERE animal_id = :aid AND id != :did"),
                {"aid": animal_id, "did": exclude_dist_id},
            ).scalar()
            or 0
        )
    else:
        used_w = float(
            db.execute(
                text("SELECT COALESCE(SUM(weight_kg), 0) FROM DistribusiQurbanKomprehensif WHERE animal_id = :aid"),
                {"aid": animal_id},
            ).scalar()
            or 0
        )
    rem_w = round(max(0.0, total_w - used_w), 2)
    if total_w > 0 and weight_kg > rem_w + 0.001:
        raise HTTPException(
            status_code=422,
            detail=f"Berat distribusi ({weight_kg:.1f} kg) melebihi sisa daging hewan {animal.get('tag_number') or animal_id} ({rem_w:.1f} kg).",
        )


@api.post("/admin/qurban-distributions")
def admin_create_qurban_distribution(payload: dict, user: dict = Depends(require_admin), db: Session = Depends(get_db)):
    aid = int(payload["animal_id"]) if payload.get("animal_id") else None
    weight_kg = float(payload.get("weight_kg") or 0)
    _validate_qurban_meat_quota(db, aid, weight_kg)
    db.execute(
        text(
            "INSERT INTO DistribusiQurbanKomprehensif (animal_id, recipient_name, recipient_address, weight_kg, package_count, distributed_at, officer_name, notes) "
            "VALUES (:aid, :rname, :raddr, :weight, :pcnt, :dat, :officer, :notes)"
        ),
        {
            "aid": aid,
            "rname": payload.get("recipient_name", ""),
            "raddr": payload.get("recipient_address", ""),
            "weight": weight_kg,
            "pcnt": int(payload.get("package_count") or 1),
            "dat": payload.get("distributed_at") or None,
            "officer": payload.get("officer_name") or "Panitia Qurban Masjid BGC",
            "notes": payload.get("notes", ""),
        },
    )
    db.commit()
    return ok(None, "Distribusi daging qurban berhasil ditambahkan.")


@api.put("/admin/qurban-distributions/{dist_id}")
def admin_update_qurban_distribution(dist_id: int, payload: dict, user: dict = Depends(require_admin), db: Session = Depends(get_db)):
    aid = int(payload["animal_id"]) if payload.get("animal_id") else None
    weight_kg = float(payload.get("weight_kg") or 0)
    _validate_qurban_meat_quota(db, aid, weight_kg, exclude_dist_id=dist_id)
    db.execute(
        text(
            "UPDATE DistribusiQurbanKomprehensif SET animal_id=:aid, recipient_name=:rname, recipient_address=:raddr, "
            "weight_kg=:weight, package_count=:pcnt, distributed_at=:dat, officer_name=:officer, notes=:notes WHERE id=:id"
        ),
        {
            "id": dist_id,
            "aid": aid,
            "rname": payload.get("recipient_name", ""),
            "raddr": payload.get("recipient_address", ""),
            "weight": weight_kg,
            "pcnt": int(payload.get("package_count") or 1),
            "dat": payload.get("distributed_at") or None,
            "officer": payload.get("officer_name") or "Panitia Qurban Masjid BGC",
            "notes": payload.get("notes", ""),
        },
    )
    db.commit()
    return ok(None, "Distribusi daging qurban berhasil diperbarui.")


@api.delete("/admin/qurban-distributions/{dist_id}")
def admin_delete_qurban_distribution(dist_id: int, user: dict = Depends(require_admin), db: Session = Depends(get_db)):
    db.execute(text("DELETE FROM DistribusiQurbanKomprehensif WHERE id=:id"), {"id": dist_id})
    db.commit()
    return ok(None, "Distribusi daging qurban berhasil dihapus.")


def _ensure_qurban_animal_column(db: Session) -> None:
    try:
        col = db.execute(text("SHOW COLUMNS FROM PesertaQurbanKomprehensif LIKE 'animal_id'")).first()
        if not col:
            db.execute(text("ALTER TABLE PesertaQurbanKomprehensif ADD COLUMN animal_id BIGINT UNSIGNED NULL AFTER qurban_package_id"))
            db.commit()
    except Exception:
        try:
            db.rollback()
        except Exception:
            pass


@api.get("/qurban/participants")
def my_qurban_participants(current_user: dict = Depends(get_current_user), db: Session = Depends(get_db)):
    _ensure_qurban_animal_column(db)
    rows = db.execute(
        text(
            "SELECT ps.*,pk.name AS package_name,pk.animal_type,h.tag_number AS animal_tag_number,h.status AS animal_status,h.weight_kg AS animal_weight_kg "
            "FROM PesertaQurbanKomprehensif ps "
            "LEFT JOIN PaketQurban pk ON pk.id=ps.qurban_package_id "
            "LEFT JOIN HewanQurban h ON h.id=ps.animal_id "
            "WHERE ps.user_id=:uid ORDER BY ps.id DESC"
        ),
        {"uid": current_user["id"]},
    ).mappings().all()
    return ok([dict(r) for r in rows])


@api.get("/qurban/registrations")
@api.get("/admin/qurban-participants")
def admin_list_qurban_participants(current_user: dict = Depends(get_current_user), db: Session = Depends(get_db)):
    _require_roles(current_user, ("super_admin", "marbot"))
    _ensure_qurban_animal_column(db)
    rows = db.execute(
        text(
            "SELECT ps.*,pk.name AS package_name,pk.animal_type,u.name AS payer_name,u.email AS payer_email,h.tag_number AS animal_tag_number,h.status AS animal_status,h.weight_kg AS animal_weight_kg "
            "FROM PesertaQurbanKomprehensif ps "
            "LEFT JOIN PaketQurban pk ON pk.id=ps.qurban_package_id "
            "LEFT JOIN Pengguna u ON u.id=ps.user_id "
            "LEFT JOIN HewanQurban h ON h.id=ps.animal_id "
            "ORDER BY ps.id DESC"
        )
    ).mappings().all()
    return ok([dict(r) for r in rows])


@api.put("/admin/qurban-participants/{part_id}/status")
def admin_update_qurban_participant_status(
    part_id: int,
    status: Optional[str] = Query(None),
    payload: Optional[dict] = None,
    current_user: dict = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    _require_roles(current_user, ("super_admin",))
    st = str(status or (payload or {}).get("status") or "").strip().lower()
    if st == "success":
        st = "paid"
    if st not in ("pending", "paid", "failed", "expired", "cancelled"):
        raise HTTPException(status_code=422, detail="Status pendaftaran qurban tidak valid.")
    row = db.execute(text("SELECT id FROM PesertaQurbanKomprehensif WHERE id = :id"), {"id": part_id}).first()
    if not row:
        raise HTTPException(status_code=404, detail="Pendaftaran qurban tidak ditemukan.")
    now = datetime.utcnow()
    db.execute(
        text(
            "UPDATE PesertaQurbanKomprehensif SET payment_status = :st, "
            "paid_at = CASE WHEN :st = 'paid' THEN COALESCE(paid_at, :now) ELSE paid_at END, "
            "updated_at = :now WHERE id = :id"
        ),
        {"st": st, "now": now, "id": part_id},
    )
    db.commit()
    return ok({"id": part_id, "payment_status": st}, message="Status pendaftaran qurban berhasil diperbarui.")


@api.post("/admin/login")
def admin_login(body: LoginRequest, db: Session = Depends(get_db)):
    row = db.execute(
        text(
            "SELECT id, name, email, password, phone, address, avatar, role, is_active, banned_until "
            "FROM Pengguna WHERE email = :email AND deleted_at IS NULL LIMIT 1"
        ),
        {"email": body.email},
    ).mappings().first()

    if not row or not verify_password(body.password, row["password"]):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Email atau password salah.",
        )

    if row["role"] != "super_admin":
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Hanya admin yang dapat mengakses endpoint ini.",
        )

    if not row["is_active"]:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Akun Anda dinonaktifkan. Silakan hubungi pengurus masjid.",
        )
    if row["banned_until"] and row["banned_until"] > datetime.utcnow():
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail=f"Akun Anda diblokir sementara hingga {row['banned_until'].strftime('%Y-%m-%d %H:%M')}.",
        )

    user = {
        "id": row["id"],
        "name": row["name"],
        "email": row["email"],
        "phone": row["phone"],
        "address": row["address"],
        "avatar": row["avatar"],
        "role": row["role"],
        "is_active": bool(row["is_active"]),
    }
    token = create_access_token({"sub": str(row["id"]), "role": row["role"]})
    _log_activity(db, row["id"], row["name"], "login", "Pengguna", row["id"], f"{row['name']} masuk ke sistem.")
    return ok({"user": user, "token": token}, message="Login berhasil.")


@api.post("/admin/social-programs", dependencies=[Depends(_dep_super_admin)])
def admin_create_social_program(body: SocialProgramRequest, current_user: dict = Depends(get_current_user), db: Session = Depends(get_db)):
    _require_roles(current_user, ("super_admin",))
    allowed = ("planning", "pending", "active", "in_progress", "completed", "cancelled")
    status_value = body.status if body.status in allowed else "active"
    end_d = body.end_date.strip() if body.end_date and body.end_date.strip() else None
    now = datetime.utcnow()
    res = db.execute(text("INSERT INTO ProgramSosial (title, description, budget, status, end_date, is_published, admin_id, created_at, updated_at) VALUES (:title,:description,:budget,:status,:end_date,1,:uid,:now,:now)"), {"title":body.title,"description":body.description,"budget":body.budget,"status":status_value,"end_date":end_d,"uid":current_user["id"],"now":now})
    db.commit()
    return ok({"id":res.lastrowid}, message="Program bansos berhasil dibuat.", status_code=201)


@api.put("/admin/social-programs/{program_id}", dependencies=[Depends(_dep_super_admin)])
def admin_update_social_program(program_id: int, body: SocialProgramRequest, current_user: dict = Depends(get_current_user), db: Session = Depends(get_db)):
    _require_roles(current_user, ("super_admin",))
    allowed = ("planning", "pending", "active", "in_progress", "completed", "cancelled")
    status_value = body.status if body.status in allowed else "active"
    end_d = body.end_date.strip() if body.end_date and body.end_date.strip() else None
    db.execute(text("UPDATE ProgramSosial SET title=:title,description=:description,budget=:budget,status=:status,end_date=:end_date,updated_at=:now WHERE id=:id"), {"title":body.title,"description":body.description,"budget":body.budget,"status":status_value,"end_date":end_d,"now":datetime.utcnow(),"id":program_id})
    db.commit()
    return ok(message="Program bansos berhasil diperbarui.")


@api.delete("/admin/social-programs/{program_id}")
def admin_delete_social_program(program_id: int, current_user: dict = Depends(get_current_user), db: Session = Depends(get_db)):
    _require_roles(current_user, ("super_admin",))
    db.execute(text("DELETE FROM PengajuanSosial WHERE program_id=:id"), {"id":program_id})
    db.execute(text("DELETE FROM ProgramSosial WHERE id=:id"), {"id":program_id})
    db.commit()
    return ok(message="Program bansos berhasil dihapus.")


@api.get("/admin/social-applications")
def admin_list_social_applications(current_user: dict = Depends(get_current_user), db: Session = Depends(get_db)):
    _require_roles(current_user, ("super_admin",))
    rows = db.execute(text("SELECT ps.*, pr.title AS program_name FROM PengajuanSosial ps LEFT JOIN ProgramSosial pr ON pr.id=ps.program_id ORDER BY ps.id DESC")).mappings().all()
    return ok([dict(r) for r in rows])


@api.post("/admin/social-applications/{application_id}/review", dependencies=[Depends(_dep_super_admin)])
def admin_review_social_application(application_id: int, body: SocialReviewRequest, current_user: dict = Depends(get_current_user), db: Session = Depends(get_db)):
    _require_roles(current_user, ("super_admin",))
    raw_st = (body.status or "pending").strip().lower()
    if raw_st in ("completed", "selesai_disalurkan", "selesai disalurkan", "disalurkan", "done"):
        raw_st = "distributed"
    allowed = ("pending", "approved", "rejected", "distributed")
    if raw_st not in allowed:
        raise HTTPException(status_code=422, detail="Status pengajuan sosial tidak valid.")
    status_value = raw_st
    now = datetime.utcnow()
    app_row = db.execute(
        text(
            "SELECT ps.*, pr.title AS program_name FROM PengajuanSosial ps "
            "LEFT JOIN ProgramSosial pr ON pr.id = ps.program_id WHERE ps.id = :id"
        ),
        {"id": application_id},
    ).mappings().first()
    if not app_row:
        raise HTTPException(status_code=404, detail="Pengajuan bantuan sosial tidak ditemukan.")
    db.execute(
        text("UPDATE PengajuanSosial SET status=:status, notes=:notes, reviewed_by=:uid, reviewed_at=:now, updated_at=:now WHERE id=:id"),
        {"status": status_value, "notes": body.notes, "uid": current_user["id"], "now": now, "id": application_id},
    )
    ref_tag = f"BANSOS_APP_{application_id}"
    if status_value in ("approved", "distributed") and float(app_row.get("requested_amount") or 0) > 0:
        exists_tx = db.execute(text("SELECT id FROM Transaksi WHERE notes=:ref AND deleted_at IS NULL LIMIT 1"), {"ref": ref_tag}).scalar()
        if not exists_tx:
            cat_id = (
                db.execute(
                    text(
                        "SELECT id FROM KategoriTransaksi WHERE type='expense' "
                        "AND (LOWER(name) LIKE '%sosial%' OR LOWER(name) LIKE '%bansos%' OR LOWER(name) LIKE '%santunan%') "
                        "ORDER BY id ASC LIMIT 1"
                    )
                ).scalar()
                or db.execute(text("SELECT id FROM KategoriTransaksi WHERE type='expense' ORDER BY id ASC LIMIT 1")).scalar()
                or 1
            )
            desc = f"Penyaluran Bansos: {app_row.get('applicant_name') or 'Pemohon'} ({app_row.get('program_name') or 'Program Sosial'})"
            db.execute(
                text(
                    "INSERT INTO Transaksi (type, category_id, description, amount, transaction_date, status, admin_id, created_by, notes, created_at, updated_at) "
                    "VALUES ('expense', :cat, :desc, :amt, :tdate, 'verified', :uid, :uid, :ref, :now, :now)"
                ),
                {
                    "cat": cat_id,
                    "desc": desc,
                    "amt": float(app_row.get("requested_amount") or 0),
                    "tdate": datetime.now().strftime("%Y-%m-%d"),
                    "uid": current_user["id"],
                    "ref": ref_tag,
                    "now": now,
                },
            )
    elif status_value in ("rejected", "pending"):
        db.execute(text("UPDATE Transaksi SET deleted_at=:now, updated_at=:now WHERE notes=:ref AND deleted_at IS NULL"), {"now": now, "ref": ref_tag})
    db.commit()
    return ok(message="Status pengajuan sosial berhasil diperbarui.")


@api.delete("/admin/social-applications/{application_id}")
def admin_delete_social_application(application_id: int, current_user: dict = Depends(get_current_user), db: Session = Depends(get_db)):
    _require_roles(current_user, ("super_admin",))
    ref_tag = f"BANSOS_APP_{application_id}"
    db.execute(text("UPDATE Transaksi SET deleted_at=:now, updated_at=:now WHERE notes=:ref AND deleted_at IS NULL"), {"now": datetime.utcnow(), "ref": ref_tag})
    db.execute(text("DELETE FROM PengajuanSosial WHERE id=:id"), {"id":application_id})
    db.commit()
    return ok(message="Pengajuan sosial berhasil dihapus.")


@api.post("/admin/announcements", dependencies=[Depends(_dep_super_admin)])
def admin_create_announcement(body: AnnouncementAdminRequest, current_user: dict = Depends(get_current_user), db: Session = Depends(get_db)):
    _require_roles(current_user,("super_admin",)); now=datetime.utcnow(); pub=now if body.status=="published" else None
    exp = body.expires_at.strip() if body.expires_at and body.expires_at.strip() else None
    res=db.execute(text("INSERT INTO Pengumuman (title,content,status,is_pinned,expires_at,published_at,admin_id,created_at,updated_at) VALUES (:title,:content,:status,:pin,:exp,:pub,:uid,:now,:now)"),{"title":body.title,"content":body.content,"status":body.status if body.status in ("draft","published","completed","archived") else "published","pin":1 if body.is_pinned else 0,"exp":exp,"pub":pub,"uid":current_user["id"],"now":now}); db.commit()
    return ok({"id":res.lastrowid},message="Warta berhasil dibuat.",status_code=201)

@api.put("/admin/announcements/{announcement_id}", dependencies=[Depends(_dep_super_admin)])
def admin_update_announcement(announcement_id:int,body:AnnouncementAdminRequest,current_user:dict=Depends(get_current_user),db:Session=Depends(get_db)):
    _require_roles(current_user,("super_admin",)); now=datetime.utcnow()
    exp = body.expires_at.strip() if body.expires_at and body.expires_at.strip() else None
    db.execute(text("UPDATE Pengumuman SET title=:title,content=:content,status=:status,is_pinned=:pin,expires_at=:exp,published_at=CASE WHEN :status='published' THEN COALESCE(published_at,:now) ELSE NULL END,updated_at=:now WHERE id=:id"),{"title":body.title,"content":body.content,"status":body.status,"pin":1 if body.is_pinned else 0,"exp":exp,"now":now,"id":announcement_id}); db.commit(); return ok(message="Warta berhasil diperbarui.")

@api.delete("/admin/announcements/{announcement_id}")
def admin_delete_announcement(announcement_id:int,current_user:dict=Depends(get_current_user),db:Session=Depends(get_db)):
    _require_roles(current_user,("super_admin",)); db.execute(text("UPDATE Pengumuman SET deleted_at=:now,updated_at=:now WHERE id=:id"),{"now":datetime.utcnow(),"id":announcement_id}); db.commit(); return ok(message="Warta berhasil dihapus.")

@api.post("/admin/events", dependencies=[Depends(_dep_super_admin)])
def admin_create_event(body:EventAdminRequest,current_user:dict=Depends(get_current_user),db:Session=Depends(get_db)):
    _require_roles(current_user,("super_admin",)); now=datetime.utcnow()
    st = body.status if body.status in ("planned","ongoing","completed","cancelled") else "planned"
    res=db.execute(text("INSERT INTO Kegiatan (title,description,location,event_date,event_time,organizer,capacity,is_registration_open,status,admin_id,created_at,updated_at) VALUES (:title,:description,:location,:date,:time,:organizer,:capacity,:reg_open,:status,:uid,:now,:now)"),{"title":body.title,"description":body.description,"location":body.location,"date":body.event_date,"time":body.event_time,"organizer":body.organizer,"capacity":body.capacity,"reg_open":1 if body.is_registration_open else 0,"status":st,"uid":current_user["id"],"now":now}); db.commit(); return ok({"id":res.lastrowid},message="Kegiatan berhasil dibuat.",status_code=201)

@api.put("/admin/events/{event_id}", dependencies=[Depends(_dep_super_admin)])
def admin_update_event(event_id:int,body:EventAdminRequest,current_user:dict=Depends(get_current_user),db:Session=Depends(get_db)):
    _require_roles(current_user,("super_admin",))
    st = body.status if body.status in ("planned","ongoing","completed","cancelled") else "planned"
    db.execute(text("UPDATE Kegiatan SET title=:title,description=:description,location=:location,event_date=:date,event_time=:time,organizer=:organizer,capacity=:capacity,is_registration_open=:reg_open,status=:status,updated_at=:now WHERE id=:id"),{"title":body.title,"description":body.description,"location":body.location,"date":body.event_date,"time":body.event_time,"organizer":body.organizer,"capacity":body.capacity,"reg_open":1 if body.is_registration_open else 0,"status":st,"now":datetime.utcnow(),"id":event_id}); db.commit(); return ok(message="Kegiatan berhasil diperbarui.")


@api.put("/admin/event-registrations/{reg_id}/status")
def admin_update_event_registration_status(reg_id: int, payload: dict, current_user: dict = Depends(get_current_user), db: Session = Depends(get_db)):
    _require_roles(current_user, ("super_admin",))
    st = str(payload.get("status") or "registered").strip().lower()
    if st not in ("registered", "attended", "cancelled"):
        raise HTTPException(status_code=422, detail="Status pendaftar tidak valid.")
    try:
        db.execute(text("UPDATE PendaftaranKegiatan SET status=:st, updated_at=:now WHERE id=:id"), {"st": st, "now": datetime.utcnow(), "id": reg_id})
        db.commit()
    except Exception:
        db.rollback()
        db.execute(text("ALTER TABLE PendaftaranKegiatan MODIFY COLUMN status ENUM('registered','attended','cancelled') NOT NULL DEFAULT 'registered'"))
        db.execute(text("UPDATE PendaftaranKegiatan SET status=:st, updated_at=:now WHERE id=:id"), {"st": st, "now": datetime.utcnow(), "id": reg_id})
        db.commit()
    return ok(None, "Status kehadiran pendaftar diperbarui.")


@api.delete("/admin/event-registrations/{reg_id}")
def admin_delete_event_registration(reg_id: int, current_user: dict = Depends(get_current_user), db: Session = Depends(get_db)):
    _require_roles(current_user, ("super_admin",))
    db.execute(text("DELETE FROM PendaftaranKegiatan WHERE id=:id"), {"id": reg_id})
    db.commit()
    return ok(None, "Pendaftar berhasil dihapus dari kegiatan.")


@api.post("/admin/upload-before-after", dependencies=[Depends(_dep_super_admin)])
async def admin_upload_before_after(
    entity: str = Form(...),
    entity_id: int = Form(...),
    kind: str = Form("after"),
    file: UploadFile = File(...),
    current_user: dict = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    _require_roles(current_user, ("super_admin",))
    table_map = {
        "campaign": "KampanyeDonasi",
        "report": "LaporanFasilitas",
        "bansos": "ProgramSosial",
    }
    if entity.strip().lower() == "event":
        raise HTTPException(status_code=422, detail="Foto Before/After tidak digunakan pada modul Kegiatan.")
    tbl = table_map.get(entity.strip().lower())
    if not tbl:
        raise HTTPException(status_code=422, detail="Entity tidak valid.")
    if tbl == "LaporanFasilitas":
        col = "image_path" if kind.strip().lower() == "before" else "after_image_path"
    else:
        col = "before_image_path" if kind.strip().lower() == "before" else "after_image_path"
    ext = os.path.splitext(file.filename or "")[1].lower()
    if not ext:
        ct = (file.content_type or "").lower()
        ext = {"image/jpeg": ".jpg", "image/png": ".png", "image/webp": ".webp", "image/gif": ".gif"}.get(ct, ".jpg")
    if ext not in (".jpg", ".jpeg", ".png", ".webp", ".gif", ".jfif", ".bmp", ".heic", ".heif"):
        raise HTTPException(status_code=422, detail="Format gambar harus JPG, PNG, WEBP, atau GIF.")
    content = await file.read()
    if len(content) > 15 * 1024 * 1024:
        raise HTTPException(status_code=422, detail="Ukuran gambar maksimal 15 MB.")
    filename = f"{entity}_{entity_id}_{kind}_{uuid.uuid4().hex[:8]}{ext}"
    ba_dir = os.path.join(STORAGE_DIR, "before_after")
    os.makedirs(ba_dir, exist_ok=True)
    with open(os.path.join(ba_dir, filename), "wb") as f:
        f.write(content)
    url = f"/storage/before_after/{filename}"
    db.execute(text(f"UPDATE {tbl} SET {col} = :url, updated_at = :now WHERE id = :id"), {"url": url, "now": datetime.utcnow(), "id": entity_id})
    db.commit()
    return ok({"url": url}, f"Foto {kind.upper()} berhasil diunggah.")

@api.delete("/admin/events/{event_id}")
def admin_delete_event(event_id:int,current_user:dict=Depends(get_current_user),db:Session=Depends(get_db)):
    _require_roles(current_user,("super_admin",)); db.execute(text("UPDATE Kegiatan SET deleted_at=:now,updated_at=:now WHERE id=:id"),{"now":datetime.utcnow(),"id":event_id}); db.commit(); return ok(message="Kegiatan berhasil dihapus.")

@api.post("/admin/donation-campaigns", dependencies=[Depends(_dep_super_admin)])
def admin_create_campaign(body: CampaignAdminRequest, current_user: dict = Depends(get_current_user), db: Session = Depends(get_db)):
    _require_roles(current_user,("super_admin",)); now=datetime.utcnow()
    st = body.status if body.status in ("active","completed","cancelled") else "active"
    res=db.execute(text("INSERT INTO KampanyeDonasi (title,description,target_amount,collected_amount,start_date,end_date,status,admin_id,created_at,updated_at) VALUES (:title,:description,:target,0,:start,:end,:status,:uid,:now,:now)"),{"title":body.title,"description":body.description,"target":body.target_amount,"start":body.start_date,"end":body.end_date,"status":st,"uid":current_user["id"],"now":now}); db.commit(); return ok({"id":res.lastrowid},message="Kampanye berhasil dibuat.",status_code=201)

@api.put("/admin/donation-campaigns/{campaign_id}", dependencies=[Depends(_dep_super_admin)])
def admin_update_campaign(campaign_id:int,body:CampaignAdminRequest,current_user:dict=Depends(get_current_user),db:Session=Depends(get_db)):
    _require_roles(current_user,("super_admin",))
    st = body.status if body.status in ("active","completed","cancelled") else "active"
    db.execute(text("UPDATE KampanyeDonasi SET title=:title,description=:description,target_amount=:target,start_date=:start,end_date=:end,status=:status,updated_at=:now WHERE id=:id"),{"title":body.title,"description":body.description,"target":body.target_amount,"start":body.start_date,"end":body.end_date,"status":st,"now":datetime.utcnow(),"id":campaign_id}); db.commit(); return ok(message="Kampanye berhasil diperbarui.")

@api.delete("/admin/donation-campaigns/{campaign_id}")
def admin_delete_campaign(campaign_id:int,current_user:dict=Depends(get_current_user),db:Session=Depends(get_db)):
    _require_roles(current_user,("super_admin",))
    db.execute(text("DELETE FROM Donasi WHERE campaign_id=:id"),{"id":campaign_id})
    db.execute(text("UPDATE KampanyeDonasi SET deleted_at=:now,updated_at=:now WHERE id=:id"),{"now":datetime.utcnow(),"id":campaign_id}); db.commit(); return ok(message="Kampanye berhasil dihapus.")

@api.post("/admin/transactions", dependencies=[Depends(_dep_super_admin)])
def admin_create_transaction(body:TransactionAdminRequest,current_user:dict=Depends(get_current_user),db:Session=Depends(get_db)):
    _require_roles(current_user,("super_admin",)); now=datetime.utcnow(); res=db.execute(text("INSERT INTO Transaksi (type,category_id,description,amount,transaction_date,status,admin_id,created_by,notes,created_at,updated_at) VALUES (:type,:category,:description,:amount,:date,'verified',:uid,:uid,:notes,:now,:now)"),{"type":body.type,"category":body.category_id,"description":body.description,"amount":body.amount,"date":body.transaction_date,"uid":current_user["id"],"notes":body.notes,"now":now}); db.commit(); return ok({"id":res.lastrowid},message="Transaksi berhasil dicatat.",status_code=201)

@api.put("/admin/transactions/{transaction_id}", dependencies=[Depends(_dep_super_admin)])
def admin_update_transaction(transaction_id:int,body:TransactionAdminRequest,current_user:dict=Depends(get_current_user),db:Session=Depends(get_db)):
    _require_roles(current_user,("super_admin",))
    db.execute(text("UPDATE Transaksi SET type=:type,category_id=:category,description=:description,amount=:amount,transaction_date=:date,notes=:notes,updated_at=:now WHERE id=:id"),{"type":body.type,"category":body.category_id,"description":body.description,"amount":body.amount,"date":body.transaction_date,"notes":body.notes,"now":datetime.utcnow(),"id":transaction_id})
    db.commit()
    return ok(message="Transaksi berhasil diperbarui.")

@api.delete("/admin/transactions/{transaction_id}")
def admin_delete_transaction(transaction_id:int,current_user:dict=Depends(get_current_user),db:Session=Depends(get_db)):
    _require_roles(current_user,("super_admin",)); db.execute(text("UPDATE Transaksi SET deleted_at=:now,updated_at=:now WHERE id=:id"),{"now":datetime.utcnow(),"id":transaction_id}); db.commit(); return ok(message="Transaksi berhasil dihapus.")


@api.post("/admin/transaction-categories")
def admin_create_tx_category(payload: dict, current_user: dict = Depends(get_current_user), db: Session = Depends(get_db)):
    _require_roles(current_user, ("super_admin",))
    name = str(payload.get("name") or "").strip()
    ctype = str(payload.get("type") or "income").strip().lower()
    if not name or ctype not in ("income", "expense"):
        raise HTTPException(status_code=422, detail="Nama kategori dan tipe (income/expense) wajib diisi.")
    db.execute(text("INSERT INTO KategoriTransaksi (name, type) VALUES (:name, :type)"), {"name": name, "type": ctype})
    db.commit()
    return ok(None, "Kategori transaksi berhasil ditambahkan.")

def _resolve_task_assignee(db: Session, requested_id: Optional[int], fallback_uid: int) -> int:
    if requested_id and int(requested_id) > 0:
        exists = db.execute(text("SELECT id FROM Pengguna WHERE id = :id AND deleted_at IS NULL"), {"id": int(requested_id)}).scalar()
        if exists:
            return int(exists)
    marbot_id = db.execute(text("SELECT id FROM Pengguna WHERE role = 'marbot' AND is_active = 1 AND deleted_at IS NULL ORDER BY id ASC LIMIT 1")).scalar()
    return int(marbot_id or fallback_uid)

@api.post("/admin/tasks", dependencies=[Depends(_dep_super_admin)])
def admin_create_task(body:TaskAdminRequest,current_user:dict=Depends(get_current_user),db:Session=Depends(get_db)):
    _require_roles(current_user,("super_admin",)); now=datetime.utcnow()
    assigned = _resolve_task_assignee(db, body.assigned_to, int(current_user["id"]))
    res=db.execute(text("INSERT INTO TugasPemeliharaan (title,description,location,priority,status,assigned_to,assigned_by,due_date,created_at,updated_at) VALUES (:title,:description,:location,:priority,'pending',:assigned,:uid,:due,:now,:now)"),{"title":body.title,"description":body.description,"location":body.location,"priority":body.priority,"assigned":assigned,"uid":current_user["id"],"due":body.due_date,"now":now}); db.commit(); return ok({"id":res.lastrowid},message="Tugas berhasil dibuat.",status_code=201)

@api.put("/admin/tasks/{task_id}", dependencies=[Depends(_dep_super_admin)])
def admin_update_task(task_id:int,body:TaskAdminRequest,current_user:dict=Depends(get_current_user),db:Session=Depends(get_db)):
    _require_roles(current_user,("super_admin",))
    assigned = _resolve_task_assignee(db, body.assigned_to, int(current_user["id"]))
    db.execute(text("UPDATE TugasPemeliharaan SET title=:title,description=:description,location=:location,priority=:priority,assigned_to=:assigned,due_date=:due,updated_at=:now WHERE id=:id"),{"title":body.title,"description":body.description,"location":body.location,"priority":body.priority,"assigned":assigned,"due":body.due_date,"now":datetime.utcnow(),"id":task_id})
    db.commit()
    return ok(message="Tugas berhasil diperbarui.")

@api.delete("/admin/tasks/{task_id}")
def admin_delete_task(task_id:int,current_user:dict=Depends(get_current_user),db:Session=Depends(get_db)):
    _require_roles(current_user,("super_admin",)); db.execute(text("DELETE FROM TugasPemeliharaan WHERE id=:id"),{"id":task_id}); db.commit(); return ok(message="Tugas berhasil dihapus.")

@api.post("/admin/users/{user_id}/ban")
def admin_ban_user(user_id:int,body:UserBanAdminRequest,current_user:dict=Depends(get_current_user),db:Session=Depends(get_db)):
    _require_roles(current_user,("super_admin",))
    if user_id == current_user["id"] and body.days > 0:
        raise HTTPException(status_code=422, detail="Tidak dapat memblokir akun sendiri.")
    db.execute(text("UPDATE Pengguna SET banned_until=:until,updated_at=:now WHERE id=:id"),{"until":datetime.utcnow()+timedelta(days=max(0,body.days)) if body.days>0 else None,"now":datetime.utcnow(),"id":user_id}); db.commit(); return ok(message="Status pengguna berhasil diperbarui.")

def _purge_user_and_associated_data(db: Session, user_id: int) -> None:
    """Hapus seluruh data milik/terkait pengguna secara menyeluruh beserta akunnya."""
    # 1. Kampanye donasi & donasi milik user
    don_tx_ids = [
        int(r[0])
        for r in db.execute(
            text(
                "SELECT DISTINCT transaction_id FROM Donasi "
                "WHERE transaction_id IS NOT NULL AND (user_id = :uid OR campaign_id IN (SELECT id FROM KampanyeDonasi WHERE admin_id = :uid))"
            ),
            {"uid": user_id},
        ).fetchall()
    ]
    admin_camp_ids = [
        int(r[0])
        for r in db.execute(text("SELECT id FROM KampanyeDonasi WHERE admin_id = :uid"), {"uid": user_id}).fetchall()
    ]
    for cid in admin_camp_ids:
        db.execute(text("DELETE FROM Donasi WHERE campaign_id = :cid"), {"cid": cid})
    if admin_camp_ids:
        db.execute(text("DELETE FROM KampanyeDonasi WHERE admin_id = :uid"), {"uid": user_id})

    affected_camp_ids = [
        int(r[0])
        for r in db.execute(
            text("SELECT DISTINCT campaign_id FROM Donasi WHERE user_id = :uid AND campaign_id IS NOT NULL"),
            {"uid": user_id},
        ).fetchall()
    ]
    db.execute(text("DELETE FROM Donasi WHERE user_id = :uid"), {"uid": user_id})
    for tid in don_tx_ids:
        db.execute(text("DELETE FROM AuditTransaksi WHERE transaction_id = :tid"), {"tid": tid})
        db.execute(text("DELETE FROM Transaksi WHERE id = :tid"), {"tid": tid})
    for cid in affected_camp_ids:
        total_paid = (
            db.execute(
                text(
                    "SELECT COALESCE(SUM(amount), 0) FROM Donasi "
                    "WHERE campaign_id = :cid AND payment_status = 'success'"
                ),
                {"cid": cid},
            ).scalar()
            or 0
        )
        db.execute(
            text("UPDATE KampanyeDonasi SET collected_amount = :tot, updated_at = NOW() WHERE id = :cid"),
            {"tot": total_paid, "cid": cid},
        )

    # 2. Pengajuan bansos & program sosial (termasuk mutasi kas BANSOS_APP_*)
    social_app_ids = [
        int(r[0])
        for r in db.execute(
            text(
                "SELECT id FROM PengajuanSosial WHERE user_id = :uid "
                "OR program_id IN (SELECT id FROM ProgramSosial WHERE admin_id = :uid)"
            ),
            {"uid": user_id},
        ).fetchall()
    ]
    for app_id in social_app_ids:
        ref_note = f"BANSOS_APP_{app_id}"
        db.execute(
            text("DELETE FROM AuditTransaksi WHERE transaction_id IN (SELECT id FROM Transaksi WHERE notes = :ref)"),
            {"ref": ref_note},
        )
        db.execute(text("DELETE FROM Transaksi WHERE notes = :ref"), {"ref": ref_note})

    db.execute(text("DELETE FROM PengajuanSosial WHERE user_id = :uid"), {"uid": user_id})
    db.execute(
        text("DELETE FROM PengajuanSosial WHERE program_id IN (SELECT id FROM ProgramSosial WHERE admin_id = :uid)"),
        {"uid": user_id},
    )
    db.execute(
        text("DELETE FROM DistribusiSosial WHERE program_id IN (SELECT id FROM ProgramSosial WHERE admin_id = :uid)"),
        {"uid": user_id},
    )
    db.execute(text("DELETE FROM DistribusiSosial WHERE admin_id = :uid"), {"uid": user_id})
    db.execute(text("DELETE FROM ProgramSosial WHERE admin_id = :uid"), {"uid": user_id})
    db.execute(text("UPDATE PengajuanSosial SET reviewed_by = NULL WHERE reviewed_by = :uid"), {"uid": user_id})

    # 3. Laporan fasilitas & tugas pemeliharaan
    db.execute(text("DELETE FROM LaporanFasilitas WHERE reported_by = :uid"), {"uid": user_id})
    db.execute(text("UPDATE LaporanFasilitas SET acknowledged_by = NULL WHERE acknowledged_by = :uid"), {"uid": user_id})
    db.execute(text("UPDATE LaporanFasilitas SET resolved_by = NULL WHERE resolved_by = :uid"), {"uid": user_id})
    db.execute(text("DELETE FROM TugasPemeliharaan WHERE assigned_to = :uid OR assigned_by = :uid"), {"uid": user_id})

    # 4. Pendaftaran kegiatan, kegiatan & pengumuman
    db.execute(text("DELETE FROM PendaftaranKegiatan WHERE user_id = :uid"), {"uid": user_id})
    db.execute(
        text("DELETE FROM PendaftaranKegiatan WHERE event_id IN (SELECT id FROM Kegiatan WHERE admin_id = :uid)"),
        {"uid": user_id},
    )
    db.execute(text("DELETE FROM Kegiatan WHERE admin_id = :uid"), {"uid": user_id})
    db.execute(text("DELETE FROM Pengumuman WHERE admin_id = :uid"), {"uid": user_id})

    # 5. Zakat & Qurban milik user
    db.execute(text("DELETE FROM TransaksiZakat WHERE user_id = :uid"), {"uid": user_id})
    db.execute(text("UPDATE TransaksiZakat SET receiver_officer_id = NULL WHERE receiver_officer_id = :uid"), {"uid": user_id})
    db.execute(text("DELETE FROM CatatanZakat WHERE admin_id = :uid"), {"uid": user_id})
    db.execute(text("DELETE FROM DistribusiZakat WHERE admin_id = :uid"), {"uid": user_id})
    db.execute(text("DELETE FROM PesertaQurbanKomprehensif WHERE user_id = :uid"), {"uid": user_id})
    db.execute(text("DELETE FROM ProgramQurban WHERE admin_id = :uid"), {"uid": user_id})

    # 6. Transaksi kas, alokasi, realisasi, inventaris & referensi audit lainnya
    db.execute(
        text(
            "DELETE FROM AuditTransaksi WHERE performed_by = :uid "
            "OR transaction_id IN (SELECT id FROM Transaksi WHERE created_by = :uid OR admin_id = :uid)"
        ),
        {"uid": user_id},
    )
    db.execute(text("DELETE FROM Transaksi WHERE created_by = :uid OR admin_id = :uid"), {"uid": user_id})
    db.execute(
        text(
            "DELETE FROM RealisasiProgram WHERE admin_id = :uid "
            "OR allocation_id IN (SELECT id FROM AlokasiProgram WHERE admin_id = :uid)"
        ),
        {"uid": user_id},
    )
    db.execute(text("DELETE FROM AlokasiProgram WHERE admin_id = :uid"), {"uid": user_id})
    db.execute(text("DELETE FROM Inventaris WHERE admin_id = :uid"), {"uid": user_id})
    db.execute(text("UPDATE AlokasiProgram SET published_by = NULL WHERE published_by = :uid"), {"uid": user_id})
    db.execute(text("UPDATE Mustahik SET verified_by = NULL WHERE verified_by = :uid"), {"uid": user_id})
    db.execute(text("UPDATE RingkasanKeuangan SET published_by = NULL WHERE published_by = :uid"), {"uid": user_id})

    # 7. Log aktivitas, sesi & akun pengguna
    db.execute(text("DELETE FROM LogAktivitas WHERE user_id = :uid"), {"uid": user_id})
    db.execute(text("DELETE FROM Sesi WHERE user_id = :uid"), {"uid": user_id})
    db.execute(text("DELETE FROM Pengguna WHERE id = :uid"), {"uid": user_id})


@api.delete("/admin/users/{user_id}")
def admin_delete_user(user_id:int,current_user:dict=Depends(get_current_user),db:Session=Depends(get_db)):
    _require_roles(current_user,("super_admin",))
    if user_id == current_user["id"]:
        raise HTTPException(status_code=422, detail="Tidak dapat menghapus akun sendiri.")
    target = db.execute(text("SELECT id, name, role FROM Pengguna WHERE id = :id"), {"id": user_id}).mappings().first()
    if not target:
        raise HTTPException(status_code=404, detail="Pengguna tidak ditemukan.")
    target_name = target["name"]
    target_role = target["role"]
    _purge_user_and_associated_data(db, user_id)
    db.commit()
    _log_activity(
        db,
        current_user["id"],
        current_user["name"],
        "delete_user_cascade",
        "Pengguna",
        user_id,
        f"Menghapus akun {target_name} ({target_role}) beserta seluruh data terkait.",
    )
    return ok(message="Pengguna beserta seluruh data terkait berhasil dihapus.")

@api.put("/admin/users/{user_id}/role", dependencies=[Depends(_dep_super_admin)])
def admin_update_user_role(user_id:int,body:UserRoleAdminRequest,current_user:dict=Depends(get_current_user),db:Session=Depends(get_db)):
    _require_roles(current_user,("super_admin",)); role=body.role
    if role not in ("jamaah","marbot","super_admin"): raise HTTPException(status_code=422,detail="Role tidak valid.")
    if user_id == current_user["id"] and role != "super_admin":
        raise HTTPException(status_code=422, detail="Tidak dapat menurunkan role akun sendiri.")
    db.execute(text("UPDATE Pengguna SET role=:role,updated_at=:now WHERE id=:id"),{"role":role,"now":datetime.utcnow(),"id":user_id}); db.commit(); return ok(message="Role pengguna berhasil diperbarui.")

@api.get("/admin/overview")
def admin_overview(current_user: dict = Depends(get_current_user), db: Session = Depends(get_db)):
    _require_roles(current_user, ("super_admin", "marbot"))
    data = {
        "users": db.execute(text("SELECT COUNT(*) FROM Pengguna WHERE deleted_at IS NULL")).scalar() or 0,
        "announcements": db.execute(text("SELECT COUNT(*) FROM Pengumuman WHERE deleted_at IS NULL")).scalar() or 0,
        "events": db.execute(text("SELECT COUNT(*) FROM Kegiatan WHERE deleted_at IS NULL")).scalar() or 0,
        "campaigns": db.execute(text("SELECT COUNT(*) FROM KampanyeDonasi WHERE deleted_at IS NULL")).scalar() or 0,
        "social_programs": db.execute(text("SELECT COUNT(*) FROM ProgramSosial")).scalar() or 0,
        "tasks": db.execute(text("SELECT COUNT(*) FROM TugasPemeliharaan WHERE deleted_at IS NULL")).scalar() or 0,
        "facility_reports": db.execute(text("SELECT COUNT(*) FROM LaporanFasilitas")).scalar() or 0,
    }
    summary = db.execute(text("SELECT opening_balance FROM RingkasanKeuangan WHERE is_published = 1 ORDER BY period_start DESC LIMIT 1")).mappings().first()
    opening = float(summary["opening_balance"] or 0) if summary else 0.0
    income = db.execute(text("SELECT COALESCE(SUM(amount),0) FROM Transaksi WHERE type='income' AND status='verified' AND deleted_at IS NULL")).scalar() or 0
    expense = db.execute(text("SELECT COALESCE(SUM(amount),0) FROM Transaksi WHERE type='expense' AND status='verified' AND deleted_at IS NULL")).scalar() or 0
    data.update({"income": float(income), "expense": float(expense), "balance": opening + float(income) - float(expense)})
    return ok(data)


@api.get("/marbot/tasks")
@api.get("/admin/tasks")
def admin_list_tasks(current_user: dict = Depends(get_current_user), db: Session = Depends(get_db)):
    _require_roles(current_user, ("super_admin", "marbot"))
    rows = db.execute(text("SELECT t.*, u.name AS assignee_name FROM TugasPemeliharaan t LEFT JOIN Pengguna u ON u.id=t.assigned_to WHERE t.deleted_at IS NULL ORDER BY t.id DESC")).mappings().all()
    return ok([dict(r) for r in rows])


@api.put("/marbot/tasks/{task_id}/status")
def marbot_update_task_status(task_id: int, body: TaskStatusRequest, current_user: dict = Depends(get_current_user), db: Session = Depends(get_db)):
    _require_roles(current_user, ("super_admin", "marbot"))
    if body.status not in ("pending", "in_progress", "completed", "cancelled"):
        raise HTTPException(status_code=422, detail="Status tugas tidak valid.")
    db.execute(text("UPDATE TugasPemeliharaan SET status=:status,started_at=CASE WHEN :status='in_progress' THEN COALESCE(started_at,:now) ELSE started_at END,completed_at=CASE WHEN :status='completed' THEN COALESCE(completed_at,:now) ELSE completed_at END,updated_at=:now WHERE id=:id"), {"status":body.status, "now":datetime.utcnow(), "id":task_id})
    db.commit()
    return ok(message="Status tugas diperbarui.")


@api.get("/marbot/facility-reports")
@api.get("/my-facility-reports")
def my_facility_reports(current_user: dict = Depends(get_current_user), db: Session = Depends(get_db)):
    rows = db.execute(
        text(
            "SELECT r.*, u.name AS reporter_name "
            "FROM LaporanFasilitas r LEFT JOIN Pengguna u ON u.id = r.reported_by "
            "WHERE r.reported_by = :uid ORDER BY r.id DESC"
        ),
        {"uid": current_user["id"]},
    ).mappings().all()
    return ok([dict(r) for r in rows])


@api.post("/marbot/facility-reports")
@api.post("/facility-reports")
def create_facility_report(
    body: FacilityReportRequest,
    current_user: dict = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    title = (body.title or "").strip()
    description = (body.description or "").strip()
    location = (body.location or "").strip()
    condition = (body.condition or "needs_repair").strip().lower()
    if condition not in ("good", "fair", "needs_repair", "damaged"):
        condition = "needs_repair"

    errors: dict[str, str] = {}
    if not title:
        errors["title"] = "Judul laporan wajib diisi."
    if not location:
        errors["location"] = "Lokasi fasilitas wajib diisi."
    if not description:
        errors["description"] = "Deskripsi kerusakan wajib diisi."
    if errors:
        return _validation_error(errors, next(iter(errors.values())))

    now = datetime.utcnow()
    res = db.execute(
        text(
            "INSERT INTO LaporanFasilitas (reported_by, title, description, location, `condition`, status, created_at, updated_at) "
            "VALUES (:uid, :title, :description, :location, :condition, 'open', :now, :now)"
        ),
        {
            "uid": current_user["id"],
            "title": title,
            "description": description,
            "location": location,
            "condition": condition,
            "now": now,
        },
    )
    db.commit()
    new_id = res.lastrowid
    _log_activity(db, current_user["id"], current_user["name"], "create_facility_report", "LaporanFasilitas", new_id, f"{current_user['name']} mengirim laporan fasilitas: {title}")
    return ok({"id": new_id}, message="Laporan kerusakan fasilitas berhasil dikirim.", status_code=201)


@api.post("/facility-reports/{report_id}/photo")
async def upload_facility_report_photo(
    report_id: int,
    kind: str = Form("before"),
    file: UploadFile = File(...),
    current_user: dict = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    row = db.execute(text("SELECT id, reported_by FROM LaporanFasilitas WHERE id = :id"), {"id": report_id}).mappings().first()
    if not row:
        raise HTTPException(status_code=404, detail="Laporan fasilitas tidak ditemukan.")
    if row["reported_by"] != current_user["id"] and current_user.get("role") not in ("super_admin", "marbot"):
        raise HTTPException(status_code=403, detail="Akses ditolak.")

    ext = os.path.splitext(file.filename or "")[1].lower()
    if not ext:
        ct = (file.content_type or "").lower()
        ext = {"image/jpeg": ".jpg", "image/png": ".png", "image/webp": ".webp", "image/gif": ".gif"}.get(ct, ".jpg")
    if ext not in (".jpg", ".jpeg", ".png", ".webp", ".gif", ".jfif", ".bmp", ".heic", ".heif"):
        raise HTTPException(status_code=422, detail="Format foto harus JPG, PNG, WEBP, atau GIF.")
    content = await file.read()
    if not content:
        raise HTTPException(status_code=422, detail="File foto kosong.")
    if len(content) > 15 * 1024 * 1024:
        raise HTTPException(status_code=422, detail="Ukuran foto maksimal 15 MB.")

    rep_dir = os.path.join(STORAGE_DIR, "reports")
    os.makedirs(rep_dir, exist_ok=True)
    fname = f"report_{report_id}_{kind}_{uuid.uuid4().hex[:8]}{ext}"
    dest = os.path.join(rep_dir, fname)
    with open(dest, "wb") as f:
        f.write(content)

    rel_path = f"/storage/reports/{fname}"
    col = "after_image_path" if kind == "after" else "image_path"
    db.execute(
        text(f"UPDATE LaporanFasilitas SET {col} = :p, updated_at = :now WHERE id = :id"),
        {"p": rel_path, "now": datetime.utcnow(), "id": report_id},
    )
    db.commit()
    return ok({"path": rel_path}, message="Foto laporan berhasil diunggah.")


@api.get("/admin/facility-reports")
def admin_list_facility_reports(current_user: dict = Depends(get_current_user), db: Session = Depends(get_db)):
    _require_roles(current_user, ("super_admin", "marbot"))
    rows = db.execute(
        text(
            "SELECT r.*, u.name AS reporter_name "
            "FROM LaporanFasilitas r "
            "INNER JOIN Pengguna u ON u.id = r.reported_by AND u.deleted_at IS NULL "
            "ORDER BY r.id DESC"
        )
    ).mappings().all()
    return ok([dict(r) for r in rows])


@api.put("/admin/facility-reports/{report_id}/status", dependencies=[Depends(_dep_admin_or_marbot)])
@api.post("/admin/facility-reports/{report_id}/status", dependencies=[Depends(_dep_admin_or_marbot)])
def admin_update_facility_report_status(
    report_id: int,
    body: FacilityReportStatusRequest,
    current_user: dict = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    _require_roles(current_user, ("super_admin", "marbot"))
    new_status = (body.status or "open").strip().lower()
    if new_status not in ("open", "acknowledged", "in_progress", "resolved"):
        raise HTTPException(status_code=422, detail="Status laporan tidak valid.")

    row = db.execute(text("SELECT id, title, notes FROM LaporanFasilitas WHERE id = :id"), {"id": report_id}).mappings().first()
    if not row:
        raise HTTPException(status_code=404, detail="Laporan fasilitas tidak ditemukan.")

    cleaned_notes = body.notes.strip() if isinstance(body.notes, str) else None
    final_notes = cleaned_notes if (cleaned_notes is not None and cleaned_notes != "") else row["notes"]

    now = datetime.utcnow()
    db.execute(
        text(
            "UPDATE LaporanFasilitas SET "
            "status = :st, "
            "notes = :notes, "
            "acknowledged_by = CASE WHEN :st IN ('acknowledged','in_progress','resolved') THEN COALESCE(acknowledged_by, :uid) ELSE acknowledged_by END, "
            "resolved_by = CASE WHEN :st = 'resolved' THEN :uid ELSE resolved_by END, "
            "after_image_path = COALESCE(:after_img, after_image_path), "
            "updated_at = :now "
            "WHERE id = :id"
        ),
        {
            "st": new_status,
            "notes": final_notes,
            "uid": current_user["id"],
            "after_img": body.after_image_path,
            "now": now,
            "id": report_id,
        },
    )
    db.commit()
    _log_activity(db, current_user["id"], current_user["name"], "update_facility_report", "LaporanFasilitas", report_id, f"{current_user['name']} memperbarui status laporan '{row['title']}' menjadi {new_status}.")
    return ok({"id": report_id, "status": new_status}, message="Status laporan fasilitas berhasil diperbarui.")


@api.delete("/admin/facility-reports/{report_id}")
def admin_delete_facility_report(report_id: int, current_user: dict = Depends(get_current_user), db: Session = Depends(get_db)):
    _require_roles(current_user, ("super_admin",))
    db.execute(text("DELETE FROM LaporanFasilitas WHERE id=:id"), {"id": report_id})
    db.commit()
    return ok(None, "Laporan fasilitas berhasil dihapus.")


@api.get("/admin/announcements")
def admin_list_announcements(current_user: dict = Depends(get_current_user), db: Session = Depends(get_db)):
    _require_roles(current_user, ("super_admin",))
    _sync_expired_announcements(db)
    rows = db.execute(text("SELECT * FROM Pengumuman WHERE deleted_at IS NULL ORDER BY is_pinned DESC, id DESC")).mappings().all()
    return ok([dict(r) for r in rows])


@api.get("/admin/donations")
def admin_list_donations(current_user: dict = Depends(get_current_user), db: Session = Depends(get_db)):
    _require_roles(current_user, ("super_admin",))
    rows = db.execute(
        text(
            "SELECT d.*, COALESCE(NULLIF(d.midtrans_order_id, ''), CONCAT('DON-MANUAL-', d.id)) AS order_id, "
            "u.name AS donor_name, u.email AS donor_email, c.title AS campaign_title, "
            "CASE WHEN (c.end_date IS NOT NULL AND c.end_date < CURDATE()) OR c.collected_amount >= c.target_amount THEN 'completed' ELSE c.status END AS campaign_status "
            "FROM Donasi d LEFT JOIN Pengguna u ON u.id=d.user_id "
            "INNER JOIN KampanyeDonasi c ON c.id=d.campaign_id AND c.deleted_at IS NULL "
            "ORDER BY d.id DESC"
        )
    ).mappings().all()
    return ok([dict(r) for r in rows])


@api.put("/admin/donations/{donation_id}/status")
def admin_update_donation_status(
    donation_id: int,
    status: Optional[str] = Query(None),
    payload: Optional[dict] = None,
    current_user: dict = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    _require_roles(current_user, ("super_admin",))
    row = db.execute(text("SELECT id, campaign_id, payment_status, amount FROM Donasi WHERE id = :id"), {"id": donation_id}).mappings().first()
    if not row:
        raise HTTPException(status_code=404, detail="Transaksi donasi tidak ditemukan.")
    raw_status = status or (payload or {}).get("status")
    st = str(raw_status).strip().lower() if raw_status is not None and str(raw_status).strip() != "" else str(row["payment_status"] or "pending").strip().lower()
    if st == "paid":
        st = "success"
    if st not in ("pending", "success", "failed", "expired", "cancelled"):
        raise HTTPException(status_code=422, detail="Status donasi tidak valid.")
    raw_amount = (payload or {}).get("amount")
    new_amount = float(raw_amount) if raw_amount is not None else float(row["amount"] or 0)
    if new_amount < 1000:
        raise HTTPException(status_code=422, detail="Nominal donasi minimal Rp 1.000.")
    now = datetime.utcnow()
    db.execute(
        text(
            "UPDATE Donasi SET payment_status = :st, amount = :amt, "
            "paid_at = CASE WHEN :st = 'success' THEN COALESCE(paid_at, :now) ELSE paid_at END, "
            "updated_at = :now WHERE id = :id"
        ),
        {"st": st, "amt": new_amount, "now": now, "id": donation_id},
    )
    if row["campaign_id"]:
        _recalc_campaign_collected(db, int(row["campaign_id"]))
    db.commit()
    return ok({"id": donation_id, "payment_status": st, "amount": new_amount}, message="Status donasi berhasil diperbarui.")


@api.put("/admin/donations/{donation_id}")
def admin_update_donation(
    donation_id: int,
    payload: dict,
    current_user: dict = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    return admin_update_donation_status(donation_id=donation_id, status=payload.get("status"), payload=payload, current_user=current_user, db=db)


@api.delete("/admin/donations/{donation_id}")
def admin_delete_donation(donation_id: int, current_user: dict = Depends(get_current_user), db: Session = Depends(get_db)):
    _require_roles(current_user, ("super_admin",))
    row = db.execute(text("SELECT campaign_id FROM Donasi WHERE id=:id"), {"id": donation_id}).mappings().first()
    db.execute(text("DELETE FROM Donasi WHERE id=:id"), {"id": donation_id})
    if row and row["campaign_id"]:
        _recalc_campaign_collected(db, int(row["campaign_id"]))
    db.commit()
    return ok(None, "Transaksi donasi berhasil dihapus.")


@api.get("/admin/transactions")
def admin_list_transactions(current_user: dict = Depends(get_current_user), db: Session = Depends(get_db)):
    _require_roles(current_user, ("super_admin",))
    rows = db.execute(text("SELECT t.*, k.name AS category_name, k.type AS category_type FROM Transaksi t LEFT JOIN KategoriTransaksi k ON k.id=t.category_id WHERE t.deleted_at IS NULL ORDER BY t.id DESC")).mappings().all()
    return ok([dict(r) for r in rows])


@api.get("/admin/transaction-categories")
def admin_list_transaction_categories(current_user: dict = Depends(get_current_user), db: Session = Depends(get_db)):
    _require_roles(current_user, ("super_admin",))
    rows = db.execute(text("SELECT * FROM KategoriTransaksi ORDER BY id ASC")).mappings().all()
    return ok([dict(r) for r in rows])


@api.get("/admin/users")
def admin_list_users(current_user: dict = Depends(get_current_user), db: Session = Depends(get_db)):
    _require_roles(current_user, ("super_admin",))
    rows = db.execute(text("SELECT id,name,email,phone,address,avatar,role,is_active,banned_until,created_at FROM Pengguna WHERE deleted_at IS NULL ORDER BY id DESC")).mappings().all()
    return ok([dict(r) for r in rows])


@api.post("/admin/users")
def admin_create_user(payload: dict, current_user: dict = Depends(get_current_user), db: Session = Depends(get_db)):
    _require_roles(current_user, ("super_admin",))
    name = str(payload.get("name") or "").strip()
    email = str(payload.get("email") or "").strip().lower()
    password = str(payload.get("password") or "")
    role = str(payload.get("role") or "jamaah").strip().lower()
    if not name or not email or len(password) < 6 or role not in ("jamaah", "marbot", "super_admin"):
        raise HTTPException(status_code=422, detail="Nama, email, password (min 6 karakter), dan role wajib valid.")
    exists = db.execute(text("SELECT id FROM Pengguna WHERE email=:email AND deleted_at IS NULL LIMIT 1"), {"email": email}).scalar()
    if exists:
        raise HTTPException(status_code=422, detail="Email sudah terdaftar.")
    hashed = hash_password(password)
    now = datetime.utcnow()
    db.execute(
        text("INSERT INTO Pengguna (name,email,password,role,is_active,created_at,updated_at) VALUES (:name,:email,:pw,:role,1,:now,:now)"),
        {"name": name, "email": email, "pw": hashed, "role": role, "now": now},
    )
    db.commit()
    return ok(None, "Pengguna baru berhasil ditambahkan.", status_code=201)


@api.get("/admin/activity-logs")
def admin_list_activity_logs(current_user: dict = Depends(get_current_user), db: Session = Depends(get_db)):
    _require_roles(current_user, ("super_admin",))
    rows = db.execute(text("SELECT * FROM LogAktivitas ORDER BY id DESC LIMIT 200")).mappings().all()
    return ok([dict(r) for r in rows])


@api.delete("/admin/activity-logs")
def admin_clear_activity_logs(current_user: dict = Depends(get_current_user), db: Session = Depends(get_db)):
    _require_roles(current_user, ("super_admin",))
    db.execute(text("DELETE FROM LogAktivitas"))
    db.commit()
    return ok(None, "Semua activity log berhasil dibersihkan.")


@api.get("/admin/events/{event_id}/participants")
def admin_list_event_participants(event_id: int, current_user: dict = Depends(get_current_user), db: Session = Depends(get_db)):
    _require_roles(current_user, ("super_admin",))
    rows = db.execute(
        text(
            "SELECT er.id, er.event_id, er.user_id, er.status, er.registered_at, "
            "u.name, u.email, u.phone, u.address, u.avatar "
            "FROM PendaftaranKegiatan er "
            "JOIN Pengguna u ON u.id = er.user_id "
            "WHERE er.event_id = :event_id AND er.status IN ('registered', 'attended') "
            "AND u.deleted_at IS NULL "
            "ORDER BY er.registered_at DESC, er.id DESC"
        ),
        {"event_id": event_id},
    ).mappings().all()

    items = []
    for row in rows:
        d = dict(row)
        d["user"] = {
            "id": d.get("user_id"),
            "name": d.get("name"),
            "email": d.get("email"),
            "phone": d.get("phone"),
            "address": d.get("address"),
            "avatar": d.get("avatar"),
        }
        items.append(d)

    return ok(items)

def _require_roles(current_user: dict, allowed_roles: tuple[str, ...]) -> None:
    if current_user.get("role") not in allowed_roles:
        raise HTTPException(status_code=403, detail="Akses ditolak.")


def _log_activity(db: Session, user_id: Optional[int], user_name: Optional[str], action: str,
                  model_type: Optional[str] = None, model_id: Optional[int] = None,
                  description: Optional[str] = None) -> None:
    try:
        db.execute(text("INSERT INTO LogAktivitas (user_id,action,model_type,model_id,description,created_at,updated_at) VALUES (:uid,:action,:model_type,:model_id,:description,:now,:now)"), {
            "uid": user_id, "action": action, "model_type": model_type,
            "model_id": model_id,
            "description": description or f"{user_name or 'Pengguna'} melakukan {action}",
            "now": datetime.utcnow(),
        })
        db.commit()
    except Exception:
        try:
            db.rollback()
        except Exception:
            pass

@api.get("/social-programs")
def social_programs(include_completed: bool = Query(False), db: Session = Depends(get_db)):
    today_wib = datetime.now().strftime("%Y-%m-%d")
    rows = db.execute(
        text(
            "SELECT pr.*, "
            "(SELECT COUNT(*) FROM PengajuanSosial ps WHERE ps.program_id = pr.id) AS applicants_count, "
            "(SELECT COALESCE(SUM(ps.requested_amount), 0) FROM PengajuanSosial ps WHERE ps.program_id = pr.id AND ps.status = 'approved') AS disbursed_amount "
            "FROM ProgramSosial pr ORDER BY pr.id DESC"
        )
    ).mappings().all()
    items = []
    for r in rows:
        d = dict(r)
        budget = float(d.get("budget") or 0)
        disbursed = float(d.get("disbursed_amount") or 0)
        d["disbursed_amount"] = disbursed
        d["applicants_count"] = int(d.get("applicants_count") or 0)
        st = str(d.get("status") or "active").lower()
        end_d = str(d.get("end_date") or "")[:10]
        expired = bool(end_d and end_d < today_wib)
        budget_full = bool(budget > 0 and disbursed >= budget)
        if st in ("active", "in_progress", "pending") and (expired or budget_full):
            st = "completed"
        d["effective_status"] = st
        d["status"] = st
        is_done = st in ("completed", "cancelled")
        d["is_completed"] = bool(is_done)
        if not include_completed and is_done:
            continue
        items.append(d)
    return ok(items)



def _collect_report_data(db: Session) -> dict:
    transactions = db.execute(
        text(
            "SELECT t.transaction_date, t.type, COALESCE(kt.name, '-') AS category, t.description, t.amount "
            "FROM Transaksi t LEFT JOIN KategoriTransaksi kt ON kt.id = t.category_id "
            "WHERE t.deleted_at IS NULL AND t.status = 'verified' "
            "ORDER BY t.transaction_date DESC, t.id DESC LIMIT 500"
        )
    ).mappings().all()
    campaigns = db.execute(
        text(
            "SELECT title, target_amount, collected_amount, "
            "CASE WHEN (end_date IS NOT NULL AND end_date < CURDATE()) OR collected_amount >= target_amount THEN 'completed' ELSE status END AS status "
            "FROM KampanyeDonasi WHERE deleted_at IS NULL ORDER BY id DESC"
        )
    ).mappings().all()
    social_apps = db.execute(
        text("SELECT applicant_name, reason, requested_amount, status FROM PengajuanSosial ORDER BY id DESC LIMIT 100")
    ).mappings().all()
    reports = db.execute(
        text("SELECT title, location, `condition`, status, COALESCE(notes, '-') AS notes FROM LaporanFasilitas ORDER BY id DESC LIMIT 100")
    ).mappings().all()
    qurban = db.execute(
        text("SELECT name, animal_type, price, quota FROM PaketQurban ORDER BY id DESC")
    ).mappings().all()
    zakat_tx = db.execute(
        text(
            "SELECT order_id, payer_name, type, payment_method, total_amount, total_rice_kg, payment_status, created_at "
            "FROM TransaksiZakat ORDER BY id DESC LIMIT 100"
        )
    ).mappings().all()
    return {
        "transactions": [dict(r) for r in transactions],
        "campaigns": [dict(r) for r in campaigns],
        "social_apps": [dict(r) for r in social_apps],
        "reports": [dict(r) for r in reports],
        "qurban": [dict(r) for r in qurban],
        "zakat": [dict(r) for r in zakat_tx],
    }


@api.get("/reports/export/pdf")
def export_report_pdf(
    current_user: dict = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    _require_roles(current_user, ("super_admin", "marbot"))
    from fpdf import FPDF

    data = _collect_report_data(db)
    pdf = FPDF()
    pdf.set_auto_page_break(auto=True, margin=15)
    pdf.add_page()
    pdf.set_text_color(0, 0, 0)
    pdf.set_draw_color(0, 0, 0)

    def heading(title: str):
        pdf.ln(4)
        pdf.set_font("Times", "B", 12)
        pdf.cell(0, 8, title, new_x="LMARGIN", new_y="NEXT")
        pdf.line(pdf.l_margin, pdf.get_y(), pdf.w - pdf.r_margin, pdf.get_y())
        pdf.ln(2)

    def row_line(cols: list[tuple[str, int]], bold: bool = False):
        pdf.set_font("Times", "B" if bold else "", 9)
        for txt, width in cols:
            safe = str(txt or "-").encode("latin-1", "replace").decode("latin-1")[:42]
            pdf.cell(width, 6, safe, border=1)
        pdf.ln()

    pdf.set_font("Times", "B", 15)
    pdf.cell(0, 8, "LAPORAN KEUANGAN & OPERASIONAL MASJID BUKIT GADING CISOKA", align="C", new_x="LMARGIN", new_y="NEXT")
    pdf.set_font("Times", "", 10)
    pdf.cell(0, 6, f"Dicetak pada: {datetime.now().strftime('%d-%m-%Y %H:%M WIB')}", align="C", new_x="LMARGIN", new_y="NEXT")

    heading("1. PEMASUKAN & PENGELUARAN KEUANGAN KAS")
    row_line([("Tanggal", 26), ("Jenis", 24), ("Kategori", 35), ("Keterangan", 70), ("Nominal (Rp)", 35)], bold=True)
    for t in data["transactions"]:
        row_line([
            (str(t["transaction_date"]), 26),
            ("Masuk" if t["type"] == "income" else "Keluar", 24),
            (t["category"], 35),
            (t["description"], 70),
            (f"{float(t['amount']):,.0f}", 35),
        ])

    heading("2. KAMPANYE DONASI")
    row_line([("Judul Kampanye", 90), ("Target (Rp)", 38), ("Terkumpul (Rp)", 38), ("Status", 24)], bold=True)
    for c in data["campaigns"]:
        row_line([
            (c["title"], 90),
            (f"{float(c['target_amount'] or 0):,.0f}", 38),
            (f"{float(c['collected_amount'] or 0):,.0f}", 38),
            (c["status"], 24),
        ])

    heading("3. PENGAJUAN BANTUAN SOSIAL & DONASI")
    row_line([("Pemohon", 45), ("Keterangan / Alasan", 85), ("Nominal (Rp)", 35), ("Status", 25)], bold=True)
    for s in data["social_apps"]:
        row_line([
            (s["applicant_name"], 45),
            (s["reason"], 85),
            (f"{float(s['requested_amount'] or 0):,.0f}", 35),
            (s["status"], 25),
        ])

    heading("4. LAPORAN FASILITAS")
    row_line([("Judul Laporan", 55), ("Lokasi", 35), ("Status", 25), ("Catatan Petugas", 75)], bold=True)
    for r in data["reports"]:
        row_line([(r["title"], 55), (r["location"], 35), (r["status"], 25), (r["notes"], 75)])

    heading("5. PROGRAM QURBAN")
    row_line([("Nama Paket", 90), ("Jenis Hewan", 35), ("Harga (Rp)", 40), ("Kuota", 25)], bold=True)
    for q in data["qurban"]:
        row_line([(q["name"], 90), (q["animal_type"], 35), (f"{float(q['price']):,.0f}", 40), (str(q["quota"]), 25)])

    buf = io.BytesIO(bytes(pdf.output()))
    return StreamingResponse(
        buf,
        media_type="application/pdf",
        headers={"Content-Disposition": "attachment; filename=MasjidBGC_Laporan_Keuangan.pdf"},
    )


@api.get("/reports/export/excel")
def export_report_excel(
    current_user: dict = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    _require_roles(current_user, ("super_admin", "marbot"))
    from openpyxl import Workbook
    from openpyxl.styles import Alignment, Border, Font, PatternFill, Side
    from openpyxl.utils import get_column_letter

    data = _collect_report_data(db)
    wb = Workbook()

    header_fill = PatternFill(start_color="065F46", end_color="065F46", fill_type="solid")
    total_fill = PatternFill(start_color="ECFDF5", end_color="ECFDF5", fill_type="solid")
    title_font = Font(name="Calibri", size=14, bold=True, color="064E3B")
    sub_font = Font(name="Calibri", size=10, italic=True, color="475569")
    header_font = Font(name="Calibri", size=11, bold=True, color="FFFFFF")
    body_font = Font(name="Calibri", size=10, color="0F172A")
    total_font = Font(name="Calibri", size=11, bold=True, color="065F46")
    thin_side = Side(style="thin", color="CBD5E1")
    border = Border(left=thin_side, right=thin_side, top=thin_side, bottom=thin_side)
    rp_format = '"Rp "#,##0'

    def setup_sheet(ws, title_text: str, headers: list[str], rows: list[list], money_cols: list[int] = None, sum_cols: list[int] = None):
        money_cols = money_cols or []
        sum_cols = sum_cols or []
        ncols = len(headers)

        ws.merge_cells(start_row=1, start_column=1, end_row=1, end_column=ncols)
        ws.cell(row=1, column=1, value=f"MASJID BUKIT GADING CISOKA - {title_text}").font = title_font
        ws.cell(row=1, column=1).alignment = Alignment(horizontal="left", vertical="center")
        ws.row_dimensions[1].height = 24

        ws.merge_cells(start_row=2, start_column=1, end_row=2, end_column=ncols)
        ws.cell(row=2, column=1, value=f"Dicetak pada: {datetime.now().strftime('%d-%m-%Y %H:%M WIB')}").font = sub_font
        ws.row_dimensions[2].height = 18

        header_row = 4
        ws.row_dimensions[header_row].height = 24
        for col_idx, h in enumerate(headers, start=1):
            c = ws.cell(row=header_row, column=col_idx, value=h)
            c.font = header_font
            c.fill = header_fill
            c.border = border
            c.alignment = Alignment(horizontal="center", vertical="center", wrap_text=True)

        start_data = 5
        for r_offset, row_vals in enumerate(rows):
            r_idx = start_data + r_offset
            ws.row_dimensions[r_idx].height = 20
            for col_idx, val in enumerate(row_vals, start=1):
                c = ws.cell(row=r_idx, column=col_idx, value=val)
                c.font = body_font
                c.border = border
                if col_idx in money_cols:
                    c.number_format = rp_format
                    c.alignment = Alignment(horizontal="right", vertical="center")
                else:
                    c.alignment = Alignment(horizontal="left", vertical="center", wrap_text=True)

        if sum_cols and rows:
            tot_row = start_data + len(rows)
            ws.row_dimensions[tot_row].height = 22
            for col_idx in range(1, ncols + 1):
                c = ws.cell(row=tot_row, column=col_idx)
                c.fill = total_fill
                c.border = border
                c.font = total_font
                if col_idx == 1:
                    c.value = "TOTAL"
                    c.alignment = Alignment(horizontal="left", vertical="center")
                elif col_idx in sum_cols:
                    col_ltr = get_column_letter(col_idx)
                    c.value = f"=SUM({col_ltr}{start_data}:{col_ltr}{tot_row - 1})"
                    if col_idx in money_cols:
                        c.number_format = rp_format
                    c.alignment = Alignment(horizontal="right", vertical="center")

        ws.freeze_panes = f"A{start_data}"
        for col_idx in range(1, ncols + 1):
            col_ltr = get_column_letter(col_idx)
            max_len = len(str(headers[col_idx - 1]))
            for row_vals in rows:
                val = row_vals[col_idx - 1]
                s = f"Rp {val:,.0f}" if col_idx in money_cols and isinstance(val, (int, float)) else str(val or "")
                max_len = max(max_len, min(len(s), 48))
            ws.column_dimensions[col_ltr].width = max(max_len + 5, 14)

    ws0 = wb.active
    ws0.title = "Ringkasan Kas"
    total_masuk = sum(float(t["amount"]) for t in data["transactions"] if t["type"] == "income")
    total_keluar = sum(float(t["amount"]) for t in data["transactions"] if t["type"] != "income")
    saldo_akhir = total_masuk - total_keluar
    setup_sheet(
        ws0,
        "RINGKASAN KEUANGAN KAS",
        ["Pos Keuangan", "Jumlah (Rp)"],
        [["Total Pemasukan Kas", total_masuk], ["Total Pengeluaran Kas", total_keluar], ["Saldo Akhir Kas Masjid", saldo_akhir]],
        money_cols=[2],
    )

    ws1 = wb.create_sheet("Transaksi Kas")
    tx_rows = [[str(t["transaction_date"]), "Pemasukan" if t["type"] == "income" else "Pengeluaran", t["category"], t["description"], float(t["amount"])] for t in data["transactions"]]
    setup_sheet(ws1, "DETAIL TRANSAKSI KAS", ["Tanggal", "Jenis", "Kategori", "Keterangan", "Nominal (Rp)"], tx_rows, money_cols=[5], sum_cols=[5])

    ws2 = wb.create_sheet("Kampanye Donasi")
    camp_rows = [[c["title"], float(c["target_amount"] or 0), float(c["collected_amount"] or 0), str(c["status"]).upper()] for c in data["campaigns"]]
    setup_sheet(ws2, "KAMPANYE DONASI", ["Judul Kampanye", "Target (Rp)", "Terkumpul (Rp)", "Status"], camp_rows, money_cols=[2, 3], sum_cols=[2, 3])

    ws_zakat = wb.create_sheet("Transaksi Zakat")
    zakat_rows = [[z["order_id"], z["payer_name"], str(z["type"]).upper(), str(z["payment_method"]).upper(), float(z["total_amount"] or 0), float(z["total_rice_kg"] or 0), str(z["payment_status"]).upper(), str(z["created_at"])] for z in data["zakat"]]
    setup_sheet(ws_zakat, "TRANSAKSI ZAKAT", ["Order ID", "Muzakki", "Jenis", "Metode", "Nominal (Rp)", "Beras (kg)", "Status", "Tanggal"], zakat_rows, money_cols=[5], sum_cols=[5, 6])

    ws3 = wb.create_sheet("Pengajuan Sosial")
    soc_rows = [[s["applicant_name"], s["reason"], float(s["requested_amount"] or 0), str(s["status"]).upper()] for s in data["social_apps"]]
    setup_sheet(ws3, "PENGAJUAN BANTUAN SOSIAL", ["Pemohon", "Alasan", "Nominal Diajukan (Rp)", "Status"], soc_rows, money_cols=[3], sum_cols=[3])

    ws4 = wb.create_sheet("Laporan Fasilitas")
    rep_rows = [[r["title"], r["location"], r["condition"], str(r["status"]).upper(), r["notes"]] for r in data["reports"]]
    setup_sheet(ws4, "LAPORAN KERUSAKAN FASILITAS", ["Judul", "Lokasi", "Kondisi", "Status", "Pesan / Catatan"], rep_rows)

    ws5 = wb.create_sheet("Paket Qurban")
    q_rows = [[q["name"], str(q["animal_type"]).upper(), float(q["price"]), int(q["quota"])] for q in data["qurban"]]
    setup_sheet(ws5, "PAKET QURBAN", ["Nama Paket", "Jenis Hewan", "Harga (Rp)", "Kuota"], q_rows, money_cols=[3], sum_cols=[4])

    buf = io.BytesIO()
    wb.save(buf)
    buf.seek(0)
    return StreamingResponse(
        buf,
        media_type="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
        headers={"Content-Disposition": "attachment; filename=MasjidBGC_Laporan_Keuangan.xlsx"},
    )


@api.get("/finance/export/pdf")
def export_finance_pdf(
    type: Optional[str] = Query(None),
    date_from: Optional[str] = Query(None),
    date_to: Optional[str] = Query(None),
    q: Optional[str] = Query(None),
    db: Session = Depends(get_db),
):
    from fpdf import FPDF

    report = _collect_finance_report(db, tx_type=type, date_from=date_from, date_to=date_to, q=q)
    now_dt = datetime.now()
    printed_str = now_dt.strftime("%d-%m-%Y %H:%M WIB")
    sign_date = _format_id_date(now_dt)

    def safe_txt(val, max_len: int = 80) -> str:
        s = str(val if val is not None and str(val).strip() != "" else "-")
        s = s.replace("\r", " ").replace("\n", " ").strip()
        if len(s) > max_len:
            s = s[: max_len - 3] + "..."
        return s.encode("latin-1", "replace").decode("latin-1")

    def rp(val: float) -> str:
        return f"Rp {float(val or 0):,.0f}".replace(",", ".")

    class MasjidFinancePDF(FPDF):
        def footer(self):
            self.set_y(-13)
            self.set_draw_color(180, 180, 180)
            self.line(self.l_margin, self.get_y(), self.w - self.r_margin, self.get_y())
            self.set_font("Times", "I", 8)
            self.set_text_color(90, 90, 90)
            self.cell(0, 6, safe_txt(f"Masjid Bukit Gading Cisoka | Dicetak: {printed_str}", 90), align="L")
            self.set_x(-40)
            self.cell(0, 6, f"Halaman {self.page_no()} / {{nb}}", align="R")

    pdf = MasjidFinancePDF(orientation="P", unit="mm", format="A4")
    pdf.alias_nb_pages()
    pdf.set_auto_page_break(auto=True, margin=18)
    pdf.set_margins(14, 14, 14)
    pdf.add_page()
    usable_w = pdf.w - pdf.l_margin - pdf.r_margin

    # Kop Resmi DKM Masjid Bukit Gading Cisoka
    pdf.set_text_color(6, 78, 59)
    pdf.set_font("Times", "B", 13)
    pdf.cell(0, 6, "DEWAN KEMAKMURAN MASJID (DKM) BUKIT GADING CISOKA", align="C", new_x="LMARGIN", new_y="NEXT")
    pdf.set_text_color(15, 23, 42)
    pdf.set_font("Times", "B", 11)
    pdf.cell(0, 6, "LAPORAN KEUANGAN KAS & DANA AMANAH MASJID", align="C", new_x="LMARGIN", new_y="NEXT")
    pdf.set_font("Times", "", 9)
    pdf.set_text_color(71, 85, 105)
    pdf.cell(0, 5, "Perumahan Bukit Gading Cisoka, Kab. Tangerang, Banten", align="C", new_x="LMARGIN", new_y="NEXT")
    pdf.ln(1.5)
    y_line = pdf.get_y()
    pdf.set_draw_color(6, 95, 70)
    pdf.set_line_width(0.8)
    pdf.line(pdf.l_margin, y_line, pdf.w - pdf.r_margin, y_line)
    pdf.set_line_width(0.25)
    pdf.line(pdf.l_margin, y_line + 1.2, pdf.w - pdf.r_margin, y_line + 1.2)
    pdf.ln(4)

    # Info Periode & Filter
    flt = report["filters"]
    type_label = {"all": "Semua Transaksi", "income": "Pemasukan Saja", "expense": "Pengeluaran Saja"}.get(flt["type"], "Semua Transaksi")
    pdf.set_text_color(15, 23, 42)
    pdf.set_font("Times", "", 9.5)
    meta_text = f"Periode: {report['period_label']}   |   Jenis: {type_label}"
    if flt["q"]:
        meta_text += f"   |   Kata Kunci: \"{flt['q']}\""
    pdf.cell(0, 5.5, safe_txt(meta_text, 120), new_x="LMARGIN", new_y="NEXT")
    pdf.ln(2)

    def section_title(title: str):
        pdf.ln(2)
        pdf.set_font("Times", "B", 10.5)
        pdf.set_text_color(6, 78, 59)
        pdf.cell(0, 6.5, safe_txt(title, 100), new_x="LMARGIN", new_y="NEXT")
        pdf.set_draw_color(203, 213, 225)
        pdf.line(pdf.l_margin, pdf.get_y(), pdf.w - pdf.r_margin, pdf.get_y())
        pdf.ln(2)
        pdf.set_text_color(15, 23, 42)

    # 1. Ringkasan Saldo Kas Operasional
    section_title("1. RINGKASAN SALDO KAS OPERASIONAL MASJID")
    summary_rows = [
        ("Total Pemasukan Kas (Terverifikasi)", rp(report["total_income"]), False),
        ("Total Pengeluaran Kas (Terverifikasi)", rp(report["total_expense"]), False),
        ("Saldo Akhir Kas Operasional", rp(report["ending_balance"]), True),
    ]
    pdf.set_draw_color(203, 213, 225)
    for label, val, is_bold in summary_rows:
        pdf.set_font("Times", "B" if is_bold else "", 9.5)
        if is_bold:
            pdf.set_fill_color(236, 253, 245)
        else:
            pdf.set_fill_color(255, 255, 255)
        pdf.cell(usable_w * 0.65, 6.5, safe_txt(label, 70), border=1, fill=True)
        pdf.cell(usable_w * 0.35, 6.5, safe_txt(val, 35), border=1, align="R", fill=True, new_x="LMARGIN", new_y="NEXT")

    # 2. Rekapitulasi Per Kategori
    section_title("2. REKAPITULASI PER KATEGORI KAS")
    cat_cols = [("Jenis", 28, "L"), ("Kategori", usable_w - 98, "L"), ("Jumlah Trx", 24, "C"), ("Total Nominal", 46, "R")]
    pdf.set_fill_color(6, 95, 70)
    pdf.set_text_color(255, 255, 255)
    pdf.set_font("Times", "B", 9)
    for h_txt, w, al in cat_cols:
        pdf.cell(w, 6.5, h_txt, border=1, align=al, fill=True)
    pdf.ln()
    pdf.set_text_color(15, 23, 42)
    pdf.set_font("Times", "", 9)
    if report["category_summary"]:
        for c in report["category_summary"]:
            pdf.cell(cat_cols[0][1], 6, "Pemasukan" if c["type"] == "income" else "Pengeluaran", border=1)
            pdf.cell(cat_cols[1][1], 6, safe_txt(c["category"], 45), border=1)
            pdf.cell(cat_cols[2][1], 6, str(c["count"]), border=1, align="C")
            pdf.cell(cat_cols[3][1], 6, rp(c["total"]), border=1, align="R")
            pdf.ln()
    else:
        pdf.cell(usable_w, 6.5, "Tidak ada transaksi pada periode/filter ini.", border=1, align="C", new_x="LMARGIN", new_y="NEXT")

    # 3. Rincian Mutasi Transaksi Kas
    section_title(f"3. RINCIAN MUTASI TRANSAKSI KAS ({report['transaction_count']} Transaksi)")
    tx_cols = [
        ("Tanggal", 21, "C"),
        ("Kategori", 27, "L"),
        ("Keterangan", usable_w - 123, "L"),
        ("Masuk", 25, "R"),
        ("Keluar", 25, "R"),
        ("Saldo", 25, "R"),
    ]
    pdf.set_fill_color(6, 95, 70)
    pdf.set_text_color(255, 255, 255)
    pdf.set_font("Times", "B", 8.5)
    for h_txt, w, al in tx_cols:
        pdf.cell(w, 6.5, h_txt, border=1, align=al, fill=True)
    pdf.ln()
    pdf.set_text_color(15, 23, 42)
    pdf.set_font("Times", "", 8.5)
    if report["transactions_asc"]:
        for t in report["transactions_asc"]:
            in_str = rp(t["amount"]) if t["type"] == "income" else "-"
            out_str = rp(t["amount"]) if t["type"] != "income" else "-"
            pdf.cell(tx_cols[0][1], 6, safe_txt(t["transaction_date"], 12), border=1, align="C")
            pdf.cell(tx_cols[1][1], 6, safe_txt(t["category_name"], 18), border=1)
            pdf.cell(tx_cols[2][1], 6, safe_txt(t["description"], 38), border=1)
            pdf.cell(tx_cols[3][1], 6, in_str, border=1, align="R")
            pdf.cell(tx_cols[4][1], 6, out_str, border=1, align="R")
            pdf.cell(tx_cols[5][1], 6, rp(t["running_balance"]), border=1, align="R")
            pdf.ln()
        pdf.set_fill_color(236, 253, 245)
        pdf.set_font("Times", "B", 8.5)
        pdf.cell(tx_cols[0][1] + tx_cols[1][1] + tx_cols[2][1], 6.5, "TOTAL MUTASI PERIODE", border=1, align="R", fill=True)
        pdf.cell(tx_cols[3][1], 6.5, rp(report["total_income"]), border=1, align="R", fill=True)
        pdf.cell(tx_cols[4][1], 6.5, rp(report["total_expense"]), border=1, align="R", fill=True)
        pdf.cell(tx_cols[5][1], 6.5, rp(report["ending_balance"]), border=1, align="R", fill=True)
        pdf.ln()
    else:
        pdf.cell(usable_w, 6.5, "Belum ada transaksi kas terverifikasi pada periode ini.", border=1, align="C", new_x="LMARGIN", new_y="NEXT")

    # 4. Rekapitulasi Dana Terikat (Amanah) — Terpisah dari Kas Operasional
    rf = report["restricted_funds"]
    # 4. Rekapitulasi Dana Terikat / Amanah - UANG (Rp saja, terpisah dari barang & kas operasional)
    section_title("4. REKAPITULASI DANA TERIKAT / AMANAH - UANG (TERPISAH DARI KAS OPERASIONAL)")
    rf_cols = [("Program Dana Terikat (Uang)", usable_w - 108, "L"), ("Terkumpul (Rp)", 36, "R"), ("Tersalurkan (Rp)", 36, "R"), ("Keterangan", 36, "L")]
    pdf.set_fill_color(6, 95, 70)
    pdf.set_text_color(255, 255, 255)
    pdf.set_font("Times", "B", 8.5)
    for h_txt, w, al in rf_cols:
        pdf.cell(w, 6.5, h_txt, border=1, align=al, fill=True)
    pdf.ln()
    pdf.set_text_color(15, 23, 42)
    pdf.set_font("Times", "", 8.5)
    q_dist_kg = float(rf["qurban"].get("total_distributed_kg", 0))
    q_total_kg = float(rf["qurban"].get("total_meat_kg", 0))
    q_rem_kg = float(rf["qurban"].get("remaining_meat_kg", 0))
    q_animal_cnt = int(rf["qurban"].get("animal_count", 0))
    q_dist_cnt = int(rf["qurban"].get("dist_count", 0))
    q_dist_pkgs = int(rf["qurban"].get("total_packages", 0))
    don_dist_total = float(rf["donations"].get("total_distributed", 0))
    don_rem_total = float(rf["donations"].get("remaining_amount", 0))

    rf_rows = [
        ("Kampanye Donasi Masjid (Total)", rp(rf["donations"]["total_collected"]), rp(don_dist_total), f"Sisa: {rp(don_rem_total)}"),
    ]
    for camp in rf["donations"].get("campaigns", []):
        rf_rows.append((f"  - {camp['title']}", rp(camp["collected_amount"]), rp(camp.get("disbursed_amount", 0)), f"Sisa: {rp(camp.get('remaining_amount', 0))}"))
    rf_rows.extend([
        ("Dana Zakat (Uang)", rp(rf["zakat"]["total_collected"]), rp(rf["zakat"]["total_distributed"]), f"Sisa: {rp(rf['zakat']['remaining_amount'])}"),
        ("Dana Qurban (Uang Pendaftaran)", rp(rf["qurban"]["total_collected"]), "Beli Hewan", f"{rf['qurban']['participants_count']} peserta ({q_animal_cnt} ekor)"),
    ])
    for prog, col_in, col_out, note in rf_rows:
        pdf.cell(rf_cols[0][1], 6, safe_txt(prog, 40), border=1)
        pdf.cell(rf_cols[1][1], 6, safe_txt(col_in, 24), border=1, align="R")
        pdf.cell(rf_cols[2][1], 6, safe_txt(col_out, 24), border=1, align="R")
        pdf.cell(rf_cols[3][1], 6, safe_txt(note, 28), border=1)
        pdf.ln()
    pdf.set_font("Times", "I", 8)
    pdf.set_text_color(71, 85, 105)
    pdf.cell(0, 5, "Catatan: Sesuai ISAK 35, dana terikat dicatat terpisah dari Kas Operasional. Dana Qurban dikonversi ke hewan & dibagikan sebagai daging.", new_x="LMARGIN", new_y="NEXT")

    # 5. Rekapitulasi Distribusi Barang (Non-Tunai: Beras & Daging Qurban)
    section_title("5. REKAPITULASI DISTRIBUSI BARANG / NON-TUNAI (BERAS & DAGING QURBAN)")
    brg_cols = [("Jenis Barang", usable_w - 108, "L"), ("Masuk / Stok", 36, "R"), ("Tersalurkan", 36, "R"), ("Sisa / Keterangan", 36, "L")]
    pdf.set_fill_color(6, 95, 70)
    pdf.set_text_color(255, 255, 255)
    pdf.set_font("Times", "B", 8.5)
    for h_txt, w, al in brg_cols:
        pdf.cell(w, 6.5, h_txt, border=1, align=al, fill=True)
    pdf.ln()
    pdf.set_text_color(15, 23, 42)
    pdf.set_font("Times", "", 8.5)
    z_rice_rem = float(rf["zakat"].get("rice_remaining_kg", 0))
    brg_rows = [
        ("Zakat Fitrah (Beras)", f"{rf['zakat']['rice_collected_kg']:.1f} kg", f"{rf['zakat']['rice_distributed_kg']:.1f} kg", f"Sisa: {z_rice_rem:.1f} kg"),
        ("Daging Qurban", f"{q_total_kg:.1f} kg ({q_animal_cnt} ekor)", f"{q_dist_kg:.1f} kg ({q_dist_pkgs} pkt)" if q_dist_cnt > 0 else "0.0 kg", f"Sisa: {q_rem_kg:.1f} kg"),
    ]
    for prog, col_in, col_out, note in brg_rows:
        pdf.cell(brg_cols[0][1], 6, safe_txt(prog, 40), border=1)
        pdf.cell(brg_cols[1][1], 6, safe_txt(col_in, 24), border=1, align="R")
        pdf.cell(brg_cols[2][1], 6, safe_txt(col_out, 24), border=1, align="R")
        pdf.cell(brg_cols[3][1], 6, safe_txt(note, 28), border=1)
        pdf.ln()

    # Rincian Penyaluran Kampanye Donasi (jika ada)
    c_dists = rf["donations"].get("distributions", [])
    if c_dists:
        section_title(f"RINCIAN PENYALURAN KAMPANYE DONASI ({len(c_dists)} Penyaluran, {rp(don_dist_total)})")
        cd_cols = [("Tanggal", 22, "C"), ("Kampanye", 50, "L"), ("Keterangan Penyaluran", usable_w - 104, "L"), ("Nominal (Rp)", 32, "R")]
        pdf.set_fill_color(6, 95, 70)
        pdf.set_text_color(255, 255, 255)
        pdf.set_font("Times", "B", 8.5)
        for h_txt, w, al in cd_cols:
            pdf.cell(w, 6.5, h_txt, border=1, align=al, fill=True)
        pdf.ln()
        pdf.set_text_color(15, 23, 42)
        pdf.set_font("Times", "", 8.5)
        for cd in c_dists:
            pdf.cell(cd_cols[0][1], 6, safe_txt(cd["realization_date"], 12), border=1, align="C")
            pdf.cell(cd_cols[1][1], 6, safe_txt(cd["campaign_title"], 30), border=1)
            pdf.cell(cd_cols[2][1], 6, safe_txt(cd["description"], 48), border=1)
            pdf.cell(cd_cols[3][1], 6, rp(cd["amount_used"]), border=1, align="R")
            pdf.ln()

    # 6. Rincian Distribusi Daging Qurban
    q_dists = rf["qurban"].get("distributions", [])
    if q_dists:
        section_title(f"6. RINCIAN DISTRIBUSI DAGING QURBAN ({q_dist_cnt} Penyaluran, {q_dist_kg:.1f} kg, {q_dist_pkgs} paket)")
        qd_cols = [("Tanggal", 22, "C"), ("Nama Penerima", 52, "L"), ("Alamat", usable_w - 114, "L"), ("Berat (kg)", 20, "R"), ("Paket", 20, "C")]
        pdf.set_fill_color(6, 95, 70)
        pdf.set_text_color(255, 255, 255)
        pdf.set_font("Times", "B", 8.5)
        for h_txt, w, al in qd_cols:
            pdf.cell(w, 6.5, h_txt, border=1, align=al, fill=True)
        pdf.ln()
        pdf.set_text_color(15, 23, 42)
        pdf.set_font("Times", "", 8.5)
        for qd in q_dists:
            pdf.cell(qd_cols[0][1], 6, safe_txt(qd["distributed_at"], 12), border=1, align="C")
            pdf.cell(qd_cols[1][1], 6, safe_txt(qd["recipient_name"], 32), border=1)
            pdf.cell(qd_cols[2][1], 6, safe_txt(qd["recipient_address"], 42), border=1)
            pdf.cell(qd_cols[3][1], 6, f"{qd['weight_kg']:.1f} kg", border=1, align="R")
            pdf.cell(qd_cols[4][1], 6, str(qd["package_count"]), border=1, align="C")
            pdf.ln()

    # 7. Rincian Distribusi Zakat (Uang & Beras)
    z_dists = rf["zakat"].get("distributions", [])
    if z_dists:
        section_title(f"7. RINCIAN DISTRIBUSI ZAKAT ({len(z_dists)} Penerima)")
        zd_cols = [("Tanggal", 22, "C"), ("Nama Mustahik", 54, "L"), ("Asnaf", usable_w - 126, "L"), ("Uang (Rp)", 28, "R"), ("Beras (kg)", 22, "R")]
        pdf.set_fill_color(6, 95, 70)
        pdf.set_text_color(255, 255, 255)
        pdf.set_font("Times", "B", 8.5)
        for h_txt, w, al in zd_cols:
            pdf.cell(w, 6.5, h_txt, border=1, align=al, fill=True)
        pdf.ln()
        pdf.set_text_color(15, 23, 42)
        pdf.set_font("Times", "", 8.5)
        for zd in z_dists:
            pdf.cell(zd_cols[0][1], 6, safe_txt(zd["distributed_at"], 12), border=1, align="C")
            pdf.cell(zd_cols[1][1], 6, safe_txt(zd["mustahik_name"], 34), border=1)
            pdf.cell(zd_cols[2][1], 6, safe_txt(zd["asnaf_category"], 28), border=1)
            pdf.cell(zd_cols[3][1], 6, rp(zd["amount"]) if zd["amount"] > 0 else "-", border=1, align="R")
            pdf.cell(zd_cols[4][1], 6, f"{zd['rice_kg']:.1f} kg" if zd["rice_kg"] > 0 else "-", border=1, align="R")
            pdf.ln()

    # Blok Tanda Tangan Resmi
    if pdf.get_y() > 235:
        pdf.add_page()
    pdf.ln(8)
    pdf.set_text_color(15, 23, 42)
    pdf.set_font("Times", "", 9.5)
    half_w = usable_w / 2
    pdf.cell(half_w, 5.5, "", align="C")
    pdf.cell(half_w, 5.5, safe_txt(f"Cisoka, {sign_date}", 45), align="C", new_x="LMARGIN", new_y="NEXT")
    pdf.cell(half_w, 5.5, "Mengetahui,", align="C")
    pdf.cell(half_w, 5.5, "Dibuat oleh,", align="C", new_x="LMARGIN", new_y="NEXT")
    pdf.set_font("Times", "B", 9.5)
    pdf.cell(half_w, 5.5, "Ketua DKM Masjid BGC", align="C")
    pdf.cell(half_w, 5.5, "Bendahara Masjid BGC", align="C", new_x="LMARGIN", new_y="NEXT")
    pdf.ln(16)
    pdf.set_font("Times", "", 9.5)
    pdf.cell(half_w, 5.5, "( ___________________________ )", align="C")
    pdf.cell(half_w, 5.5, "( ___________________________ )", align="C", new_x="LMARGIN", new_y="NEXT")

    buf = io.BytesIO(bytes(pdf.output()))
    fname = f"Laporan_Keuangan_MasjidBGC_{now_dt.strftime('%Y%m%d')}.pdf"
    return StreamingResponse(
        buf,
        media_type="application/pdf",
        headers={"Content-Disposition": f"inline; filename={fname}"},
    )


@api.get("/finance/export/excel")
def export_finance_excel(
    type: Optional[str] = Query(None),
    date_from: Optional[str] = Query(None),
    date_to: Optional[str] = Query(None),
    q: Optional[str] = Query(None),
    db: Session = Depends(get_db),
):
    from openpyxl import Workbook
    from openpyxl.styles import Alignment, Border, Font, PatternFill, Side
    from openpyxl.utils import get_column_letter

    report = _collect_finance_report(db, tx_type=type, date_from=date_from, date_to=date_to, q=q)
    now_dt = datetime.now()
    printed_str = now_dt.strftime("%d-%m-%Y %H:%M WIB")
    wb = Workbook()

    header_fill = PatternFill(start_color="065F46", end_color="065F46", fill_type="solid")
    total_fill = PatternFill(start_color="ECFDF5", end_color="ECFDF5", fill_type="solid")
    title_font = Font(name="Calibri", size=13, bold=True, color="064E3B")
    sub_font = Font(name="Calibri", size=10, italic=True, color="475569")
    header_font = Font(name="Calibri", size=10, bold=True, color="FFFFFF")
    body_font = Font(name="Calibri", size=10, color="0F172A")
    total_font = Font(name="Calibri", size=10, bold=True, color="065F46")
    thin_side = Side(style="thin", color="CBD5E1")
    border = Border(left=thin_side, right=thin_side, top=thin_side, bottom=thin_side)
    rp_format = '"Rp "#,##0'

    def write_sheet(ws, title_text: str, headers: list[str], rows: list[list], money_cols: list[int] = None, sum_cols: list[int] = None, extra_footer: list[list] = None):
        money_cols = money_cols or []
        sum_cols = sum_cols or []
        ncols = len(headers)

        ws.merge_cells(start_row=1, start_column=1, end_row=1, end_column=ncols)
        ws.cell(row=1, column=1, value=f"MASJID BUKIT GADING CISOKA - {title_text}").font = title_font
        ws.row_dimensions[1].height = 24

        ws.merge_cells(start_row=2, start_column=1, end_row=2, end_column=ncols)
        ws.cell(row=2, column=1, value=f"Periode: {report['period_label']} | Dicetak: {printed_str}").font = sub_font
        ws.row_dimensions[2].height = 18

        header_row = 4
        ws.row_dimensions[header_row].height = 24
        for col_idx, h in enumerate(headers, start=1):
            c = ws.cell(row=header_row, column=col_idx, value=h)
            c.font = header_font
            c.fill = header_fill
            c.border = border
            c.alignment = Alignment(horizontal="center", vertical="center", wrap_text=True)

        start_data = 5
        for r_offset, row_vals in enumerate(rows):
            r_idx = start_data + r_offset
            ws.row_dimensions[r_idx].height = 20
            for col_idx, val in enumerate(row_vals, start=1):
                c = ws.cell(row=r_idx, column=col_idx, value=val)
                c.font = body_font
                c.border = border
                if col_idx in money_cols and isinstance(val, (int, float)):
                    c.number_format = rp_format
                    c.alignment = Alignment(horizontal="right", vertical="center")
                else:
                    c.alignment = Alignment(horizontal="left", vertical="center", wrap_text=True)

        next_row = start_data + len(rows)
        if sum_cols and rows:
            ws.row_dimensions[next_row].height = 22
            for col_idx in range(1, ncols + 1):
                c = ws.cell(row=next_row, column=col_idx)
                c.fill = total_fill
                c.border = border
                c.font = total_font
                if col_idx == 1:
                    c.value = "TOTAL"
                    c.alignment = Alignment(horizontal="left", vertical="center")
                elif col_idx in sum_cols:
                    col_ltr = get_column_letter(col_idx)
                    c.value = f"=SUM({col_ltr}{start_data}:{col_ltr}{next_row - 1})"
                    if col_idx in money_cols:
                        c.number_format = rp_format
                    c.alignment = Alignment(horizontal="right", vertical="center")
            next_row += 1

        if extra_footer:
            for f_vals in extra_footer:
                ws.row_dimensions[next_row].height = 22
                for col_idx, val in enumerate(f_vals, start=1):
                    c = ws.cell(row=next_row, column=col_idx, value=val)
                    c.fill = total_fill
                    c.border = border
                    c.font = total_font
                    if col_idx in money_cols:
                        c.number_format = rp_format
                        c.alignment = Alignment(horizontal="right", vertical="center")
                next_row += 1

        ws.freeze_panes = f"A{start_data}"
        for col_idx in range(1, ncols + 1):
            col_ltr = get_column_letter(col_idx)
            max_len = len(str(headers[col_idx - 1]))
            for row_vals in rows:
                val = row_vals[col_idx - 1]
                s = f"Rp {val:,.0f}" if col_idx in money_cols and isinstance(val, (int, float)) else str(val or "")
                max_len = max(max_len, min(len(s), 46))
            ws.column_dimensions[col_ltr].width = max(max_len + 5, 14)

    # Sheet 1: Ringkasan Kas Operasional
    ws0 = wb.active
    ws0.title = "Ringkasan Kas"
    write_sheet(
        ws0,
        "RINGKASAN SALDO KAS OPERASIONAL",
        ["Pos Keuangan", "Jumlah (Rp)"],
        [
            ["Total Pemasukan Kas (Terverifikasi)", report["total_income"]],
            ["Total Pengeluaran Kas (Terverifikasi)", report["total_expense"]],
        ],
        money_cols=[2],
        extra_footer=[["Saldo Akhir Kas Operasional", "=B5-B6"]],
    )

    # Sheet 2: Mutasi Transaksi Kas
    ws1 = wb.create_sheet("Mutasi Transaksi Kas")
    tx_rows = [
        [
            t["transaction_date"],
            "Pemasukan" if t["type"] == "income" else "Pengeluaran",
            t["category_name"],
            t["description"],
            float(t["amount"]) if t["type"] == "income" else 0.0,
            float(t["amount"]) if t["type"] != "income" else 0.0,
            float(t["running_balance"]),
        ]
        for t in report["transactions_asc"]
    ]
    write_sheet(
        ws1,
        "RINCIAN MUTASI TRANSAKSI KAS",
        ["Tanggal", "Jenis", "Kategori", "Keterangan", "Pemasukan (Rp)", "Pengeluaran (Rp)", "Saldo Berjalan (Rp)"],
        tx_rows,
        money_cols=[5, 6, 7],
        sum_cols=[5, 6],
    )

    # Sheet 3: Rekap Per Kategori
    ws2 = wb.create_sheet("Rekap Per Kategori")
    cat_rows = [
        ["Pemasukan" if c["type"] == "income" else "Pengeluaran", c["category"], int(c["count"]), float(c["total"])]
        for c in report["category_summary"]
    ]
    write_sheet(
        ws2,
        "REKAPITULASI PER KATEGORI KAS",
        ["Jenis", "Kategori", "Jumlah Transaksi", "Total Nominal (Rp)"],
        cat_rows,
        money_cols=[4],
        sum_cols=[3, 4],
    )

    # Sheet 4: Dana Terikat / Amanah — UANG (Rp saja)
    rf = report["restricted_funds"]
    ws3 = wb.create_sheet("Dana Terikat (Uang)")
    q_dist_kg = float(rf["qurban"].get("total_distributed_kg", 0))
    q_dist_cnt = int(rf["qurban"].get("dist_count", 0))
    q_dist_pkgs = int(rf["qurban"].get("total_packages", 0))
    q_total_kg = float(rf["qurban"].get("total_meat_kg", 0))
    q_rem_kg = float(rf["qurban"].get("remaining_meat_kg", 0))
    q_animal_cnt = int(rf["qurban"].get("animal_count", 0))
    don_dist_total = float(rf["donations"].get("total_distributed", 0))
    don_rem_total = float(rf["donations"].get("remaining_amount", 0))
    rf_rows = [
        ["Kampanye Donasi Masjid (Total)", float(rf["donations"]["total_collected"]), don_dist_total, f"Sisa: Rp {don_rem_total:,.0f}"],
    ]
    for camp in rf["donations"].get("campaigns", []):
        rf_rows.append([f"  - {camp['title']}", float(camp["collected_amount"]), float(camp.get("disbursed_amount", 0)), f"Sisa: Rp {float(camp.get('remaining_amount', 0)):,.0f}"])
    rf_rows.extend([
        ["Dana Zakat (Uang)", float(rf["zakat"]["total_collected"]), float(rf["zakat"]["total_distributed"]), f"Sisa amanah: Rp {rf['zakat']['remaining_amount']:,.0f}"],
        ["Dana Qurban (Uang Pendaftaran)", float(rf["qurban"]["total_collected"]), 0.0, f"Dikonversi beli hewan ({q_animal_cnt} ekor, {rf['qurban']['participants_count']} peserta)"],
    ])
    write_sheet(
        ws3,
        "REKAPITULASI DANA TERIKAT / AMANAH - UANG (TERPISAH DARI KAS OPERASIONAL)",
        ["Program Dana Terikat (Uang)", "Terkumpul (Rp)", "Tersalurkan (Rp)", "Keterangan"],
        rf_rows,
        money_cols=[2, 3],
    )

    # Sheet 5: Distribusi Barang / Non-Tunai (kg & paket saja, tanpa format Rp)
    ws4 = wb.create_sheet("Distribusi Barang")
    z_rice_rem = float(rf["zakat"].get("rice_remaining_kg", 0))
    brg_rows = [
        ["Zakat Fitrah (Beras)", f"{rf['zakat']['rice_collected_kg']:.1f} kg", f"{rf['zakat']['rice_distributed_kg']:.1f} kg", f"Sisa: {z_rice_rem:.1f} kg"],
        ["Daging Qurban", f"{q_total_kg:.1f} kg ({q_animal_cnt} ekor)", f"{q_dist_kg:.1f} kg ({q_dist_pkgs} paket)" if q_dist_cnt > 0 else "0.0 kg", f"Sisa: {q_rem_kg:.1f} kg"],
    ]
    write_sheet(
        ws4,
        "REKAPITULASI DISTRIBUSI BARANG / NON-TUNAI (BERAS & DAGING QURBAN)",
        ["Jenis Barang", "Masuk / Stok", "Tersalurkan", "Sisa / Keterangan"],
        brg_rows,
        money_cols=[],
    )

    # Sheet 6: Rincian Distribusi Daging Qurban
    ws5 = wb.create_sheet("Distribusi Qurban")
    qd_rows = [
        [
            qd["distributed_at"],
            qd["recipient_name"],
            qd["recipient_address"],
            float(qd["weight_kg"]),
            int(qd["package_count"]),
        ]
        for qd in rf["qurban"].get("distributions", [])
    ]
    write_sheet(
        ws5,
        f"RINCIAN DISTRIBUSI DAGING QURBAN ({q_dist_cnt} PENYALURAN, {q_dist_kg:.1f} KG)",
        ["Tanggal", "Nama Penerima", "Alamat", "Berat (kg)", "Jumlah Paket"],
        qd_rows,
        money_cols=[],
        sum_cols=[4, 5],
    )

    # Sheet 7: Rincian Distribusi Zakat (Uang & Beras)
    ws6 = wb.create_sheet("Distribusi Zakat")
    zd_rows = [
        [
            zd["distributed_at"],
            zd["mustahik_name"],
            zd["asnaf_category"],
            float(zd["amount"]),
            float(zd["rice_kg"]),
        ]
        for zd in rf["zakat"].get("distributions", [])
    ]
    write_sheet(
        ws6,
        f"RINCIAN DISTRIBUSI ZAKAT ({len(zd_rows)} PENERIMA)",
        ["Tanggal", "Nama Mustahik", "Kategori / Asnaf", "Nominal Uang (Rp)", "Berat Beras (kg)"],
        zd_rows,
        money_cols=[4],
        sum_cols=[4, 5],
    )

    # Tambahkan blok tanda tangan di Sheet 1 (Ringkasan Kas)
    sign_date = _format_id_date(now_dt)
    sign_r = 11
    ws0.cell(row=sign_r, column=1, value=f"Cisoka, {sign_date}").font = body_font
    ws0.cell(row=sign_r + 1, column=1, value="Mengetahui,").font = body_font
    ws0.cell(row=sign_r + 1, column=2, value="Dibuat oleh,").font = body_font
    ws0.cell(row=sign_r + 2, column=1, value="Ketua DKM Masjid BGC").font = Font(name="Calibri", size=10, bold=True)
    ws0.cell(row=sign_r + 2, column=2, value="Bendahara Masjid BGC").font = Font(name="Calibri", size=10, bold=True)
    ws0.cell(row=sign_r + 6, column=1, value="( _______________________ )").font = body_font
    ws0.cell(row=sign_r + 6, column=2, value="( _______________________ )").font = body_font

    buf = io.BytesIO()
    wb.save(buf)
    buf.seek(0)
    fname = f"Laporan_Keuangan_MasjidBGC_{now_dt.strftime('%Y%m%d')}.xlsx"
    return StreamingResponse(
        buf,
        media_type="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
        headers={"Content-Disposition": f"attachment; filename={fname}"},
    )


app.include_router(api)

