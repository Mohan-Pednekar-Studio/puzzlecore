#!/usr/bin/env python3
"""Actual host SQLite inventory proof; not Android framework/device evidence."""
import base64
import sqlite3
import subprocess
import sys

CP = sys.argv[1]
CMD = ["java", "-cp", CP, "com.mohanpednekar.puzzlemechanics.dedicated.DedicatedRecordCodecWitness"]
inventory, meta, record = subprocess.check_output(CMD + ["--schema-definitions"], text=True).splitlines()

def check(db, accepted):
    before = db.total_changes
    rows = db.execute(inventory).fetchall()
    data = "".join("\t".join("-" if value is None else base64.b64encode(value.encode()).decode()
                             for value in row) + "\n" for row in rows)
    result = subprocess.run(CMD + ["--schema-rows"], input=data, text=True, capture_output=True)
    assert (result.returncode == 0) == accepted, result.stderr
    assert db.total_changes == before

def fresh():
    db = sqlite3.connect(":memory:")
    db.execute(meta)
    db.execute(record)
    db.execute("PRAGMA user_version=1")
    return db

with fresh() as db:
    check(db, True)
    db.execute("CREATE TABLE android_metadata (locale TEXT)")
    check(db, True)
for ddl in (
    "CREATE TRIGGER unexpected AFTER INSERT ON dedicated_record BEGIN DELETE FROM dedicated_meta; END",
    "CREATE VIEW extra AS SELECT * FROM dedicated_record",
    "CREATE TABLE extra (id INTEGER)",
    "CREATE INDEX unexpected ON dedicated_record(revision)",
    "CREATE TABLE android_metadata (locale TEXT, extra TEXT)",
):
    with fresh() as db:
        db.execute(ddl)
        check(db, False)
        assert db.execute("SELECT count(*) FROM dedicated_record").fetchone() == (0,)
with sqlite3.connect(":memory:") as db:
    db.execute(meta)
    db.execute(record.replace("CHECK(recipe=1)", "CHECK(recipe>=1)"))
    check(db, False)
with sqlite3.connect(":memory:") as db:
    db.execute(meta)
    check(db, False)
print("Actual SQLite inventory: canonical with/without Android metadata; trigger/view/table/index/constraint/missing rejection passed (host only).")
