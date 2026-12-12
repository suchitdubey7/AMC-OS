"""Helpers shared by the AMC OS Alembic revisions (MIG-nnn, DBE-003 §3).

Baseline revisions MIG-001 … MIG-006 apply the frozen reference DDL files DDL-000 … DDL-005
exactly as they are in `database/ddl/`.  Each revision pins the SHA-256 of its file: if the
file has changed since it was frozen (Step 18), the upgrade stops, because a changed baseline
would give a database that no longer matches the databases already built from it.  A change
to the schema is a new DDL file plus a new revision (DBE-003 §3, rule MG-2).

The SQL is sent to PostgreSQL unchanged through the driver's plain cursor (no SQLAlchemy text
parsing, so `:name` and `%` in the SQL are not treated as parameters).  The outer `BEGIN;` /
`COMMIT;` lines of a reference file are removed so that the file runs inside the revision's
own transaction (env.py: one transaction per revision); nothing else in the file is changed.
"""
from __future__ import annotations

import hashlib
import re
from pathlib import Path

from alembic import op

DDL_DIR = Path(__file__).resolve().parents[1] / "ddl"

_BEGIN = re.compile(r"^BEGIN;[ \t]*$", re.MULTILINE)
_COMMIT = re.compile(r"^COMMIT;[ \t]*$", re.MULTILINE)


def _normalised(path: Path) -> str:
    # Line endings are normalised so a Windows checkout gives the same hash (DBE-003 §3, MG-3).
    return path.read_bytes().decode("utf-8").replace("\r\n", "\n")


def file_sha256(path: Path) -> str:
    return hashlib.sha256(_normalised(path).encode("utf-8")).hexdigest()


def frozen_sql(file_name: str, sha256: str) -> str:
    """Return the SQL of a frozen reference DDL file, after checking its hash and its
    transaction wrapper (at most one outer BEGIN; and one matching final COMMIT;)."""
    path = DDL_DIR / file_name
    if not path.is_file():
        raise RuntimeError(f"{file_name}: reference DDL file not found in {DDL_DIR}")
    actual = file_sha256(path)
    if actual != sha256:
        raise RuntimeError(
            f"{file_name} has changed since a migration revision froze it "
            f"(expected SHA-256 {sha256}, found {actual}). Do not edit a frozen DDL file: add a "
            f"new DDL file and a new revision instead (DBE-003 §3, rule MG-2).")
    sql = _normalised(path)
    begins, commits = _BEGIN.findall(sql), _COMMIT.findall(sql)
    if len(begins) != len(commits) or len(begins) > 1:
        raise RuntimeError(f"{file_name}: expected at most one outer BEGIN;/COMMIT; pair, "
                           f"found {len(begins)} BEGIN; and {len(commits)} COMMIT;")
    if begins:
        b, c = _BEGIN.search(sql), list(_COMMIT.finditer(sql))[-1]
        if b.start() > c.start() or not _only_comments(sql[c.end():]):
            raise RuntimeError(f"{file_name}: SQL found after the final COMMIT;")
        sql = sql[:b.start()] + "-- (outer BEGIN; removed by ddl_runner)" + sql[b.end():c.start()] \
            + "-- (outer COMMIT; removed by ddl_runner)" + sql[c.end():]
    return sql


def _only_comments(text: str) -> bool:
    return all(not line.strip() or line.lstrip().startswith("--") for line in text.splitlines())


def execute_raw(sql: str) -> None:
    """Run a multi-statement SQL script on the revision's connection, unchanged."""
    dbapi_conn = op.get_bind().connection.dbapi_connection
    with dbapi_conn.cursor() as cur:
        cur.execute(sql)  # no parameters: psycopg2 sends the text as it is


def fresh_session_state() -> None:
    """Give each reference file the session psql would give it: no temporary objects
    (DDL files create session-local helpers in pg_temp) and default settings."""
    execute_raw("DISCARD TEMP; RESET ALL;")


def apply_frozen_ddl(file_name: str, sha256: str) -> None:
    sql = frozen_sql(file_name, sha256)
    fresh_session_state()
    execute_raw(sql)
    fresh_session_state()


def baseline_downgrade(revision: str) -> None:
    raise RuntimeError(
        f"{revision} is part of the frozen baseline (DDL-000 … DDL-005) and has no downgrade "
        f"(DBE-003 §3, rule MG-5 [DES]): rebuild the database from empty, or restore a backup.")
