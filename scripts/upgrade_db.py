"""Upgrades an existing HealthX database to what the current code needs. Safe to run more than once.

It only adds: missing tables (from database/schema.sql), missing columns, and lets reading columns
store "no reading" / "Unknown". It never deletes tables, columns or data.

    python scripts/upgrade_db.py
"""
import os
import re

import pymysql
from dotenv import load_dotenv

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
load_dotenv(os.path.join(ROOT, ".env"))
conn = pymysql.connect(host=os.environ.get("DB_HOST", "localhost"), port=int(os.environ.get("DB_PORT", 3306)),
                       user=os.environ.get("DB_USER", "root"), password=os.environ.get("DB_PASSWORD", ""),
                       database=os.environ.get("DB_NAME", "health_db_ecg"))
cur = conn.cursor()


def columns(table):
    cur.execute("SELECT COLUMN_NAME, COLUMN_TYPE, IS_NULLABLE FROM information_schema.COLUMNS "
                "WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = %s", (table,))
    return {name: (ctype, nullable) for name, ctype, nullable in cur.fetchall()}


def run(sql, why):
    print(f"- {why}")
    cur.execute(sql)


# 1. Create any missing table (CREATE TABLE IF NOT EXISTS never touches existing tables)
schema = open(os.path.join(ROOT, "database", "schema.sql"), encoding="utf8").read()
cur.execute("SHOW TABLES")
existing = {r[0] for r in cur.fetchall()}
for statement, name in re.findall(r"(CREATE TABLE IF NOT EXISTS (\w+) \(.*?\n\);)", schema, re.S):
    if name not in existing:
        run(statement, f"create table {name}")

# 2. Columns the current code needs on older tables
ecg = columns("ecg_readings")
if "class_name" not in ecg:
    run("ALTER TABLE ecg_readings ADD COLUMN class_name VARCHAR(100)", "ecg_readings: add class_name")
if "ml_suggestions" not in ecg:
    run("ALTER TABLE ecg_readings ADD COLUMN ml_suggestions TEXT", "ecg_readings: add ml_suggestions")
if ecg.get("heart_rate", ("", "YES"))[1] == "NO" or ecg.get("heart_rate", ("float",))[0].startswith("int"):
    run("ALTER TABLE ecg_readings MODIFY heart_rate FLOAT NULL", "ecg_readings: heart_rate may be empty (no finger)")
if ecg.get("reading_data", ("mediumtext",))[0] == "text":
    run("ALTER TABLE ecg_readings MODIFY reading_data MEDIUMTEXT", "ecg_readings: room for longer ECG windows")
if ecg.get("result_status", ("varchar",))[0].startswith("enum"):
    run("ALTER TABLE ecg_readings MODIFY result_status VARCHAR(20) NOT NULL", "ecg_readings: result_status as text")

for table, value_col, value_type in [("temperature_readings", "temperature_value", "FLOAT"), ("oximeter_readings", "oxygen_level", "FLOAT")]:
    cols = columns(table)
    if value_col in cols and cols[value_col][1] == "NO":
        run(f"ALTER TABLE {table} MODIFY {value_col} {value_type} NULL", f"{table}: {value_col} may be empty (no reading)")
    if cols.get("status", ("varchar",))[0].startswith("enum"):
        run(f"ALTER TABLE {table} MODIFY status VARCHAR(20) NOT NULL", f"{table}: status can also be Unknown")

conn.commit()
print("Database is up to date.")
