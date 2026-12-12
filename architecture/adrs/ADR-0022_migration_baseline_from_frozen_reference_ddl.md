---
id: ADR-0022
title: Migration baseline from frozen reference DDL files (amends ADR-0004)
status: Draft
date: 2026-12-13
deciders: ARB (interim: project owner)
domains: all (database)
related: ADR-0004; DA-001 M19; DBE-003 §2–§4; STD-001 rule 9; QA-001 (database row); GOV-006 Step 18
---

# ADR-0022 — Migration baseline from frozen reference DDL files (amends ADR-0004)

## Status
Draft — proposed in Step 18 (review STEP-18 round 1, finding 1). Not in force until the owner (interim ARB) accepts it.

## Context
ADR-0004 (Draft) decides Alembic for migrations and says: "DDL-000 is kept as the reference schema; WP4 produces Alembic migrations that must reproduce it exactly (verified by schema diff in CI) and DDL-000 then becomes generated documentation". It rejects "hand-written SQL migrations only" as weaker for review and rollback.

By Step 18 the reference schema is six SQL files (DDL-000 … DDL-005, 937 kB): 682 tables, 9 views, 842 foreign keys, hundreds of PL/pgSQL triggers, row-level security policies, grants and the rows of transition tables. Most of it cannot be expressed as Alembic operations or generated from SQLAlchemy models (there are no models before WP7, GOV-008 rule 3; `--autogenerate` produces no triggers, policies or rows). DDL-001 … DDL-005 also refuse to run on tables that hold rows: they were written for an empty database.

## Decision
1. Alembic stays the migration tool (ADR-0004 unchanged on that point). Each revision applies **exactly one** reference DDL file in `database/ddl/`, unchanged, and pins its SHA-256 (DBE-003 rules MG-1, MG-2). The SQL files remain the source of the schema; a revision never contains a second copy of it.
2. A pinned file is **frozen**. A schema change is a new DDL file plus a new revision in the same pull request. This replaces ADR-0004's "DDL-000 then becomes generated documentation".
3. The baseline MIG-001 … MIG-006 (DDL-000 … DDL-005) has **no downgrade**: undoing it means rebuilding the empty database or restoring a backup. Every revision after the baseline has a downgrade that removes exactly what its upgrade added, tested in CI by a round trip (DBE-003 MG-5). This is the QA-001 "apply/rollback" rule with one stated exception.
4. CI proves on every push that `alembic upgrade head` gives exactly the database that applying every DDL file with `psql` gives (full `pg_dump` comparison, DBE-003 §4).

## Alternatives considered
| Option | Pros | Cons | Why not chosen |
| --- | --- | --- | --- |
| ADR-0004 as written: migrations become the source, DDL generated from the database afterwards | One source in Python; DDL always matches | Would need the whole schema rewritten as Alembic operations or raw-SQL blocks now; generated DDL loses the explanatory comments the reviews rely on | Large rewrite with no gain before application code exists |
| Copy each DDL file's SQL into its revision | Revision self-contained | Two copies that can drift | Drift risk |
| Autogenerate from SQLAlchemy models | Standard Alembic workflow | No models yet; misses triggers, policies, grants, rows | Not possible now |
| Downgrades for the baseline (drop everything) | Full QA-001 rollback | A "downgrade" of the first schema is a drop of the database; cluster roles are shared between databases | No value over rebuilding from empty |

## Consequences
- Fix rounds can no longer edit DDL-000 … DDL-006; a fix (for example the DDL-001 transition-cause pattern noted in LOOP_STATE) becomes DDL-007 and MIG-008.
- QA-001's database row needs the baseline exception; ADR-0004's Decision sentence about generated DDL is superseded if this ADR is accepted.
- When application code starts (WP7), SQLAlchemy models are written against the migrated schema; whether later revisions use Alembic operations instead of SQL files can be decided then (this ADR does not forbid it, as long as MG-1's "one reference file per revision" is changed by a new ADR).

## Validation
CI job `migrations` green on `main` (schema diff and round trip); a later step adds DDL-007 / MIG-008 without touching a frozen file.

## Change log
| Date | Status | By | Note |
| --- | --- | --- | --- |
| 2026-12-13 | Draft | Build loop (Step 18) | Proposed after review STEP-18 round 1, finding 1 |
