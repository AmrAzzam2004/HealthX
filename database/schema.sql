-- HealthX database schema
-- Run once:  mysql -u root -p < database/schema.sql

CREATE DATABASE IF NOT EXISTS health_db_ecg;
USE health_db_ecg;

CREATE TABLE IF NOT EXISTS users (
    user_id       INT AUTO_INCREMENT PRIMARY KEY,
    first_name    VARCHAR(100) NOT NULL,
    last_name     VARCHAR(100) NOT NULL,
    date_of_birth DATE NOT NULL,
    gender        VARCHAR(20) NOT NULL,
    email         VARCHAR(255) NOT NULL UNIQUE,
    phone         VARCHAR(30),
    address       VARCHAR(255),
    password      VARCHAR(255) NOT NULL,
    height_cm     FLOAT NOT NULL,
    weight_kg     FLOAT NOT NULL,
    bmi           FLOAT,
    created_at    DATETIME DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS ecg_readings (
    reading_id     INT AUTO_INCREMENT PRIMARY KEY,
    user_id        INT NOT NULL,
    heart_rate     FLOAT,
    reading_data   MEDIUMTEXT,          -- JSON array of 187 ECG samples
    result_status  VARCHAR(20),         -- Normal / Abnormal
    class_name     VARCHAR(100),        -- ML classification
    ml_suggestions TEXT,                -- JSON list of advice
    recording_time DATETIME DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (user_id) REFERENCES users(user_id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS temperature_readings (
    temp_id           INT AUTO_INCREMENT PRIMARY KEY,
    user_id           INT NOT NULL,
    temperature_value FLOAT,
    status            VARCHAR(20),
    recording_time    DATETIME DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (user_id) REFERENCES users(user_id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS oximeter_readings (
    oxi_id         INT AUTO_INCREMENT PRIMARY KEY,
    user_id        INT NOT NULL,
    oxygen_level   FLOAT,
    status         VARCHAR(20),
    recording_time DATETIME DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (user_id) REFERENCES users(user_id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS diseases (
    disease_id   INT AUTO_INCREMENT PRIMARY KEY,
    user_id      INT NOT NULL,
    disease_type VARCHAR(255) NOT NULL,
    `time`       DATETIME DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (user_id) REFERENCES users(user_id) ON DELETE CASCADE
);

-- ESP32 devices linked to a user. device_key is the ID the device shows on its
-- LCD at startup (HX- + 6 hex digits from the chip's MAC address).
-- last_seen is updated every time the device sends data; "connected" means
-- data arrived in the last 15 seconds.
CREATE TABLE IF NOT EXISTS devices (
    device_id   INT AUTO_INCREMENT PRIMARY KEY,
    user_id     INT NOT NULL,
    device_key  VARCHAR(20) NOT NULL UNIQUE,
    device_name VARCHAR(100) NOT NULL,
    created_at  DATETIME DEFAULT CURRENT_TIMESTAMP,
    last_seen   DATETIME NULL,
    FOREIGN KEY (user_id) REFERENCES users(user_id) ON DELETE CASCADE
);

-- Short incident reports: what went wrong, when, and the values at that moment.
-- The same problems continuing within 60 seconds extend one report (ended_at, occurrences).
CREATE TABLE IF NOT EXISTS reports (
    report_id      INT AUTO_INCREMENT PRIMARY KEY,
    user_id        INT NOT NULL,
    device_key     VARCHAR(20) NULL,
    problem_key    VARCHAR(255) NOT NULL,   -- e.g. "spo2:low|temp:high", used to group an episode
    problems       TEXT NOT NULL,           -- JSON list of plain-language sentences
    heart_rate     FLOAT,
    spo2           FLOAT,
    temperature    FLOAT,
    ecg_class      VARCHAR(100),
    advice         TEXT,
    ecg_reading_id INT NULL,
    started_at     DATETIME DEFAULT CURRENT_TIMESTAMP,
    ended_at       DATETIME DEFAULT CURRENT_TIMESTAMP,
    occurrences    INT DEFAULT 1,
    FOREIGN KEY (user_id) REFERENCES users(user_id) ON DELETE CASCADE,
    FOREIGN KEY (ecg_reading_id) REFERENCES ecg_readings(reading_id) ON DELETE SET NULL
);

-- Doctor accounts (separate from patients)
CREATE TABLE IF NOT EXISTS doctors (
    doctor_id      INT AUTO_INCREMENT PRIMARY KEY,
    first_name     VARCHAR(100) NOT NULL,
    last_name      VARCHAR(100) NOT NULL,
    specialization VARCHAR(100) NOT NULL,
    license_number VARCHAR(50) NOT NULL UNIQUE,
    hospital_affiliation VARCHAR(150),
    email          VARCHAR(255) NOT NULL UNIQUE,
    phone          VARCHAR(30),
    password       VARCHAR(255) NOT NULL,     -- hashed
    created_at     DATETIME DEFAULT CURRENT_TIMESTAMP
);

-- A patient finds a doctor by name and gives them access to their reports.
-- One row per patient-doctor pair; is_active = 1 means the doctor has access,
-- removing access sets is_active = 0 (the row is kept as history).
CREATE TABLE IF NOT EXISTS doctor_patient (
    relationship_id         INT AUTO_INCREMENT PRIMARY KEY,
    doctor_id               INT NOT NULL,
    user_id                 INT NOT NULL,
    relationship_start_date DATE NOT NULL,
    is_active               TINYINT(1) DEFAULT 1,
    UNIQUE KEY unique_doctor_patient (doctor_id, user_id),
    FOREIGN KEY (doctor_id) REFERENCES doctors(doctor_id) ON DELETE CASCADE,
    FOREIGN KEY (user_id) REFERENCES users(user_id) ON DELETE CASCADE
);
