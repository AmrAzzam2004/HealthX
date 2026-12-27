# HealthX: Real-Time ECG Monitoring System

*Precision in every beat.*

HealthX is a low-cost health monitoring kit. An ESP32 reads **ECG**, **heart rate / SpO₂**, and **body temperature**. A Flask web app stores the readings in MySQL, classifies each heartbeat with a Random Forest model, and shows everything on a live dashboard with health alerts, on the web and in a Flutter mobile app.

## How it works

```
 AD8232 (ECG) ─┐
 MAX30100 ─────┼─> ESP32 ──USB serial──> scripts/read_serial.py ──HTTP POST──> Flask API ──> MySQL
 MAX30205 ─────┘     │                    (batches of 4 s = 500 ECG samples)             │
                  LCD 16x2                                        Random Forest ECG classifier
                                                                                  │
                                          Web dashboard (Chart.js) / Flutter app <┘
```

## Project structure

```
├── app/                    Flask backend
│   ├── routes.py           Pages + REST API
│   ├── doctor_routes.py    Doctor portal and patient → doctor access
│   ├── reports.py          Incident reports
│   ├── models.py           MySQL connection (settings from .env)
│   ├── ECGClassifier.py    Heartbeat classifier (MIT-BIH, 5 classes)
│   ├── Oximeter.py         SpO₂ range check
│   ├── TemperatureMonitor.py
│   ├── MedicalDiseasePredictor.py   Disease-risk model (not wired into the app yet)
│   └── ml_models/          Trained model files (.pkl)
├── templates/, static/     Frontend (HTML, CSS)
├── flutter/                Mobile app (see flutter/README.md)
├── device_code/            ESP32 Arduino sketch
├── scripts/read_serial.py  Serial → API bridge
├── database/schema.sql     MySQL tables
├── docs/                   Project book (Word + PDF) and presentation
└── main.py                 App entry point
```

## Setup

### 1. Database
Install MySQL 8 and create the tables:
```bash
mysql -u root -p < database/schema.sql
```
Already have the database from an older version? Run the same command again: it only adds missing tables (such as `devices`, `reports`, `doctors` and `doctor_access`) and keeps your data.

### 2. Backend
Requires Python 3.10+.
```bash
python -m venv .venv
.venv\Scripts\activate          # Windows  (Linux/macOS: source .venv/bin/activate)
pip install -r requirements.txt
copy .env.example .env          # then put your MySQL password in .env
python main.py
```
Open http://localhost:5000, register an account, and log in.

### 3. Device
1. Open `device_code/device_code.ino` in the Arduino IDE.
2. Install the ESP32 board package, plus the libraries **MAX30100lib** (OXullo Intersecans) and **LiquidCrystal I2C** (Frank de Brabander).
3. Wiring:

| Sensor | ESP32 pin |
|---|---|
| AD8232 OUTPUT / LO+ / LO- | GPIO34 / GPIO32 / GPIO25 |
| MAX30100, MAX30205, LCD (I2C) | SDA GPIO21, SCL GPIO22 |

4. Upload the sketch. At startup the LCD shows the **device ID** (for example `HX-3FA2C1`) for 3 seconds.
5. On the website, open **My Device** (or the **Device** tab in the app), enter the ID and press **Link device**.
6. Start the bridge with your COM port. The device status changes to **Connected** when data arrives (data in the last 15 seconds).
```bash
python scripts/read_serial.py --port COM9
```
Firmware without a device ID can still send data with `--user-id <your user id>`.
Add `--save` to also keep each batch as JSON in `recordings/`.

### 4. Mobile app (optional)
See [flutter/README.md](flutter/README.md). In short: `cd flutter`, `flutter pub get`, `flutter run`, then set the backend address on the login screen.

## API

| Method | Endpoint | Description |
|---|---|---|
| POST | `/api/sensor` | `{"device_key", "ecg": [500 values], "bpm", "spo2", "temp"}` (3–40 s of ECG at 125 Hz). Finds the device owner, classifies each heartbeat, stores the reading, alerts and a report if something is wrong |
| GET | `/api/reports?limit=30` | Incident reports: what went wrong, when, the readings and the ECG at that moment. A doctor adds `&patient_id=` and only gets reports of patients who gave access |
| GET | `/api/doctors/search?q=name` | Patient searches doctors by name (name, specialization, hospital only) |
| GET / POST | `/api/my-doctors` | List the doctors who have access, or give access `{"doctor_id"}` |
| DELETE | `/api/my-doctors/<doctor_id>` | Remove a doctor's access |
| GET | `/api/ecg?limit=1` | Latest ECG readings |
| GET | `/api/vitals_history?limit=20` | Heart rate, SpO₂ and temperature history |
| GET | `/api/ml_analysis_results?limit=5` | ECG classification results |
| GET | `/api/diseases?limit=5` | Health alerts |
| POST | `/api/auth/register` | Create an account (JSON, same rules as the web form) |
| POST | `/api/auth/login` | `{"email", "password"}`. Starts a session (cookie) |
| POST | `/api/auth/logout` | Ends the session |
| GET / PUT | `/api/profile` | Read or update the logged-in user's profile |
| GET / POST | `/api/devices` | List your devices with their connection status, or link one `{"device_key", "device_name"}` |
| DELETE | `/api/devices/<id>` | Remove a device from your account |

All GET endpoints, `/api/profile` and `/api/devices` require a logged-in session; without one they return `401` JSON. `/api/sensor` only accepts data from linked devices.

## Reports
Whenever a reading is abnormal (irregular heartbeat, no heartbeat, heart rate outside 60–100 BPM, SpO₂ below 95%, temperature outside 36.1–37.2 °C), the server writes a short report: what happened, when, the device, the readings and the ECG at that moment. The same problem continuing within 60 seconds extends one report instead of creating many. See **Reports** on the website or in the app; the web page can be printed or saved as PDF.

## Doctor portal
- Doctors register at `/doctor/register` and log in at `/doctor/login` (there's a link on the patient login page).
- A patient opens **My Doctors** in the profile menu (or in the app's Profile tab), searches for their doctor by name and presses **Give access**.
- The doctor then sees that patient under **My Patients** and can open their reports. Doctors never see patients who didn't give access, and can't open dashboards, profiles or devices.
- The patient can remove access at any time; it takes effect immediately.

## Machine learning
- **ECG:** Random Forest trained on the [MIT-BIH Heartbeat dataset](https://www.kaggle.com/datasets/shayanfazeli/heartbeat) (187 samples per beat at 125 Hz, scaled to 0–1). It classifies beats as Normal, Supraventricular, Ventricular, Fusion, or Unknown.
  - The server cuts each 4-second window into beats **the same way as the training data**: find the R peaks, take 1.2 × the median R-R interval from each peak, scale to 0–1 and zero-pad to 187 samples. Windows with no clear heartbeat (loose electrodes, noise) are reported as *No heartbeat detected*.
  - Checked with simulated ECG: a steady normal rhythm is classified Normal at every window position (feeding raw windows gave about 7% false alarms). Accuracy on real labelled data still has to be measured with `mitbih_test.csv`.
- **Diseases:** Random Forest on a synthetic dataset (heart rate, SpO₂, temperature, BMI, …).

> ⚠️ This is a student project, not a medical device. Do not use it for diagnosis.

## Team
Project #21, supervised by Dr. Mohammad Awwad and Dr. Hesham Sakr.
Dariene Shadi, Mostafa Gamal, Mennatullah Mohamed, Amr Hany, Jana Tamer, Omar Nader, Ereny Magdy, Ahmed Ibrahim, Ahmed Elsayed, Amr Mohamed.
