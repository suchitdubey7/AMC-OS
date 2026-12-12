# database/migrations

Alembic migrations that build the AMC OS database. Rules and design: [DBE-003](/docs/06_database_engineering/DBE-003_migrations_referential_integrity_and_seeds.md) (Draft, Step 18).

| File | Purpose |
| --- | --- |
| `alembic.ini`, `env.py`, `script.py.mako` | Alembic configuration; the database address comes only from `AMCOS_DATABASE_URL` |
| `ddl_runner.py` | Applies a frozen reference DDL file from `database/ddl/` unchanged, after checking its pinned SHA-256 |
| `versions/mig_001_…` … `mig_006_…` | MIG-001 … MIG-006: the frozen baseline (DDL-000 … DDL-005); no downgrade |
| `versions/mig_007_…` | MIG-007: personal-data column comments (DDL-006), with downgrade |
| `schema_diff.py` | Schema-diff check: `alembic upgrade head` must equal every DDL file applied with `psql`; `--round-trip` also tests downgrades |
| `requirements.txt` | Pinned tool versions (Alembic, SQLAlchemy, psycopg2) |

A schema change is a new DDL file **and** a new revision in the same pull request; a DDL file pinned by a revision is never edited again (DBE-003 §3, rules MG-1, MG-2).

```bash
pip install -r database/migrations/requirements.txt
AMCOS_DATABASE_URL='postgresql+psycopg2://postgres@/amcos?host=/tmp' \
  alembic -c database/migrations/alembic.ini upgrade head
PGHOST=/tmp PGUSER=postgres python3 database/migrations/schema_diff.py --round-trip
```
