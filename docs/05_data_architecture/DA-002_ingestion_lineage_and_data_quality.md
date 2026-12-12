---
id: DA-002
title: Data ingestion, lineage and data quality — how data enters AMC OS, reaches analytics, and is traced and checked
status: Draft
version: 0.1
owner: Data Architect
approver: Project owner (interim ARB)
work_package: WP4 / Step 19
last_updated: 2026-12-13
---

# DA-002 — Data Ingestion, Lineage and Data Quality

This document says how data gets into AMC OS, how it travels from the operational database to analytics, how every figure can be traced back to the file, event or record it came from, and how bad or late data is caught before it reaches a certified report. It is GOV-006 row 19 (first half; the second half is [DBE-002](../06_database_engineering/DBE-002_partition_index_and_capacity_strategy.md)), master prompt §7 items 16 ("Incremental data ingestion") and 17 ("Data lineage") and the "Data lineage" deliverable, and the design behind PRD-016 FR-D16-001, -002, -006, -007, -022, -024, -029 and -030. It also closes DBE-003 gap G3 (register of the 423 ID references without a foreign key) with the generated annex [DA-002-A1](DA-002-A1_id_reference_register.md).

**Builds on Draft documents:** DA-000 v0.9 (Ch 8, 9), DA-001 v0.9 (M1–M22, §3.3, §6.2, §11), DBE-001 v0.2, DBE-003 v0.1, DDL-000 … DDL-006 and DBT-000 … DBT-006, PRD-016, INT-001, EA-002, EA-003, EA-005, EA-007, ADR-0007, ADR-0017, ADR-0022 (all Draft; Steps 18's DBE-003, DDL-006 and ADR-0022 are still waiting for the owner to merge). Nothing used here is Approved.

**Status of every decision in this document:** **[DES]** — a design proposal for the owner (interim ARB), unless another label is shown. No business rule, threshold, deadline value or retention period is set here: DQ thresholds and T+0 / T+1 deadlines are tenant settings (PRD-016 C9) and retention periods are **[VAL]** for REG-001 (Step 25). No provider interface is described: every file layout is "Confirm with &lt;provider&gt;" in INT-002 … INT-018.

**Plain-language terms**

| Term | Meaning here |
| --- | --- |
| Ingestion | Bringing data into AMC OS: an outside file or message, or a copy of operational data going to analytics |
| Raw zone | Object storage where every file or message is kept exactly as received, write-once, with its checksum |
| Operational database | The PostgreSQL database of a cell that the modules write (DDL-000 … DDL-006) |
| Analytics database | A separate PostgreSQL database that holds copies of operational data and the reporting tables built from them (Q65 proposal, DA-001 §6.2) |
| Logical replication | A PostgreSQL feature that streams the changes of chosen tables (and chosen columns) from one database to another |
| Staging / curated / mart | The three layers inside the analytics database: copied as is; joined into the canonical shape with history; shaped for reports (facts and dimensions) |
| Lineage | The recorded chain "this figure ← this calculation ← these rows ← this file", so any number can be traced back |
| OpenLineage | An open standard for recording which job read which datasets and wrote which datasets, run by run |
| DQ rule | A data-quality check with a severity (`BLOCKING` or `WARNING`) and an approved version (`analytics.dq_rule`) |
| Certified | A dataset for a business date that passed all its blocking rules (or a steward accepted the failure) and may appear on a CXO dashboard or in an AI answer (BRL-D16-002, FR-D16-024) |
| ID reference | A column holding another record's ID without a database foreign key (DA-001 M4) |

## 1. What Step 19 delivers (this document's half)

| Item | Where | ID |
| --- | --- | --- |
| Ingestion paths and rules IG-1 … IG-12 | §2, §3 | — |
| Analytical layers and the first marts | §4 | — |
| Lineage levels and rules LN-1 … LN-8 | §5 | — |
| Data-quality framework, rules DQ-1 … DQ-10, starter rule kinds | §6 | — |
| Register of the 423 ID references without a foreign key, with a reconciliation method per kind (closes DBE-003 G3 in design) | §7; [DA-002-A1](DA-002-A1_id_reference_register.md); generator `docs/05_data_architecture/tools/da002_id_reference_register.py` | DA-002-A1 |
| Pipeline orchestrator choice (ADR-0007 said "chosen by ADR with DA-002, Step 19") | §8; [ADR-0023](../../architecture/adrs/ADR-0023_data_pipeline_orchestrator.md) (Draft, owner-only folder) | ADR-0023 |

## 2. How data moves

```mermaid
flowchart LR
  subgraph out[Outside parties — INT-002 … INT-018]
    F[Files and messages]
  end
  subgraph cell[One cell]
    subgraph raw[Raw zone — object storage, write-once]
      R[(raw/tenant/source/date/sha256)]
    end
    subgraph op[Operational PostgreSQL]
      A[Adapter inside the owning module] --> L[load_run + rows with provenance]
      M[Module writes] --> O[(module tables)]
      L --> O
    end
    subgraph an[Analytics PostgreSQL — separate database]
      S[staging: copies] --> C[curated: canonical shape, history] --> K[marts: facts and dimensions]
    end
    O -- logical replication: published columns only --> S
    O -- outbox events --> S
    K --> Q[semantic layer: certified metrics]
    Q --> U[dashboards, reports, regulatory extracts, AI tools]
    REG[(analytics registry in the operational DB:\ndataset, dq_rule, dq_result,\ndataset_certification, pipeline_run,\nlineage_pointer)]
    LN[(lineage store — OpenLineage)]
  end
  F --> R --> A
  S -. run events .-> LN
  C -. run events .-> LN
  K -. run events .-> LN
  K -. results .-> REG
```

There are exactly two ways data enters:

1. **From outside parties**, always through the owning module's adapter (INT-001 I1–I13): raw landing first, then parse, validate, check totals, load into the module's own tables with provenance (DA-001 M9, §3.3). Analytics never loads an outside file directly into a mart; a file that analytics needs (for example AMFI industry data for market share, PRD-016 FR-D16-026) is landed and loaded by its owning module like any other.
2. **From the operational database to analytics**, as a read-only copy (FR-D16-030). The pilot uses PostgreSQL logical replication of chosen tables and columns, plus the modules' outbox events for facts that exist only as events. No Kafka and no Debezium in the pilot: D-70 starts with database-backed messaging, and logical replication is built into PostgreSQL. Kafka-based change capture (DA-000 Ch 8, FR-D16-001) is added with Kafka when D-70's trigger is reached.

**Why a separate analytics database, not the operational one:** analytical scans must not compete with order, NAV and posting work (ADR-0007 "Single PostgreSQL for everything" rejected), and DA-001 §6.2 point 1 proposes exactly this for the pilot (owner question Q65, still open). The marts are written once in dbt so they can move unchanged to ClickHouse when a DBE-002 §6 trigger is reached.

**Departure from PRD-016 FR-D16-002 (Iceberg tables for the lake zones):** in the pilot the standardised and curated layers live in the analytics PostgreSQL database, not in Apache Iceberg tables; only the raw zone is in object storage. Time travel comes from the bi-temporal operational rows (DA-001 M7) and the SCD2 dimensions (§4), which PostgreSQL handles at pilot volumes. Iceberg is added together with ClickHouse, on the same trigger. This needs a PRD-016 revision if the owner accepts it (owner question **Q111**).

## 3. Ingestion rules

| Rule | Rule text | Source |
| --- | --- | --- |
| IG-1 | **Two doors only.** Outside data enters through the owning module's adapter (INT-001 §2); operational data reaches analytics only as a read-only copy (§2). Analytics never writes an operational schema, and no module reads the analytics database to make a decision | FR-D16-030; EA-003 B1; BRL-D16-009 |
| IG-2 | **Raw first, write-once.** Every inbound file or message is stored unchanged in the raw zone at `raw/{tenant_id}/{source}/{business_date}/{sha256}` under an object-lock retention, and registered in `operations.inbound_file` with its SHA-256, before it is parsed. A file is never parsed in place and never edited; a correction is a new file (INT-001 IN6). Retention period **[VAL — REG-001]** | INT-001 I4; DA-000 Ch 8; BRL-D16-001 |
| IG-3 | **One load, one record.** Each load is one `<module>.load_run` naming the `inbound_file_id` it read; every loaded row carries the `load_run_id` (DA-001 §3.3). A load either commits whole or leaves nothing behind, unless the family's rule allows record-level partial loads (INT-001 IN4) | M9; NFR-AUD-019 |
| IG-4 | **Idempotent.** The same file loaded twice has no second effect (INT-001 IN3, §5). In analytics, every mart is rebuilt per `(tenant_id, business_date)` slice (delete-and-insert of that slice in one transaction), so re-running a day gives the same rows | Master prompt §3.2; DA-000 Ch 9 |
| IG-5 | **Incremental.** Replication sends only changes. Batch steps in analytics read what changed since the last run by a watermark: `recorded_at` / `created_at` for insert-only and version tables (most tables, DA-001 M7, M8), `updated_at` with `row_version` for state tables. A watermark is stored per pipeline and table and moves only when the run succeeds | Master prompt §7 item 16 |
| IG-6 | **Late and corrected data.** A correction in the operational database is a new version or a reversal, never an edit (M7, M8). The pipeline re-runs every business date the change touches. Reports for a past date are rebuilt "as known at" a stated time from `recorded_at` / `superseded_at`, so a past report can be reproduced exactly as it was issued (BR-D16-006) | DA-001 BT-1 … BT-5 |
| IG-7 | **One tenant per run.** Every pipeline run is for one tenant and carries the tenant from its schedule (INT-001 I8, EA-005 §2). Analytics tables have `tenant_id` first in every key and forced row-level security, set by the same `platform.apply_tenant_rls()` approach as the operational database | Master prompt §3.4; FR-D16-026 |
| IG-8 | **No personal data in analytics.** Replication publications list their columns, and no column marked `PII:` (DDL-006, DBE-003 §6) is ever in a list. Investors, folios and distributors appear in analytics only by their internal UUIDs, which are pseudonymous keys; names, PAN, contact details and bank details never leave the Investor and Distribution modules. A person who needs them for an approved purpose uses an access request (`analytics.access_request`, FR-D16-025), served by the owning module, never by detokenising inside analytics. PostgreSQL's own documentation says a column list is **not** a security control on its own ("do not rely on this feature for security"), so the analytics database also runs under its own role, network rule and the CI check of §9 test T-DA-1 | NFR-PRIV-004; BRL-D16-003; M22; PostgreSQL docs §31.4 [S4] |
| IG-9 | **Schema contracts.** The shape of a replicated table is its reference DDL (DBE-003 MG-1); the shape of an event is its JSON Schema in `contracts/events/` (EA-007). A DDL change to a replicated table and the matching change to its publication and staging model go in the **same** pull request; a CI check compares the publication's column lists with the staging models (§9 test T-DA-2). Schema drift in an outside file is caught by the adapter and quarantines the load (FR-D16-022) | FR-D16-001 "schema registry"; INT-001 IN4 |
| IG-10 | **Engines' figures are copied, never recomputed.** NAV, positions, postings, commissions and other engine outputs reach analytics as the engines wrote them, with the engine run ID. Analytics adds figures only through certified metric definitions over those outputs (`analytics.metric_definition`) | BRL-D16-009; master prompt §3.1 |
| IG-11 | **Licence travels with the data.** Rows from licensed sources keep their source and licence tag into the marts; a mart mixing licences takes the strictest. The AI gateway refuses data whose licence does not allow AI use **[VAL — per licence]** | INT-001 I11; D-62 |
| IG-12 | **Freshness is measured, not assumed.** Each dataset has an expected time per business date (tenant setting; NFR-PERF-025 proposes T+0 by 21:00 IST and T+1 by 08:00 IST). A dataset not ready by then gets a `WARNING` or `BLOCKING` freshness result (§6) and stays uncertified until it arrives | FR-D16-024; IN1 |

**Publications.** One publication per module schema, so each module's data can later move with the module (ADR-0020): `pub_<schema>`, listing tables and columns. Insert-only and version tables publish inserts only (a column list may then leave out the replica identity, PostgreSQL docs §31.4); state tables publish inserts and updates, with their primary key as replica identity. Partitioned tables publish through the parent (`publish_via_partition_root = true`) so a new monthly partition needs no publication change and the parent's column list applies [S4]. Which tables each publication carries is decided mart by mart (§4); nothing is published "just in case".

## 4. Analytical layers and first marts

| Layer | Prefix | What it holds | Built by |
| --- | --- | --- | --- |
| Staging | `stg_<schema>__<table>` | Replicated rows and loaded events, same columns, plus `_ingested_at` | Logical replication; event loader |
| Curated | `cur_<entity>` | Canonical entities of DA-001 §4 with full history: one row per version with `valid_from`, `valid_to`, `recorded_from`, `recorded_to` | dbt models |
| Marts | `fct_<process>`, `dim_<entity>` | Star schemas for reporting; dimensions are SCD Type 2 (a new row when an attribute changes, with validity dates), so past MIS never changes when a mapping changes | dbt models |
| Semantic | — | Certified metric versions (`analytics.metric_definition`) applied to marts; the only layer that dashboards, extracts and AI tools read (FR-D16-011, -027; BRL-D16-010) | Semantic-layer service (product chosen in WP7) |

Conformed dimensions take their keys from DA-001 §6.2: `dim_scheme`, `dim_plan` (`product`), `dim_security`, `dim_issuer`, `dim_counterparty`, `dim_benchmark` (`master`), `dim_distributor`, `dim_rm` (`distribution`), `dim_org_unit` (`platform`), `dim_date` (business calendar). First facts, in the order FR-D16-003 lists them:

| Fact | Grain | Comes from |
| --- | --- | --- |
| `fct_investor_txn` (sales) | One row per investor transaction version in force | `investor.investor_txn` (DA-000 §8.1 mapping) |
| `fct_aum_daily` | Scheme × plan × business date | NAV results and units outstanding (`nav.nav_result`; the operational view `analytics.v_daily_aum`) |
| `fct_holdings_daily` | Scheme × security × business date | `portfolio.snapshot_position` (frozen snapshots) |
| `fct_nav` | Plan × NAV date × publication | `nav.nav_result`, `nav.nav_publication` |
| `fct_journal` | Journal line | `accounting.journal_line`, `journal_batch` |
| `fct_commission` | Commission line | `distribution.commission_line`, `commission_run` |
| `fct_complaint` | Complaint version | `investor.complaint` (IDs only, IG-8) |

An investor-segment dimension (FR-D16-003) is built only from non-personal attributes (for example segment code from `distribution` segment membership); its rule list is tenant configuration.

## 5. Lineage

Lineage is kept at three levels. Each one answers a different question and lives where its data lives.

| Level | Question it answers | Where it is kept | Exists today? |
| --- | --- | --- | --- |
| L1 — record provenance | "Which file, message or load did this row come from?" | Operational database: `load_run_id` on every loaded row, `operations.inbound_file` (SHA-256, object key), adapter version (DA-001 §3.3, M9) | Yes — DDL-001 … DDL-005; tested by the DBT fixtures |
| L2 — run lineage | "Which job run read which datasets and wrote which, when, and did it succeed?" | OpenLineage run events from the orchestrator, dbt and the event loader, kept in an OpenLineage-compatible lineage store in the cell; each run is also one `analytics.pipeline_run` row with its `lineage_run_ref` | Tables yes (DDL-005); store and emitters no |
| L3 — column lineage | "Which source columns feed this report column?" | OpenLineage column-lineage facets produced from the dbt models; shown in the catalogue (FR-D16-020) | No |

The chain from a report cell back to the bytes received is:

```mermaid
flowchart RL
  CELL[Report cell] --> MV[Metric version used\nanalytics.metric_definition]
  MV --> DC[Dataset certification\nfor the business date]
  DC --> PR[Pipeline run\nanalytics.pipeline_run]
  PR --> OL[OpenLineage run:\ninputs, outputs, columns]
  OL --> ST[Staging rows]
  ST --> OP[Operational rows\n+ engine run ID]
  OP --> LR[load_run]
  LR --> IF[operations.inbound_file\nSHA-256]
  IF --> RAW[Raw object]
```

| Rule | Rule text |
| --- | --- |
| LN-1 | Every pipeline run — replication catch-up checks, event loads, dbt runs, DQ runs, extracts — emits OpenLineage `START` and `COMPLETE` or `FAIL` events and writes one `analytics.pipeline_run` row whose `lineage_run_ref` is the OpenLineage run ID |
| LN-2 | A dataset can be certified for a business date only if a **succeeded** pipeline run with a lineage reference built it for that date. DDL-005 does not check this yet (`lineage_run_ref` may be empty); the check goes into the next DDL file (G3) |
| LN-3 | Dataset names in lineage events are stable: `postgres://<cell>/<database>/<schema>.<table>` for tables, `s3://<bucket>/raw/<tenant>/<source>` for the raw zone, with the tenant as a facet. The same name is used in `analytics.lineage_pointer.object_ref` |
| LN-4 | An engine run (NAV, valuation, posting, commission …) records the master-data versions and configuration versions it used (BRL-D16-011, DA-001 M13), and a `lineage_pointer` of type `ENGINE_RUN` links the run to its lineage, so analytics lineage joins up with engine lineage |
| LN-5 | Lineage events never carry data values, only names, counts, checksums and run IDs, so the lineage store holds no personal data and no prices (M22) |
| LN-6 | The lineage store is per cell and every event carries the tenant; a user sees only their tenant's runs (EA-005 isolation table) |
| LN-7 | Before a canonical-model or mart change is released, its lineage (L2 and L3) lists the downstream datasets, metrics and reports it touches; the list goes into the change's impact assessment (FR-D16-021) |
| LN-8 | Lineage, pipeline runs, DQ results and metric versions are kept for the retention period of NFR-AUD-016 **[VAL — REG-001]**; lineage of a certified figure is never deleted while the figure is kept |

## 6. Data quality

### 6.1 What is checked, where

| Where | What | Effect of a failure |
| --- | --- | --- |
| **At load** (adapter, operational DB) | Format, mandatory fields, code lists, dates against the business calendar, references to known securities / schemes / folios / orders, control totals (INT-001 IN4, IN5) | The load is quarantined whole or in part (IN4); nothing reaches analytics. Recorded on the load run and raised as an exception to the feed owner |
| **In the pipeline** (analytics DB) | Completeness, validity, uniqueness, timeliness, reconciliation to source, cross-module references (§7), business plausibility | A `dq_result` row per rule, dataset and business date; a `BLOCKING` failure makes the dataset `UNCERTIFIED` for that date (DDL-005 trigger), a `WARNING` does not |
| **In engines** | Engine pre-checks (for example NAV gates, balanced batches) | Belong to the engine (FE-01 … FE-10, Steps 20–23), not to DQ |

### 6.2 Rules

| Rule | Rule text |
| --- | --- |
| DQ-1 | A DQ rule is an approved version (`analytics.dq_rule`: `DRAFT → PENDING_APPROVAL → APPROVED → SUPERSEDED`, maker ≠ checker) for one dataset; results cite the rule version they ran (as built in DDL-005) |
| DQ-2 | Severity is `BLOCKING` or `WARNING` (as built). Thresholds (for example "at most 0.5 % unmapped") are part of the rule version and are **tenant settings**; AMC OS ships rule kinds and defaults of "no tolerance" only where the rule is a pure integrity check (PRD-016 C9) |
| DQ-3 | `rule_definition` is a JSON object of one of the kinds in §6.3, with a fixed key list per kind validated by the DQ runner; free SQL is not allowed in a rule, so a rule cannot read outside its dataset or tenant (M20 keeps JSON for variable payloads only) |
| DQ-4 | Every run writes one `dq_result` per rule, dataset and business date with `checked_count` and `failed_count` (as built); failing **rows** are written to a per-tenant quarantine table in the analytics DB, never to the operational DB, and hold IDs, not personal data |
| DQ-5 | A blocking failure is never hidden (BRL-D16-008): the dataset stays `UNCERTIFIED` until a later run passes or a steward accepts the failure through a `dq_exception` with a decision note (`OPEN → IN_PROGRESS → RESOLVED / ACCEPTED`, as built) |
| DQ-6 | Every figure shown on a dashboard, extract or AI answer carries the certification state of its dataset and date; an uncertified figure is shown with the badge and reason (FR-D16-024, AC-US-D16-004-1) |
| DQ-7 | The same rule failing on a set number of consecutive business dates (tenant setting) opens a data incident for the dataset owner (FR-D16-029) — an `operations.exception` raised through the Operations module's interface |
| DQ-8 | DQ never fixes data. A wrong value is corrected at its source module (a new version, reversal or corrected file, IG-6), then the pipeline re-runs |
| DQ-9 | Reconciliation-to-source rules compare analytics totals with the operational totals of the same date (row counts and amount sums per tenant, scheme and date), so a replication gap shows up as a DQ failure, not as a quietly wrong report |
| DQ-10 | DQ rules on the ID-reference register (§7, method XR-5 / XR-7) run nightly per tenant and report orphans as `WARNING` results on a dataset `ref_integrity.<schema>`; an orphan on an approval or person reference (XR-1, XR-2) is `BLOCKING` for that dataset |

### 6.3 Starter rule kinds (no values)

| Kind | Example use | Severity suggested |
| --- | --- | --- |
| `NOT_NULL` / `COMPLETENESS` | Every plan in `fct_aum_daily` for the date | BLOCKING |
| `UNIQUE` | One NAV per plan and date in `fct_nav` | BLOCKING |
| `ACCEPTED_VALUES` | Transaction types in the canonical list (DA-000 §8.1) | BLOCKING |
| `FRESHNESS` | Dataset ready by the tenant's expected time (IG-12) | WARNING then BLOCKING at the deadline |
| `RECONCILE_TO_SOURCE` | Counts and sums equal the operational database for the date (DQ-9) | BLOCKING |
| `REFERENCE` | Every ID of an XR register entry resolves (DQ-10) | per DQ-10 |
| `RANGE` / `PLAUSIBILITY` | Day-on-day AUM change within a tenant-set band | WARNING |

## 7. Register of ID references without a foreign key (DBE-003 G3)

DBT-006 R6 counts 423 `*_id` columns that are in no foreign key and are not in the 40-row same-schema register of DBE-003 §5.2. [DA-002-A1](DA-002-A1_id_reference_register.md) lists every one with its target, its kind and its reconciliation method. It is generated from the reference database's catalogue by `docs/05_data_architecture/tools/da002_id_reference_register.py`, which stops if a new column matches no rule.

### 7.1 Kinds and how each is reconciled

| Kind | Columns | Points at | How it is checked when written | How it is reconciled afterwards (method) |
| --- | --- | --- | --- | --- |
| APPROVAL | 211 | `workflow.approval_request` (M21, §3.6) | The writing module gets the approval through Workflow's interface; the row's check constraints need it for approved states | **XR-1** — per-module mismatch view in the pattern of `analytics.order_approval_mismatch` (DDL-004): the request exists, is approved, and names this object; nightly DQ-10 `BLOCKING` |
| PERSON | 91 | `identity.app_user` | A few are set by the database from the acting user (for example `platform.tg_set_person` on `distribution.due_diligence_review.reviewer_user_id`, `ai.feedback.user_id`, DDL-005); the rest are set by the writing module from the signed-in user or checked against Identity's interface | **XR-2** — nightly DQ-10: the user exists in the tenant and was active on the row's date; `BLOCKING` |
| FK_POSSIBLE | 13 | `product.scheme`, `product.plan`, `master.security`, `master.issuer`, `platform.organisation_unit`, `platform.config_version` | Nothing at the database level today | **XR-3** — M3 allows a foreign key to these schemas, so declare one in the next DDL file (owner question **Q112**); until then DQ-10 orphan check |
| SAME_SCHEMA | 10 | A table in the same schema under another name (for example `master.issuer_group_version_closure.group_id` → `master.issuer_group`, `investor.investor_txn.reverses_txn_id` → `investor.investor_txn`) | Nothing at the database level | **XR-4** — breaks M4 as written, like the 40 of DBE-003 §5.2; DBT-006 R4 does not find them because the column name differs from the table name. Add them to Q107's decision (Q112); add them to the DBT-006 register in the next test file |
| CROSS_MODULE | 47 | Another module's record (`trading.order`, `documents.document`, `portfolio.snapshot`, `settlement.trade`, `compliance.rule` …) | Through the owning module's interface at write time (EA-003 B-rules) | **XR-5** — nightly DQ-10 orphan check in the analytics database, where both sides are replicated; `WARNING`, raised to the referencing module's owner |
| PROVENANCE | 21 | `operations.inbound_file`, `operations.connection`, `operations.outbound_file` | Load-run register (`operations.file_load`, DDL-004) | **XR-6** — the Operations module's file and load registers (`operations.inbound_file`, `operations.file_load`; a file becomes `LOADED` only with a finished load, DDL-004); DQ-10 lists any load run naming an unknown file |
| POLYMORPHIC | 21 | Depends on a type column (`object_type`, `source_type`, `subject_type`, `entity_type` …) | By the writing module per type | **XR-7** — DQ-10 per type value: a mapping table "type value → target table" kept with the rule; an unknown type value is itself a failure |
| NOT_A_ROW | 9 | Not a row: provider message numbers, broker execution IDs, Temporal workflow IDs, correlation IDs, an evaluation-run grouping number, and one table's own unique ID (`nav.nav_publication.publication_id`) | Format only | **XR-8** — none; DBT-006 R6 should leave these out of its count in the next test file |

### 7.2 Findings from the register

1. **13 references could have a foreign key today and do not** (kind FK_POSSIBLE). M3 allows cross-schema foreign keys to `platform`, `master` and `product`, and these columns point there: for example `accounting.journal_line.scheme_id`, `plan_id`, `security_id`; `compliance.check_result.scheme_id`; `valuation.deviation_report.security_id`; `trading.approval_ref.config_version_id`. A foreign key from a partitioned table to an ordinary table is allowed in PostgreSQL 16, so the partitioned `journal_line` and `check_result` are not an obstacle.
2. **10 same-schema references are not in DBE-003's register** (kind SAME_SCHEMA) because their column name differs from the target table's name, so DBT-006 R4 cannot see them. Together with DBE-003's 40 there are 50 same-schema references without a foreign key.
3. **14 of the listed columns are closure-table keys** (marked *closure key* in the annex). For them the natural check is "the closed key exists in the version table of the same schema", the same question as Q107.
4. **APPROVAL and PERSON references are 302 of 423 (71 %).** They are the main reason ADR-0020's Workflow read model and per-module database roles matter: until then XR-1 and XR-2 run as DQ rules in analytics, after the fact.
5. One column in the workflow schema itself (`workflow.delegation_version_closure.request_id`) is an approval reference inside Workflow — like the two M21 columns DBE-003 §5.2 already lists.

## 8. Orchestration and tools

| Need | Proposed tool | Status |
| --- | --- | --- |
| Business workflows (NAV, settlement, commission …) | Temporal (EA-007, ADR-0006) | Unchanged |
| Data pipelines (replication checks, event loads, dbt runs, DQ runs, extracts) | **Apache Airflow 3** — see ADR-0023 (Draft) | Owner decides (Q110) |
| Transformations | dbt Core models (SQL, versioned in Git, tested in CI) | **[DES]**; DA-000 Ch 8 |
| Processing outside SQL | Python and Polars (ADR-0007) | Unchanged |
| Lineage | OpenLineage events from Airflow (its OpenLineage provider) and dbt (`openlineage-dbt`); an OpenLineage-compatible store per cell | **[DES]**; store product chosen in WP7 |
| DQ runner | A small runner inside the pipeline that reads approved `dq_rule` versions, runs the rule kinds of §6.3 and writes `dq_result` | **[DES]**; built in WP7 |

ADR-0023 compares Airflow 3, Dagster and running data pipelines on Temporal. In short: Temporal already runs the business workflows, but has no lineage integration of its own, so every pipeline step would have to emit OpenLineage events by hand; Dagster's asset model fits dbt well, but its OpenLineage integration package was last released on 1 Oct 2025 and its page asks for new maintainers [S6]; Airflow's OpenLineage provider is maintained as part of Airflow and had a release on 8 Dec 2026 [S5]. Business workflows stay on Temporal in every option. The owner decides (Q110); this document assumes Airflow only in §8.

## 9. Tests to add (with the first pipeline code, WP7)

| Test | What it proves | Rule |
| --- | --- | --- |
| T-DA-1 | No column with a `PII:` comment is in any publication's column list; the analytics role cannot connect to the operational database except as a replication subscriber | IG-8 |
| T-DA-2 | Every published column has a staging column and every staging model's source column is published | IG-9 |
| T-DA-3 | Re-running a business date gives identical mart rows (checksum per slice) | IG-4 |
| T-DA-4 | A mart rebuilt "as known at" a past time equals the stored report of that time | IG-6, BR-D16-006 |
| T-DA-5 | A run without lineage events fails, and a dataset built by it cannot be certified | LN-1, LN-2 |
| T-DA-6 | A planted orphan in each XR kind is reported by DQ-10 with the expected severity | DQ-10, §7 |
| T-DA-7 | Two tenants' pipeline runs never read or write each other's rows (RLS in analytics, one tenant per run) | IG-7 |

## 10. Effects on other documents

| Document | Change | When |
| --- | --- | --- |
| PRD-016 FR-D16-001, FR-D16-002 | Pilot ingestion without Kafka / Debezium (D-70) and without Iceberg; both added on the DBE-002 §6 trigger (Q111) | Next PRD-016 revision, if accepted |
| DBE-003 G3 | Closed in design by §7 and DA-002-A1 | Next DBE-003 revision |
| DBE-003 §5.2, Q107 | 10 more same-schema references (§7.2 point 2) | With the owner's answer to Q107 / Q112 |
| DBT-006 R4, R6 | R4 register gains the 10; R6 leaves out the 9 NOT_A_ROW columns | Next database test file (owner-only path) |
| DDL (next file, DDL-007) | LN-2 check on certification; foreign keys for FK_POSSIBLE (if Q112 says so) | With DBE-002's DDL-007 work |
| ADR-0007 | Orchestrator decided by ADR-0023 | Owner |
| DA-001 §6.2 | Layers and marts now in DA-002 §4 | Next DA-001 revision |
| GOV-001 §7 | Register rows DA-002, DA-002-A1, ADR-0023 | This step |

## 11. Non-functional requirements

No new NFR is proposed. The rules apply NFR-PERF-025, NFR-PERF-026, NFR-AUD-016, NFR-AUD-019, NFR-RET-007, NFR-PRIV-004 and NFR-SCAL-004 (PRD-016, INT-001).

## 12. Gaps and open points

| # | Gap | Closed by |
| --- | --- | --- |
| G1 | ClickHouse timing for the pilot (PostgreSQL-only analytics proposed) | Owner question Q65 |
| G2 | Pilot without Iceberg and without Kafka-based change capture departs from PRD-016 FR-D16-001 / -002 | Owner question **Q111** |
| G3 | Certification does not yet require a pipeline run with lineage (LN-2) | Next DDL file |
| G4 | 13 FK_POSSIBLE and 10 SAME_SCHEMA references without foreign keys | Owner question **Q112** (with Q107) |
| G5 | Orchestrator not decided | Owner question **Q110**; ADR-0023 |
| G6 | Lineage store and semantic-layer products not chosen | WP7 build increment |
| G7 | Retention of raw zone, lineage, DQ history | REG-001 (Step 25) **[VAL]** |
| G8 | RTA and other provider layouts for the first staging models | Confirm with CAMS / KFin and each provider (INT-006, INT-007; owner question Q76) |
| G9 | XR-1 / XR-2 run after the fact until ADR-0020's Workflow read model and module roles exist | Owner: ADR-0020 |

## Sources

| # | Source | Used for |
| --- | --- | --- |
| S1 | [MASTER_BUILD_PROMPT.md](../../MASTER_BUILD_PROMPT.md) §5 L6, §7 | Data stores, design principles 16–18, "Data lineage" deliverable |
| S2 | [PRD-016](../03_product_requirements/PRD-016_enterprise_data_platform.md) FR-D16-001 … -030, BRL-D16-001 … -011, NFRs | Requirements this design meets |
| S3 | [DA-000](DA-000_data_and_database_architecture_v0.9.md) Ch 8, 9; [DA-001](DA-001_canonical_enterprise_data_model.md) §3.3, §6.2, §11; [INT-001](../07_api_and_integrations/INT-001_integration_architecture.md) §2, §4, §5; [DBE-003](../06_database_engineering/DBE-003_migrations_referential_integrity_and_seeds.md) §5 | Layers, provenance, inbound rules, reference counts |
| S4 | PostgreSQL 15 documentation, §31.4 "Column Lists" (logical replication): <https://www.postgresql.org/docs/15/logical-replication-col-lists.html> (opened 13 Dec 2026) | Per-table column lists; "do not rely on this feature for security"; replica-identity rule; `publish_via_partition_root` |
| S5 | Apache Airflow OpenLineage provider changelog: <https://airflow.apache.org/docs/apache-airflow-providers-openlineage/stable/changelog.html> (opened 13 Dec 2026: version 2.21.2, 8 Dec 2026) | Airflow's lineage integration is maintained with Airflow |
| S6 | PyPI `openlineage-dagster`: <https://pypi.org/project/openlineage-dagster> (opened 13 Dec 2026: 1.38.0, 1 Oct 2025; "New integration maintainers are needed!") | State of Dagster's OpenLineage integration |
| S7 | Reference database built from DDL-000 … DDL-006 on PostgreSQL 16.15 (Step 19 run, local) | Every count in §7 and DA-002-A1 |
