# HealthX mobile app (Flutter)

The mobile client for the HealthX monitoring system. It talks to the Flask backend in the parent folder.

## Screens
| Screen | What it does |
|---|---|
| Welcome | HealthX title, health icons, Sign Up / Log In (design from the presentation) |
| Log In / Register | Account access; register validates fields and shows your BMI as you type |
| Dashboard | Heart rate, SpO₂, temperature, ECG status, ECG waveform, vitals history, ECG analysis and health alerts; refreshes every 5 s |
| Device | Connect your device: link a device by its ID (shown on its LCD) and see whether it is Connected; refreshes every 5 s |
| Reports | Automatic incident reports: what went wrong, when, the readings and the ECG at that moment |
| BMI | BMI calculator with category and healthy weight range (design from the presentation) |
| Profile / Edit Profile | View and update personal information and health metrics |
| My Doctors (from Profile) | Find a doctor by name and give or remove access to your reports |

## Run it
1. Start the backend first (see the main README): `python main.py`.
2. Get the packages and run the app:
   ```bash
   cd flutter
   flutter pub get
   flutter run
   ```
3. Set the backend address on the login screen under **Server settings**:
   - Android emulator: `http://10.0.2.2:5000` (the default)
   - Real phone on the same Wi-Fi: `http://<your PC's IP>:5000`. Find the IP with `ipconfig`, and allow port 5000 through Windows Firewall.

   You can also set the default when building: `flutter run --dart-define=API_URL=http://192.168.1.10:5000`

## Notes
- The app keeps the login session only while it is open, so you log in again each time you start it.
- Plain HTTP is allowed (Android `usesCleartextTraffic`, iOS `NSAllowsArbitraryLoads`) so the app can reach the local development server. Use HTTPS before publishing.
- Tests: `flutter test`
