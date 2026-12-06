from __future__ import annotations

import sqlite3

drone_db_file = "database.sqlite"

print(f"Creating Drone database: {drone_db_file}")

try:
    sqlite3.connect(f"{drone_db_file}")

except Exception as exc:
    raise exc
