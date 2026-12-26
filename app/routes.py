from flask import request, jsonify, render_template, url_for, session, Flask, redirect, flash
from app.models import get_db_connection
import pymysql
import json
from app.TemperatureMonitor import TemperatureMonitor # Updated version
from app.Oximeter import Oximeter # Updated version
from app.ECGClassifier import ECGClassifier
from app.reports import find_problems, save_report, heart_rate_status
from app.doctor_routes import doctor_has_access
from app.auth_utils import password_matches
from datetime import datetime, date, timedelta
from functools import wraps
import re
from werkzeug.security import generate_password_hash

import pymysql.cursors

# Initialize sensor classes
temp_monitor = TemperatureMonitor()
oximeter = Oximeter()
ecg_classifier = ECGClassifier(model_filename="ecg_arrhythmia_rf_model.pkl")

# A device counts as connected if it sent data within this many seconds
DEVICE_CONNECTED_SECONDS = 15
DEVICE_KEY_PATTERN = re.compile(r"^HX-[0-9A-F]{6}$")

# Decorator to check if user is logged in
def login_required(f):
    @wraps(f)
    def decorated_function(*args, **kwargs):
        if "user_id" not in session:
            if request.path.startswith("/api/"):
                return jsonify({"status": "error", "message": "Not logged in"}), 401
            flash("Please log in to access this page.", "warning")
            return redirect(url_for("login"))
        return f(*args, **kwargs)
    return decorated_function

def configure_routes(app):
    @app.route("/")
    def index():
        return render_template("index.html")

    @app.route("/profile-info")
    @login_required
    def profile_info():
        user_id = session.get("user_id")
        conn = None
        cursor = None
        user_data = None
        try:
            conn = get_db_connection()
            cursor = conn.cursor(pymysql.cursors.DictCursor)
            cursor.execute("SELECT first_name, last_name, date_of_birth, gender, email, phone, address, height_cm, weight_kg, bmi FROM users WHERE user_id = %s", (user_id,))
            user_data = cursor.fetchone()
            if user_data and user_data.get("date_of_birth"):
                 user_data["date_of_birth"] = user_data["date_of_birth"].strftime("%Y-%m-%d") # Format date for display
        except Exception as e:
            print(f"Error fetching profile info: {e}")
            flash("Could not load profile information.", "danger")
        finally:
            if cursor: cursor.close()
            if conn: conn.close()
        
        # Use the user-provided template
        return render_template("profile_info.html", user=user_data)

    @app.route("/edit-profile", methods=["GET", "POST"])
    @login_required
    def edit_profile():
        user_id = session.get("user_id")
        conn = None
        cursor = None

        if request.method == "POST":
            data_form = request.form
            # Basic validation (add more as needed)
            required = ["first_name", "last_name", "date_of_birth", "gender", "email", "height_cm", "weight_kg"]
            if not all(data_form.get(field) for field in required):
                flash("Please fill in all required fields.", "danger")
                # Fetch data again for GET part of the template rendering
                try:
                    conn = get_db_connection()
                    cursor = conn.cursor(pymysql.cursors.DictCursor)
                    cursor.execute("SELECT first_name, last_name, date_of_birth, gender, email, phone, address, height_cm, weight_kg FROM users WHERE user_id = %s", (user_id,))
                    user_data = cursor.fetchone()
                    if user_data and user_data.get("date_of_birth"):
                        user_data["date_of_birth"] = user_data["date_of_birth"].strftime("%Y-%m-%d")
                except Exception as e:
                    print(f"Error fetching profile data for re-render: {e}")
                    user_data = None # Prevent error in template if fetch fails
                finally:
                    if cursor: cursor.close()
                    if conn: conn.close()
                return render_template("edit_profile.html", user=user_data)

            try:
                height_cm = float(data_form["height_cm"])
                weight_kg = float(data_form["weight_kg"])
                if height_cm <= 0 or weight_kg <= 0:
                     raise ValueError("Height and weight must be positive.")
                height_m = height_cm / 100
                bmi = round(weight_kg / (height_m * height_m), 2)

                conn = get_db_connection()
                cursor = conn.cursor()
                cursor.execute("""
                    UPDATE users SET 
                    first_name = %s, last_name = %s, date_of_birth = %s, gender = %s, 
                    email = %s, phone = %s, address = %s, height_cm = %s, weight_kg = %s, bmi = %s
                    WHERE user_id = %s
                """, (
                    data_form["first_name"], data_form["last_name"], data_form["date_of_birth"], 
                    data_form["gender"], data_form["email"], data_form.get("phone"), 
                    data_form.get("address"), height_cm, weight_kg, bmi, user_id
                ))
                conn.commit()
                flash("Profile updated successfully!", "success")
                # Update session name if changed
                session["user_name"] = f"{data_form['first_name']} {data_form['last_name']}"
                session["user_email"] = data_form["email"]
                return redirect(url_for("profile_info"))
            except ValueError as ve:
                 flash(f"Invalid input: {ve}", "danger")
            except pymysql.Error as db_error:
                if conn: conn.rollback()
                print(f"Database error updating profile: {db_error}")
                flash("Database error. Could not update profile.", "danger")
            except Exception as e:
                if conn: conn.rollback()
                print(f"Error updating profile: {e}")
                flash("An unexpected error occurred. Could not update profile.", "danger")
            finally:
                if cursor: cursor.close()
                if conn: conn.close()
        
        # GET request: Fetch current user data to populate the form
        user_data = None
        try:
            conn = get_db_connection()
            cursor = conn.cursor(pymysql.cursors.DictCursor)
            cursor.execute("SELECT first_name, last_name, date_of_birth, gender, email, phone, address, height_cm, weight_kg FROM users WHERE user_id = %s", (user_id,))
            user_data = cursor.fetchone()
            if user_data and user_data.get("date_of_birth"):
                 user_data["date_of_birth"] = user_data["date_of_birth"].strftime("%Y-%m-%d") # Format for input type=date
        except Exception as e:
            print(f"Error fetching profile data for edit: {e}")
            flash("Could not load profile data for editing.", "danger")
        finally:
            if cursor: cursor.close()
            if conn: conn.close()

        # Use the user-provided template
        return render_template("edit_profile.html", user=user_data)

    @app.route("/dashboard")
    @login_required
    def dashboard():
        # Pass user name to dashboard template if needed
        return render_template("Dashboard.html", user_name=session.get("user_name"))

    @app.route("/bmi")
    @login_required # Assuming BMI calculation might be user-specific or needs login
    def bmi():
        return render_template("bmi.html")

  
    @app.route("/register", methods=["GET", "POST"])
    def register():
        if request.method == "GET":
            return render_template("register.html")
        
        data_form = request.form
        required_fields = [
            "first_name", "last_name", "date_of_birth", "gender", 
            "email", "password", "height_cm", "weight_kg"
        ]
        
        # Validate required fields
        for field in required_fields:
            if not data_form.get(field):
                flash(f"{field.replace('_', ' ').title()} is required", "danger")
                return render_template("register.html", form_data=data_form)
        
        # Validate password length
        password = data_form["password"]
        if len(password) < 8:
            flash("Password must be at least 8 characters long.", "danger")
            return render_template("register.html", form_data=data_form)

        try:
            # Convert and validate numeric fields
            height_cm = float(data_form["height_cm"])
            weight_kg = float(data_form["weight_kg"])
            
            if height_cm <= 0 or weight_kg <= 0:
                flash("Height and weight must be positive numbers", "danger")
                return render_template("register.html", form_data=data_form)
                
            # Calculate BMI
            height_m = height_cm / 100
            bmi = round(weight_kg / (height_m * height_m), 2)
    
            # Validate age (at least 13 years old)
            dob = datetime.strptime(data_form["date_of_birth"], "%Y-%m-%d").date()
            min_age_date = date.today() - timedelta(days=365*13 + 3)  # Approx 13 years
            if dob > min_age_date:
                flash("You must be at least 13 years old to register", "danger")
                return render_template("register.html", form_data=data_form)
    
        except ValueError as e:
            flash("Invalid input format for numeric or date fields", "danger")
            return render_template("register.html", form_data=data_form)
    
        try:
            conn = get_db_connection()
        except pymysql.Error as db_error:
            print(f"Database connection error during registration: {db_error}")
            flash("Database error. Please try again.", "danger")
            return render_template("register.html", form_data=data_form)
        cursor = conn.cursor()
    
        try:
            # Check if email exists
            cursor.execute("SELECT email FROM users WHERE email = %s", (data_form["email"],))
            if cursor.fetchone():
                flash("Email is already registered", "danger")
                return render_template("register.html", form_data=data_form)
    
            # Insert new user with calculated BMI (password stored hashed)
            cursor.execute("""
                INSERT INTO users 
                (first_name, last_name, date_of_birth, gender, email, phone, address, 
                 password, height_cm, weight_kg, bmi) 
                VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s)
            """, (
                data_form["first_name"],
                data_form["last_name"],
                data_form["date_of_birth"],
                data_form["gender"],
                data_form["email"],
                data_form.get("phone"),
                data_form.get("address"),
                generate_password_hash(password),
                height_cm,
                weight_kg,
                bmi
            ))
    
            conn.commit()
            flash("Registration successful! Please log in.", "success")
            return redirect(url_for("login")) # Redirect to login after successful registration
    
        except pymysql.Error as db_error:
            conn.rollback()
            print(f"Database error during registration: {db_error}")
            flash("Database error. Please try again.", "danger")
            return render_template("register.html", form_data=data_form)
        except Exception as e:
            conn.rollback()
            print(f"Error during registration: {e}")
            flash("Something went wrong. Please try again.", "danger")
            return render_template("register.html", form_data=data_form)
        finally:
            cursor.close()
            conn.close()
    

    @app.route("/login", methods=["GET", "POST"])
    def login():
        if request.method == "GET":
            # If already logged in, redirect to dashboard
            if 'user_id' in session:
                return redirect(url_for('dashboard'))
            return render_template("login.html")

        email = request.form.get("email")
        password = request.form.get("password")

        if not email or not password:
            flash("Email and password are required", "danger")
            return render_template("login.html"), 400
        
        # Password length validation (as requested)
        if len(password) < 8:
            flash("Password must be at least 8 characters long.", "danger") # Provide feedback
            return render_template("login.html"), 401 # Use 401 for auth failure

        conn = None
        cursor = None
        try:
            conn = get_db_connection()
            cursor = conn.cursor(pymysql.cursors.DictCursor)

            # Get user including password from database
            cursor.execute("""
                SELECT user_id, first_name, last_name, email, password
                FROM users 
                WHERE email = %s
            """, (email,))

            user = cursor.fetchone()

            # Check if user exists and password matches
            if not password_matches(user, password):
                flash("Invalid email or password", "danger") # Specific error message
                return render_template("login.html"), 401

            # Create session
            session.clear()
            session["user_id"] = user["user_id"]
            session["user_name"] = f"{user['first_name']} {user['last_name']}"
            session["user_email"] = user["email"]
            session.permanent = True # Make session permanent (lasts longer)

            # Redirect to index page as requested by user
            return redirect(url_for("index")) 

        except pymysql.Error as db_error:
            print(f"Database error during login: {db_error}")
            flash("Database error. Please try again.", "danger")
            return render_template("login.html"), 500
        except Exception as e:
            print(f"Unexpected error during login: {e}")
            flash("Login failed. Please try again.", "danger")
            return render_template("login.html"), 500
        finally:
            if cursor: cursor.close()
            if conn: conn.close()   
            
    @app.route("/logout")
    @login_required
    def logout():
        session.clear()
        flash("You have been logged out.", "info")
        # Redirect to login page as requested by user
        return redirect(url_for("login"))

    # --- API Routes --- (Keep existing API routes below)

    @app.route("/api/sensor", methods=["POST"])
    def receive_sensor_data():
        # Expecting JSON data from read.py (which gets it from ESP32)
        # Example: {"ecg": [...], "bpm": 75, "spo2": 98, "temp": 36.5, "user_id": 1 (optional)}
        data = request.json 
        if not data:
            return jsonify({"status": "error", "message": "No JSON data received"}), 400

        print(f"Received sensor data: {data}")

        # A linked device identifies its owner; otherwise fall back to the session or an explicit user_id
        device_key = str(data.get("device_key") or "").strip().upper()
        user_id = None
        if not device_key:
            user_id = session.get("user_id") or data.get("user_id")
            if user_id is None:
                return jsonify({"status": "error", "message": "Missing device_key or user_id"}), 400
        
        # Validate required fields from the ESP32 JSON payload
        required_keys = ["ecg", "bpm", "spo2", "temp"]
        if not all(key in data for key in required_keys):
            missing_keys = [key for key in required_keys if key not in data]
            return jsonify({"status": "error", "message": f"Missing required data fields: {', '.join(missing_keys)}"}), 400

        conn = get_db_connection()
        if not conn:
            return jsonify({"status": "error", "message": "Database connection failed"}), 500
        cursor = conn.cursor()
        ml_output = None # Initialize ml_output

        try:
            if device_key:
                cursor.execute("SELECT user_id FROM devices WHERE device_key = %s", (device_key,))
                row = cursor.fetchone()
                if not row:
                    return jsonify({"status": "error", "message": f"Device {device_key} is not linked to an account. Add it on the Connect your device page."}), 403
                user_id = row[0]
                cursor.execute("UPDATE devices SET last_seen = NOW() WHERE device_key = %s", (device_key,))

            # Process ECG data with ML model
            ecg_raw_data = data["ecg"]
            pulse_rate = data.get("bpm") # Use BPM from ESP32 as heart_rate
            temperature_value = data.get("temp")
            spo2_value = data.get("spo2")

            # A data problem is not a heart problem, so it never creates a cardiac alert (is_abnormal False)
            def data_error(name, advice):
                return {"status": "Error", "class_name": name, "is_abnormal": False,
                        "suggestions": [{"type": "System", "finding": "ECG Data Error", "advice": advice}]}

            if not (isinstance(ecg_raw_data, list) and all(isinstance(x, (int, float)) for x in ecg_raw_data)):
                ecg_raw_data = []
                ml_output = data_error("Data Format Error", "Received ECG data in an unexpected format.")
            elif not 375 <= len(ecg_raw_data) <= 5000:
                ml_output = data_error("ECG Segment Length Error",
                                       f"Received {len(ecg_raw_data)} ECG samples; send 3-40 seconds (375-5000 samples at 125 Hz).")
            else:
                ml_output = ecg_classifier.classify_ecg(ecg_raw_data)
            
            ecg_str = json.dumps([round(val, 4) for val in ecg_raw_data])
            db_rhythm_status = "Abnormal" if ml_output["status"] != "Normal" else "Normal"
            ml_suggestions_json = json.dumps(ml_output.get("suggestions", []))
            class_name = ml_output.get("class_name", "N/A")

            cursor.execute("""
                INSERT INTO ecg_readings 
                (user_id, heart_rate, reading_data, result_status, class_name, ml_suggestions) 
                VALUES (%s, %s, %s, %s, %s, %s)
            """, (user_id, pulse_rate, ecg_str, db_rhythm_status, class_name, ml_suggestions_json))
            ecg_reading_id = cursor.lastrowid
            
            if ml_output.get("is_abnormal", False):
                disease_type = f"Cardiac Abnormality: {class_name}" if class_name != "N/A" else "Cardiac Abnormality"
                cursor.execute("INSERT INTO diseases (user_id, disease_type) VALUES (%s, %s)", (user_id, disease_type))

            # Process temperature data
            temp_status = temp_monitor.check_value(temperature_value)
            cursor.execute("INSERT INTO temperature_readings (user_id, temperature_value, status) VALUES (%s, %s, %s)", (user_id, temperature_value, temp_status))
            if temp_status == "Abnormal":
                cursor.execute("INSERT INTO diseases (user_id, disease_type) VALUES (%s, %s)", (user_id, "Temperature Abnormality"))

            # Process SpO2 data
            spo2_status = oximeter.check_value(spo2_value)
            cursor.execute("INSERT INTO oximeter_readings (user_id, oxygen_level, status) VALUES (%s, %s, %s)", (user_id, spo2_value, spo2_status))
            if spo2_status == "Abnormal":
                cursor.execute("INSERT INTO diseases (user_id, disease_type) VALUES (%s, %s)", (user_id, "Oxygen Level Abnormality"))

            # Heart rate (60-100 BPM)
            if heart_rate_status(pulse_rate) == "Abnormal":
                cursor.execute("INSERT INTO diseases (user_id, disease_type) VALUES (%s, %s)", (user_id, "Heart Rate Abnormality"))

            # Short incident report of anything that went wrong in this batch
            problems = find_problems(ml_output, pulse_rate, spo2_value, temperature_value)
            if problems:
                save_report(cursor, user_id, device_key, problems, ml_output, pulse_rate, spo2_value, temperature_value, ecg_reading_id)

            conn.commit()
            return jsonify({"status": "success", "message": "Data processed successfully", "ml_analysis": ml_output})
            
        except Exception as e:
            conn.rollback()
            print(f"Error in receive_sensor_data: {e}")
            return jsonify({"status": "error", "message": str(e)}), 500
        finally:
            cursor.close()
            conn.close()

    @app.route("/api/ml_analysis_results", methods=["GET"])
    @login_required # Secure this endpoint
    def get_ml_analysis_results():
        user_id = session["user_id"] # Use logged-in user's ID
        limit = request.args.get("limit", 5, type=int)

        conn = get_db_connection()
        if not conn:
            return jsonify({"status": "error", "message": "Database connection failed"}), 500
        cursor = conn.cursor(pymysql.cursors.DictCursor)

        try:
            cursor.execute("""
                SELECT recording_time, heart_rate, result_status, class_name, ml_suggestions 
                FROM ecg_readings 
                WHERE user_id = %s AND ml_suggestions IS NOT NULL
                ORDER BY recording_time DESC 
                LIMIT %s
            """, (user_id, limit))
            results = cursor.fetchall()
            for result in results:
                if result["ml_suggestions"]:
                    try:
                        result["ml_suggestions"] = json.loads(result["ml_suggestions"])
                    except json.JSONDecodeError:
                        result["ml_suggestions"] = [{"type": "Error", "finding": "Data Error", "advice": "Could not parse suggestions."}]
                if result["recording_time"]:
                     result["recording_time"] = result["recording_time"].isoformat()
            return jsonify({"status": "success", "data": results})
        except Exception as e:
            print(f"Error in get_ml_analysis_results: {e}")
            return jsonify({"status": "error", "message": str(e)}), 500
        finally:
            cursor.close()
            conn.close()

    @app.route("/api/ecg", methods=["GET"])
    @login_required # Secure this endpoint
    def get_ecg_data():
        user_id = session["user_id"] # Use logged-in user's ID
        limit = int(request.args.get("limit", 1)) # Fetch only the latest for the main ECG chart
        conn = get_db_connection()
        cursor = conn.cursor(pymysql.cursors.DictCursor)
        try:
            cursor.execute("""
                SELECT recording_time, heart_rate, result_status as rhythm_status, class_name, reading_data 
                FROM ecg_readings 
                WHERE user_id = %s 
                ORDER BY recording_time DESC 
                LIMIT %s
            """, (user_id, limit))
            data = cursor.fetchall()
            for row in data:
                if row["recording_time"]:
                    row["recording_time"] = row["recording_time"].isoformat()
                if row["reading_data"]:
                    try:
                        row["reading_data"] = json.loads(row["reading_data"])
                    except json.JSONDecodeError:
                        row["reading_data"] = [] 
            return jsonify({"ecg_readings": data})
        except Exception as e:
            print(f"Error in get_ecg_data: {e}")
            return jsonify({"status": "error", "message": str(e)}), 500
        finally:
            cursor.close()
            conn.close()

    @app.route("/api/vitals_history", methods=["GET"])
    @login_required # Secure this endpoint
    def get_vitals_history():
        user_id = session["user_id"] # Use logged-in user's ID
        limit = request.args.get("limit", 20, type=int)
        conn = get_db_connection()
        if not conn: return jsonify({"status": "error", "message": "DB connection failed"}),500
        cursor = conn.cursor(pymysql.cursors.DictCursor)
        try:
            # Fetch HR from ecg_readings
            cursor.execute("SELECT recording_time, heart_rate FROM ecg_readings WHERE user_id = %s ORDER BY recording_time DESC LIMIT %s", (user_id, limit))
            hr_data = cursor.fetchall()
            # Fetch SpO2 from oximeter_readings
            cursor.execute("SELECT recording_time, oxygen_level FROM oximeter_readings WHERE user_id = %s ORDER BY recording_time DESC LIMIT %s", (user_id, limit))
            spo2_data = cursor.fetchall()
            # Fetch Temp from temperature_readings
            cursor.execute("SELECT recording_time, temperature_value FROM temperature_readings WHERE user_id = %s ORDER BY recording_time DESC LIMIT %s", (user_id, limit))
            temp_data = cursor.fetchall()

            # Combine and format data (simplified merge)
            vitals = {}
            for row in hr_data: vitals.setdefault(row['recording_time'].isoformat(), {})['hr'] = row['heart_rate']
            for row in spo2_data: vitals.setdefault(row['recording_time'].isoformat(), {})['spo2'] = row['oxygen_level']
            for row in temp_data: vitals.setdefault(row['recording_time'].isoformat(), {})['temp'] = float(row['temperature_value']) if row['temperature_value'] is not None else None
            
            # Oldest first, one array per series, as Dashboard.html expects
            times = sorted(vitals)
            history = {
                "timestamps": [datetime.fromisoformat(t).strftime("%H:%M:%S") for t in times],
                "heart_rates": [vitals[t].get('hr') for t in times],
                "spo2_levels": [vitals[t].get('spo2') for t in times],
                "temperatures": [vitals[t].get('temp') for t in times],
            }
            return jsonify({"status": "success", "history": history})
        except Exception as e:
            print(f"Error in get_vitals_history: {e}")
            return jsonify({"status": "error", "message": str(e)}), 500
        finally:
            cursor.close()
            conn.close()

    @app.route("/api/diseases", methods=["GET"])
    @login_required
    def get_diseases():
        user_id = session["user_id"]
        limit = request.args.get("limit", 5, type=int)
        conn = get_db_connection()
        cursor = conn.cursor(pymysql.cursors.DictCursor)
        try:
            cursor.execute("""
                SELECT disease_type, `time`
                FROM diseases
                WHERE user_id = %s
                ORDER BY `time` DESC
                LIMIT %s
            """, (user_id, limit))
            diseases = cursor.fetchall()
            for row in diseases:
                row["time"] = row["time"].isoformat()
            return jsonify({"status": "success", "diseases": diseases})
        except Exception as e:
            print(f"Error in get_diseases: {e}")
            return jsonify({"status": "error", "message": str(e)}), 500
        finally:
            cursor.close()
            conn.close()

    # --- Devices (used by the "Connect your device" page on the website and in the app) ---

    @app.route("/devices")
    @login_required
    def devices_page():
        return render_template("devices.html", connected_seconds=DEVICE_CONNECTED_SECONDS)

    @app.route("/api/devices", methods=["GET", "POST"])
    @login_required
    def api_devices():
        user_id = session["user_id"]
        conn = get_db_connection()
        cursor = conn.cursor(pymysql.cursors.DictCursor)
        try:
            if request.method == "POST":
                data = request.get_json(silent=True) or {}
                key = str(data.get("device_key") or "").strip().upper()
                name = str(data.get("device_name") or "").strip() or "My HealthX device"
                if not DEVICE_KEY_PATTERN.match(key):
                    return jsonify({"status": "error", "message": "Device ID must look like HX-1A2B3C (shown on the device's screen at startup)."}), 400
                cursor.execute("SELECT user_id FROM devices WHERE device_key = %s", (key,))
                owner = cursor.fetchone()
                if owner:
                    mine = owner["user_id"] == user_id
                    return jsonify({"status": "error", "message": "This device is already in your list." if mine else "This device is linked to another account."}), 409
                cursor.execute("INSERT INTO devices (user_id, device_key, device_name) VALUES (%s, %s, %s)", (user_id, key, name[:100]))
                conn.commit()
            cursor.execute(f"""
                SELECT device_id, device_key, device_name, created_at, last_seen,
                       (last_seen IS NOT NULL AND TIMESTAMPDIFF(SECOND, last_seen, NOW()) <= {DEVICE_CONNECTED_SECONDS}) AS connected
                FROM devices WHERE user_id = %s ORDER BY created_at
            """, (user_id,))
            devices = cursor.fetchall()
            for d in devices:
                d["connected"] = bool(d["connected"])
                for k in ("created_at", "last_seen"):
                    d[k] = d[k].isoformat() if d[k] else None
            return jsonify({"status": "success", "devices": devices}), 201 if request.method == "POST" else 200
        finally:
            cursor.close()
            conn.close()

    @app.route("/api/devices/<int:device_id>", methods=["DELETE"])
    @login_required
    def api_delete_device(device_id):
        conn = get_db_connection()
        cursor = conn.cursor()
        try:
            cursor.execute("DELETE FROM devices WHERE device_id = %s AND user_id = %s", (device_id, session["user_id"]))
            conn.commit()
            if cursor.rowcount == 0:
                return jsonify({"status": "error", "message": "Device not found"}), 404
            return jsonify({"status": "success"})
        finally:
            cursor.close()
            conn.close()

    # --- Incident reports ---

    @app.route("/reports")
    @login_required
    def reports_page():
        return render_template("reports.html")

    @app.route("/api/reports", methods=["GET"])
    def api_reports():
        # A patient sees their own reports; a doctor sees a patient's reports only if the patient gave access
        if "user_id" in session:
            owner_id = session["user_id"]
        elif "doctor_id" in session:
            owner_id = request.args.get("patient_id", type=int)
            if owner_id is None or not doctor_has_access(session["doctor_id"], owner_id):
                return jsonify({"status": "error", "message": "This patient has not given you access"}), 403
        else:
            return jsonify({"status": "error", "message": "Not logged in"}), 401
        limit = min(request.args.get("limit", 30, type=int), 200)
        conn = get_db_connection()
        cursor = conn.cursor(pymysql.cursors.DictCursor)
        try:
            cursor.execute("""
                SELECT r.report_id, r.device_key, d.device_name, r.problems, r.heart_rate, r.spo2, r.temperature,
                       r.ecg_class, r.advice, r.started_at, r.ended_at, r.occurrences, e.reading_data AS ecg
                FROM reports r
                LEFT JOIN ecg_readings e ON e.reading_id = r.ecg_reading_id
                LEFT JOIN devices d ON d.device_key = r.device_key AND d.user_id = r.user_id
                WHERE r.user_id = %s
                ORDER BY r.started_at DESC, r.report_id DESC
                LIMIT %s
            """, (owner_id, limit))
            reports = cursor.fetchall()
            for r in reports:
                r["problems"] = json.loads(r["problems"])
                r["ecg"] = json.loads(r["ecg"]) if r["ecg"] else []
                r["started_at"] = r["started_at"].isoformat()
                r["ended_at"] = r["ended_at"].isoformat()
            return jsonify({"status": "success", "reports": reports})
        finally:
            cursor.close()
            conn.close()

    # --- JSON API for the mobile app (same rules as the web forms) ---

    PROFILE_FIELDS = "user_id, first_name, last_name, date_of_birth, gender, email, phone, address, height_cm, weight_kg, bmi"

    def profile_json(row):
        row = dict(row)
        if row.get("date_of_birth"):
            row["date_of_birth"] = row["date_of_birth"].strftime("%Y-%m-%d")
        return row

    def validate_user_data(data, require_password):
        required = ["first_name", "last_name", "date_of_birth", "gender", "email", "height_cm", "weight_kg"]
        if require_password:
            required.append("password")
        missing = [f for f in required if not str(data.get(f) or "").strip()]
        if missing:
            return None, f"Missing fields: {', '.join(missing)}"
        if require_password and len(data["password"]) < 8:
            return None, "Password must be at least 8 characters long."
        try:
            height_cm, weight_kg = float(data["height_cm"]), float(data["weight_kg"])
            dob = datetime.strptime(data["date_of_birth"], "%Y-%m-%d").date()
        except (TypeError, ValueError):
            return None, "Invalid number or date (use YYYY-MM-DD)."
        if height_cm <= 0 or weight_kg <= 0:
            return None, "Height and weight must be positive numbers."
        if dob > date.today() - timedelta(days=365 * 13 + 3):
            return None, "You must be at least 13 years old."
        bmi = round(weight_kg / ((height_cm / 100) ** 2), 2)
        return (height_cm, weight_kg, bmi), None

    @app.route("/api/auth/register", methods=["POST"])
    def api_register():
        data = request.get_json(silent=True) or {}
        numbers, error = validate_user_data(data, require_password=True)
        if error:
            return jsonify({"status": "error", "message": error}), 400
        height_cm, weight_kg, bmi = numbers
        conn = get_db_connection()
        cursor = conn.cursor()
        try:
            cursor.execute("SELECT 1 FROM users WHERE email = %s", (data["email"],))
            if cursor.fetchone():
                return jsonify({"status": "error", "message": "Email is already registered"}), 409
            cursor.execute("""
                INSERT INTO users (first_name, last_name, date_of_birth, gender, email, phone, address,
                                   password, height_cm, weight_kg, bmi)
                VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s)
            """, (data["first_name"], data["last_name"], data["date_of_birth"], data["gender"], data["email"],
                  data.get("phone"), data.get("address"), generate_password_hash(data["password"]),
                  height_cm, weight_kg, bmi))
            conn.commit()
            return jsonify({"status": "success", "message": "Registration successful"}), 201
        finally:
            cursor.close()
            conn.close()

    @app.route("/api/auth/login", methods=["POST"])
    def api_login():
        data = request.get_json(silent=True) or {}
        conn = get_db_connection()
        cursor = conn.cursor(pymysql.cursors.DictCursor)
        try:
            cursor.execute("SELECT user_id, first_name, last_name, email, password FROM users WHERE email = %s",
                           (data.get("email"),))
            user = cursor.fetchone()
        finally:
            cursor.close()
            conn.close()
        if not password_matches(user, data.get("password") or ""):
            return jsonify({"status": "error", "message": "Invalid email or password"}), 401
        session.clear()
        session["user_id"] = user["user_id"]
        session["user_name"] = f"{user['first_name']} {user['last_name']}"
        session["user_email"] = user["email"]
        session.permanent = True
        return jsonify({"status": "success", "user": {"user_id": user["user_id"], "name": session["user_name"], "email": user["email"]}})

    @app.route("/api/auth/logout", methods=["POST"])
    def api_logout():
        session.clear()
        return jsonify({"status": "success"})

    @app.route("/api/profile", methods=["GET", "PUT"])
    @login_required
    def api_profile():
        user_id = session["user_id"]
        conn = get_db_connection()
        cursor = conn.cursor(pymysql.cursors.DictCursor)
        try:
            if request.method == "PUT":
                data = request.get_json(silent=True) or {}
                numbers, error = validate_user_data(data, require_password=False)
                if error:
                    return jsonify({"status": "error", "message": error}), 400
                height_cm, weight_kg, bmi = numbers
                cursor.execute("""
                    UPDATE users SET first_name = %s, last_name = %s, date_of_birth = %s, gender = %s, email = %s,
                                     phone = %s, address = %s, height_cm = %s, weight_kg = %s, bmi = %s
                    WHERE user_id = %s
                """, (data["first_name"], data["last_name"], data["date_of_birth"], data["gender"], data["email"],
                      data.get("phone"), data.get("address"), height_cm, weight_kg, bmi, user_id))
                conn.commit()
                session["user_name"] = f"{data['first_name']} {data['last_name']}"
                session["user_email"] = data["email"]
            cursor.execute(f"SELECT {PROFILE_FIELDS} FROM users WHERE user_id = %s", (user_id,))
            return jsonify({"status": "success", "user": profile_json(cursor.fetchone())})
        except pymysql.err.IntegrityError:
            conn.rollback()
            return jsonify({"status": "error", "message": "Email is already used by another account"}), 409
        finally:
            cursor.close()
            conn.close()

    # Add a context processor to make session info available to all templates
    @app.context_processor
    def inject_user():
        return dict(session_user=session.get('user_name'), session_user_id=session.get('user_id'))

