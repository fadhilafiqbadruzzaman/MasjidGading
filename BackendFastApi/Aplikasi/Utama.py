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
from .Konfigurasi import APP_NAME, GOOGLE_CLIENT_ID, JWT_ALGORITHM, JWT_SECRET_KEY, MIDTRANS_SERVER_KEY
from .BasisData import get_db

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

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)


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
    return JSONResponse(
        status_code=500,
        content={
            "success": False,
            "message": f"Terjadi kesalahan server: {str(exc)}",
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
    assigned_to: int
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
        status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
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
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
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
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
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
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail="Format gambar harus JPG, PNG, WEBP, atau GIF.",
        )

    content = await photo.read()
    if len(content) > 5 * 1024 * 1024:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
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


@api.get("/events")
def list_events(
    per_page: int = Query(15, ge=1, le=100),
    include_past: bool = Query(False),
    db: Session = Depends(get_db),
):
    rows = db.execute(
        text(
            "SELECT e.id, e.title, e.description, e.location, e.event_date, "
            "TIME_FORMAT(e.event_time, '%H:%i:%s') AS event_time, "
            "e.organizer, e.capacity, e.before_image_path, e.after_image_path, "
            "CASE WHEN TIMESTAMP(e.event_date, COALESCE(e.event_time, '23:59:59')) < NOW() THEN 0 ELSE e.is_registration_open END AS is_registration_open, "
            "CASE WHEN TIMESTAMP(e.event_date, COALESCE(e.event_time, '23:59:59')) < NOW() AND e.status IN ('planned','ongoing') THEN 'completed' ELSE e.status END AS status, "
            "(SELECT COUNT(*) FROM PendaftaranKegiatan er WHERE er.event_id = e.id AND er.status = 'registered') AS active_registrations_count "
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
        if not include_past and is_done:
            continue
        items.append(d)
    return ok({"data": items})


@api.get("/events/{event_id}")
def show_event(event_id: int, db: Session = Depends(get_db)):
    row = db.execute(
        text(
            "SELECT id, title, description, location, event_date, "
            "TIME_FORMAT(event_time, '%H:%i:%s') AS event_time, "
            "organizer, capacity, is_registration_open, status "
            "FROM Kegiatan WHERE id = :id AND deleted_at IS NULL"
        ),
        {"id": event_id},
    ).mappings().first()
    if not row:
        raise HTTPException(status_code=404, detail="Kegiatan tidak ditemukan.")
    return ok(dict(row))


@api.post("/events/{event_id}/register")
def register_event(
    event_id: int,
    current_user: dict = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    event = db.execute(
        text("SELECT id, is_registration_open, capacity FROM Kegiatan WHERE id = :id AND deleted_at IS NULL"),
        {"id": event_id},
    ).mappings().first()
    if not event:
        raise HTTPException(status_code=404, detail="Kegiatan tidak ditemukan.")
    if not event["is_registration_open"]:
        raise HTTPException(status_code=422, detail="Pendaftaran kegiatan belum dibuka atau sudah ditutup.")

    active_count = db.execute(
        text("SELECT COUNT(*) FROM PendaftaranKegiatan WHERE event_id = :eid AND status = 'registered'"),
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
            "SELECT id, title, description, target_amount, collected_amount, start_date, end_date, image_path, "
            "before_image_path, after_image_path, admin_id, created_at, updated_at, "
            "CASE WHEN (end_date IS NOT NULL AND end_date < CURDATE()) OR collected_amount >= target_amount THEN 'completed' ELSE status END AS status "
            "FROM KampanyeDonasi WHERE deleted_at IS NULL "
            "ORDER BY id DESC LIMIT :limit"
        ),
        {"limit": per_page},
    ).mappings().all()
    items = []
    for r in rows:
        d = dict(r)
        is_done = d["status"] != "active" or float(d["collected_amount"] or 0) >= float(d["target_amount"] or 1)
        d["is_completed"] = bool(is_done)
        if not include_completed and is_done:
            continue
        items.append(d)
    return ok({"data": items})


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


@api.get("/donations/{order_id}/invoice")
def donation_invoice_pdf(order_id: str, db: Session = Depends(get_db)):
    from fpdf import FPDF

    row = db.execute(
        text(
            "SELECT d.*, c.title AS campaign_title, u.name AS donor_name, u.email AS donor_email "
            "FROM Donasi d "
            "LEFT JOIN KampanyeDonasi c ON c.id = d.campaign_id "
            "LEFT JOIN Pengguna u ON u.id = d.user_id "
            "WHERE d.midtrans_order_id = :oid LIMIT 1"
        ),
        {"oid": order_id},
    ).mappings().first()
    if not row:
        raise HTTPException(status_code=404, detail="Invoice donasi tidak ditemukan.")

    def safe(v):
        return str(v if v is not None else "-").encode("latin-1", "replace").decode("latin-1")

    pdf = FPDF()
    pdf.add_page()
    pdf.set_font("Times", "B", 14)
    pdf.cell(0, 8, "BUKTI DONASI - MASJID BUKIT GADING CISOKA", align="C", new_x="LMARGIN", new_y="NEXT")
    pdf.set_font("Times", "", 10)
    pdf.cell(0, 6, f"Dicetak: {datetime.now().strftime('%d-%m-%Y %H:%M WIB')}", align="C", new_x="LMARGIN", new_y="NEXT")
    pdf.ln(4)
    pdf.line(pdf.l_margin, pdf.get_y(), pdf.w - pdf.r_margin, pdf.get_y())
    pdf.ln(6)

    items = [
        ("Order ID", row["midtrans_order_id"]),
        ("Nama Donatur", row["donor_name"]),
        ("Email", row["donor_email"]),
        ("Kampanye Donasi", row["campaign_title"]),
        ("Nominal Donasi", f"Rp {float(row['amount'] or 0):,.0f}".replace(",", ".")),
        ("Metode Pembayaran", str(row["payment_method"] or "-").upper()),
        ("Status Pembayaran", str(row["payment_status"] or "-").upper()),
        ("Tanggal", str(row["paid_at"] or row["created_at"] or "-")),
        ("Catatan / Doa", row["notes"] or "-"),
    ]
    for k, v in items:
        pdf.set_font("Times", "B", 10)
        pdf.cell(55, 7, safe(k), border=1)
        pdf.set_font("Times", "", 10)
        pdf.cell(0, 7, safe(v), border=1, new_x="LMARGIN", new_y="NEXT")

    pdf.ln(10)
    pdf.set_font("Times", "I", 10)
    pdf.cell(0, 6, "Jazakumullahu khairan katsiran atas infaq/donasi yang telah diberikan.", align="C", new_x="LMARGIN", new_y="NEXT")

    buf = io.BytesIO(bytes(pdf.output()))
    return StreamingResponse(
        buf,
        media_type="application/pdf",
        headers={"Content-Disposition": f"inline; filename=Invoice_{order_id}.pdf"},
    )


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

    don_collected = float(don_period["total_amount"] or 0)
    if not d_from and not d_to and don_collected == 0:
        don_collected = float(camp_row["total_collected"] or 0)

    zakat_collected = float(zakat_in["total_amount"] or 0)
    zakat_distributed = float(zakat_out["total_amount"] or 0)
    zakat_rice_in = float(zakat_in["total_rice_kg"] or 0)
    zakat_rice_out = float(zakat_out["total_rice_kg"] or 0)
    qurban_collected = float(qurban_in["total_amount"] or 0)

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
            },
            "zakat": {
                "tx_count": int(zakat_in["tx_count"] or 0),
                "dist_count": int(zakat_out["dist_count"] or 0),
                "total_collected": zakat_collected,
                "total_distributed": zakat_distributed,
                "remaining_amount": zakat_collected - zakat_distributed,
                "rice_collected_kg": zakat_rice_in,
                "rice_distributed_kg": zakat_rice_out,
            },
            "qurban": {
                "participants_count": int(qurban_in["participants_count"] or 0),
                "total_shares": int(qurban_in["total_shares"] or 0),
                "total_collected": qurban_collected,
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
    ztype = str(payload.get("type") or "fitrah").lower()
    if ztype not in ("fitrah", "maal"):
        ztype = "fitrah"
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
    try:
        total_rice = float(payload.get("total_rice_kg") or 0)
    except (TypeError, ValueError):
        total_rice = 0.0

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


@api.get("/zakat/{order_id}/invoice")
def zakat_invoice_pdf(order_id: str, db: Session = Depends(get_db)):
    row = db.execute(text("SELECT * FROM TransaksiZakat WHERE order_id = :oid LIMIT 1"), {"oid": order_id}).mappings().first()
    if not row:
        raise HTTPException(status_code=404, detail="Invoice zakat tidak ditemukan.")
    return _build_simple_invoice_pdf(
        "BUKTI PEMBAYARAN ZAKAT - MASJID BUKIT GADING CISOKA",
        [
            ("Order ID", row["order_id"]),
            ("Nama Muzakki", row["payer_name"]),
            ("Jenis Zakat", str(row["type"] or "-").upper()),
            ("Jumlah Jiwa", str(row["number_of_souls"] or 1)),
            ("Nominal (Rp)", f"Rp {float(row['total_amount'] or 0):,.0f}".replace(",", ".")),
            ("Beras (kg)", f"{float(row['total_rice_kg'] or 0):.1f} kg"),
            ("Metode Pembayaran", str(row["payment_method"] or "-").upper()),
            ("Status", str(row["payment_status"] or "-").upper()),
            ("Tanggal", str(row["paid_at"] or row["created_at"] or "-")),
        ],
        "Semoga Allah menerima zakat yang ditunaikan dan memberikan keberkahan.",
        f"Invoice_{order_id}.pdf",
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


@api.get("/qurban/{order_id}/invoice")
def qurban_invoice_pdf(order_id: str, db: Session = Depends(get_db)):
    row = db.execute(
        text(
            "SELECT ps.*, pk.name AS package_name FROM PesertaQurbanKomprehensif ps "
            "LEFT JOIN PaketQurban pk ON pk.id = ps.qurban_package_id WHERE ps.order_id = :oid LIMIT 1"
        ),
        {"oid": order_id},
    ).mappings().first()
    if not row:
        raise HTTPException(status_code=404, detail="Invoice qurban tidak ditemukan.")
    return _build_simple_invoice_pdf(
        "BUKTI PENDAFTARAN QURBAN - MASJID BUKIT GADING CISOKA",
        [
            ("Order ID", row["order_id"]),
            ("Nama Shohibul Qurban", row["participant_name"]),
            ("Paket Qurban", row["package_name"]),
            ("Jumlah Bagian", str(row["shares_count"])),
            ("Total (Rp)", f"Rp {float(row['total_amount'] or 0):,.0f}".replace(",", ".")),
            ("Metode Pembayaran", str(row["payment_method"] or "-").upper()),
            ("Status", str(row["payment_status"] or "-").upper()),
            ("Tanggal", str(row["paid_at"] or row["created_at"] or "-")),
        ],
        "Jazakumullahu khairan atas partisipasi ibadah qurban Anda.",
        f"Invoice_{order_id}.pdf",
    )


@api.post("/social-programs/{program_id}/apply")
def apply_social_program(
    program_id: int,
    body: SocialApplyRequest,
    current_user: dict = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    prog = db.execute(text("SELECT id, title FROM ProgramSosial WHERE id = :id LIMIT 1"), {"id": program_id}).mappings().first()
    if not prog:
        raise HTTPException(status_code=404, detail="Program sosial tidak ditemukan.")
    applicant = (body.applicant_name or "").strip()
    reason = (body.reason or "").strip()
    if not applicant or not reason:
        raise HTTPException(status_code=422, detail="Nama pemohon dan alasan pengajuan wajib diisi.")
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
    return ok([dict(r) for r in rows])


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
    aid = int(payload["animal_id"]) if payload.get("animal_id") else None
    db.execute(text("UPDATE PesertaQurbanKomprehensif SET animal_id=:aid WHERE id=:id"), {"aid": aid, "id": part_id})
    db.commit()
    return ok(None, "Hewan qurban peserta berhasil ditetapkan.")


@api.post("/admin/qurban-distributions")
def admin_create_qurban_distribution(payload: dict, user: dict = Depends(require_admin), db: Session = Depends(get_db)):
    aid = int(payload["animal_id"]) if payload.get("animal_id") else None
    db.execute(
        text(
            "INSERT INTO DistribusiQurbanKomprehensif (animal_id, recipient_name, recipient_address, weight_kg, package_count, distributed_at, officer_name, notes) "
            "VALUES (:aid, :rname, :raddr, :weight, :pcnt, :dat, :officer, :notes)"
        ),
        {
            "aid": aid,
            "rname": payload.get("recipient_name", ""),
            "raddr": payload.get("recipient_address", ""),
            "weight": float(payload.get("weight_kg") or 0),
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
            "weight": float(payload.get("weight_kg") or 0),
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


@api.get("/admin/qurban-participants")
def admin_list_qurban_participants(current_user: dict = Depends(get_current_user), db: Session = Depends(get_db)):
    _require_roles(current_user, ("super_admin",))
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


@api.post("/admin/social-programs")
def admin_create_social_program(body: SocialProgramRequest, current_user: dict = Depends(get_current_user), db: Session = Depends(get_db)):
    _require_roles(current_user, ("super_admin",))
    allowed = ("planning", "pending", "active", "in_progress", "completed", "cancelled")
    status_value = body.status if body.status in allowed else "active"
    end_d = body.end_date.strip() if body.end_date and body.end_date.strip() else None
    now = datetime.utcnow()
    res = db.execute(text("INSERT INTO ProgramSosial (title, description, budget, status, end_date, is_published, admin_id, created_at, updated_at) VALUES (:title,:description,:budget,:status,:end_date,1,:uid,:now,:now)"), {"title":body.title,"description":body.description,"budget":body.budget,"status":status_value,"end_date":end_d,"uid":current_user["id"],"now":now})
    db.commit()
    return ok({"id":res.lastrowid}, message="Program bansos berhasil dibuat.", status_code=201)


@api.put("/admin/social-programs/{program_id}")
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


@api.post("/admin/social-applications/{application_id}/review")
def admin_review_social_application(application_id: int, body: SocialReviewRequest, current_user: dict = Depends(get_current_user), db: Session = Depends(get_db)):
    _require_roles(current_user, ("super_admin",))
    allowed = ("pending", "approved", "rejected", "completed")
    status_value = body.status if body.status in allowed else "pending"
    now = datetime.utcnow()
    app_row = db.execute(
        text(
            "SELECT ps.*, pr.title AS program_name FROM PengajuanSosial ps "
            "LEFT JOIN ProgramSosial pr ON pr.id = ps.program_id WHERE ps.id = :id"
        ),
        {"id": application_id},
    ).mappings().first()
    db.execute(
        text("UPDATE PengajuanSosial SET status=:status, notes=:notes, reviewed_by=:uid, reviewed_at=:now, updated_at=:now WHERE id=:id"),
        {"status": status_value, "notes": body.notes, "uid": current_user["id"], "now": now, "id": application_id},
    )
    ref_tag = f"BANSOS_APP_{application_id}"
    if status_value in ("approved", "completed") and app_row and float(app_row.get("requested_amount") or 0) > 0:
        exists_tx = db.execute(text("SELECT id FROM Transaksi WHERE notes=:ref AND deleted_at IS NULL LIMIT 1"), {"ref": ref_tag}).scalar()
        if not exists_tx:
            cat_id = db.execute(text("SELECT id FROM KategoriTransaksi WHERE type='expense' ORDER BY id ASC LIMIT 1")).scalar() or 1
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


@api.post("/admin/announcements")
def admin_create_announcement(body: AnnouncementAdminRequest, current_user: dict = Depends(get_current_user), db: Session = Depends(get_db)):
    _require_roles(current_user,("super_admin",)); now=datetime.utcnow(); pub=now if body.status=="published" else None
    exp = body.expires_at.strip() if body.expires_at and body.expires_at.strip() else None
    res=db.execute(text("INSERT INTO Pengumuman (title,content,status,is_pinned,expires_at,published_at,admin_id,created_at,updated_at) VALUES (:title,:content,:status,:pin,:exp,:pub,:uid,:now,:now)"),{"title":body.title,"content":body.content,"status":body.status if body.status in ("draft","published","completed","archived") else "published","pin":1 if body.is_pinned else 0,"exp":exp,"pub":pub,"uid":current_user["id"],"now":now}); db.commit()
    return ok({"id":res.lastrowid},message="Warta berhasil dibuat.",status_code=201)

@api.put("/admin/announcements/{announcement_id}")
def admin_update_announcement(announcement_id:int,body:AnnouncementAdminRequest,current_user:dict=Depends(get_current_user),db:Session=Depends(get_db)):
    _require_roles(current_user,("super_admin",)); now=datetime.utcnow()
    exp = body.expires_at.strip() if body.expires_at and body.expires_at.strip() else None
    db.execute(text("UPDATE Pengumuman SET title=:title,content=:content,status=:status,is_pinned=:pin,expires_at=:exp,published_at=CASE WHEN :status='published' THEN COALESCE(published_at,:now) ELSE NULL END,updated_at=:now WHERE id=:id"),{"title":body.title,"content":body.content,"status":body.status,"pin":1 if body.is_pinned else 0,"exp":exp,"now":now,"id":announcement_id}); db.commit(); return ok(message="Warta berhasil diperbarui.")

@api.delete("/admin/announcements/{announcement_id}")
def admin_delete_announcement(announcement_id:int,current_user:dict=Depends(get_current_user),db:Session=Depends(get_db)):
    _require_roles(current_user,("super_admin",)); db.execute(text("UPDATE Pengumuman SET deleted_at=:now,updated_at=:now WHERE id=:id"),{"now":datetime.utcnow(),"id":announcement_id}); db.commit(); return ok(message="Warta berhasil dihapus.")

@api.post("/admin/events")
def admin_create_event(body:EventAdminRequest,current_user:dict=Depends(get_current_user),db:Session=Depends(get_db)):
    _require_roles(current_user,("super_admin",)); now=datetime.utcnow()
    st = body.status if body.status in ("planned","ongoing","completed","cancelled") else "planned"
    res=db.execute(text("INSERT INTO Kegiatan (title,description,location,event_date,event_time,organizer,capacity,is_registration_open,status,admin_id,created_at,updated_at) VALUES (:title,:description,:location,:date,:time,:organizer,:capacity,:reg_open,:status,:uid,:now,:now)"),{"title":body.title,"description":body.description,"location":body.location,"date":body.event_date,"time":body.event_time,"organizer":body.organizer,"capacity":body.capacity,"reg_open":1 if body.is_registration_open else 0,"status":st,"uid":current_user["id"],"now":now}); db.commit(); return ok({"id":res.lastrowid},message="Kegiatan berhasil dibuat.",status_code=201)

@api.put("/admin/events/{event_id}")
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
    db.execute(text("UPDATE PendaftaranKegiatan SET status=:st, updated_at=:now WHERE id=:id"), {"st": st, "now": datetime.utcnow(), "id": reg_id})
    db.commit()
    return ok(None, "Status kehadiran pendaftar diperbarui.")


@api.delete("/admin/event-registrations/{reg_id}")
def admin_delete_event_registration(reg_id: int, current_user: dict = Depends(get_current_user), db: Session = Depends(get_db)):
    _require_roles(current_user, ("super_admin",))
    db.execute(text("DELETE FROM PendaftaranKegiatan WHERE id=:id"), {"id": reg_id})
    db.commit()
    return ok(None, "Pendaftar berhasil dihapus dari kegiatan.")


@api.post("/admin/upload-before-after")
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
        "event": "Kegiatan",
        "campaign": "KampanyeDonasi",
        "report": "LaporanFasilitas",
        "bansos": "ProgramSosial",
    }
    tbl = table_map.get(entity.strip().lower())
    if not tbl:
        raise HTTPException(status_code=422, detail="Entity tidak valid.")
    col = "before_image_path" if kind.strip().lower() == "before" else "after_image_path"
    ext = os.path.splitext(file.filename or "")[1].lower()
    if ext not in (".jpg", ".jpeg", ".png", ".webp", ".gif"):
        raise HTTPException(status_code=422, detail="Format gambar harus JPG, PNG, WEBP, atau GIF.")
    content = await file.read()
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

@api.post("/admin/donation-campaigns")
def admin_create_campaign(body: CampaignAdminRequest, current_user: dict = Depends(get_current_user), db: Session = Depends(get_db)):
    _require_roles(current_user,("super_admin",)); now=datetime.utcnow()
    st = body.status if body.status in ("active","completed","cancelled") else "active"
    res=db.execute(text("INSERT INTO KampanyeDonasi (title,description,target_amount,collected_amount,start_date,end_date,status,admin_id,created_at,updated_at) VALUES (:title,:description,:target,0,:start,:end,:status,:uid,:now,:now)"),{"title":body.title,"description":body.description,"target":body.target_amount,"start":body.start_date,"end":body.end_date,"status":st,"uid":current_user["id"],"now":now}); db.commit(); return ok({"id":res.lastrowid},message="Kampanye berhasil dibuat.",status_code=201)

@api.put("/admin/donation-campaigns/{campaign_id}")
def admin_update_campaign(campaign_id:int,body:CampaignAdminRequest,current_user:dict=Depends(get_current_user),db:Session=Depends(get_db)):
    _require_roles(current_user,("super_admin",))
    st = body.status if body.status in ("active","completed","cancelled") else "active"
    db.execute(text("UPDATE KampanyeDonasi SET title=:title,description=:description,target_amount=:target,start_date=:start,end_date=:end,status=:status,updated_at=:now WHERE id=:id"),{"title":body.title,"description":body.description,"target":body.target_amount,"start":body.start_date,"end":body.end_date,"status":st,"now":datetime.utcnow(),"id":campaign_id}); db.commit(); return ok(message="Kampanye berhasil diperbarui.")

@api.delete("/admin/donation-campaigns/{campaign_id}")
def admin_delete_campaign(campaign_id:int,current_user:dict=Depends(get_current_user),db:Session=Depends(get_db)):
    _require_roles(current_user,("super_admin",))
    db.execute(text("DELETE FROM Donasi WHERE campaign_id=:id"),{"id":campaign_id})
    db.execute(text("UPDATE KampanyeDonasi SET deleted_at=:now,updated_at=:now WHERE id=:id"),{"now":datetime.utcnow(),"id":campaign_id}); db.commit(); return ok(message="Kampanye berhasil dihapus.")

@api.post("/admin/transactions")
def admin_create_transaction(body:TransactionAdminRequest,current_user:dict=Depends(get_current_user),db:Session=Depends(get_db)):
    _require_roles(current_user,("super_admin",)); now=datetime.utcnow(); res=db.execute(text("INSERT INTO Transaksi (type,category_id,description,amount,transaction_date,status,admin_id,created_by,notes,created_at,updated_at) VALUES (:type,:category,:description,:amount,:date,'verified',:uid,:uid,:notes,:now,:now)"),{"type":body.type,"category":body.category_id,"description":body.description,"amount":body.amount,"date":body.transaction_date,"uid":current_user["id"],"notes":body.notes,"now":now}); db.commit(); return ok({"id":res.lastrowid},message="Transaksi berhasil dicatat.",status_code=201)

@api.put("/admin/transactions/{transaction_id}")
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

@api.post("/admin/tasks")
def admin_create_task(body:TaskAdminRequest,current_user:dict=Depends(get_current_user),db:Session=Depends(get_db)):
    _require_roles(current_user,("super_admin",)); now=datetime.utcnow(); res=db.execute(text("INSERT INTO TugasPemeliharaan (title,description,location,priority,status,assigned_to,assigned_by,due_date,created_at,updated_at) VALUES (:title,:description,:location,:priority,'pending',:assigned,:uid,:due,:now,:now)"),{"title":body.title,"description":body.description,"location":body.location,"priority":body.priority,"assigned":body.assigned_to,"uid":current_user["id"],"due":body.due_date,"now":now}); db.commit(); return ok({"id":res.lastrowid},message="Tugas berhasil dibuat.",status_code=201)

@api.put("/admin/tasks/{task_id}")
def admin_update_task(task_id:int,body:TaskAdminRequest,current_user:dict=Depends(get_current_user),db:Session=Depends(get_db)):
    _require_roles(current_user,("super_admin",))
    db.execute(text("UPDATE TugasPemeliharaan SET title=:title,description=:description,location=:location,priority=:priority,assigned_to=:assigned,due_date=:due,updated_at=:now WHERE id=:id"),{"title":body.title,"description":body.description,"location":body.location,"priority":body.priority,"assigned":body.assigned_to,"due":body.due_date,"now":datetime.utcnow(),"id":task_id})
    db.commit()
    return ok(message="Tugas berhasil diperbarui.")

@api.delete("/admin/tasks/{task_id}")
def admin_delete_task(task_id:int,current_user:dict=Depends(get_current_user),db:Session=Depends(get_db)):
    _require_roles(current_user,("super_admin",)); db.execute(text("DELETE FROM TugasPemeliharaan WHERE id=:id"),{"id":task_id}); db.commit(); return ok(message="Tugas berhasil dihapus.")

@api.post("/admin/users/{user_id}/ban")
def admin_ban_user(user_id:int,body:UserBanAdminRequest,current_user:dict=Depends(get_current_user),db:Session=Depends(get_db)):
    _require_roles(current_user,("super_admin",)); db.execute(text("UPDATE Pengguna SET banned_until=:until,updated_at=:now WHERE id=:id"),{"until":datetime.utcnow()+timedelta(days=max(0,body.days)) if body.days>0 else None,"now":datetime.utcnow(),"id":user_id}); db.commit(); return ok(message="Status pengguna berhasil diperbarui.")

@api.delete("/admin/users/{user_id}")
def admin_delete_user(user_id:int,current_user:dict=Depends(get_current_user),db:Session=Depends(get_db)):
    _require_roles(current_user,("super_admin",)); db.execute(text("UPDATE Pengguna SET deleted_at=:now,updated_at=:now WHERE id=:id"),{"now":datetime.utcnow(),"id":user_id}); db.commit(); return ok(message="Pengguna berhasil dihapus.")

@api.put("/admin/users/{user_id}/role")
def admin_update_user_role(user_id:int,body:UserRoleAdminRequest,current_user:dict=Depends(get_current_user),db:Session=Depends(get_db)):
    _require_roles(current_user,("super_admin",)); role=body.role
    if role not in ("jamaah","marbot","super_admin"): raise HTTPException(status_code=422,detail="Role tidak valid.")
    db.execute(text("UPDATE Pengguna SET role=:role,updated_at=:now WHERE id=:id"),{"role":role,"now":datetime.utcnow(),"id":user_id}); db.commit(); return ok(message="Role pengguna berhasil diperbarui.")

@api.get("/admin/overview")
def admin_overview(current_user: dict = Depends(get_current_user), db: Session = Depends(get_db)):
    _require_roles(current_user, ("super_admin",))
    data = {
        "users": db.execute(text("SELECT COUNT(*) FROM Pengguna WHERE deleted_at IS NULL")).scalar() or 0,
        "announcements": db.execute(text("SELECT COUNT(*) FROM Pengumuman WHERE deleted_at IS NULL")).scalar() or 0,
        "events": db.execute(text("SELECT COUNT(*) FROM Kegiatan WHERE deleted_at IS NULL")).scalar() or 0,
        "campaigns": db.execute(text("SELECT COUNT(*) FROM KampanyeDonasi WHERE deleted_at IS NULL")).scalar() or 0,
        "social_programs": db.execute(text("SELECT COUNT(*) FROM ProgramSosial")).scalar() or 0,
        "tasks": db.execute(text("SELECT COUNT(*) FROM TugasPemeliharaan WHERE deleted_at IS NULL")).scalar() or 0,
        "facility_reports": db.execute(text("SELECT COUNT(*) FROM LaporanFasilitas")).scalar() or 0,
    }
    income = db.execute(text("SELECT COALESCE(SUM(amount),0) FROM Transaksi WHERE type='income' AND deleted_at IS NULL")).scalar() or 0
    expense = db.execute(text("SELECT COALESCE(SUM(amount),0) FROM Transaksi WHERE type='expense' AND deleted_at IS NULL")).scalar() or 0
    data.update({"income": float(income), "expense": float(expense), "balance": float(income) - float(expense)})
    return ok(data)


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
    if ext not in (".jpg", ".jpeg", ".png", ".webp"):
        raise HTTPException(status_code=422, detail="Format foto harus JPG, PNG, atau WEBP.")
    content = await file.read()
    if len(content) > 5 * 1024 * 1024:
        raise HTTPException(status_code=422, detail="Ukuran foto maksimal 5 MB.")

    fname = f"report_{report_id}_{kind}_{uuid.uuid4().hex[:8]}{ext}"
    dest = os.path.join(STORAGE_DIR, "reports", fname)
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
    rows = db.execute(text("SELECT r.*, u.name AS reporter_name FROM LaporanFasilitas r LEFT JOIN Pengguna u ON u.id=r.reported_by ORDER BY r.id DESC")).mappings().all()
    return ok([dict(r) for r in rows])


@api.put("/admin/facility-reports/{report_id}/status")
@api.post("/admin/facility-reports/{report_id}/status")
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

    row = db.execute(text("SELECT id, title FROM LaporanFasilitas WHERE id = :id"), {"id": report_id}).mappings().first()
    if not row:
        raise HTTPException(status_code=404, detail="Laporan fasilitas tidak ditemukan.")

    now = datetime.utcnow()
    db.execute(
        text(
            "UPDATE LaporanFasilitas SET "
            "status = :st, "
            "notes = COALESCE(:notes, notes), "
            "acknowledged_by = CASE WHEN :st IN ('acknowledged','in_progress','resolved') THEN COALESCE(acknowledged_by, :uid) ELSE acknowledged_by END, "
            "resolved_by = CASE WHEN :st = 'resolved' THEN :uid ELSE resolved_by END, "
            "after_image_path = COALESCE(:after_img, after_image_path), "
            "updated_at = :now "
            "WHERE id = :id"
        ),
        {
            "st": new_status,
            "notes": body.notes,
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
            "SELECT d.*, u.name AS donor_name, u.email AS donor_email, c.title AS campaign_title, "
            "CASE WHEN (c.end_date IS NOT NULL AND c.end_date < CURDATE()) OR c.collected_amount >= c.target_amount THEN 'completed' ELSE c.status END AS campaign_status "
            "FROM Donasi d LEFT JOIN Pengguna u ON u.id=d.user_id "
            "INNER JOIN KampanyeDonasi c ON c.id=d.campaign_id AND c.deleted_at IS NULL "
            "ORDER BY d.id DESC"
        )
    ).mappings().all()
    return ok([dict(r) for r in rows])


@api.delete("/admin/donations/{donation_id}")
def admin_delete_donation(donation_id: int, current_user: dict = Depends(get_current_user), db: Session = Depends(get_db)):
    _require_roles(current_user, ("super_admin",))
    row = db.execute(text("SELECT campaign_id FROM Donasi WHERE id=:id"), {"id": donation_id}).mappings().first()
    db.execute(text("DELETE FROM Donasi WHERE id=:id"), {"id": donation_id})
    if row and row["campaign_id"]:
        db.execute(
            text(
                "UPDATE KampanyeDonasi SET collected_amount = ("
                "SELECT COALESCE(SUM(amount), 0) FROM Donasi WHERE campaign_id = :cid AND payment_status = 'paid'"
                ") WHERE id = :cid"
            ),
            {"cid": row["campaign_id"]},
        )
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
            "WHERE er.event_id = :event_id AND er.status = 'registered' "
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
def export_report_pdf(db: Session = Depends(get_db)):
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
def export_report_excel(db: Session = Depends(get_db)):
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
        ("Saldo Awal Periode", rp(report["opening_balance"]), False),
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
    section_title("4. REKAPITULASI DANA TERIKAT / AMANAH (TERPISAH DARI KAS OPERASIONAL)")
    rf_cols = [("Program Dana Terikat", usable_w - 108, "L"), ("Terkumpul", 36, "R"), ("Tersalurkan", 36, "R"), ("Keterangan", 36, "L")]
    pdf.set_fill_color(6, 95, 70)
    pdf.set_text_color(255, 255, 255)
    pdf.set_font("Times", "B", 8.5)
    for h_txt, w, al in rf_cols:
        pdf.cell(w, 6.5, h_txt, border=1, align=al, fill=True)
    pdf.ln()
    pdf.set_text_color(15, 23, 42)
    pdf.set_font("Times", "", 8.5)
    rf_rows = [
        ("Kampanye Donasi Masjid", rp(rf["donations"]["total_collected"]), "-", f"{rf['donations']['campaign_count']} kampanye aktif"),
        ("Dana Zakat (Uang)", rp(rf["zakat"]["total_collected"]), rp(rf["zakat"]["total_distributed"]), f"Sisa: {rp(rf['zakat']['remaining_amount'])}"),
        ("Dana Zakat (Beras)", f"{rf['zakat']['rice_collected_kg']:.1f} kg", f"{rf['zakat']['rice_distributed_kg']:.1f} kg", f"{rf['zakat']['tx_count']} trx / {rf['zakat']['dist_count']} salur"),
        ("Dana Qurban", rp(rf["qurban"]["total_collected"]), "-", f"{rf['qurban']['participants_count']} peserta ({rf['qurban']['total_shares']} bagian)"),
    ]
    for prog, col_in, col_out, note in rf_rows:
        pdf.cell(rf_cols[0][1], 6, safe_txt(prog, 40), border=1)
        pdf.cell(rf_cols[1][1], 6, safe_txt(col_in, 24), border=1, align="R")
        pdf.cell(rf_cols[2][1], 6, safe_txt(col_out, 24), border=1, align="R")
        pdf.cell(rf_cols[3][1], 6, safe_txt(note, 26), border=1)
        pdf.ln()
    pdf.set_font("Times", "I", 8)
    pdf.set_text_color(71, 85, 105)
    pdf.cell(0, 5, "Catatan: Sesuai standar akuntansi masjid (ISAK 35), dana terikat (Zakat, Qurban, Kampanye) dicatat terpisah dari Kas Operasional.", new_x="LMARGIN", new_y="NEXT")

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
        headers={"Content-Disposition": f"attachment; filename={fname}"},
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
            ["Saldo Awal Periode", report["opening_balance"]],
            ["Total Pemasukan Kas (Terverifikasi)", report["total_income"]],
            ["Total Pengeluaran Kas (Terverifikasi)", report["total_expense"]],
        ],
        money_cols=[2],
        extra_footer=[["Saldo Akhir Kas Operasional", "=B5+B6-B7"]],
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

    # Sheet 4: Dana Terikat / Amanah (ISAK 35)
    rf = report["restricted_funds"]
    ws3 = wb.create_sheet("Dana Terikat (Amanah)")
    rf_rows = [
        ["Kampanye Donasi Masjid", rf["donations"]["total_collected"], 0.0, f"{rf['donations']['campaign_count']} kampanye aktif"],
        ["Dana Zakat (Uang)", rf["zakat"]["total_collected"], rf["zakat"]["total_distributed"], f"Sisa amanah: Rp {rf['zakat']['remaining_amount']:,.0f}"],
        ["Dana Zakat (Beras)", f"{rf['zakat']['rice_collected_kg']:.1f} kg", f"{rf['zakat']['rice_distributed_kg']:.1f} kg", f"{rf['zakat']['tx_count']} trx masuk / {rf['zakat']['dist_count']} salur"],
        ["Dana Qurban", rf["qurban"]["total_collected"], 0.0, f"{rf['qurban']['participants_count']} peserta ({rf['qurban']['total_shares']} bagian)"],
    ]
    write_sheet(
        ws3,
        "REKAPITULASI DANA TERIKAT / AMANAH (TERPISAH DARI KAS OPERASIONAL)",
        ["Program Dana Terikat", "Terkumpul", "Tersalurkan", "Keterangan"],
        rf_rows,
        money_cols=[2, 3],
    )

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

