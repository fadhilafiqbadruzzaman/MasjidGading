#!/usr/bin/env python3
"""
Suite Pengujian Otomatis Ekosistem Masjid BGC (TDD Red-Green-Refactor & Regression).
Non-destruktif: tidak menghapus data pengguna yang ada; setiap data uji sementara
berawalan AUDIT_TDD_ selalu dibersihkan pada blok finally.
"""
import json
import subprocess
import sys
import urllib.error
import urllib.parse
import urllib.request

API = "http://127.0.0.1:8000/api"
WEB = "http://127.0.0.1:8088"


def http_call(url: str, method: str = "GET", data=None, token: str = None, headers: dict = None):
    hdrs = dict(headers or {})
    if token:
        hdrs["Authorization"] = f"Bearer {token}"
    body = None
    if data is not None:
        if isinstance(data, (dict, list)):
            body = json.dumps(data).encode("utf-8")
            hdrs.setdefault("Content-Type", "application/json")
        elif isinstance(data, bytes):
            body = data
        else:
            body = str(data).encode("utf-8")
    req = urllib.request.Request(url, data=body, headers=hdrs, method=method)
    try:
        resp = urllib.request.urlopen(req, timeout=15)
        raw = resp.read()
        try:
            parsed = json.loads(raw.decode("utf-8"))
        except Exception:
            parsed = None
        return resp.status, dict(resp.headers), raw, parsed
    except urllib.error.HTTPError as e:
        raw = e.read()
        try:
            parsed = json.loads(raw.decode("utf-8"))
        except Exception:
            parsed = None
        return e.code, dict(e.headers), raw, parsed


def run_suite():
    passed = 0
    failed = 0
    failures = []

    def check(name: str, cond: bool, detail: str = ""):
        nonlocal passed, failed
        if cond:
            passed += 1
            print(f"  [PASS] {name}")
        else:
            failed += 1
            failures.append((name, detail))
            print(f"  [FAIL] {name} -> {detail}")

    print("=== RUNNING ECOSYSTEM TDD & INTEGRATION SUITE ===")

    test_email = "audit_tdd_jamaah@masjid-bgc.test"
    jamaah_token = None
    created_test_user_id = None

    try:
        # 1. Public Transparency endpoint (Mobile Jejak Amanah)
        st, _, _, body = http_call(f"{API}/transparency")
        check("T01 GET /api/transparency returns 200 list", st == 200 and isinstance((body or {}).get("data"), list), f"HTTP {st} {body}")

        # 2. Security: Operational report export MUST require admin/marbot auth (not 200 unauthenticated)
        st_op_pdf, _, _, _ = http_call(f"{API}/reports/export/pdf")
        st_op_xls, _, _, _ = http_call(f"{API}/reports/export/excel")
        check("T02 SEC-01 /api/reports/export/pdf rejects unauthenticated (401)", st_op_pdf == 401, f"HTTP {st_op_pdf}")
        check("T03 SEC-01 /api/reports/export/excel rejects unauthenticated (401)", st_op_xls == 401, f"HTTP {st_op_xls}")

        # 3. Public Finance export remains accessible (200)
        st_fin_pdf, _, raw_pdf, _ = http_call(f"{API}/finance/export/pdf")
        st_fin_xls, _, raw_xls, _ = http_call(f"{API}/finance/export/excel")
        check("T04 Public /api/finance/export/pdf valid PDF", st_fin_pdf == 200 and raw_pdf[:5] == b"%PDF-", f"HTTP {st_fin_pdf}")
        check("T05 Public /api/finance/export/excel valid XLSX", st_fin_xls == 200 and raw_xls[:2] == b"PK", f"HTTP {st_fin_xls}")

        # 4. Register temporary Jamaah & test Jamaah/Mobile endpoints + RBAC
        st_reg, _, _, reg_body = http_call(
            f"{API}/register",
            method="POST",
            data={
                "name": "AUDIT_TDD_Jamaah",
                "email": test_email,
                "phone": "081299998888",
                "password": "AuditUser123!",
                "password_confirmation": "AuditUser123!",
                "address": "Blok Audit No 1 Cisoka",
            },
        )
        if st_reg == 201 and (reg_body or {}).get("data", {}).get("user", {}).get("id"):
            created_test_user_id = int(reg_body["data"]["user"]["id"])
        if st_reg == 422 and "sudah digunakan" in json.dumps(reg_body or {}):
            st_reg, _, _, reg_body = http_call(
                f"{API}/login",
                method="POST",
                data={"email": test_email, "password": "AuditUser123!"},
            )
            if st_reg == 200 and (reg_body or {}).get("data", {}).get("user", {}).get("id"):
                created_test_user_id = int(reg_body["data"]["user"]["id"])
        check("T06 Jamaah register/login succeeds", st_reg in (200, 201) and bool((reg_body or {}).get("data", {}).get("token")), f"HTTP {st_reg} {reg_body}")
        if reg_body and reg_body.get("data", {}).get("token"):
            jamaah_token = reg_body["data"]["token"]

        if jamaah_token:
            # Mobile facility reports GET /api/marbot/facility-reports
            st_mfr, _, _, b_mfr = http_call(f"{API}/marbot/facility-reports", token=jamaah_token)
            check("T07 Mobile GET /api/marbot/facility-reports returns 200", st_mfr == 200 and isinstance((b_mfr or {}).get("data"), list), f"HTTP {st_mfr} {b_mfr}")

            # Jamaah forbidden from /api/marbot/tasks and /api/reports/export/pdf
            st_mt_forbid, _, _, _ = http_call(f"{API}/marbot/tasks", token=jamaah_token)
            check("T08 RBAC Jamaah forbidden from GET /api/marbot/tasks (403)", st_mt_forbid == 403, f"HTTP {st_mt_forbid}")

            st_rep_forbid, _, _, _ = http_call(f"{API}/reports/export/pdf", token=jamaah_token)
            check("T09 SEC-01 Jamaah forbidden from /api/reports/export/pdf (403)", st_rep_forbid == 403, f"HTTP {st_rep_forbid}")

            # Mobile preset avatar update via POST /api/profile/avatar JSON OR PUT /api/profile
            st_av, _, _, b_av = http_call(
                f"{API}/profile",
                method="PUT",
                token=jamaah_token,
                data={"avatar": "https://api.dicebear.com/7.x/bottts/png?seed=UstadzBGC"},
            )
            check("T10 Mobile preset avatar update via PUT /api/profile", st_av == 200 and (b_av or {}).get("data", {}).get("avatar", "").startswith("https://"), f"HTTP {st_av} {b_av}")

        # 5. Missing Admin/Marbot routes check (without token should return 401, NOT 404/405!)
        admin_routes = [
            ("GET", "/marbot/tasks"),
            ("GET", "/qurban/registrations"),
            ("POST", "/admin/zakat-distributions"),
            ("PUT", "/admin/zakat-transactions/999999/status?status=paid"),
            ("PUT", "/admin/donations/999999/status?status=success"),
            ("PUT", "/admin/qurban-participants/999999/status?status=paid"),
        ]
        for idx, (m, path) in enumerate(admin_routes, start=11):
            st_r, _, _, _ = http_call(f"{API}{path}", method=m, data={} if m in ("POST", "PUT") else None)
            check(f"T{idx:02d} Route {m} /api{path.split('?')[0]} exists & requires auth (401)", st_r == 401, f"HTTP {st_r} (expected 401, got 404/405 if missing)")

        # 6. Web root http://127.0.0.1:8088/ serves PHP portal (not blank Flutter index.html)
        st_root, _, raw_root, _ = http_call(f"{WEB}/")
        root_txt = raw_root.decode("utf-8", "replace")
        check("T17 Web root / serves Masjid BGC PHP Portal (not Flutter placeholder)", st_root == 200 and "Website &amp; Portal Digital Masjid" in root_txt and "$FLUTTER_BASE_HREF" not in root_txt, f"HTTP {st_root}")
    finally:
        if created_test_user_id is not None:
            try:
                subprocess.run(
                    [
                        "docker", "exec", "masjidgading_db",
                        "mariadb", "-u", "masjid_user", "-pmasjid_password_2024", "masjid_bgc",
                        "-e",
                        f"DELETE FROM LogAktivitas WHERE user_id = {created_test_user_id}; "
                        f"DELETE FROM Pengguna WHERE id = {created_test_user_id} AND email = '{test_email}';",
                    ],
                    stdout=subprocess.DEVNULL,
                    stderr=subprocess.DEVNULL,
                    check=False,
                )
            except Exception:
                pass

    print(f"\n=== SUMMARY: {passed} PASSED, {failed} FAILED ===")
    return 0 if failed == 0 else 1


if __name__ == "__main__":
    sys.exit(run_suite())

