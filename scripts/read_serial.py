"""
Reads ECG + vitals from the ESP32 over USB serial and sends them to the Flask API.

Usage:
    python scripts/read_serial.py --port COM9

The device must first be linked to an account on the "Connect your device" page
(website or app). Older firmware without a device ID can use --user-id instead.

The device (device_code/device_code.ino) prints:
    <number>                    one ECG sample
    VITALS,<bpm>,<spo2>,<temp>  once per second
    DEVICE,<id>                 once per second (the device ID, e.g. HX-3FA2C1)
    # ...                       debug messages (ignored)
"""
import argparse
import json
import os
from datetime import datetime

import requests
import serial

BAUD_RATE = 115200
BATCH_SIZE = 500  # 4 s of ECG at 125 Hz: always several complete heartbeats for the classifier
RECORDINGS_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "recordings")


def send_data_to_server(api_url, data):
    try:
        response = requests.post(api_url, json=data, timeout=10)
        if response.status_code >= 400:
            try:
                reason = response.json().get("message")
            except ValueError:
                reason = response.text[:200]
            print(f"Server rejected the data ({response.status_code}): {reason}")
            return
        print(f"Data successfully sent to server. Status: {response.status_code}")
    except requests.exceptions.RequestException as e:
        print(f"Error sending data to server: {e}")


def save_data_to_file(data):
    os.makedirs(RECORDINGS_DIR, exist_ok=True)
    filename = os.path.join(RECORDINGS_DIR, f"ecg_data_{datetime.now().strftime('%Y%m%d_%H%M%S')}.json")
    try:
        with open(filename, 'w') as f:
            json.dump(data, f, indent=4)
        print(f"[💾] Data saved to {filename}")
    except Exception as e:
        print(f"Error saving data to file: {e}")


def parse_vitals(line):
    """'VITALS,75.0,98.0,36.50' -> dict; 0 means the sensor had no reading."""
    _, bpm, spo2, temp = line.split(",")
    as_value = lambda v: float(v) if float(v) > 0 else None
    return {"bpm": as_value(bpm), "spo2": as_value(spo2), "temp": as_value(temp)}


def main():
    parser = argparse.ArgumentParser(description="ESP32 serial -> HealthX API bridge")
    parser.add_argument("--port", default=os.environ.get("SERIAL_PORT", "COM9"))
    parser.add_argument("--user-id", type=int, default=os.environ.get("USER_ID"),
                        help="only for firmware without a device ID: user_id the readings belong to")
    parser.add_argument("--api-url", default=os.environ.get("API_URL", "http://localhost:5000/api/sensor"))
    parser.add_argument("--save", action="store_true", help="also save every batch to recordings/")
    args = parser.parse_args()

    ecg_data_list = []
    vitals = {"bpm": None, "spo2": None, "temp": None}
    device_key = None

    try:
        with serial.Serial(args.port, BAUD_RATE, timeout=1) as ser:
            print(f"Connected to {args.port} at {BAUD_RATE} baud rate.")

            while True:
                line = ser.readline().decode('utf-8', errors='ignore').strip()
                if not line or line.startswith("#"):
                    continue

                if line.startswith("DEVICE,"):
                    if device_key != line[7:].strip():
                        device_key = line[7:].strip()
                        print(f"Device ID: {device_key}")
                    continue

                if line.startswith("VITALS,"):
                    try:
                        vitals = parse_vitals(line)
                        print(f"Vitals: {vitals}")
                    except ValueError:
                        print(f"Warning: bad vitals line: '{line}'")
                    continue

                try:
                    ecg_data_list.append(int(line))
                except ValueError:
                    print(f"Warning: Received non-integer data: '{line}'")
                    continue

                if len(ecg_data_list) >= BATCH_SIZE:
                    if not device_key and args.user_id is None:
                        print("Waiting for the device ID (or start with --user-id)...")
                        ecg_data_list.clear()
                        continue
                    data_package = {"ecg": ecg_data_list.copy(), **vitals}
                    if device_key:
                        data_package["device_key"] = device_key
                    else:
                        data_package["user_id"] = args.user_id
                    print(f"Sending {len(ecg_data_list)} ECG samples with vitals {vitals}")
                    send_data_to_server(args.api_url, data_package)
                    if args.save:
                        save_data_to_file(data_package)
                    ecg_data_list.clear()

    except serial.SerialException as e:
        print(f"Serial port error: {e}")
    except KeyboardInterrupt:
        print("\n[✋] Recording stopped by user.")


if __name__ == "__main__":
    main()
