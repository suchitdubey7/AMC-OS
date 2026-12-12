---
id: DBE-003
title: Migrations, schema-diff check, referential-integrity tests and seeds
status: Draft
version: 0.1
owner: Data Architect
approver: Project owner (interim ARB)
work_package: WP4
last_updated: 2026-12-13
---

# DBE-003 — Migrations, Schema-Diff Check, Referential-Integrity Tests and Seeds

This document explains how the AMC OS database is built and changed from Step 18 on (GOV-006 row 18): the Alembic migrations that reproduce the reference DDL, the check in CI that proves they build exactly the same database, the referential-integrity test suite, and the synthetic seed data. It also closes DBE-001 gaps G4 (no personal data in payloads) and G5 (personal-data column marking).

**Builds on Draft documents:** DA-001 v0.9 (rules M1–M22, especially M4, M12, M19, M21, M22), DDL-000 … DDL-005 and DBT-000 … DBT-005, DBE-001 v0.2, STD-001, QA-001, GOV-003 (all Draft). Nothing here is Approved.

**Status of every decision in this document:** **[DES]** — a design proposal for the owner (interim ARB), unless another label is shown. No regulatory fact is stated here.

**Plain-language terms**

| Term | Meaning here |
| --- | --- |
| Migration (revision) | A small Python file that Alembic runs to move a database from one version of the schema to the next; each has an ID `MIG-nnn` |
| Reference DDL | The SQL files in `database/ddl/` (DDL-000 …). They say what the database must look like |
| Baseline | The first six migrations, MIG-001 … MIG-006, which build an empty database up to the end of Step 16 |
| Frozen file | A reference DDL file that a migration has pinned by its fingerprint (SHA-256); it may no longer be edited |
| Schema diff | Building the database twice — once from the reference files, once through the migrations — and comparing the two completely |
| Orphan | A value in a reference column that points at a row that does not exist |
| Seed | Invented sample data loaded into a non-production database so people can try the system |

## 1. What Step 18 delivers

| Item | Where | ID |
| --- | --- | --- |
| Alembic environment (configuration, runner, revision template) | `database/migrations/` (`alembic.ini`, `env.py`, `ddl_runner.py`, `script.py.mako`, `requirements.txt`) | — |
| Baseline revisions applying DDL-000 … DDL-005 | `database/migrations/versions/mig_001_…` … `mig_006_…` | MIG-001 … MIG-006 |
| Personal-data column comments (DBE-001 G5) | `database/ddl/DDL-006_step18_pii_column_comments.sql`, `database/migrations/versions/mig_007_…` | DDL-006, MIG-007 |
| Schema-diff check | `database/migrations/schema_diff.py`; CI job `migrations` | — |
| Referential-integrity and personal-data tests | `database/tests/DBT-006_step18_referential_integrity_tests.sql` | DBT-006 |
| Migration approach (departs from ADR-0004) | `architecture/adrs/ADR-0022_migration_baseline_from_frozen_reference_ddl.md` | ADR-0022 |
| Synthetic demonstration tenant | `database/seeds/seed_001_synthetic_demo_tenant.sql` | (no ID prefix, G7) |
| DBE-001 generator reads the `PII:` comments; annexes A1 and A5 regenerated | `docs/06_database_engineering/tools/`, DBE-001-A1, DBE-001-A5 | — |

## 2. How the migrations are built, and why

```mermaid
flowchart LR
  subgraph repo[Repository]
    D0[DDL-000] --- D1[DDL-001] --- D5[DDL-005] --- D6[DDL-006]
    M1[MIG-001] -. pins SHA-256 .-> D0
    M2[MIG-002] -. pins .-> D1
    M6[MIG-006] -. pins .-> D5
    M7[MIG-007] -. pins .-> D6
  end
  D0 & D1 & D5 & D6 -->|psql, in name order| REF[(reference database)]
  M1 --> M2 --> M6 --> M7 -->|alembic upgrade head| MIG[(migrated database)]
  REF -->|pg_dump| C{identical?}
  MIG -->|pg_dump| C
```

Each revision applies **exactly one** reference DDL file, unchanged, and pins its SHA-256. The reference files stay the single source of the schema; the migrations are the way to apply them in order, record the version reached (`alembic_version`), and add downgrades for later changes.

**This departs from ADR-0004 (Draft).** ADR-0004 says the Alembic migrations reproduce DDL-000 and that DDL-000 "then becomes generated documentation", and it rejects hand-written SQL migrations as weaker for review and rollback. Here the SQL files stay the source, the revisions only apply them, and the baseline has no rollback (MG-5). The departure is proposed as **ADR-0022** (Draft, amends ADR-0004), which the owner must accept or reject (G9); until then this design is a proposal, like everything in this document.

Alternatives considered (ADR-0022 lists them with pros and cons):

| Option | Why not chosen |
| --- | --- |
| ADR-0004 as written: the migrations become the source and the DDL is generated from the database | The whole schema would have to be rewritten now as Alembic operations or raw-SQL blocks; generated DDL loses the explanatory comments that the reviews of Steps 16a–16e relied on |
| Let Alembic generate revisions from SQLAlchemy models (`--autogenerate`) | There are no models yet (no application code before WP7, GOV-008 rule 3), and autogenerate does not produce triggers, row-level security, grants or the transition rows the DDL ships |
| Copy each DDL file's SQL into its revision | Two copies of 937 kB of SQL that can drift apart; the schema diff would have to catch every drift after the fact |
| Rewrite the DDL as Alembic operations (`op.create_table` …) | Same drift risk, and most of the DDL (PL/pgSQL triggers, policies, DO blocks) would still be raw SQL |

## 3. Migration rules

| Rule | Rule text |
| --- | --- |
| MG-1 | Every file in `database/ddl/` is applied by exactly one revision, and the revisions apply them in file-name order. A schema change is a **new** DDL file plus a **new** revision in the same pull request. `schema_diff.py` fails if a file has no revision or two |
| MG-2 | A DDL file pinned by a revision is **frozen**: it is never edited again. The revision stops with an error if the file's SHA-256 differs from the pinned value. A fix to a frozen file (for example the DDL-001:1512 transition-cause fix noted in LOOP_STATE) goes into a new DDL file and revision |
| MG-3 | The fingerprint is taken after turning Windows line endings into Unix ones, so a checkout on Windows gives the same value |
| MG-4 | The schema-diff check (§4) must pass on every push (CI job `migrations`) |
| MG-5 | The baseline (MIG-001 … MIG-006) has **no downgrade**: undoing it means rebuilding from empty or restoring a backup (ADR-0022 decision 3; QA-001's "apply/rollback" with one stated exception). Every revision after the baseline has a downgrade that removes exactly what its upgrade added, and CI tests it by a round trip (§4) |
| MG-6 | Each revision runs in its own transaction at READ COMMITTED (the bi-temporal rules of DDL-001 need it). Before and after each file the runner clears temporary objects and session settings (`DISCARD TEMP; RESET ALL`), so a file runs as it would in its own `psql` session. The outer `BEGIN;` / `COMMIT;` of a file is removed (at most one pair, nothing but comments after it), so the whole file is one step of the revision's transaction. Because the runner sends files through the database driver, not `psql`, **a DDL file contains no `psql` meta-commands** (`\set`, `\if`, `\echo` …); the schema diff would catch one (review STEP-18 round 1, finding 11) |
| MG-7 | The database address comes only from the environment variable `AMCOS_DATABASE_URL`; no address or password is ever written in the repository (STD-001, GOV-003 §5) |
| MG-8 | A revision that adds tables ends with `platform.apply_tenant_rls()` (DA-001 M19, AGENTS.md §2.4) — in practice its DDL file does, as DDL-000 … DDL-005 do — and comes with DBT tests; every new table must be in DA-001 and DBE-001 (master prompt §21) |
| MG-9 | **Data in existing databases.** DDL-001 … DDL-005 reshape DDL-000 tables without moving rows and refuse to run if those tables hold rows. So the baseline builds **empty** databases only. No database holding real data has been built from DDL-000 … DDL-004 (documentation phase; no deployment) **[ASSUMPTION — owner Q108]**, so no data-moving revision is written. From now on, a revision that changes a table which may hold rows must move the data itself and be tested on a copy (STD-001 rule 9) |
| MG-10 | Alembic's own table `public.alembic_version` lives in schema `public`, outside the 23 AMC OS schemas; it holds only the revision reached. The DBE-001 generator and the schema diff leave it out |

How to run (from the repository root, PostgreSQL 16, superuser or migration owner):

```bash
pip install -r database/migrations/requirements.txt
createdb amcos
AMCOS_DATABASE_URL='postgresql+psycopg2://postgres@/amcos?host=/tmp' \
  alembic -c database/migrations/alembic.ini upgrade head
PGHOST=/tmp PGUSER=postgres python3 database/migrations/schema_diff.py --round-trip
```

The revisions:

| ID | Revision | Applies | What it builds |
| --- | --- | --- | --- |
| MIG-001 | `mig_001` | DDL-000 | Core schema v0.9: 23 schemas, roles, row-level security function, first tables |
| MIG-002 | `mig_002` | DDL-001 | Step 16a: shared building blocks, numeric widening, `platform`, `identity`, `audit`, `master` |
| MIG-003 | `mig_003` | DDL-002 | Step 16b: `product`, `investment`, `portfolio`, `trading`, `execution`, `settlement` |
| MIG-004 | `mig_004` | DDL-003 | Step 16c: `compliance`, `risk`, `accounting`, `valuation`, `nav` |
| MIG-005 | `mig_005` | DDL-004 | Step 16d: `operations`, `workflow`, `documents`, `investor` |
| MIG-006 | `mig_006` | DDL-005 | Step 16e: `distribution`, `finance`, `analytics`, `ai` (end of the baseline) |
| MIG-007 | `mig_007` | DDL-006 | Step 18: `PII:` comments on the 36 personal-data columns (§6); downgrade removes them |

## 4. The schema-diff check

`schema_diff.py` builds `<prefix>_ref` from every reference file with `psql` and `<prefix>_mig` with `alembic upgrade head`, then compares a full `pg_dump` of both: tables, columns, types, defaults, constraints, indexes, functions, triggers, views, row-level security policies, grants, comments, and the **rows** the DDL ships (transition tables, permissions, code lists). Only lines that differ for reasons unrelated to the schema are dropped (dump comments, `SET` lines, `\restrict` keys of newer `pg_dump` versions). It also checks rule MG-1.

With `--round-trip` it then downgrades the migrated database to the end of the baseline (`mig_006`), compares it with a third database built from the baseline files only, upgrades again and repeats the first comparison. This proves that MIG-007's downgrade removes exactly what its upgrade added.

What it does not compare: database roles (they belong to the server, not to one database; both databases share them) and server settings. Results in Step 18 (run locally on PostgreSQL 16.15): all three comparisons identical (27,825 significant dump lines; 27,789 for the baseline). A deliberate change (one extra column comment) was reported as a difference, and an edited frozen file stopped the upgrade with the MG-2 error at the revision that pins it, leaving the database at the revision before (tested with DDL-006: stopped at `mig_007`, left at `mig_006`).

## 5. Referential-integrity test suite (DBT-006)

DBT-006 runs after DBT-000 … DBT-005, so it also checks the rows their fixtures left. Checks already in DBT-001 (no floating-point money, forced row-level security, the M3 list, cross-schema foreign keys only to `platform`, `master`, `product`, tenant-first composite foreign keys) are not repeated.

| Test | What it proves | Rule |
| --- | --- | --- |
| R1 | Every table has a primary key; every tenant table's key starts with `tenant_id` | M1, M2 |
| R2 | All 842 foreign keys are validated and use `NO ACTION` / `RESTRICT`: deleting or changing a row never cascades to, or empties, the rows that point at it | M12 **[DES]** |
| R3 | Behaviour: a plan needs an existing scheme of the **same tenant** (refused by `plan_tenant_id_scheme_id_fkey`, checked by name); a scheme with child rows cannot be deleted (refused by a foreign key to `product.scheme`) | M2 |
| R4 | The same-schema references without a declared foreign key are exactly the 40 of the register (§5.2): a new one fails the test until it gets a foreign key or a register row with a reason | M4 |
| R5, R5b | None of the 38 checked references has an orphan value; a planted orphan is found (and rolled back) | M4 |
| R6 | Counts the other `*_id` columns that have no foreign key (423 today): ID references across schemas or not resolvable by name (information only, G3) | M4 |
| R7 | Every column named like personal data — the DBE-001 rule C2 pattern, one of the plain names of R8 such as `pan`, `mobile`, `date_of_birth`, or a name ending `_pan`, `_dob`, `_mobile`, `_phone`, `_aadhaar` — carries a `PII:` comment; every marked column is in `investor`, `distribution` or `identity`, except the two recorded ones (§6) | M22, DBE-001 G5 |
| R8, R8b | No personal-data key name (the 36 marked column names except `name`, `value`, `address`, plus 29 plain names such as `pan`, `account_number`, `mobile`, `date_of_birth`, `aadhaar`, `ckyc_number`, `holder_name`: 53 in all) appears at any depth in the six payload columns (audit before / after images, `platform.outbox_event.payload`, `trading.order_event.detail`, `ai.tool_call_log.input_payload`, `ai.proposal.payload`); planted keys (`pan_last4`, and a plain `pan` inside an array) are found | M22, DBE-001 G4 |

Result in Step 18: 10 of 10 pass (R6 prints a count) on the reference database after DBT-000 … DBT-005 (which still pass: 23, 43, 91, 157, 139, 207 checks).

### 5.1 Foreign keys and ID references

DA-001 M4 says foreign keys are declared inside a schema, while links across schemas (other than to `platform.tenant`, `master.*`, `product.*`) are **ID references**: plain `<entity>_id` columns checked by the owning module and by reconciliation, so that a module can later move to its own database. M21 makes `approval_request_id` such an ID reference on every table.

### 5.2 Register of same-schema references without a foreign key

DBT-006 finds 40 columns `<x>_id` in a schema that also has a table `<x>`, with no foreign key. They break M4 as written. 33 are the key columns of **closure tables** (the END / RETRACT rows of D-76, made by the shared helper `make_bitemporal`, which creates no foreign key to the anchor); 5 are ordinary columns (`analytics.dq_result.pipeline_run_id`, `documents.legal_hold.document_id`, `operations.inbound_file.connection_id`, `operations.load_run.inbound_file_id`, `workflow.approval_decision.delegation_id`); 2 are M21 `approval_request_id` columns inside `workflow` itself (`workflow.approval_chain`, `workflow.delegation_version`), which stay ID references and are not checked for orphans because the DBT fixtures use placeholder request IDs. For 33 of the 38 checked columns the target is unique on `(tenant_id, <key>)`, so a foreign key can be declared. For the other 5 it cannot as the tables stand: `documents.legal_hold.document_id` points at a document whose key includes the version number, and the four `*.external_identifier_closure` tables point at bi-temporal version tables that have no anchor table (the orphan check accepts a match with any version). Owner question **Q107** asks whether to declare the 33 foreign keys (and add anchors for the other 5) in a new DDL file; until then R5 detects orphans after the fact.

### 5.3 Cross-schema ID references

The 423 other `*_id` columns without a foreign key include `maker_user_id`, `request_id`, `owner_user_id` and similar, which point at `identity.app_user`, `workflow.approval_request` and other modules' records. A complete register (column → target module, interface and reconciliation) is gap G3; it belongs with DA-002 lineage (Step 19) and the per-module database roles of ADR-0020.

### 5.4 Personal data in payloads — limits

| # | Limit |
| --- | --- |
| L1 | R8 checks **key names**, not values: a personal-data value under an innocent key (for example free text in an AI message) is not found. AI message text and document contents are not scanned |
| L2 | The fixtures leave few payload rows (2 audit events without images, no outbox events, 32 order events, 3 tool calls, 2 proposals), so R8 is a guard for future data more than a proof about today's |
| L3 | The generic names `name`, `value` and `address` are left out of the key list, because payloads use them for things that are not about a person (a scheme name); a person's name must therefore never travel under the key `name` **[DES]** |
| L4 | "Masked" has no agreed format yet, so R8 allows **no** personal-data key at all in these payloads (records are referred to by ID); a masking format, if one is needed, comes with SEC-001 (Step 25) |
| L5 | The plain-name list is fixed in DBT-006 **[DES]**: a payload using another word for a personal identifier (for example a vendor's own field name) is not found. Payloads refer to people and bank accounts by ID; `account_number` is refused in payloads even for a scheme's own account |

## 6. Personal-data column comments (DBE-001 G5)

DDL-006 marks every personal-data column with a comment of the form `PII: <why>` — for example `COMMENT ON COLUMN investor.investor.pan_ciphertext IS 'PII: encrypted with the tenant data key'`. The comment is the one place that says a column holds personal data:

- the DBE-001 generator reads it (it no longer guesses from column names, and stops if a column named like personal data has no comment);
- DBT-006 R7 fails when a column named like personal data (rule C2 pattern, a plain name such as `pan`, `mobile`, `date_of_birth`, or a name ending `_pan`, `_dob`, `_mobile`, `_phone`, `_aadhaar`) has no `PII:` comment, so such a column cannot be added unmarked; a personal-data column with an unusual name still depends on its author marking it;
- DBT-006 R8 takes the key names it looks for from the marked columns plus the fixed plain-name list (§5, L5).

The 36 marked columns are the DBE-001 rule C2 list plus the two G5 found: `distribution.external_identifier.value` (a distributor's outside code; the distributor may be an individual) and `platform.notification_channel.address` (may be a person's own mailbox). With them, `platform.notification_channel`, `distribution.external_identifier` and its closure table become `RESTRICTED_PII` (DBE-001 v0.2: 59 tables and views). The two columns outside `investor`, `distribution` and `identity` — `audit.audit_event.client_ip` (Q106) and `platform.notification_channel.address` — are the recorded exceptions to M22.

## 7. Seeds

| Rule | Rule text |
| --- | --- |
| S1 | Seeds hold **synthetic** data only (GOV-003 §5): invented names, the reserved domain `demo-amc.example` (RFC 2606) for e-mail addresses, IDs starting `dec00000-` |
| S2 | A seed runs only when the caller states that the target is not production (`psql -v seed_non_production=yes`), and never on a database that has a `PRODUCTION` cell |
| S3 | A seed can run twice without changing anything (every insert skips existing rows) and checks at the end that its rows are there |
| S4 | A seed loads no business fact or rule — no role grants, schemes, securities, prices, holidays, configuration values or thresholds: those need approvals and facts only an AMC can give (AGENTS.md §3.3). Test fixtures stay in `database/tests/` |

`seed_001_synthetic_demo_tenant.sql` loads one non-production cell (`DEMO-CELL-1`, shared, `ap-south-1` as ADR-0018), one tenant `DEMO_AMC` (`ACTIVE`), the currency INR with 2 decimal places (ISO 4217, maintained by SIX: <https://www.six-group.com/en/products-services/financial-information/data-standards.html>; source not opened in Step 18) **[IND]**, and four users (administrator, fund manager, fund accountant, service identity). Tested in Step 18: refused without `seed_non_production=yes`; loaded twice on a migrated database (4 users, tenant `ACTIVE`); refused on a database with a `PRODUCTION` cell.

## 8. Gaps and open points

| # | Gap | Closed by |
| --- | --- | --- |
| G1 | The baseline has no downgrade (MG-5); QA-001 asks that migrations "apply/rollback" | Owner: accept or reject ADR-0022 (decision 3) |
| G2 | 40 same-schema references have no foreign key, against M4; 33 could have one today, 5 need an anchor or document-key change first (§5.2) | Owner question **Q107**; then a new DDL file and revision |
| G3 | No full register of the 423 cross-schema ID references and their reconciliation (§5.3) | DA-002 (Step 19); ADR-0020 |
| G4 | The DBE-001 annexes cannot be regenerated in CI as an exact diff: fixture rows carry clock times, random IDs and transaction numbers. Step 18 regenerated A1 and A5 by hand and kept unchanged example values | Make the generator print fixed placeholders for clock, random and transaction values, then add a CI check (CI is owner-only) |
| G5 | Moving existing data (MG-9) is not designed: the baseline is for empty databases | Owner question **Q108** |
| G6 | Loading a live AMC's existing schemes and history at onboarding (owner question Q91, default "the one-off data migration") is a **tenant data migration**, not a schema migration; Step 18 does not build it | Pilot migration and parallel-run plan (master prompt §19 roadmap) |
| G7 | GOV-001 §2 has no ID prefix for seed files; seeds are named `seed_nnn_…` and governed by this document | Owner: add a prefix to GOV-001 §2 (owner-only file) if wanted |
| G8 | The CI job `migrations` (`.github/`, owner-only) has been run only locally in pieces (socket connection, PostgreSQL 16.15, Python 3.13); its first run on GitHub failed only because `ubuntu-latest` is now Ubuntu 26.04, which has no `postgresql-client-16`; the job is pinned to `ubuntu-24.04` (Python 3.12, `postgres:16` service) and then passed (schema diff 3/3, seed loaded twice; run 49016026895) | Closed in Step 18 |
| G9 | The migration approach (§2) departs from ADR-0004 | Owner (interim ARB) **must** accept or reject ADR-0022 before the approach is relied on; if rejected, the migrations are rewritten as ADR-0004 says |

## 9. Effects on other documents

| Document | Change | When |
| --- | --- | --- |
| DBE-001 | v0.2: G4 and G5 closed; rule C2 reads the `PII:` comments; totals 59 `RESTRICTED_PII`, 494 `CONFIDENTIAL`; annexes A1, A5 regenerated | This step |
| QA-001 | Database row: "Migrations apply/rollback" — add the baseline exception (MG-5) if ADR-0022 is accepted | Next QA-001 revision |
| DA-001 | M4: decide whether closure-table keys get foreign keys (Q107); M22: the two recorded exceptions (§6) | Next DA-001 revision |
| GOV-001 | Register rows for DBE-003, DDL-006, DBT-006, MIG-001 … MIG-007, ADR-0022 | This step |
| ADR-0004 | Decision sentence "DDL-000 then becomes generated documentation" superseded if ADR-0022 is accepted | Owner |
| `database/migrations/README.md`, `database/seeds/README.md` | Describe the contents | This step |

## 10. Non-functional requirements

No new NFR is proposed. The rules apply STD-001 rule 9 (no production database change outside a reviewed Alembic migration), QA-001 (database tests on every pull request touching `database/`), DA-001 M19 (migration governance) and NFR-PRIV-001 / NFR-PRIV-002 / NFR-PRIV-004 (personal data), as DBE-001 §10 does.
