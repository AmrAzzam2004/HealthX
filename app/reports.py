"""Incident reports: a short record of what went wrong, when, and the values at that moment.

One report is written per problem episode. If the same problems are still present in the next
batch (within MERGE_SECONDS), the existing report is extended instead of creating a new one.
"""
import json

from app.Oximeter import Oximeter
from app.TemperatureMonitor import TemperatureMonitor

HEART_RATE_MIN, HEART_RATE_MAX = 60, 100   # same rule as the disease-risk dataset
MERGE_SECONDS = 60

_temp = TemperatureMonitor()
_ox = Oximeter()


def heart_rate_status(bpm):
    if not bpm:
        return "Unknown"   # 0 / None = no finger on the sensor
    return "Normal" if HEART_RATE_MIN <= bpm <= HEART_RATE_MAX else "Abnormal"


def find_problems(ml_output, bpm, spo2, temperature):
    """Returns a list of (key, sentence). key groups the same kind of problem across batches."""
    problems = []
    status, name = ml_output.get("status"), ml_output.get("class_name", "")
    if status == "Abnormal":
        beats = ml_output.get("beats") or {}
        total = sum(beats.values())
        detail = f" ({beats.get(name, 0)} of {total} heartbeats)" if total else ""
        problems.append((f"ecg:{name}", f"Abnormal heartbeat detected: {name}{detail}."))
    elif status == "Unknown" and name == "No heartbeat detected":
        problems.append(("ecg:none", "No heartbeat found in the ECG. The electrodes may be loose or disconnected."))
    elif status == "Error":
        problems.append(("ecg:error", f"The ECG could not be analysed ({name})."))

    if heart_rate_status(bpm) == "Abnormal":
        kind = "fast" if bpm > HEART_RATE_MAX else "slow"
        problems.append((f"hr:{kind}", f"Heart rate too {kind}: {bpm:.0f} BPM (normal {HEART_RATE_MIN}–{HEART_RATE_MAX} BPM)."))

    if _ox.check_value(spo2) == "Abnormal":
        problems.append(("spo2:low", f"Low blood oxygen: {spo2:.0f}% (normal {_ox.NORMAL_MIN}–{_ox.NORMAL_MAX}%)."))

    if _temp.check_value(temperature) == "Abnormal":
        kind = "high" if temperature > _temp.NORMAL_MAX else "low"
        problems.append((f"temp:{kind}", f"Body temperature too {kind}: {temperature:.1f} °C "
                                         f"(normal {_temp.NORMAL_MIN}–{_temp.NORMAL_MAX} °C)."))
    return problems


def save_report(cursor, user_id, device_key, problems, ml_output, bpm, spo2, temperature, ecg_reading_id):
    """Creates a report, or extends the last one if the same problems are still going on."""
    key = "|".join(sorted(k for k, _ in problems))
    cursor.execute("""
        SELECT report_id FROM reports
        WHERE user_id = %s AND problem_key = %s AND TIMESTAMPDIFF(SECOND, ended_at, NOW()) <= %s
        ORDER BY ended_at DESC LIMIT 1
    """, (user_id, key, MERGE_SECONDS))
    row = cursor.fetchone()
    if row:
        cursor.execute("UPDATE reports SET ended_at = NOW(), occurrences = occurrences + 1 WHERE report_id = %s", (row[0],))
        return
    advice = " ".join(s.get("advice", "") for s in ml_output.get("suggestions", []) if ml_output.get("status") != "Normal")
    cursor.execute("""
        INSERT INTO reports (user_id, device_key, problem_key, problems, heart_rate, spo2, temperature,
                             ecg_class, advice, ecg_reading_id)
        VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s)
    """, (user_id, device_key or None, key[:255], json.dumps([s for _, s in problems]), bpm or None, spo2, temperature,
          ml_output.get("class_name"), advice or None, ecg_reading_id))
