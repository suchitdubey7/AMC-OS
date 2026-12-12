"""Alembic environment for AMC OS (DBE-003 §3).

Online mode only: the revisions run SQL against a live PostgreSQL 16 database.  The database
URL comes from the environment variable AMCOS_DATABASE_URL (for example
`postgresql+psycopg2://postgres@/amcos?host=/tmp`), never from a file in the repository, so no
credential is ever committed (STD-001, GOV-003).  Each revision runs in its own transaction.
"""
from __future__ import annotations

import os
import sys
from pathlib import Path

from alembic import context
from sqlalchemy import create_engine, pool

sys.path.insert(0, str(Path(__file__).resolve().parent))  # lets revisions import ddl_runner

config = context.config


def _url() -> str:
    url = os.environ.get("AMCOS_DATABASE_URL")
    if not url:
        raise RuntimeError("Set AMCOS_DATABASE_URL to the target database "
                           "(e.g. postgresql+psycopg2://postgres@/amcos?host=/tmp)")
    return url


def run_migrations_offline() -> None:
    raise RuntimeError("Offline (--sql) mode is not supported: the baseline revisions run the "
                       "reference DDL files directly (DBE-003 §3).")


def run_migrations_online() -> None:
    engine = create_engine(_url(), poolclass=pool.NullPool,
                           isolation_level="READ COMMITTED")  # DDL-001 BT rules need READ COMMITTED
    with engine.connect() as connection:
        context.configure(connection=connection, target_metadata=None,
                          transaction_per_migration=True)
        with context.begin_transaction():
            context.run_migrations()


if context.is_offline_mode():
    run_migrations_offline()
else:
    run_migrations_online()
