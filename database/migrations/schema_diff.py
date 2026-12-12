#!/usr/bin/env python3
"""Schema-diff check for AMC OS migrations (DBE-003 §4; DA-001 M19; GOV-006 Step 18).

Builds two empty databases on the same PostgreSQL 16 server:
  <prefix>_ref  every database/ddl/*.sql file applied with psql, in name order (the reference);
  <prefix>_mig  `alembic upgrade head` (the migrations).
Then compares a full `pg_dump` of both (schema, grants, row-level security, comments and the
rows the DDL ships, such as state-transition tables), leaving out only Alembic's own
`public.alembic_version` table.  Any difference fails the check.

With --round-trip it also downgrades the migrations database to the last baseline revision,
compares it with a third database <prefix>_base built from the baseline DDL files only, then
upgrades it again and repeats the first comparison (rule MG-5: every revision after the
baseline has a working downgrade that removes exactly what its upgrade added).

It also checks that every reference DDL file is applied by exactly one revision (rule MG-1).

Connection: the usual libpq variables (PGHOST, PGPORT, PGUSER, PGPASSWORD); the role must be
able to create databases, extensions and roles (superuser or migration owner).  Usage from the
repository root:
  PGHOST=/tmp PGUSER=postgres python3 database/migrations/schema_diff.py --round-trip
Exit code 0 = identical, 1 = differences (printed as a unified diff), 2 = setup error.
"""
from __future__ import annotations

import argparse
import difflib
import os
import re
import subprocess
import sys
from pathlib import Path
from urllib.parse import quote

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
DDL_DIR = ROOT / "database" / "ddl"
VERSIONS = HERE / "versions"
BASELINE_HEAD = "mig_006"  # last revision of the frozen baseline (MIG-006)

# pg_dump lines that differ between two databases for reasons unrelated to the schema.
_NOISE = re.compile(r"^(--.*|\\restrict .*|\\unrestrict .*|SET .*|SELECT pg_catalog\.set_config\(.*)$")


def run(cmd: list[str], **kw) -> subprocess.CompletedProcess:
    return subprocess.run(cmd, check=True, text=True, **kw)


def psql(db: str, *args: str, capture: bool = False) -> str:
    out = run(["psql", "-X", "-q", "-v", "ON_ERROR_STOP=1", "-d", db, *args],
              stdout=subprocess.PIPE if capture else subprocess.DEVNULL, stderr=subprocess.PIPE)
    return out.stdout or ""


def recreate(db: str) -> None:
    run(["dropdb", "--if-exists", db], stdout=subprocess.DEVNULL)
    run(["createdb", db])


def alembic(db: str, *args: str) -> None:
    host = os.environ.get("PGHOST", "localhost")
    user = os.environ.get("PGUSER", "postgres")
    pw = os.environ.get("PGPASSWORD")
    port = os.environ.get("PGPORT", "5432")
    auth = quote(user) + (":" + quote(pw) if pw else "")
    if host.startswith("/"):
        url = f"postgresql+psycopg2://{auth}@/{db}?host={quote(host)}&port={port}"
    else:
        url = f"postgresql+psycopg2://{auth}@{host}:{port}/{db}"
    env = dict(os.environ, AMCOS_DATABASE_URL=url)
    run([sys.executable, "-m", "alembic", "-c", str(HERE / "alembic.ini"), *args], env=env,
        stdout=subprocess.DEVNULL, stderr=subprocess.PIPE)


def dump(db: str) -> list[str]:
    out = run(["pg_dump", "--no-password", "--exclude-table=public.alembic_version", db],
              stdout=subprocess.PIPE).stdout
    return [line for line in out.splitlines() if line.strip() and not _NOISE.match(line)]


def baseline_files() -> list[str]:
    """The DDL files applied by the baseline revisions mig_001 … BASELINE_HEAD, in order."""
    files = []
    for rev in sorted(VERSIONS.glob("mig_*.py")):
        m = re.search(r'^DDL_FILE\s*=\s*"([^"]+)"', rev.read_text(), re.MULTILINE)
        if m:
            files.append(m.group(1))
        if rev.name.startswith(BASELINE_HEAD + "_"):
            break
    return files


def check_revisions_cover_ddl() -> list[str]:
    problems = []
    ddl_files = sorted(p.name for p in DDL_DIR.glob("*.sql"))
    pinned: dict[str, list[str]] = {}
    for rev in sorted(VERSIONS.glob("*.py")):
        m = re.search(r'^DDL_FILE\s*=\s*"([^"]+)"', rev.read_text(), re.MULTILINE)
        if m:
            pinned.setdefault(m.group(1), []).append(rev.name)
    for f in ddl_files:
        if len(pinned.get(f, [])) != 1:
            problems.append(f"MG-1: {f} is applied by {len(pinned.get(f, []))} revisions (expected 1)")
    for f in pinned:
        if f not in ddl_files:
            problems.append(f"MG-1: revision {pinned[f]} names {f}, which is not in database/ddl")
    return problems


def compare(ref: list[str], mig: list[str], label: str) -> bool:
    if ref == mig:
        print(f"PASS  {label}: pg_dump of the migrated database equals the reference "
              f"({len(ref)} significant lines)")
        return True
    print(f"FAIL  {label}: the migrated database differs from the reference DDL")
    sys.stdout.writelines(difflib.unified_diff([l + "\n" for l in ref], [l + "\n" for l in mig],
                                               "reference-ddl", "alembic-head", n=2))
    return False


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--prefix", default="amcos_schemadiff")
    ap.add_argument("--round-trip", action="store_true",
                    help=f"also downgrade to {BASELINE_HEAD}, upgrade again and compare")
    ap.add_argument("--keep", action="store_true", help="keep the two databases afterwards")
    a = ap.parse_args()
    ref_db, mig_db = f"{a.prefix}_ref", f"{a.prefix}_mig"

    problems = check_revisions_cover_ddl()
    for p in problems:
        print("FAIL  " + p)
    try:
        recreate(ref_db)
        for f in sorted(DDL_DIR.glob("*.sql")):
            psql(ref_db, "-f", str(f))
        recreate(mig_db)
        alembic(mig_db, "upgrade", "head")
    except subprocess.CalledProcessError as e:
        print(f"ERROR {e.cmd[0]} failed:\n{e.stderr or ''}")
        return 2
    ref = dump(ref_db)
    ok = not problems and compare(ref, dump(mig_db), "upgrade head")
    if a.round_trip:
        base_db = f"{a.prefix}_base"
        try:
            recreate(base_db)
            for f in baseline_files():
                psql(base_db, "-f", str(DDL_DIR / f))
            alembic(mig_db, "downgrade", BASELINE_HEAD)
            ok = compare(dump(base_db), dump(mig_db),
                         f"downgrade to {BASELINE_HEAD} (against the baseline files only)") and ok
            alembic(mig_db, "upgrade", "head")
        except subprocess.CalledProcessError as e:
            print(f"ERROR alembic round trip failed:\n{e.stderr or ''}")
            return 2
        ok = compare(ref, dump(mig_db), f"downgrade to {BASELINE_HEAD} and upgrade head") and ok
        if not a.keep:
            run(["dropdb", "--if-exists", base_db], stdout=subprocess.DEVNULL)
    if not a.keep:
        for db in (ref_db, mig_db):
            run(["dropdb", "--if-exists", db], stdout=subprocess.DEVNULL)
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
