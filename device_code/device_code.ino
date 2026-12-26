/*
  HealthX - ESP32 device code
  Sensors:
    - AD8232   ECG            (analog,  GPIO34, LO+ GPIO32, LO- GPIO25)
    - MAX30100 Heart rate/SpO2 (I2C,    SDA GPIO21, SCL GPIO22)
    - MAX30205 Temperature     (I2C,    address 0x48)
    - LCD1602 with I2C backpack (address 0x27, change to 0x3F if needed)

  Libraries (Arduino Library Manager):
    - "MAX30100lib" by OXullo Intersecans
    - "LiquidCrystal I2C" by Frank de Brabander

  Serial output (115200 baud), read by scripts/read_serial.py:
    <number>                    one ECG sample (0-4095, 0 = leads off), 125 per second
    VITALS,<bpm>,<spo2>,<temp>  once per second (0 = no reading)
    DEVICE,<id>                 once per second; the ID (HX-xxxxxx) is made from the chip's MAC address
                                and is entered on the "Connect your device" page to link the device
    # ...                       status / debug messages
*/

#include <Wire.h>
#include <LiquidCrystal_I2C.h>
#include "MAX30100_PulseOximeter.h"

// I2C pins for ESP32
#define SDA_PIN 21
#define SCL_PIN 22

// AD8232 ECG pins
#define ECG_PIN 34   // ECG output
#define LO_PLUS 32   // LO+
#define LO_MINUS 25  // LO-

#define MAX30205_ADDRESS 0x48
#define TEMP_CALIBRATION_OFFSET 2.0  // Adjust offset as needed

#define ECG_SAMPLE_PERIOD_MS 8       // 125 Hz, the sample rate the ECG model was trained on
#define REPORTING_PERIOD_MS 1000     // Vitals + LCD update every second

PulseOximeter pox;
LiquidCrystal_I2C lcd(0x27, 16, 2);

char deviceId[12];  // e.g. "HX-3FA2C1"
uint32_t lastEcgSampleTime = 0;
uint32_t lastReportTime = 0;

void onBeatDetected() {
  Serial.println("# Beat");
}

float readTemperature() {
  Wire.beginTransmission(MAX30205_ADDRESS);
  Wire.write(0x00);
  Wire.endTransmission();
  Wire.requestFrom(MAX30205_ADDRESS, 2);

  if (Wire.available() == 2) {
    uint8_t msb = Wire.read();
    uint8_t lsb = Wire.read();
    int16_t raw = ((msb << 8) | lsb);
    return raw * 0.00390625 + TEMP_CALIBRATION_OFFSET;
  }
  return 0;  // Error / no sensor
}

void setup() {
  Serial.begin(115200);
  Wire.begin(SDA_PIN, SCL_PIN);

  // Unique device ID from the last 3 bytes of the chip's MAC address
  uint64_t mac = ESP.getEfuseMac();
  snprintf(deviceId, sizeof(deviceId), "HX-%06X", (uint32_t)((mac >> 24) & 0xFFFFFF));

  pinMode(LO_PLUS, INPUT);
  pinMode(LO_MINUS, INPUT);
  pinMode(ECG_PIN, INPUT);

  lcd.init();
  lcd.backlight();
  lcd.clear();
  // Show the device ID so the user can link it on the website / app
  lcd.setCursor(0, 0);
  lcd.print("Device ID:");
  lcd.setCursor(0, 1);
  lcd.print(deviceId);
  Serial.print("# Device ID: ");
  Serial.println(deviceId);
  delay(3000);

  lcd.clear();
  lcd.setCursor(0, 0);
  lcd.print("HealthX");
  lcd.setCursor(0, 1);
  lcd.print("Initializing...");

  Serial.print("# Initializing MAX30100... ");
  if (!pox.begin()) {
    Serial.println("FAILED");
    lcd.clear();
    lcd.print("Sensor ERROR");
    while (1);
  }
  Serial.println("SUCCESS");

  pox.setIRLedCurrent(MAX30100_LED_CURR_7_6MA);
  pox.setOnBeatDetectedCallback(onBeatDetected);

  lcd.clear();
  lcd.print("Place Finger...");
}

void loop() {
  // Must be called as often as possible, so no delay() anywhere in loop()
  pox.update();

  uint32_t now = millis();

  // ECG sample
  if (now - lastEcgSampleTime >= ECG_SAMPLE_PERIOD_MS) {
    lastEcgSampleTime = now;
    // If leads are off (either LO+ or LO- is HIGH), output 0 (flatline)
    if (digitalRead(LO_PLUS) == HIGH || digitalRead(LO_MINUS) == HIGH) {
      Serial.println(0);
    } else {
      Serial.println(analogRead(ECG_PIN));
    }
  }

  // Vitals + LCD
  if (now - lastReportTime >= REPORTING_PERIOD_MS) {
    lastReportTime = now;

    float heartRate = pox.getHeartRate();
    float spo2 = pox.getSpO2();
    float tempC = readTemperature();
    bool fingerDetected = heartRate > 30 && heartRate < 220 && spo2 > 70 && spo2 <= 100;

    if (!fingerDetected) {
      heartRate = 0;
      spo2 = 0;
    }

    Serial.print("DEVICE,");
    Serial.println(deviceId);
    Serial.print("VITALS,");
    Serial.print(heartRate, 1);
    Serial.print(",");
    Serial.print(spo2, 1);
    Serial.print(",");
    Serial.println(tempC, 2);

    lcd.setCursor(0, 0);
    if (fingerDetected) {
      lcd.print("BPM:");
      lcd.print(heartRate, 0);
      lcd.print(" SpO2:");
      lcd.print(spo2, 0);
      lcd.print("%   ");
    } else {
      lcd.print("No Finger       ");
    }
    lcd.setCursor(0, 1);
    lcd.print("Temp: ");
    lcd.print(tempC, 1);
    lcd.print(" C     ");
  }
}
