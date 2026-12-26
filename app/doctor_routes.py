"""Doctor accounts and patient -> doctor access.

Access is a row in doctor_patient with is_active = 1 (the team's existing table).

A patient searches for a doctor by name and gives them access. A doctor sees only the
patients who gave them access, and only those patients' reports.
"""
from datetime import date
from functools import wraps

import pymysql
import pymysql.cursors
from flask import flash, jsonify, redirect, render_template, request, session, url_for
from werkzeug.security import generate_password_hash

from app.auth_utils import password_matches
from app.models import get_db_connection


def doctor_has_access(doctor_id, user_id):
    conn = get_db_connection()
    cursor = conn.cursor()
    try:
        cursor.execute("SELECT 1 FROM doctor_patient WHERE doctor_id = %s AND user_id = %s AND is_active = 1", (doctor_id, user_id))
        return cursor.fetchone() is not None
    finally:
        cursor.close()
        conn.close()


def doctor_required(f):
    @wraps(f)
    def wrapper(*args, **kwargs):
        if "doctor_id" not in session:
            if request.path.startswith("/api/"):
                return jsonify({"status": "error", "message": "Doctor login required"}), 401
            return redirect(url_for("doctor_login"))
        return f(*args, **kwargs)
    return wrapper


def patient_api_required(f):
    @wraps(f)
    def wrapper(*args, **kwargs):
        if "user_id" not in session:
            return jsonify({"status": "error", "message": "Not logged in"}), 401
        return f(*args, **kwargs)
    return wrapper


def _age(dob):
    if not dob:
        return None
    today = date.today()
    return today.year - dob.year - ((today.month, today.day) < (dob.month, dob.day))


def configure_doctor_routes(app):
    # ---------- doctor accounts ----------

    @app.route("/doctor/register", methods=["GET", "POST"])
    def doctor_register():
        if request.method == "GET":
            return render_template("doctor/doctor_registration.html")
        f = request.form
        required = ["first_name", "last_name", "specialization", "license_number", "email", "password"]
        if not all(f.get(k, "").strip() for k in required):
            return render_template("doctor/doctor_registration.html", error="Please fill in all required fields.")
        if len(f["password"]) < 8:
            return render_template("doctor/doctor_registration.html", error="Password must be at least 8 characters long.")
        if f["password"] != f.get("confirm_password"):
            return render_template("doctor/doctor_registration.html", error="Passwords do not match.")
        conn = get_db_connection()
        cursor = conn.cursor()
        try:
            cursor.execute("SELECT 1 FROM doctors WHERE email = %s", (f["email"].strip(),))
            if cursor.fetchone():
                return render_template("doctor/doctor_registration.html", error="This email is already registered.")
            cursor.execute("SELECT 1 FROM doctors WHERE license_number = %s", (f["license_number"].strip(),))
            if cursor.fetchone():
                return render_template("doctor/doctor_registration.html", error="This license number is already registered.")
            cursor.execute("""
                INSERT INTO doctors (first_name, last_name, specialization, license_number, hospital_affiliation, email, phone, password)
                VALUES (%s, %s, %s, %s, %s, %s, %s, %s)
            """, (f["first_name"].strip(), f["last_name"].strip(), f["specialization"].strip(), f["license_number"].strip(),
                  f.get("hospital_affiliation", "").strip() or None, f["email"].strip(), f.get("phone", "").strip() or None,
                  generate_password_hash(f["password"])))
            conn.commit()
            return render_template("doctor/doctor_registration.html", success=True)
        finally:
            cursor.close()
            conn.close()

    @app.route("/doctor/login", methods=["GET", "POST"])
    def doctor_login():
        if request.method == "GET":
            if "doctor_id" in session:
                return redirect(url_for("doctor_dashboard"))
            return render_template("doctor/doctor_login.html")
        email, password = request.form.get("email", "").strip(), request.form.get("password", "")
        conn = get_db_connection()
        cursor = conn.cursor(pymysql.cursors.DictCursor)
        try:
            cursor.execute("SELECT doctor_id, first_name, last_name, password FROM doctors WHERE email = %s", (email,))
            doctor = cursor.fetchone()
        finally:
            cursor.close()
            conn.close()
        if not password_matches(doctor, password):
            return render_template("doctor/doctor_login.html", error="Invalid email or password."), 401
        session.clear()   # a doctor session never carries a patient's user_id
        session["doctor_id"] = doctor["doctor_id"]
        session["doctor_name"] = f"Dr. {doctor['first_name']} {doctor['last_name']}"
        session.permanent = True
        return redirect(url_for("doctor_dashboard"))

    @app.route("/doctor/logout")
    def doctor_logout():
        session.clear()
        return redirect(url_for("doctor_login"))

    # ---------- doctor portal ----------

    @app.route("/doctor")
    @doctor_required
    def doctor_dashboard():
        conn = get_db_connection()
        cursor = conn.cursor(pymysql.cursors.DictCursor)
        try:
            cursor.execute("""
                SELECT u.user_id, u.first_name, u.last_name, u.gender, u.date_of_birth, a.relationship_start_date AS granted_at,
                       (SELECT COUNT(*) FROM reports r WHERE r.user_id = u.user_id) AS report_count,
                       (SELECT MAX(r.started_at) FROM reports r WHERE r.user_id = u.user_id) AS last_report
                FROM doctor_patient a JOIN users u ON u.user_id = a.user_id
                WHERE a.doctor_id = %s AND a.is_active = 1
                ORDER BY last_report IS NULL, last_report DESC, u.first_name
            """, (session["doctor_id"],))
            patients = cursor.fetchall()
        finally:
            cursor.close()
            conn.close()
        for p in patients:
            p["age"] = _age(p["date_of_birth"])
        return render_template("doctor/doctor_dashboard.html", patients=patients)

    @app.route("/doctor/patient/<int:user_id>")
    @doctor_required
    def doctor_patient(user_id):
        if not doctor_has_access(session["doctor_id"], user_id):
            flash("This patient has not given you access.", "danger")
            return redirect(url_for("doctor_dashboard"))
        conn = get_db_connection()
        cursor = conn.cursor(pymysql.cursors.DictCursor)
        try:
            cursor.execute("SELECT first_name, last_name, gender, date_of_birth FROM users WHERE user_id = %s", (user_id,))
            patient = cursor.fetchone()
        finally:
            cursor.close()
            conn.close()
        patient["age"] = _age(patient["date_of_birth"])
        return render_template("reports.html", doctor_view=True, patient_id=user_id, patient=patient)

    # ---------- patient side: find a doctor and give access ----------

    @app.route("/doctors")
    def my_doctors_page():
        if "user_id" not in session:
            return redirect(url_for("login"))
        return render_template("my_doctors.html")

    def _doctor_rows(cursor, user_id, where, args):
        cursor.execute(f"""
            SELECT d.doctor_id, d.first_name, d.last_name, d.specialization, d.hospital_affiliation AS hospital,
                   a.relationship_start_date AS granted_at, (a.user_id IS NOT NULL) AS has_access
            FROM doctors d
            LEFT JOIN doctor_patient a ON a.doctor_id = d.doctor_id AND a.user_id = %s AND a.is_active = 1
            WHERE {where}
            ORDER BY d.first_name, d.last_name
            LIMIT 20
        """, (user_id, *args))
        rows = cursor.fetchall()
        for r in rows:   # only public information: no email, phone or license number
            r["name"] = f"Dr. {r.pop('first_name')} {r.pop('last_name')}"
            r["has_access"] = bool(r["has_access"])
            r["granted_at"] = r["granted_at"].isoformat() if r["granted_at"] else None
        return rows

    @app.route("/api/doctors/search")
    @patient_api_required
    def api_search_doctors():
        q = request.args.get("q", "").strip()
        if len(q) < 2:
            return jsonify({"status": "error", "message": "Type at least 2 letters of the doctor's name."}), 400
        like = f"%{q}%"
        conn = get_db_connection()
        cursor = conn.cursor(pymysql.cursors.DictCursor)
        try:
            rows = _doctor_rows(cursor, session["user_id"],
                                "CONCAT(d.first_name, ' ', d.last_name) LIKE %s OR d.last_name LIKE %s", (like, like))
            return jsonify({"status": "success", "doctors": rows})
        finally:
            cursor.close()
            conn.close()

    @app.route("/api/my-doctors", methods=["GET", "POST"])
    @patient_api_required
    def api_my_doctors():
        user_id = session["user_id"]
        conn = get_db_connection()
        cursor = conn.cursor(pymysql.cursors.DictCursor)
        try:
            if request.method == "POST":
                doctor_id = (request.get_json(silent=True) or {}).get("doctor_id")
                cursor.execute("SELECT 1 FROM doctors WHERE doctor_id = %s", (doctor_id,))
                if not cursor.fetchone():
                    return jsonify({"status": "error", "message": "Doctor not found"}), 404
                cursor.execute("""
                    INSERT INTO doctor_patient (doctor_id, user_id, relationship_start_date, is_active)
                    VALUES (%s, %s, CURDATE(), 1)
                    ON DUPLICATE KEY UPDATE relationship_start_date = IF(is_active, relationship_start_date, CURDATE()), is_active = 1
                """, (doctor_id, user_id))
                conn.commit()
            rows = _doctor_rows(cursor, user_id, "a.user_id IS NOT NULL", ())
            return jsonify({"status": "success", "doctors": rows}), 201 if request.method == "POST" else 200
        finally:
            cursor.close()
            conn.close()

    @app.route("/api/my-doctors/<int:doctor_id>", methods=["DELETE"])
    @patient_api_required
    def api_remove_doctor(doctor_id):
        conn = get_db_connection()
        cursor = conn.cursor()
        try:
            # keep the row as history; is_active = 0 means no access
            cursor.execute("UPDATE doctor_patient SET is_active = 0 WHERE user_id = %s AND doctor_id = %s AND is_active = 1",
                           (session["user_id"], doctor_id))
            conn.commit()
            if cursor.rowcount == 0:
                return jsonify({"status": "error", "message": "This doctor does not have access"}), 404
            return jsonify({"status": "success"})
        finally:
            cursor.close()
            conn.close()
