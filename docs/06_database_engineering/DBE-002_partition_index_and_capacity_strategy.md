---
id: DBE-002
title: Partition, index and capacity strategy
status: Draft
version: 0.1
owner: Data Architect
approver: Project owner (interim ARB)
work_package: WP4 / Step 19
last_updated: 2026-12-13
---

# DBE-002 — Partition, Index and Capacity Strategy

This document says which tables are split into partitions and how those partitions are created, watched, archived and dropped; how indexes are chosen; how big the database of the largest tenant is expected to be; when analytics should move to ClickHouse; and how long each kind of cached value may live. It is GOV-006 row 19 (second half; the first half is [DA-002](../05_data_architecture/DA-002_ingestion_lineage_and_data_quality.md)), master prompt §7 items 13 ("Indexed query paths"), 14 ("Controlled partitioning") and 15 ("Archival and retention policies") and its "Index strategy" and "Partition strategy" deliverables. It closes DA-001 §6.1's pointer ("Partition boundaries, creation ahead of time and archiving are DBE-002"), sets the ClickHouse trigger values DA-001 §6.2 point 2 asked for, and closes EA-003 G9 (cache time-to-live per use, ADR-0017 decision 6) in design.

**Builds on Draft documents:** DA-000 v0.9 (Ch 9, 10), DA-001 v0.9 (§6, M1–M22), DBE-001 v0.2, DBE-003 v0.1, DDL-000 … DDL-006, EA-004, EA-005, ADR-0007, ADR-0017, PRD-016 (all Draft; DBE-003 and DDL-006 still wait for the owner to merge). Nothing used here is Approved.

**Status of every decision in this document:** **[DES]**, unless another label is shown. Sizes, volumes and trigger values are **[ASSUMPTION]** until the capacity test (EA-004 §4.2, QA-001) measures them. Retention periods are **[VAL — REG-001, Step 25]**. Facts about the reference database were read from its catalogue in this step (PostgreSQL 16.15, DDL-000 … DDL-006 applied, DBT-000 … DBT-006 passing); facts about PostgreSQL's behaviour marked "tested" were tried on the same server in this step.

**Plain-language terms**

| Term | Meaning here |
| --- | --- |
| Partition | One slice of a big table (for example one month of journal lines), stored as its own table; queries go to the parent table and PostgreSQL reads only the slices it needs |
| Default partition | A catch-all slice for rows that fit no other slice |
| Horizon | How far into the future partitions already exist |
| Detach / attach | Taking a slice out of the parent table (to archive it) or putting a ready-made table in as a slice |
| Supporting index | An index that starts with a foreign key's columns, so the database can find the rows that point at a record without reading the whole table |
| Volume class | V1 (small), V2 (medium), V3 (more than about 10 million rows a year for the largest tenant) |
| Time-to-live (TTL) | How long a cached value may be used before it must be read again from the database |

## 1. What Step 19 delivers (this document's half)

| Item | Where | ID |
| --- | --- | --- |
| Current state of partitioning, read from the catalogue, and five findings | §2 | — |
| Partition rules PT-1 … PT-12, archive procedure | §3 | — |
| Volume classes and capacity model for the largest tenant | §4 | — |
| Index rules IX-1 … IX-10 and the list of 323 foreign keys without a supporting index | §5; [DBE-002-A1](DBE-002-A1_foreign_keys_without_index.md); generator `docs/06_database_engineering/tools/dbe002_fk_index_report.py` | DBE-002-A1 |
| ClickHouse trigger values | §6 | — |
| Cache time-to-live per use (EA-003 G9) | §7 | — |
| Operating settings, monitoring and the tests to add with DDL-007 | §8, §9 | — |

## 2. Partitioning today (reference database, 13 Dec 2026)

16 tables are partitioned, all by `RANGE` on one date or timestamp column:

| Table | Key | Grain | Partitions built | Default partition | Last date covered |
| --- | --- | --- | --- | --- | --- |
| `audit.audit_event` | `occurred_at` | Month | 2026-11, 2026-12 | Yes | 31 Dec 2026 |
| `audit.access_log` | `accessed_at` | Month | 2026-11, 2026-12 | Yes | 31 Dec 2026 |
| `execution.fill` | `executed_at` | Month | 2026-11, 2026-12 | Yes | 31 Dec 2026 |
| `execution.raw_message` | `received_at` | Month | 2026-11, 2026-12 | Yes | 31 Dec 2026 |
| `settlement.raw_message` | `received_at` | Month | 2026-11, 2026-12 | Yes | 31 Dec 2026 |
| `accounting.journal_line` | `accounting_date` | Month | 2026-11, 2026-12 | Yes | 31 Dec 2026 |
| `investor.investor_txn` | `txn_date` | Month | 2026-11, 2026-12 | Yes | 31 Dec 2026 |
| `portfolio.position_event` | `event_date` | Month | 2026-11, 2026-12 | Yes | 31 Dec 2026 |
| `ai.tool_call_log` | `called_at` | Month | 2026-12 … 2027-12 | Yes | 31 Dec 2027 |
| `ai.retrieval_log` | `retrieved_at` | Month | 2026-12 … 2027-12 | Yes | 31 Dec 2027 |
| `portfolio.snapshot_position` | `as_of_date` | Year | 2026, 2027 | **No** | 31 Dec 2027 |
| `compliance.check_result` | `checked_on` | Year | 2026, 2027 | **No** | 31 Dec 2027 |
| `valuation.price` | `price_date` | Year | 2026, 2027 | **No** | 31 Dec 2027 |
| `valuation.valuation_result` | `valuation_date` | Year | 2026, 2027 | Yes | 31 Dec 2027 |
| `settlement.holding_statement` | `statement_date` | Year | 2026, 2027 | Yes | 31 Dec 2027 |
| `analytics.dq_result` | `business_date` | Year | 2026, 2027 | Yes | 31 Dec 2027 |

Findings:

| # | Finding | Effect | Rule |
| --- | --- | --- | --- |
| P1 | Eight monthly tables have partitions only up to **31 Dec 2026**; nothing creates more. Any database running into January 2027 puts those rows into the default partition | No outage (the default takes the rows), but every later step of §3 gets harder (P5); there is no deployed database today, so nothing is affected yet | PT-6; DDL-007 |
| P2 | `portfolio.snapshot_position`, `compliance.check_result` and `valuation.price` have **no default partition**: a row dated 2028 is refused | An insert outside the built years fails outright | PT-9 |
| P3 | `settlement.holding_statement` is partitioned (DDL-002) but is missing from DA-001 §6.1's list | Documentation only | DA-001 next revision |
| P4 | In 11 partitions built by DDL-000 (`journal_line`, `audit_event`, `check_result`, `fill`: 2026 months / years and defaults) the application role `amc_app` holds `UPDATE` directly on the partition although the parent table no longer grants it. Each of these partitions has the parent's "immutable" trigger, which refuses the update, so the rule still holds — but only through the trigger. All 16 parents' partitions do have forced row-level security with the tenant policy (`platform.apply_tenant_rls()` reaches partitions) | Defence in depth missing on immutable tables | PT-8; DDL-007 |
| P5 | Tested: creating a partition for a range fails while the default partition holds a row of that range ("updated partition constraint for default partition … would be violated"); `DETACH PARTITION … CONCURRENTLY` is refused when a default partition exists; `CREATE TABLE … PARTITION OF` and a plain `DETACH` take an `ACCESS EXCLUSIVE` lock on the parent, while `ATTACH PARTITION` takes only `SHARE UPDATE EXCLUSIVE` on the parent — but, per the PostgreSQL 16 `ALTER TABLE` page (quoted in review STEP-19 round 2), also `ACCESS EXCLUSIVE` on the table being attached and on the default partition, which it scans unless a constraint proves the new range is not in it; `CREATE INDEX CONCURRENTLY` is refused on a partitioned table | Shapes PT-7, PT-9, PT-10 and IX-10 | — |

Timestamp partitions start at 00:00 Indian Standard Time (bounds read back as `+05:30`), which matches business days (DA-001 time model). Monthly bounds for `date` columns are calendar months.

## 3. Partition rules

| Rule | Rule text |
| --- | --- |
| PT-1 | **Which tables.** A table is partitioned when it is volume class V3 **and** its rows are never updated after a period closes (logs, insert-only facts, daily snapshots), so old slices can be archived whole. The 16 tables of §2 stay partitioned. Candidates to measure in the capacity test, not partitioned now: `distribution.commission_line`, `trading.order_event`, `investor.communication`. Outbox, inbox and idempotency tables are **not** partitioned (DA-001 §6.1: their unique keys must hold across all rows) |
| PT-2 | **Key.** The business date for financial facts (`accounting_date`, `txn_date`, `price_date` …), the event time for logs. The key is part of the primary key and of every unique key (as built; PostgreSQL requires it) |
| PT-3 | **Grain.** Monthly for V3 facts and logs; yearly for daily snapshots and results (as built, DA-001 §6.1). A grain changes only by a new DDL file that re-creates future partitions; past partitions are never re-sliced |
| PT-4 | **Boundaries.** `date` keys: first day of the month / year. `timestamptz` keys: 00:00 Asia/Kolkata on that day; the creating session sets `TimeZone = 'Asia/Kolkata'` explicitly so a server in another zone gives the same bounds |
| PT-5 | **Names.** `<table>_YYYY_MM`, `<table>_YYYY`, `<table>_default`, in the parent's schema (as built) |
| PT-6 | **Horizon.** Monthly tables always have at least **three** future months; yearly tables have next year's partition from **1 October** of the year before. A database function `platform.ensure_partitions()` (to be written in DDL-007 with a registry table `platform.partition_policy` listing table, grain and horizon) creates what is missing. Creating or attaching a partition needs the owner of the parent table, `amc_migration_owner`, whose credential ADR-0020 decision 4 keeps "only by the migration pipeline (CI/CD, from the secrets manager) … never by the application or a person's day-to-day login", with each use logged. So the function is run **by the migration pipeline**, on a monthly schedule and after every deployment — not by an application or worker role, and not by a new definer function that would need its own ADR-0020 exception. A three-month horizon leaves two missed runs of slack, and the horizon alert (§8) fires before the third (review STEP-19 round 1, finding 4). Creating a partition is a routine operation of the shipped function, not a schema change, so it needs no new migration; changing `partition_policy` does |
| PT-7 | **Create without blocking.** The function creates each new slice as a plain table with the parent's columns and a `CHECK` constraint equal to the partition bounds, then `ATTACH`es it — `SHARE UPDATE EXCLUSIVE` on the parent instead of the `ACCESS EXCLUSIVE` that `CREATE TABLE … PARTITION OF` takes (P5). The attach still takes `ACCESS EXCLUSIVE` on the default partition (P5), so it waits for any query reading the default partition, and new readers queue behind it. To keep that wait short: the empty default partition carries a `CHECK` constraint excluding the ranges of the next horizon, so the attach does not scan it; the function sets a short `lock_timeout` and retries later instead of queuing; and it runs outside the NAV window (EA-004 §4.1) |
| PT-8 | **Security of new slices.** After attaching, the function calls `platform.apply_tenant_rls()` (forced row-level security and the tenant policy on the new slice) and grants **nothing** on the slice to application roles: they reach rows only through the parent, whose grants, triggers and policies apply. DDL-007 also revokes the direct partition grants of P4 |
| PT-9 | **Default partitions.** Every partitioned table has a default partition as a safety net (add it to the three tables of P2), and the default must stay **empty**: one row in a default partition raises an alert (§8). A non-empty default is emptied by a repair procedure in a maintenance window: detach the default (plain detach, `ACCESS EXCLUSIVE`), create and attach the missing slices, move the rows with `INSERT … SELECT` under the same triggers, re-attach the empty default. Trade-off: a default partition blocks concurrent detach (P5), so archiving takes a short exclusive lock (PT-10); without it a missed horizon would stop writes, including the audit trail |
| PT-10 | **Archive.** Only whole slices older than the online window (five years online **[ASSUMPTION — DA-000 Ch 9; owner question Q113]**) are archived: (1) in a maintenance window, detach the slice (`ACCESS EXCLUSIVE` on the parent for a moment); (2) export it to Parquet under `archive/{tenant_id}/{schema.table}/{period}` in object storage, per tenant, with row count and SHA-256 per file; (3) read the export back and compare counts and per-tenant amount sums; (4) keep the detached table read-only until the check passes; (5) drop it only when the retention period of every row's class has ended **[VAL — REG-001]** and no legal hold names it (`documents.legal_hold`). Archived slices stay queryable from analytics. A slice still pointed at by a foreign key (for example `investor.investor_txn` rows superseded by later rows, or referenced from other tables) cannot be detached until the referencing slices go first; the archive order follows the foreign keys |
| PT-11 | **No tenant sub-partitioning in shared cells.** A shared cell has at most 10 tenants (EA-004 §4.2 **[ASSUMPTION]**); tenant-first indexes and row-level security are enough. A tenant too big for that gets a dedicated cell (EA-004 §4.2, "more than one third") rather than hash sub-partitions |
| PT-12 | **Pruning.** Every query on a partitioned table states a range of the partition key, so PostgreSQL reads only the slices needed; query reviews check the plan shows the pruning (IX-9) |

## 4. Volume classes and capacity

### 4.1 Volume classes

| Class | Rows a year, largest tenant | Examples | Treatment |
| --- | --- | --- | --- |
| V1 | Below 100,000 | Reference data, configuration, schemes, rules, state machines' transition tables | Primary and unique keys; foreign-key indexes only when measured |
| V2 | 100,000 to 10 million | Orders and their versions for most AMCs, NAV results, settlement instructions, commission lines of smaller AMCs | Indexes for named query paths; measured in the capacity test |
| V3 | More than 10 million | The 16 partitioned tables; investor mirror tables (`investor.investor`, `investor_version`, `folio`, `folio_holder`, `nominee`, `bank_account`, `bank_account_version`, `communication`); `accounting.journal_batch`; `distribution.commission_line`; `trading.order`, `order_version`, `order_event`; `settlement.trade`, `instruction`; `platform.outbox_event` | Partitioned where PT-1 allows; every foreign key indexed (IX-3) |

The V3 list is the one the annex generator uses. It rests on the DA-000 Ch 9 largest-tenant assumption (10 million folios, 50 million investor transactions a year, about 1 million journal lines on peak days, five years online) **[ASSUMPTION — NFR-SCAL-004]**.

### 4.2 Size of the largest tenant

Row sizes below are **estimates from the column types** in the catalogue: fixed-width types at their size, `numeric` at 12 bytes, `text` at 24 bytes, `jsonb` at 300 bytes, `bytea` at 33 bytes, plus 28 bytes of row header; each index entry about 70 bytes **[ASSUMPTION — to be replaced by measured sizes in the capacity test]**.

| Table | Columns | Indexes | Estimated row incl. indexes | Rows a year (DA-000 Ch 9) | About a year | Five years online |
| --- | --- | --- | --- | --- | --- | --- |
| `investor.investor_txn` | 41 | 4 | ~730 + 4 × 70 ≈ 1,010 bytes | 50 million | ~50 GB | ~250 GB |
| `accounting.journal_line` | 13 | 3 | ~260 + 3 × 70 ≈ 470 bytes | ~250 million | ~118 GB | ~590 GB |
| **Both** | | | | | **~168 GB** | **~840 GB** |

DA-000 Ch 9 and EA-004 §4.1 used about 400 bytes per investor transaction and 250 bytes per journal line *including* indexes (about 80 GB a year, 400 GB for five years). The column-type estimate is about twice that (~168 GB against ~82.5 GB a year), because `investor_txn` has 41 columns and both tables carry several indexes. The difference matters for EA-004 §4.2: a tenant of this size would need well over one third of a shared cell's database and would be offered a dedicated cell. Neither figure is measured; the capacity test settles it (owner question **Q113**). The other V3 tables (audit trail, AI logs, investor mirror versions, positions) are not estimated here: their row counts depend on how many writes each business process makes, which the first build increment will show.

### 4.3 Analytics database

The analytics database (DA-002 §2) holds staging copies of the published columns (roughly the size of those columns in the operational database, without the operational indexes), curated history and marts. Planning figure: **1 to 1.5 times** the operational size of the published tables **[ASSUMPTION]**, on its own storage, outside the operational cluster's backups' recovery-time target (it can be rebuilt from the operational database and the raw zone).

## 5. Index rules

Facts (reference database): 960 indexes on non-partition tables (870 B-tree, 90 GiST); every index of a tenant table starts with `tenant_id` except two: `platform.tenant_tenant_code_key` on the tenant table itself (`platform.tenant` is left out by `platform.apply_tenant_rls()`), and `platform.outbox_event.outbox_unpublished_ix` on `occurred_at` for unpublished events; the outbox relay works tenant by tenant under row-level security (EA-005 §2), so a `(tenant_id, occurred_at)` index serves it as well and DDL-007 should replace it); 697 declared foreign keys (842 counting the copies PostgreSQL keeps per partition, as DBE-003 R2 counts them), of which 323 have no supporting index (a partial index does not count, since it does not cover every row).

| Rule | Rule text |
| --- | --- |
| IX-1 | **Tenant first.** Every index of a tenant table starts with `tenant_id`; `platform.tenant` itself is not a tenant table in this sense and is exempt. Today `outbox_unpublished_ix` (above) breaks the rule; it is replaced in DDL-007 |
| IX-2 | **Keys are the business identity.** Primary and unique keys state what makes a row unique for the business (for example `(tenant_id, rta_code, rta_txn_ref)`), never only a generated ID |
| IX-3 | **Foreign keys on V3 tables have a supporting index.** The 50 foreign keys on V3 tables without one ([DBE-002-A1](DBE-002-A1_foreign_keys_without_index.md), recommendation ADD) get an index in DDL-007 — among them `provenance_load_run_fk` on `investor.investor_txn`, `folio`, `folio_holder`, `investor_version`, `nominee`, `bank_account_version`, `valuation.price` and `settlement.holding_statement` (finding all rows of one load, for a correction or a reload), `investor_txn_supersedes_fk` (finding the version that replaced a row), `execution.fill`'s link to its broker order and `valuation.valuation_result`'s link to its run, and two that today have only a partial index (`distribution.commission_line` → its run, `trading.order` → its scheme). The other 273 (MEASURE) get an index only when a measured query or a parent-row check needs it: in this model parent rows are almost never deleted (DBE-003 R2, no cascades), so the index's main use is reading, and each index costs write time and space |
| IX-4 | **Partial indexes for open work.** Queues of open items (open orders, open breaks, unpublished events, pending approvals) use partial indexes on the open states (as built, DA-000 Ch 9) |
| IX-5 | **GiST for "no overlap".** Exclusion constraints on validity periods use GiST (as built: 90 GiST indexes, mostly the bi-temporal tables of DA-001 BT-1 … BT-5) |
| IX-6 | **BRIN only when measured.** A BRIN index on an append-only timestamp of a very large partition is added only when the capacity test shows a B-tree too large for its use |
| IX-7 | **Covering indexes for named hot queries.** `INCLUDE` columns only for a named query with a measured plan, for example the trial balance (`journal_line_tb_ix`, as built) |
| IX-8 | **Names.** `<table>_<purpose>_ix` and `<table>_<purpose>_ux`; constraint-made indexes keep PostgreSQL's names (DBT-002 pins some constraint names) |
| IX-9 | **Every index has a reason.** A new index names the query it serves and comes with its plan (`EXPLAIN`) in the pull request; `pg_stat_user_indexes` is reviewed monthly and an index unused for 90 days is proposed for removal (a change by DDL file, MG-1) |
| IX-10 | **Building indexes on large live tables.** On a partitioned table, `CREATE INDEX CONCURRENTLY` is refused (P5); the index is created `ON ONLY` the parent, then concurrently on each slice, then each slice's index is attached. `CONCURRENTLY` cannot run inside a transaction, but DBE-003 MG-6 runs every revision in one transaction, so such a revision needs a documented exception to MG-6 (gap G4). On empty databases (the case today, MG-9) a plain `CREATE INDEX` is used |

## 6. When analytics moves to ClickHouse (DA-001 §6.2 point 2)

The pilot runs analytics on a separate PostgreSQL database (DA-002 §2; Q65 still open). ClickHouse — one database per tenant inside the cell's ClickHouse (DA-001 §6.2 point 3) — is added when **any one** of these is measured **[ASSUMPTION — values to confirm in the capacity test; owner question Q113]**:

| # | Trigger | Measured by |
| --- | --- | --- |
| C1 | Standard daily datasets miss their T+0 / T+1 time (NFR-PERF-025) on more than 3 business days in a calendar month, after index and model tuning | `analytics.dataset_certification` and pipeline run times |
| C2 | Warehouse query p95 above 5 seconds for standard reports (NFR-PERF-026) for two weeks running, after tuning | Query statistics of the analytics database |
| C3 | The analytics database of one cell passes 2 TB, or `fct_holdings_daily` plus `fct_investor_txn` pass 1 billion rows | Database size; table statistics |
| C4 | A dedicated-cell customer asks for it in its contract | Contract |

Iceberg tables for the lake layers come with ClickHouse (DA-002 §2, Q111).

## 7. Cache time-to-live per use (EA-003 G9; ADR-0017 decision 6)

Everything cached can be rebuilt from PostgreSQL and is never a source of truth (ADR-0017 decisions 2–4). Values are starting points **[ASSUMPTION — confirm in the performance test]**; every key starts with `t:{tenant_id}:`.

| Use (ADR-0017 decision 3) | Time-to-live | Also removed when |
| --- | --- | --- |
| Sign-in session and token-check results | Until the token expires, at most 5 minutes | The session is ended or the user is disabled (Identity event) |
| Permission and grant look-ups | 5 seconds | A grant, role right or scope row changes (Identity event). The TTL only limits the damage of a lost event: a revoked right may be used for at most 5 seconds, the same bound the PRDs accept for a restricted-list change (NFR-PERF-003). Approvals and other decisions that need a right are checked again in PostgreSQL by the database rules (for example maker ≠ checker), never from the cache |
| Security-master and scheme "hot sets" | 15 minutes | A new master-data or scheme version is approved (versioned event); engines never use the cache for an official figure (ADR-0017 decision 4) |
| Restricted list | 5 seconds | Pushed on every change. NFR-PERF-003 asks for a change to be effective in every OMS session within 5 s, so even a lost push is bounded by 5 s. The cache serves screens and early warnings only: the pre-trade compliance check (FE-04, Step 21) must read the restricted list in PostgreSQL, never the cache. On a cache miss or error the OMS reads PostgreSQL — never "allow" on a missing entry |
| Per-tenant rate-limit counters | The length of the rate window | — |
| Fast duplicate checks in front of PostgreSQL | 24 hours | — (PostgreSQL's unique keys remain the real check, ADR-0017 decision 3) |

## 8. Operating settings and monitoring

| Item | Starting value or rule | Label |
| --- | --- | --- |
| Statement time-out | 5 s for request-serving roles; 30 min for batch roles (DA-000 Ch 9) | **[ASSUMPTION]** |
| Connection pools | PgBouncer in transaction mode, one pool per module, sized from the capacity test | **[ASSUMPTION]** |
| Autovacuum | Lower scale factors on frequently updated state tables (orders, breaks, settlement); insert-only tables rely on insert-triggered autovacuum | **[DES]** |
| Read replica | Long reports and exports read the replica; NAV approval, OMS and anything that decides read the primary (DA-000 Ch 9) | **[DES]** |

Monitored, each with an owner and a runbook (INF-001, Step 26): partition horizon per table (alert when below PT-6), **rows in any default partition (alert at 1)**, partitions past the online window not yet archived, reporting-extract delay per tenant and dataset, table and index bloat, unused indexes, long transactions and lock waits (especially during attach and detach), and the cache hit rate per use.

## 9. Tests to add with DDL-007 (owner-only path)

| Test | What it proves | Rule |
| --- | --- | --- |
| P-1 | Every partitioned table has a default partition, and every default partition is empty after the fixtures | PT-9 |
| P-2 | `platform.ensure_partitions()` creates the missing slices up to the horizon, twice without change, with bounds at 00:00 Asia/Kolkata under a session in another time zone | PT-4, PT-6 |
| P-3 | A new slice has forced row-level security and no direct grant to application roles; no partition grants more than its parent | PT-8, P4 |
| P-4 | Every foreign key on a V3 table has a supporting index (the ADD list of DBE-002-A1 is empty) | IX-3 |
| P-5 | Every index of a table with a `tenant_id` column, other than `platform.tenant`, starts with `tenant_id` | IX-1 |

## 10. Effects on other documents

| Document | Change | When |
| --- | --- | --- |
| DA-001 §6.1 | Add `settlement.holding_statement` (P3); point to DBE-002 for boundaries and archiving | Next DA-001 revision |
| EA-004 §4.1 | Largest-tenant size estimate ~168 GB a year, not ~80 GB, until measured (§4.2) | Next EA-004 revision |
| EA-003 G9; ADR-0017 decision 6 | Closed in design by §7 | Next EA-003 revision |
| DBE-003 MG-6 | Exception for revisions that build indexes concurrently (IX-10) | With the first such revision |
| DDL-007 (new file, owner-only) | `platform.partition_policy`, `platform.ensure_partitions()`, default partitions for P2, revoke partition grants (P4), the 50 ADD indexes, tests P-1 … P-5 | Next database step, after the owner merges Step 18 |
| GOV-001 §7 | Register rows DBE-002, DBE-002-A1 | This step |

## 11. Non-functional requirements

No new NFR is proposed. The rules apply NFR-SCAL-004, NFR-SCAL-005, NFR-PERF-025, NFR-PERF-026 and NFR-RET-001 … NFR-RET-008.

## 12. Gaps and open points

| # | Gap | Closed by |
| --- | --- | --- |
| G1 | Partition horizon ends 31 Dec 2026 for eight monthly tables and nothing creates more (P1) | DDL-007 (`ensure_partitions`) before any database runs past that date |
| G2 | Row sizes, volumes and trigger values are estimates | Capacity test (QA-001, WP6); owner question **Q113** |
| G3 | Online window (five years) and retention periods | Q113; REG-001 (Step 25) **[VAL]** |
| G4 | Concurrent index builds need an exception to DBE-003 MG-6 | Owner, with ADR-0022 |
| G5 | Volume of audit, AI and investor-mirror tables not estimated | First build increment measurements |

## Sources

| # | Source | Used for |
| --- | --- | --- |
| S1 | [MASTER_BUILD_PROMPT.md](../../MASTER_BUILD_PROMPT.md) §7 | Design principles 13–15; index and partition strategy deliverables |
| S2 | [DA-000](../05_data_architecture/DA-000_data_and_database_architecture_v0.9.md) Ch 9, 10; [DA-001](../05_data_architecture/DA-001_canonical_enterprise_data_model.md) §6; [EA-004](../04_enterprise_architecture/EA-004_deployment_and_cell_architecture.md) §4; [ADR-0017](../../architecture/adrs/ADR-0017_cache.md) | Volume assumptions, partitioned tables, cell limits, cache uses |
| S3 | Reference database: DDL-000 … DDL-006 applied on PostgreSQL 16.15, DBT-000 … DBT-006 passing (Step 19 run, local); catalogue queries in the two generators and in this run | §2 table and findings P1–P4; §5 counts; DBE-002-A1 |
| S4 | Behaviour tests on the same PostgreSQL 16.15 server in this run (scratch database): default partition blocking a new range; `DETACH … CONCURRENTLY` refused with a default partition; lock modes of `CREATE … PARTITION OF`, `ATTACH`, `DETACH` read from `pg_locks`; `CREATE INDEX CONCURRENTLY` refused on a partitioned table | Finding P5; PT-7, PT-9, PT-10, IX-10 |
