---
id: DBE-001
title: Data dictionary — every table and view of the reference DDL
status: Draft
version: 0.2
owner: Data Architect
approver: Project owner (interim ARB)
work_package: WP4
last_updated: 2026-12-13
---

# DBE-001 — Data Dictionary

This document is the data dictionary of AMC OS: for every table and view that the reference DDL builds, it gives the business purpose, the columns with their data types and nullability, the keys, constraints and indexes, who owns the rows (tenant), how the rows change over time, the data classification, the retention class, the audit rule and an example record. It is master prompt §7 "Required database documentation" and §14 Stage C item 3 ("Complete data dictionary"), and closes DA-001 §10 G7 ("Column-level detail, indexes and example rows").

The column-level detail is in five annexes, one per schema group, **generated** from the PostgreSQL catalogue so that it cannot drift from the DDL. This document holds what the catalogue cannot hold: the rules that assign classification, retention class, audit rule and time model to each table (§4), the completeness check against DA-001 (§7), and the gaps (§8).

**Builds on Draft documents:** DA-001 v0.9 and its ERD annexes, DDL-000 … DDL-005 and DBT-000 … DBT-005 (all merged to `main`, all Draft), PRD-001, PRD-002, PRD-006, PRD-010, PRD-012, PRD-013, PRD-014, PRD-015, PRD-016, PRD-017, INT-001, EA-005, EA-007 — allowed by owner decision D-3 ([GOV-008](../00_governance/GOV-008_build_loop.md) §2 rule 3). Nothing used here is Approved.

**Status of every decision in this document:** **[DES]** — a design proposal for the owner (interim ARB), unless another label is shown. No regulatory fact is stated here. Every retention **period** is **[VAL — REG-001, Step 25]**: this document assigns each table a retention **class** only, as DA-001 §7 and M17 require. No business rule is set here.

**Plain-language terms**

| Term | Meaning here |
| --- | --- |
| Data dictionary | The list of every table and column, saying what each holds and how it is protected |
| Reference database | A PostgreSQL 16 database on which every `database/ddl/*.sql` file has been run in order; it is what the DDL builds, not a live system |
| Annex | One of the five generated files below, each covering a group of schemas |
| Classification | How sensitive the rows are: `PUBLIC`, `INTERNAL`, `CONFIDENTIAL` or `RESTRICTED_PII` (PRD-016 FR-D16-008) |
| Retention class | The kind of record a table holds, for example books of account or investor records; REG-001 will give each class its keeping period |
| Audit rule | How changes and reads are recorded: `FULL`, `EVENT` or `ACCESS` (DA-001 §7) |
| Time model | How rows change over time: `BT`, `VR`, `SM`, `IO`, `LOG`, `MU`, `DER` (DA-001 §3.1) or `M3` (product-level list) |
| Fixture | A row that a database test (DBT-000 … DBT-005) inserted and that every constraint and trigger accepted; all fixture data is synthetic (GOV-003 §5) |

## 1. Scope

Everything in the reference DDL on `main` as of 12 Dec 2026 (DDL-000 … DDL-005; DDL-006 of Step 18 adds only the `PII:` column comments, no table or column): **682 tables and 9 views** (one of them materialized) in **23 schemas**, **6,355 columns**. Partitions are documented with their parent table. Tables that DA-001 plans but that wait for ADR-0020 (§7.3) are not built yet and therefore not here; they are added when the DDL builds them.

| Annex | Schemas | Tables and views | Columns | Example from a fixture |
| --- | --- | --- | --- | --- |
| [DBE-001-A1](DBE-001-A1_platform_identity_audit_master.md) | `platform`, `identity`, `audit`, `master` | 95 | 892 | 50 |
| [DBE-001-A2](DBE-001-A2_product_front_office.md) | `product`, `investment`, `portfolio`, `trading`, `execution`, `settlement` | 157 | 1,410 | 98 |
| [DBE-001-A3](DBE-001-A3_compliance_risk_accounting_nav.md) | `compliance`, `risk`, `accounting`, `valuation`, `nav` | 137 | 1,203 | 109 |
| [DBE-001-A4](DBE-001-A4_operations_workflow_documents_investor.md) | `operations`, `workflow`, `documents`, `investor` | 134 | 1,310 | 105 |
| [DBE-001-A5](DBE-001-A5_distribution_finance_analytics_ai.md) | `distribution`, `finance`, `analytics`, `ai` | 168 | 1,540 | 143 |
| **Total** | 23 | **691** | **6,355** | **505** |

## 2. Where each required field is

Master prompt §7 lists sixteen things to document for every table. Each annex entry has them in this order:

| Master prompt §7 field | Where in an annex entry | Source |
| --- | --- | --- |
| Schema, table name | Heading `schema.table` (the table's ID, GOV-001 §4) | Catalogue |
| Business purpose | "Purpose" row, with its source named | DA-001 §4, the DDL's own comments, or §3.2 |
| Column name, data type, nullability | Column table | Catalogue |
| Primary key, foreign keys, unique constraints | Bullet list under the column table (exclusion constraints are listed with unique constraints, because they are how bi-temporal and versioned tables stop overlaps, DA-001 §3.1) | Catalogue |
| Indexes | "Other indexes" (indexes behind a primary key, unique or exclusion constraint are not repeated) | Catalogue |
| Tenant ownership | "Tenant ownership" row: `tenant_id` first in the key, forced row-level security, or why the table has no tenant column (DA-001 M2, M3) | Catalogue |
| Effective date | "Effective date" row: `valid_period`, `recorded_at` / `superseded_at`, business-date columns | Catalogue |
| Audit requirements | "Audit rule" row (§4.3) and the "Triggers" bullet, which lists the rules the database itself enforces (insert-only, state machine, acting user, maker ≠ checker …) | §4.3; catalogue |
| Data retention | "Retention class" row (§4.2) | §4.2 |
| Data sensitivity | "Data classification" row (§4.1) and the "Personal data" column | §4.1 |
| Example records | "Example" column of the column table (§3.4) | DBT fixtures |

Two extra rows help readers: "First created in" (which DDL file first built the table) and "Partitioning".

## 3. How the dictionary is produced

### 3.1 From the catalogue, not by hand

1. Start an empty PostgreSQL 16 database; run every `database/ddl/*.sql` file in order, then every `database/tests/*.sql` file (the test files leave their accepted fixture rows behind; rejected attempts are rolled back).
2. Run [`tools/catalogue.sql`](tools/catalogue.sql) — a read-only catalogue query — and [`tools/dbe001_generate.py`](tools/dbe001_generate.py), which applies the rules of §4 and writes the five annexes and the index in §6.
3. "First created in" comes from running the same DDL files one at a time and listing the tables after each (the generator's `--origin-dir` option; the commands are in the generator's header).

The generator sits in this document's folder, not in `scripts/`, because `scripts/` is owner-only (CODEOWNERS) and the tool is documentation, not part of CI. Fixture timestamps change on every run, so a regenerated annex differs from the committed one only in example timestamps and generated IDs unless the DDL or the rules changed.

**When the DDL changes** (Step 18 migrations and later), the same commands regenerate the annexes; a table that is in the DDL but not in an annex is an undocumented table (master prompt §21, DA-001 M19). Step 18 should add the regeneration to CI as a schema-diff check (owner-only path `.github/`).

### 3.2 Where each purpose comes from

Each entry names its source. In order of preference:

| Source | Tables |
| --- | --- |
| DA-001 §4 entity catalogue | 324 |
| Written for this document from the DDL, because DA-001 §4 does not name the table and the DDL has no usable description (for `analytics.mv_daily_aum` and `analytics.v_daily_aum` the DDL has only a one-line technical comment) | 18 |
| `COMMENT ON TABLE` in the DDL | 187 |
| The comment block above `CREATE TABLE` in the DDL | 9 |
| The table family the DDL helper built (§3.3) | 153 |

### 3.3 Table families built by shared helpers

Most tables in the DDL belong to a family that a shared helper builds with the same columns and rules (DA-001 §11). Each is still documented on its own in the annexes.

| Family | Name | What it holds | Time model | Count |
| --- | --- | --- | --- | --- |
| Transition table | `<entity>_transition` | The allowed state moves `(from_state, to_state, cause)`; the first state is `(NEW) → <state>` (M14) | M3 | 130 |
| State history | `<entity>_history` | One row per accepted state move, written only by the state-machine trigger | LOG (IO for the 2 that DA-001 §4 names as IO) | 130 |
| Version table | `<entity>_version` | Bi-temporal versions of an anchor (DA-001 §3.1 rule 1) | BT | 35 tables end in `_version`: 24 bi-temporal (BT), 10 approved versions (VR), 1 insert-only (IO) |
| Closure table | `<version table>_closure` | End and retract marker rows (owner decision D-76) | IO | 55 |
| Load run | `<schema>.load_run` | Provenance of loaded rows (M9, DA-001 §3.3) | MU (DA-001 says IO; §7.4) | 12 |

Where an entity has two state machines (business state and delivery state, for example `settlement.instruction`), its families are named `<entity>_business_*` and `<entity>_delivery_*`.

### 3.4 Example records

The "Example" column shows one row per table, taken from the DBT fixtures (**505 tables and views**). These rows passed every constraint and trigger, so they show real, valid shapes. All fixture data is synthetic (GOV-003 §5). Columns marked as personal data (rule C2, §4.1: since Step 18 the columns whose comment starts with `PII:`, DDL-006) are **masked** in the examples even though the fixture values are synthetic (DA-001 M22). DBT-006 R7 fails if a column named like personal data (the C2 pattern or a plain name such as `pan`, `mobile`, `date_of_birth`) has no such comment, so such a column cannot be shown unmasked by mistake (G5, closed); a personal-data column with an unusual name still needs the author to mark it. Encrypted and hashed values are shown only as their length. Long text and JSON values are cut at 70 characters. Numbers are shown exactly as the database returns them, with their declared scale (read as decimals, never as floating point).

For **186 tables and views no fixture leaves a row**. Their example column is marked "illustrative": it shows the shape (type-correct placeholder values) but is not checked against the table's triggers. Most of these are transition-table neighbours of rarely tested states, configuration lists and the views. They become fixture examples as the tests grow (§8 G3).

## 4. Assignment rules

Each table gets one classification, one retention class, one audit rule and one time-model code. The generator applies the rules below in order (first match wins) and the annex names the rule used, so a reader can check every assignment and the owner can change a rule rather than 691 rows.

### 4.1 Data classification (PRD-016 FR-D16-008; DA-001 §7, M22)

| Rule | Condition | Classification | Tables |
| --- | --- | --- | --- |
| C1 | The DDL itself fixes `data_classification = 'RESTRICTED_PII'` on the table | `RESTRICTED_PII` | 13 |
| C2 | The table has a personal-data column — since Step 18 a column whose comment starts with `PII:` (DDL-006, convention of DBE-003 §6; the generator reads the comment). The 36 marked columns are: `*_ciphertext`, `*_hmac`, `pan_last4`, `account_last4`, `email`, `display_name`, `external_subject` (a user's sign-in identity), `client_ip`, `prospect_name`, `ifsc`, `folio_number`, `euin`, `arn`, `residency`, `fatca_reportable`, `tax_status`, `distribution.distributor.name` (individual distributors, M22), and the two columns G5 found: `distribution.external_identifier.value`, `platform.notification_channel.address` | `RESTRICTED_PII` | 9 |
| C3 | Any other tenant table in `investor` whose rows are about a folio or an investor (personal data under the DPDP Act even without a name in it **[VAL — DPO]**). Not `investor.load_run` (provenance), `investor.code_map` (RTA code mapping), `investor.purpose` (the purpose list), `investor.flow_batch` (scheme-level totals) or `investor.platform_file` (tracking of files sent to MF platforms; the file itself is in `operations.outbound_file`) and their history and attempt tables, which go to C5 | `RESTRICTED_PII` | 33 |
| C6 | A history, closure, version or attempt table takes the stricter of its own classification and its parent's (for example `distribution.euin_closure`, `distribution.distributor_history`, `distribution.external_identifier_closure`) | parent's, if stricter | 4 |
| C4 | No tenant column: product-level lists shipped with a release (M3) and records of the cell itself | `INTERNAL` | 138 |
| C5 | Every other tenant table, and `platform.tenant` | `CONFIDENTIAL` | 494 |

Totals: `RESTRICTED_PII` 59 (58 tables and the view `investor.unit_balance`), `CONFIDENTIAL` 494, `INTERNAL` 138, `PUBLIC` 0. No table is `PUBLIC`: even published data (a published NAV, a scheme document) sits in tables that also hold unpublished rows. Single **rows** can carry their own classification where the DDL has a `data_classification` column (the `master` versions, `documents.document`), which may be lower than the table's.

`audit.audit_event` and `identity.session` are `RESTRICTED_PII` because they hold the user's IP address (`client_ip`), which is personal data of staff. `audit.access_log` is `CONFIDENTIAL`. This differs from DA-001 M22, which says personal data is held only in `investor`, `distribution` and `identity`, encrypted with tenant keys, and from DM-19, which relies on the audit trail holding no readable personal data when a tenant's keys are destroyed at exit: `client_ip` is plain `inet`. §8 G11 and owner question **Q106** ask whether staff IP addresses are masked, encrypted or exempt; §9 lists the DA-001 change. DA-001 M22 also forbids unmasked personal data in audit **images** (the before / after JSON); since Step 18 DBT-006 R8 checks audit images, event payloads and AI logs for personal-data key names, within the limits of DBE-003 §5.4 (§8 G4).

### 4.2 Retention classes (DA-001 §7, M17)

DA-001 §7 asks for one class per kind of record. The classes below follow the retention NFRs already in the PRDs. **Every period is [VAL — REG-001, Step 25]**; the codes can be loaded as `documents.retention_class` rows when REG-001 sets periods, so tables and stored documents use one list.

| Class | Kind of record | Requirement it follows | Tables |
| --- | --- | --- | --- |
| `AUDIT_LOG` | Audit trail, access log, hash-chain anchors | NFR-RET-001 (PRD-001) | 3 |
| `ACCESS_CONTROL` | Users, role grants, approval authorities, sessions, recertification | No retention requirement yet; treated like NFR-RET-001 (PRD-001) access logs **[DES]**, Q105 | 21 |
| `CONFIGURATION` | Tenant configuration, organisation tree, calendars, subscriptions, cell and release records | No retention requirement yet **[DES]**, Q105 | 25 |
| `REFERENCE_DATA` | Security master, issuers, ratings, benchmarks, counterparties, crosswalks | NFR-AUD-016 (PRD-016: master-data versions kept for the retention period); vendor licence terms (INT-001 §3) | 31 |
| `PRODUCT_RECORD` | Schemes, plans, scheme versions and documents, fees and loads | NFR-RET-002 (PRD-002) | 23 |
| `TRADE_RECORD` | Research, investment decisions, portfolios, orders, executions, settlements | No single requirement yet: NFR-RET-003 (PRD-006) covers only raw broker messages and contract notes **[DES]**, Q105 | 100 |
| `COMPLIANCE_RISK_RECORD` | Rules, checks, breaches, overrides, reports; risk models, runs, alerts | No retention requirement yet **[DES]**, Q105 | 52 |
| `BOOKS_OF_ACCOUNT` | Accounting, valuation and NAV | NFR-RET-004 (PRD-010) | 51 |
| `OPERATIONS_RECORD` | Connections, files expected, reconciliations, breaks, exceptions, day close, approvals, tasks | PRD-012 C12 (retention periods for documents, REG-001) **[VAL]**; otherwise none yet **[DES]**, Q105 | 37 |
| `DOCUMENT_RECORD` | Stored documents and their versions, holds and disposals — each document also carries its own class | NFR-RET-002 (PRD-002); `documents.retention_class` | 6 |
| `INVESTOR_RECORD` | The RTA mirror: investors, folios, transactions, registrations, service requests, complaints, consents | NFR-RET-005 (PRD-013) | 55 |
| `DISTRIBUTION_RECORD` | Distributors, registrations, rates, commission runs and lines, payments, disputes | NFR-RET-006 (PRD-014) | 52 |
| `FINANCE_RECORD` | ERP loads, revenue and cost runs, budgets, plans, management close, board packs | NFR-AUD-015 (PRD-015: kept and reproducible for any past month) | 27 |
| `ANALYTICS_RECORD` | Metric definitions, datasets, data-quality results, certifications, lineage | NFR-AUD-016 (PRD-016: pipeline logs, DQ results, metric versions kept for the retention period) | 23 |
| `AI_RECORD` | Assistant, prompt and tool versions, sessions, messages, tool calls, retrievals, proposals | NFR-AUD-017 (PRD-017: AI session records kept for the retention period) | 28 |
| `RAW_INBOUND` | Load runs, raw broker and bank messages, inbound and outbound files (and their history tables, R5) | NFR-RET-008 (INT-001): kept as long as the records they support; NFR-RET-003 (PRD-006) for raw broker messages; NFR-RET-007 (PRD-016) for the raw data zone | 19 |
| `MESSAGING` | `platform.outbox_event`, `platform.idempotency_key` | EA-007 D8: 35 days after delivery **[ASSUMPTION — Q75]**; idempotency keys until they expire | 2 |
| `PRODUCT_DEFINITION` | Lists shipped with each release (transition tables, permissions, code lists, configuration catalogue, currencies) | Kept with the release history; changed only by migration (M3) | 136 |

Rules: **R1** — the class of the owning schema (as listed), unless R2–R4 apply; **R2** — a product-level list without a tenant column → `PRODUCT_DEFINITION` (except `platform.tenant`, `platform.cell`, `platform.environment_release`, which are records of the cell → `CONFIGURATION`); **R3** — the DDL-000 outbox and idempotency tables → `MESSAGING`; **R4** — load runs, raw messages and inbound / outbound file tables → `RAW_INBOUND`; **R5** — a history, closure, version or attempt table takes its parent's class (2 tables changed by R5: `operations.inbound_file_history`, `operations.file_load_history`).

Where two classes could apply (for example an investor complaint is both an investor record and a service record), the longer period of the two applies once REG-001 sets them **[DES]** — to be checked by the DPO against the DPDP duty to erase personal data once it is no longer needed **[VAL — DPO]**.

### 4.3 Audit rule (DA-001 §7; NFR-AUD-001)

| Rule | Condition | Audit rule | Meaning | Tables |
| --- | --- | --- | --- | --- |
| U1 | Classification `RESTRICTED_PII` | `ACCESS` | Changes as for `FULL` or `EVENT`, **and every read** is logged in `audit.access_log` | 59 (58 tables and the view `investor.unit_balance`, whose reads show personal data) |
| U2 | Time model IO, LOG or M3, or an insert-only trigger (`platform.tg_immutable`) | `EVENT` | The row itself is the record; the database refuses update and delete | 409 |
| U3 | Any other table | `FULL` | Before and after images through the audit write function (EA-003 B8) | 215 |
| U4 | Other views (8 of the 9) | — | A view holds no rows; its base tables are audited. A view still shows a retention class: that of the records it shows | 8 |

`ACCESS` on all 59 `RESTRICTED_PII` tables and views means every read of investor data, and of the audit trail itself (it holds staff IP addresses), is logged. That is the strict reading of DA-001 §7; it has a cost in log volume, so it is owner question **Q104** (§8).

### 4.4 Time model (DA-001 §3.1)

The code shown is the table **as built**, read from its triggers, and cross-checked with DA-001 §4. Where they differ for a real reason, the annex shows both and §7.4 lists them.

| Rule | Condition | Code |
| --- | --- | --- |
| T1 | View or materialized view | `DER` |
| T2 | Transition table, or another table without a tenant column and without its own triggers (`M3` list); if DA-001 §4 names the table, its code is used | `M3` (or DA-001's) |
| T3 | `_history` table written only by the state-machine trigger | `LOG` |
| T4 | `_closure` table | `IO` |
| T5 | Bi-temporal triggers (`tg_bt_*`), or the anchor of a bi-temporal entity whose versions are in `<entity>_version` | `BT` |
| T6 | Frozen-version trigger (`tg_vr_frozen`); its status is also a state machine | `VR` |
| T7 | State-machine trigger | `SM` |
| T8 | Insert-only trigger; `LOG` if partitioned by time or named as a log, otherwise `IO` (DA-001's choice between the two is kept where it names the table) | `IO` / `LOG` |
| T9 | Rows of a parent record that change only while the parent is open (`tg_parent_state_guard`) | DA-001's code, or `MU` |
| T10 | Anything else | `MU` |

Totals: BT 79, VR 59, SM 75, IO 148, LOG 143, MU 48, DER 9, M3 130.

## 5. Results in numbers

| Check | Result |
| --- | --- |
| Tables and views in the reference DDL | 691 (682 tables, 9 views) |
| Documented in an annex | 691 — **no undocumented table** (master prompt §21) |
| Have a classification, retention class and audit rule (DA-001 §7 completeness check) | 691 of 691 |
| Tenant tables with `tenant_id` and forced row-level security | all except `platform.tenant` (the tenant register itself, by design: DDL-000) |
| Purpose | 324 from DA-001, 196 from the DDL's comments, 18 written for this document from the DDL, 153 from the table family; 0 without a purpose |
| Example from a DBT fixture | 505; 186 illustrative |
| Time model differs from DA-001 §4 | 19 (§7.4) |

## 6. Table index

Every table and view, with its annex entry. Columns: kind, time model, classification, retention class, audit rule, number of columns, and whether the example comes from a fixture.

| Table | Kind | Time | Classification | Retention class | Audit | Columns | Example |
| --- | --- | --- | --- | --- | --- | --- | --- |
| [`platform.business_calendar`](DBE-001-A1_platform_identity_audit_master.md#platformbusiness_calendar) | table | BT | CONFIDENTIAL | CONFIGURATION | FULL | 8 | fixture |
| [`platform.business_calendar_closure`](DBE-001-A1_platform_identity_audit_master.md#platformbusiness_calendar_closure) | table | IO | CONFIDENTIAL | CONFIGURATION | EVENT | 13 | illustrative |
| [`platform.cell`](DBE-001-A1_platform_identity_audit_master.md#platformcell) | table | MU | INTERNAL | CONFIGURATION | FULL | 8 | fixture |
| [`platform.code_list`](DBE-001-A1_platform_identity_audit_master.md#platformcode_list) | table | VR | INTERNAL | PRODUCT_DEFINITION | FULL | 4 | illustrative |
| [`platform.code_value`](DBE-001-A1_platform_identity_audit_master.md#platformcode_value) | table | VR | INTERNAL | PRODUCT_DEFINITION | FULL | 6 | illustrative |
| [`platform.config_item`](DBE-001-A1_platform_identity_audit_master.md#platformconfig_item) | table | VR | INTERNAL | PRODUCT_DEFINITION | FULL | 14 | illustrative |
| [`platform.config_promotion`](DBE-001-A1_platform_identity_audit_master.md#platformconfig_promotion) | table | IO | CONFIDENTIAL | CONFIGURATION | EVENT | 8 | illustrative |
| [`platform.config_value`](DBE-001-A1_platform_identity_audit_master.md#platformconfig_value) | table | VR | CONFIDENTIAL | CONFIGURATION | FULL | 6 | fixture |
| [`platform.config_version`](DBE-001-A1_platform_identity_audit_master.md#platformconfig_version) | table | VR | CONFIDENTIAL | CONFIGURATION | FULL | 14 | fixture |
| [`platform.config_version_history`](DBE-001-A1_platform_identity_audit_master.md#platformconfig_version_history) | table | LOG | CONFIDENTIAL | CONFIGURATION | EVENT | 7 | fixture |
| [`platform.config_version_transition`](DBE-001-A1_platform_identity_audit_master.md#platformconfig_version_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`platform.environment_release`](DBE-001-A1_platform_identity_audit_master.md#platformenvironment_release) | table | IO | INTERNAL | CONFIGURATION | EVENT | 7 | illustrative |
| [`platform.feature_flag`](DBE-001-A1_platform_identity_audit_master.md#platformfeature_flag) | table | MU | CONFIDENTIAL | CONFIGURATION | FULL | 9 | illustrative |
| [`platform.idempotency_key`](DBE-001-A1_platform_identity_audit_master.md#platformidempotency_key) | table | MU | CONFIDENTIAL | MESSAGING | FULL | 7 | illustrative |
| [`platform.notification_channel`](DBE-001-A1_platform_identity_audit_master.md#platformnotification_channel) | table | MU | RESTRICTED_PII | CONFIGURATION | ACCESS | 10 | illustrative |
| [`platform.organisation_unit`](DBE-001-A1_platform_identity_audit_master.md#platformorganisation_unit) | table | BT | CONFIDENTIAL | CONFIGURATION | FULL | 3 | fixture |
| [`platform.organisation_unit_version`](DBE-001-A1_platform_identity_audit_master.md#platformorganisation_unit_version) | table | BT | CONFIDENTIAL | CONFIGURATION | FULL | 11 | fixture |
| [`platform.organisation_unit_version_closure`](DBE-001-A1_platform_identity_audit_master.md#platformorganisation_unit_version_closure) | table | IO | CONFIDENTIAL | CONFIGURATION | EVENT | 12 | illustrative |
| [`platform.outbox_event`](DBE-001-A1_platform_identity_audit_master.md#platformoutbox_event) | table | MU | CONFIDENTIAL | MESSAGING | FULL | 9 | illustrative |
| [`platform.reporting_line`](DBE-001-A1_platform_identity_audit_master.md#platformreporting_line) | table | BT | CONFIDENTIAL | CONFIGURATION | FULL | 3 | illustrative |
| [`platform.reporting_line_version`](DBE-001-A1_platform_identity_audit_master.md#platformreporting_line_version) | table | BT | CONFIDENTIAL | CONFIGURATION | FULL | 10 | illustrative |
| [`platform.reporting_line_version_closure`](DBE-001-A1_platform_identity_audit_master.md#platformreporting_line_version_closure) | table | IO | CONFIDENTIAL | CONFIGURATION | EVENT | 12 | illustrative |
| [`platform.schedule_entry`](DBE-001-A1_platform_identity_audit_master.md#platformschedule_entry) | table | MU | CONFIDENTIAL | CONFIGURATION | FULL | 13 | illustrative |
| [`platform.subscription`](DBE-001-A1_platform_identity_audit_master.md#platformsubscription) | table | BT | CONFIDENTIAL | CONFIGURATION | FULL | 3 | illustrative |
| [`platform.subscription_version`](DBE-001-A1_platform_identity_audit_master.md#platformsubscription_version) | table | BT | CONFIDENTIAL | CONFIGURATION | FULL | 8 | illustrative |
| [`platform.subscription_version_closure`](DBE-001-A1_platform_identity_audit_master.md#platformsubscription_version_closure) | table | IO | CONFIDENTIAL | CONFIGURATION | EVENT | 12 | illustrative |
| [`platform.tenant`](DBE-001-A1_platform_identity_audit_master.md#platformtenant) | table | MU | CONFIDENTIAL | CONFIGURATION | FULL | 13 | fixture |
| [`platform.tenant_entitlement`](DBE-001-A1_platform_identity_audit_master.md#platformtenant_entitlement) | table | BT | CONFIDENTIAL | CONFIGURATION | FULL | 11 | illustrative |
| [`platform.tenant_entitlement_closure`](DBE-001-A1_platform_identity_audit_master.md#platformtenant_entitlement_closure) | table | IO | CONFIDENTIAL | CONFIGURATION | EVENT | 12 | illustrative |
| [`platform.tenant_status_history`](DBE-001-A1_platform_identity_audit_master.md#platformtenant_status_history) | table | IO | CONFIDENTIAL | CONFIGURATION | EVENT | 6 | fixture |
| [`platform.usage_meter`](DBE-001-A1_platform_identity_audit_master.md#platformusage_meter) | table | IO | CONFIDENTIAL | CONFIGURATION | EVENT | 6 | illustrative |
| [`identity.api_client`](DBE-001-A1_platform_identity_audit_master.md#identityapi_client) | table | MU | CONFIDENTIAL | ACCESS_CONTROL | FULL | 12 | illustrative |
| [`identity.app_user`](DBE-001-A1_platform_identity_audit_master.md#identityapp_user) | table | MU | RESTRICTED_PII | ACCESS_CONTROL | ACCESS | 15 | fixture |
| [`identity.approval_authority`](DBE-001-A1_platform_identity_audit_master.md#identityapproval_authority) | table | BT | CONFIDENTIAL | ACCESS_CONTROL | FULL | 3 | illustrative |
| [`identity.approval_authority_version`](DBE-001-A1_platform_identity_audit_master.md#identityapproval_authority_version) | table | BT | CONFIDENTIAL | ACCESS_CONTROL | FULL | 14 | illustrative |
| [`identity.approval_authority_version_closure`](DBE-001-A1_platform_identity_audit_master.md#identityapproval_authority_version_closure) | table | IO | CONFIDENTIAL | ACCESS_CONTROL | EVENT | 12 | illustrative |
| [`identity.permission`](DBE-001-A1_platform_identity_audit_master.md#identitypermission) | table | VR | INTERNAL | PRODUCT_DEFINITION | FULL | 4 | fixture |
| [`identity.recertification_campaign`](DBE-001-A1_platform_identity_audit_master.md#identityrecertification_campaign) | table | SM | CONFIDENTIAL | ACCESS_CONTROL | FULL | 9 | fixture |
| [`identity.recertification_campaign_history`](DBE-001-A1_platform_identity_audit_master.md#identityrecertification_campaign_history) | table | LOG | CONFIDENTIAL | ACCESS_CONTROL | EVENT | 7 | fixture |
| [`identity.recertification_campaign_transition`](DBE-001-A1_platform_identity_audit_master.md#identityrecertification_campaign_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`identity.recertification_item`](DBE-001-A1_platform_identity_audit_master.md#identityrecertification_item) | table | SM | CONFIDENTIAL | ACCESS_CONTROL | FULL | 11 | illustrative |
| [`identity.recertification_item_history`](DBE-001-A1_platform_identity_audit_master.md#identityrecertification_item_history) | table | LOG | CONFIDENTIAL | ACCESS_CONTROL | EVENT | 8 | illustrative |
| [`identity.recertification_item_transition`](DBE-001-A1_platform_identity_audit_master.md#identityrecertification_item_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`identity.request_use`](DBE-001-A1_platform_identity_audit_master.md#identityrequest_use) | table | MU | CONFIDENTIAL | ACCESS_CONTROL | FULL | 5 | fixture |
| [`identity.role`](DBE-001-A1_platform_identity_audit_master.md#identityrole) | table | MU | CONFIDENTIAL | ACCESS_CONTROL | FULL | 3 | fixture |
| [`identity.role_grant_request`](DBE-001-A1_platform_identity_audit_master.md#identityrole_grant_request) | table | SM | CONFIDENTIAL | ACCESS_CONTROL | FULL | 18 | fixture |
| [`identity.role_grant_request_history`](DBE-001-A1_platform_identity_audit_master.md#identityrole_grant_request_history) | table | LOG | CONFIDENTIAL | ACCESS_CONTROL | EVENT | 7 | fixture |
| [`identity.role_grant_request_transition`](DBE-001-A1_platform_identity_audit_master.md#identityrole_grant_request_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`identity.role_permission`](DBE-001-A1_platform_identity_audit_master.md#identityrole_permission) | table | BT | CONFIDENTIAL | ACCESS_CONTROL | FULL | 7 | fixture |
| [`identity.role_permission_closure`](DBE-001-A1_platform_identity_audit_master.md#identityrole_permission_closure) | table | IO | CONFIDENTIAL | ACCESS_CONTROL | EVENT | 13 | fixture |
| [`identity.scope_attribute`](DBE-001-A1_platform_identity_audit_master.md#identityscope_attribute) | table | BT | CONFIDENTIAL | ACCESS_CONTROL | FULL | 8 | fixture |
| [`identity.scope_attribute_closure`](DBE-001-A1_platform_identity_audit_master.md#identityscope_attribute_closure) | table | IO | CONFIDENTIAL | ACCESS_CONTROL | EVENT | 14 | fixture |
| [`identity.session`](DBE-001-A1_platform_identity_audit_master.md#identitysession) | table | MU | RESTRICTED_PII | ACCESS_CONTROL | ACCESS | 8 | fixture |
| [`identity.user_role`](DBE-001-A1_platform_identity_audit_master.md#identityuser_role) | table | BT | CONFIDENTIAL | ACCESS_CONTROL | EVENT | 5 | fixture |
| [`identity.user_role_version`](DBE-001-A1_platform_identity_audit_master.md#identityuser_role_version) | table | BT | CONFIDENTIAL | ACCESS_CONTROL | FULL | 8 | fixture |
| [`identity.user_role_version_closure`](DBE-001-A1_platform_identity_audit_master.md#identityuser_role_version_closure) | table | IO | CONFIDENTIAL | ACCESS_CONTROL | EVENT | 12 | fixture |
| [`audit.access_log`](DBE-001-A1_platform_identity_audit_master.md#auditaccess_log) | partitioned | LOG | CONFIDENTIAL | AUDIT_LOG | EVENT | 11 | fixture |
| [`audit.audit_event`](DBE-001-A1_platform_identity_audit_master.md#auditaudit_event) | partitioned | LOG | RESTRICTED_PII | AUDIT_LOG | ACCESS | 15 | fixture |
| [`audit.chain_anchor`](DBE-001-A1_platform_identity_audit_master.md#auditchain_anchor) | table | IO | CONFIDENTIAL | AUDIT_LOG | EVENT | 6 | illustrative |
| [`master.benchmark`](DBE-001-A1_platform_identity_audit_master.md#masterbenchmark) | table | BT | CONFIDENTIAL | REFERENCE_DATA | EVENT | 4 | fixture |
| [`master.benchmark_constituent`](DBE-001-A1_platform_identity_audit_master.md#masterbenchmark_constituent) | table | IO | CONFIDENTIAL | REFERENCE_DATA | EVENT | 14 | illustrative |
| [`master.benchmark_level`](DBE-001-A1_platform_identity_audit_master.md#masterbenchmark_level) | table | IO | CONFIDENTIAL | REFERENCE_DATA | EVENT | 14 | illustrative |
| [`master.benchmark_version`](DBE-001-A1_platform_identity_audit_master.md#masterbenchmark_version) | table | BT | CONFIDENTIAL | REFERENCE_DATA | FULL | 14 | fixture |
| [`master.benchmark_version_closure`](DBE-001-A1_platform_identity_audit_master.md#masterbenchmark_version_closure) | table | IO | CONFIDENTIAL | REFERENCE_DATA | EVENT | 12 | illustrative |
| [`master.counterparty`](DBE-001-A1_platform_identity_audit_master.md#mastercounterparty) | table | BT | CONFIDENTIAL | REFERENCE_DATA | EVENT | 3 | fixture |
| [`master.counterparty_version`](DBE-001-A1_platform_identity_audit_master.md#mastercounterparty_version) | table | BT | CONFIDENTIAL | REFERENCE_DATA | FULL | 17 | fixture |
| [`master.counterparty_version_closure`](DBE-001-A1_platform_identity_audit_master.md#mastercounterparty_version_closure) | table | IO | CONFIDENTIAL | REFERENCE_DATA | EVENT | 12 | illustrative |
| [`master.credit_rating`](DBE-001-A1_platform_identity_audit_master.md#mastercredit_rating) | table | BT | CONFIDENTIAL | REFERENCE_DATA | EVENT | 7 | illustrative |
| [`master.credit_rating_version`](DBE-001-A1_platform_identity_audit_master.md#mastercredit_rating_version) | table | BT | CONFIDENTIAL | REFERENCE_DATA | FULL | 14 | illustrative |
| [`master.credit_rating_version_closure`](DBE-001-A1_platform_identity_audit_master.md#mastercredit_rating_version_closure) | table | IO | CONFIDENTIAL | REFERENCE_DATA | EVENT | 12 | illustrative |
| [`master.currency`](DBE-001-A1_platform_identity_audit_master.md#mastercurrency) | table | MU | INTERNAL | PRODUCT_DEFINITION | FULL | 2 | fixture |
| [`master.external_identifier`](DBE-001-A1_platform_identity_audit_master.md#masterexternal_identifier) | table | BT | CONFIDENTIAL | REFERENCE_DATA | FULL | 16 | fixture |
| [`master.external_identifier_closure`](DBE-001-A1_platform_identity_audit_master.md#masterexternal_identifier_closure) | table | IO | CONFIDENTIAL | REFERENCE_DATA | EVENT | 12 | fixture |
| [`master.identifier_scheme`](DBE-001-A1_platform_identity_audit_master.md#masteridentifier_scheme) | table | MU | CONFIDENTIAL | REFERENCE_DATA | FULL | 10 | fixture |
| [`master.issuer`](DBE-001-A1_platform_identity_audit_master.md#masterissuer) | table | BT | CONFIDENTIAL | REFERENCE_DATA | EVENT | 3 | fixture |
| [`master.issuer_group`](DBE-001-A1_platform_identity_audit_master.md#masterissuer_group) | table | BT | CONFIDENTIAL | REFERENCE_DATA | EVENT | 3 | illustrative |
| [`master.issuer_group_version`](DBE-001-A1_platform_identity_audit_master.md#masterissuer_group_version) | table | BT | CONFIDENTIAL | REFERENCE_DATA | FULL | 14 | illustrative |
| [`master.issuer_group_version_closure`](DBE-001-A1_platform_identity_audit_master.md#masterissuer_group_version_closure) | table | IO | CONFIDENTIAL | REFERENCE_DATA | EVENT | 12 | illustrative |
| [`master.issuer_version`](DBE-001-A1_platform_identity_audit_master.md#masterissuer_version) | table | BT | CONFIDENTIAL | REFERENCE_DATA | FULL | 18 | fixture |
| [`master.issuer_version_closure`](DBE-001-A1_platform_identity_audit_master.md#masterissuer_version_closure) | table | IO | CONFIDENTIAL | REFERENCE_DATA | EVENT | 12 | illustrative |
| [`master.load_run`](DBE-001-A1_platform_identity_audit_master.md#masterload_run) | table | MU | CONFIDENTIAL | RAW_INBOUND | FULL | 13 | fixture |
| [`master.match_candidate`](DBE-001-A1_platform_identity_audit_master.md#mastermatch_candidate) | table | SM | CONFIDENTIAL | REFERENCE_DATA | FULL | 15 | illustrative |
| [`master.match_candidate_history`](DBE-001-A1_platform_identity_audit_master.md#mastermatch_candidate_history) | table | LOG | CONFIDENTIAL | REFERENCE_DATA | EVENT | 7 | illustrative |
| [`master.match_candidate_transition`](DBE-001-A1_platform_identity_audit_master.md#mastermatch_candidate_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`master.security`](DBE-001-A1_platform_identity_audit_master.md#mastersecurity) | table | BT | CONFIDENTIAL | REFERENCE_DATA | EVENT | 5 | fixture |
| [`master.security_schedule`](DBE-001-A1_platform_identity_audit_master.md#mastersecurity_schedule) | table | BT | CONFIDENTIAL | REFERENCE_DATA | FULL | 16 | fixture |
| [`master.security_schedule_closure`](DBE-001-A1_platform_identity_audit_master.md#mastersecurity_schedule_closure) | table | IO | CONFIDENTIAL | REFERENCE_DATA | EVENT | 14 | illustrative |
| [`master.security_version`](DBE-001-A1_platform_identity_audit_master.md#mastersecurity_version) | table | BT | CONFIDENTIAL | REFERENCE_DATA | FULL | 23 | fixture |
| [`master.security_version_closure`](DBE-001-A1_platform_identity_audit_master.md#mastersecurity_version_closure) | table | IO | CONFIDENTIAL | REFERENCE_DATA | EVENT | 12 | illustrative |
| [`master.source_precedence_rule`](DBE-001-A1_platform_identity_audit_master.md#mastersource_precedence_rule) | table | VR | CONFIDENTIAL | REFERENCE_DATA | FULL | 10 | fixture |
| [`master.source_precedence_rule_history`](DBE-001-A1_platform_identity_audit_master.md#mastersource_precedence_rule_history) | table | LOG | CONFIDENTIAL | REFERENCE_DATA | EVENT | 9 | fixture |
| [`master.source_precedence_rule_transition`](DBE-001-A1_platform_identity_audit_master.md#mastersource_precedence_rule_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`master.steward_request`](DBE-001-A1_platform_identity_audit_master.md#mastersteward_request) | table | SM | CONFIDENTIAL | REFERENCE_DATA | FULL | 15 | illustrative |
| [`master.steward_request_history`](DBE-001-A1_platform_identity_audit_master.md#mastersteward_request_history) | table | LOG | CONFIDENTIAL | REFERENCE_DATA | EVENT | 7 | illustrative |
| [`master.steward_request_transition`](DBE-001-A1_platform_identity_audit_master.md#mastersteward_request_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`product.benchmark_mapping`](DBE-001-A2_product_front_office.md#productbenchmark_mapping) | table | BT | CONFIDENTIAL | PRODUCT_RECORD | FULL | 8 | fixture |
| [`product.benchmark_mapping_closure`](DBE-001-A2_product_front_office.md#productbenchmark_mapping_closure) | table | IO | CONFIDENTIAL | PRODUCT_RECORD | EVENT | 13 | fixture |
| [`product.category`](DBE-001-A2_product_front_office.md#productcategory) | table | VR | CONFIDENTIAL | PRODUCT_RECORD | FULL | 11 | fixture |
| [`product.category_history`](DBE-001-A2_product_front_office.md#productcategory_history) | table | LOG | CONFIDENTIAL | PRODUCT_RECORD | EVENT | 8 | fixture |
| [`product.category_transition`](DBE-001-A2_product_front_office.md#productcategory_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`product.exit_load_slab`](DBE-001-A2_product_front_office.md#productexit_load_slab) | table | BT | CONFIDENTIAL | PRODUCT_RECORD | FULL | 9 | illustrative |
| [`product.exit_load_slab_closure`](DBE-001-A2_product_front_office.md#productexit_load_slab_closure) | table | IO | CONFIDENTIAL | PRODUCT_RECORD | EVENT | 13 | illustrative |
| [`product.external_identifier`](DBE-001-A2_product_front_office.md#productexternal_identifier) | table | BT | CONFIDENTIAL | PRODUCT_RECORD | FULL | 16 | fixture |
| [`product.external_identifier_closure`](DBE-001-A2_product_front_office.md#productexternal_identifier_closure) | table | IO | CONFIDENTIAL | PRODUCT_RECORD | EVENT | 12 | illustrative |
| [`product.fee_schedule`](DBE-001-A2_product_front_office.md#productfee_schedule) | table | BT | CONFIDENTIAL | PRODUCT_RECORD | FULL | 8 | fixture |
| [`product.fee_schedule_closure`](DBE-001-A2_product_front_office.md#productfee_schedule_closure) | table | IO | CONFIDENTIAL | PRODUCT_RECORD | EVENT | 13 | fixture |
| [`product.load_run`](DBE-001-A2_product_front_office.md#productload_run) | table | MU | CONFIDENTIAL | RAW_INBOUND | FULL | 13 | illustrative |
| [`product.nfo`](DBE-001-A2_product_front_office.md#productnfo) | table | SM | CONFIDENTIAL | PRODUCT_RECORD | FULL | 15 | fixture |
| [`product.nfo_history`](DBE-001-A2_product_front_office.md#productnfo_history) | table | LOG | CONFIDENTIAL | PRODUCT_RECORD | EVENT | 7 | fixture |
| [`product.nfo_transition`](DBE-001-A2_product_front_office.md#productnfo_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`product.plan`](DBE-001-A2_product_front_office.md#productplan) | table | MU | CONFIDENTIAL | PRODUCT_RECORD | FULL | 9 | fixture |
| [`product.scheme`](DBE-001-A2_product_front_office.md#productscheme) | table | SM | CONFIDENTIAL | PRODUCT_RECORD | FULL | 11 | fixture |
| [`product.scheme_change_request`](DBE-001-A2_product_front_office.md#productscheme_change_request) | table | SM | CONFIDENTIAL | PRODUCT_RECORD | FULL | 14 | illustrative |
| [`product.scheme_change_request_history`](DBE-001-A2_product_front_office.md#productscheme_change_request_history) | table | LOG | CONFIDENTIAL | PRODUCT_RECORD | EVENT | 7 | illustrative |
| [`product.scheme_change_request_transition`](DBE-001-A2_product_front_office.md#productscheme_change_request_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`product.scheme_document_link`](DBE-001-A2_product_front_office.md#productscheme_document_link) | table | BT | CONFIDENTIAL | PRODUCT_RECORD | FULL | 9 | illustrative |
| [`product.scheme_document_link_closure`](DBE-001-A2_product_front_office.md#productscheme_document_link_closure) | table | IO | CONFIDENTIAL | PRODUCT_RECORD | EVENT | 13 | illustrative |
| [`product.scheme_event`](DBE-001-A2_product_front_office.md#productscheme_event) | table | IO | CONFIDENTIAL | PRODUCT_RECORD | EVENT | 12 | illustrative |
| [`product.scheme_history`](DBE-001-A2_product_front_office.md#productscheme_history) | table | LOG | CONFIDENTIAL | PRODUCT_RECORD | EVENT | 7 | fixture |
| [`product.scheme_mandate`](DBE-001-A2_product_front_office.md#productscheme_mandate) | table | VR | CONFIDENTIAL | PRODUCT_RECORD | FULL | 9 | fixture |
| [`product.scheme_transition`](DBE-001-A2_product_front_office.md#productscheme_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`product.scheme_version`](DBE-001-A2_product_front_office.md#productscheme_version) | table | VR | CONFIDENTIAL | PRODUCT_RECORD | FULL | 14 | fixture |
| [`product.scheme_version_history`](DBE-001-A2_product_front_office.md#productscheme_version_history) | table | LOG | CONFIDENTIAL | PRODUCT_RECORD | EVENT | 8 | fixture |
| [`product.scheme_version_transition`](DBE-001-A2_product_front_office.md#productscheme_version_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`investment.coverage`](DBE-001-A2_product_front_office.md#investmentcoverage) | table | BT | CONFIDENTIAL | TRADE_RECORD | FULL | 8 | illustrative |
| [`investment.coverage_closure`](DBE-001-A2_product_front_office.md#investmentcoverage_closure) | table | IO | CONFIDENTIAL | TRADE_RECORD | EVENT | 13 | illustrative |
| [`investment.credit_approval`](DBE-001-A2_product_front_office.md#investmentcredit_approval) | table | VR | CONFIDENTIAL | TRADE_RECORD | FULL | 11 | illustrative |
| [`investment.credit_approval_history`](DBE-001-A2_product_front_office.md#investmentcredit_approval_history) | table | LOG | CONFIDENTIAL | TRADE_RECORD | EVENT | 8 | illustrative |
| [`investment.credit_approval_transition`](DBE-001-A2_product_front_office.md#investmentcredit_approval_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`investment.decision_record`](DBE-001-A2_product_front_office.md#investmentdecision_record) | table | IO | CONFIDENTIAL | TRADE_RECORD | EVENT | 6 | fixture |
| [`investment.house_view`](DBE-001-A2_product_front_office.md#investmenthouse_view) | table | VR | CONFIDENTIAL | TRADE_RECORD | FULL | 12 | illustrative |
| [`investment.house_view_history`](DBE-001-A2_product_front_office.md#investmenthouse_view_history) | table | LOG | CONFIDENTIAL | TRADE_RECORD | EVENT | 8 | illustrative |
| [`investment.house_view_transition`](DBE-001-A2_product_front_office.md#investmenthouse_view_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`investment.ic_agenda_item`](DBE-001-A2_product_front_office.md#investmentic_agenda_item) | table | MU | CONFIDENTIAL | TRADE_RECORD | FULL | 11 | fixture |
| [`investment.ic_meeting`](DBE-001-A2_product_front_office.md#investmentic_meeting) | table | SM | CONFIDENTIAL | TRADE_RECORD | FULL | 11 | fixture |
| [`investment.ic_meeting_history`](DBE-001-A2_product_front_office.md#investmentic_meeting_history) | table | LOG | CONFIDENTIAL | TRADE_RECORD | EVENT | 7 | fixture |
| [`investment.ic_meeting_transition`](DBE-001-A2_product_front_office.md#investmentic_meeting_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`investment.ic_vote`](DBE-001-A2_product_front_office.md#investmentic_vote) | table | IO | CONFIDENTIAL | TRADE_RECORD | EVENT | 8 | fixture |
| [`investment.internal_limit_request`](DBE-001-A2_product_front_office.md#investmentinternal_limit_request) | table | SM | CONFIDENTIAL | TRADE_RECORD | FULL | 13 | illustrative |
| [`investment.internal_limit_request_history`](DBE-001-A2_product_front_office.md#investmentinternal_limit_request_history) | table | LOG | CONFIDENTIAL | TRADE_RECORD | EVENT | 7 | illustrative |
| [`investment.internal_limit_request_transition`](DBE-001-A2_product_front_office.md#investmentinternal_limit_request_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`investment.investment_policy`](DBE-001-A2_product_front_office.md#investmentinvestment_policy) | table | VR | CONFIDENTIAL | TRADE_RECORD | FULL | 11 | illustrative |
| [`investment.investment_policy_history`](DBE-001-A2_product_front_office.md#investmentinvestment_policy_history) | table | LOG | CONFIDENTIAL | TRADE_RECORD | EVENT | 8 | illustrative |
| [`investment.investment_policy_transition`](DBE-001-A2_product_front_office.md#investmentinvestment_policy_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`investment.recommendation`](DBE-001-A2_product_front_office.md#investmentrecommendation) | table | VR | CONFIDENTIAL | TRADE_RECORD | FULL | 13 | illustrative |
| [`investment.recommendation_history`](DBE-001-A2_product_front_office.md#investmentrecommendation_history) | table | LOG | CONFIDENTIAL | TRADE_RECORD | EVENT | 8 | illustrative |
| [`investment.recommendation_transition`](DBE-001-A2_product_front_office.md#investmentrecommendation_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`investment.research_note`](DBE-001-A2_product_front_office.md#investmentresearch_note) | table | IO | CONFIDENTIAL | TRADE_RECORD | EVENT | 6 | illustrative |
| [`investment.research_note_version`](DBE-001-A2_product_front_office.md#investmentresearch_note_version) | table | VR | CONFIDENTIAL | TRADE_RECORD | FULL | 11 | illustrative |
| [`investment.research_note_version_history`](DBE-001-A2_product_front_office.md#investmentresearch_note_version_history) | table | LOG | CONFIDENTIAL | TRADE_RECORD | EVENT | 8 | illustrative |
| [`investment.research_note_version_transition`](DBE-001-A2_product_front_office.md#investmentresearch_note_version_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`investment.restricted_list_entry`](DBE-001-A2_product_front_office.md#investmentrestricted_list_entry) | table | BT | CONFIDENTIAL | TRADE_RECORD | EVENT | 5 | fixture |
| [`investment.restricted_list_entry_version`](DBE-001-A2_product_front_office.md#investmentrestricted_list_entry_version) | table | BT | CONFIDENTIAL | TRADE_RECORD | FULL | 8 | fixture |
| [`investment.restricted_list_entry_version_closure`](DBE-001-A2_product_front_office.md#investmentrestricted_list_entry_version_closure) | table | IO | CONFIDENTIAL | TRADE_RECORD | EVENT | 12 | illustrative |
| [`investment.scheme_strategy`](DBE-001-A2_product_front_office.md#investmentscheme_strategy) | table | VR | CONFIDENTIAL | TRADE_RECORD | FULL | 10 | illustrative |
| [`investment.scheme_strategy_history`](DBE-001-A2_product_front_office.md#investmentscheme_strategy_history) | table | LOG | CONFIDENTIAL | TRADE_RECORD | EVENT | 8 | illustrative |
| [`investment.scheme_strategy_transition`](DBE-001-A2_product_front_office.md#investmentscheme_strategy_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`investment.universe_member`](DBE-001-A2_product_front_office.md#investmentuniverse_member) | table | BT | CONFIDENTIAL | TRADE_RECORD | FULL | 8 | fixture |
| [`investment.universe_member_closure`](DBE-001-A2_product_front_office.md#investmentuniverse_member_closure) | table | IO | CONFIDENTIAL | TRADE_RECORD | EVENT | 13 | illustrative |
| [`portfolio.attribution_result`](DBE-001-A2_product_front_office.md#portfolioattribution_result) | table | IO | CONFIDENTIAL | TRADE_RECORD | EVENT | 5 | illustrative |
| [`portfolio.cash_ladder_entry`](DBE-001-A2_product_front_office.md#portfoliocash_ladder_entry) | table | MU | CONFIDENTIAL | TRADE_RECORD | FULL | 14 | illustrative |
| [`portfolio.exposure_view`](DBE-001-A2_product_front_office.md#portfolioexposure_view) | view | DER | CONFIDENTIAL | TRADE_RECORD | — | 10 | fixture |
| [`portfolio.model_portfolio`](DBE-001-A2_product_front_office.md#portfoliomodel_portfolio) | table | VR | CONFIDENTIAL | TRADE_RECORD | FULL | 9 | fixture |
| [`portfolio.model_portfolio_history`](DBE-001-A2_product_front_office.md#portfoliomodel_portfolio_history) | table | LOG | CONFIDENTIAL | TRADE_RECORD | EVENT | 8 | fixture |
| [`portfolio.model_portfolio_line`](DBE-001-A2_product_front_office.md#portfoliomodel_portfolio_line) | table | MU | CONFIDENTIAL | TRADE_RECORD | FULL | 5 | fixture |
| [`portfolio.model_portfolio_transition`](DBE-001-A2_product_front_office.md#portfoliomodel_portfolio_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`portfolio.performance_result`](DBE-001-A2_product_front_office.md#portfolioperformance_result) | table | IO | CONFIDENTIAL | TRADE_RECORD | EVENT | 12 | illustrative |
| [`portfolio.performance_run`](DBE-001-A2_product_front_office.md#portfolioperformance_run) | table | SM | CONFIDENTIAL | TRADE_RECORD | FULL | 12 | fixture |
| [`portfolio.performance_run_history`](DBE-001-A2_product_front_office.md#portfolioperformance_run_history) | table | LOG | CONFIDENTIAL | TRADE_RECORD | EVENT | 7 | fixture |
| [`portfolio.performance_run_transition`](DBE-001-A2_product_front_office.md#portfolioperformance_run_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`portfolio.portfolio`](DBE-001-A2_product_front_office.md#portfolioportfolio) | table | MU | CONFIDENTIAL | TRADE_RECORD | FULL | 11 | fixture |
| [`portfolio.position`](DBE-001-A2_product_front_office.md#portfolioposition) | table | MU | CONFIDENTIAL | TRADE_RECORD | FULL | 8 | fixture |
| [`portfolio.position_event`](DBE-001-A2_product_front_office.md#portfolioposition_event) | partitioned | IO | CONFIDENTIAL | TRADE_RECORD | EVENT | 10 | fixture |
| [`portfolio.position_lot`](DBE-001-A2_product_front_office.md#portfolioposition_lot) | table | MU | CONFIDENTIAL | TRADE_RECORD | FULL | 10 | fixture |
| [`portfolio.rebalance_proposal`](DBE-001-A2_product_front_office.md#portfoliorebalance_proposal) | table | SM | CONFIDENTIAL | TRADE_RECORD | FULL | 12 | fixture |
| [`portfolio.rebalance_proposal_history`](DBE-001-A2_product_front_office.md#portfoliorebalance_proposal_history) | table | LOG | CONFIDENTIAL | TRADE_RECORD | EVENT | 7 | fixture |
| [`portfolio.rebalance_proposal_line`](DBE-001-A2_product_front_office.md#portfoliorebalance_proposal_line) | table | MU | CONFIDENTIAL | TRADE_RECORD | FULL | 8 | fixture |
| [`portfolio.rebalance_proposal_transition`](DBE-001-A2_product_front_office.md#portfoliorebalance_proposal_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`portfolio.snapshot`](DBE-001-A2_product_front_office.md#portfoliosnapshot) | table | SM | CONFIDENTIAL | TRADE_RECORD | FULL | 9 | fixture |
| [`portfolio.snapshot_history`](DBE-001-A2_product_front_office.md#portfoliosnapshot_history) | table | LOG | CONFIDENTIAL | TRADE_RECORD | EVENT | 7 | fixture |
| [`portfolio.snapshot_position`](DBE-001-A2_product_front_office.md#portfoliosnapshot_position) | partitioned | IO | CONFIDENTIAL | TRADE_RECORD | EVENT | 11 | fixture |
| [`portfolio.snapshot_transition`](DBE-001-A2_product_front_office.md#portfoliosnapshot_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`trading.approval_ref`](DBE-001-A2_product_front_office.md#tradingapproval_ref) | table | IO | CONFIDENTIAL | TRADE_RECORD | EVENT | 11 | fixture |
| [`trading.block`](DBE-001-A2_product_front_office.md#tradingblock) | table | SM | CONFIDENTIAL | TRADE_RECORD | FULL | 10 | illustrative |
| [`trading.block_allocation`](DBE-001-A2_product_front_office.md#tradingblock_allocation) | table | MU | CONFIDENTIAL | TRADE_RECORD | FULL | 10 | illustrative |
| [`trading.block_history`](DBE-001-A2_product_front_office.md#tradingblock_history) | table | LOG | CONFIDENTIAL | TRADE_RECORD | EVENT | 7 | illustrative |
| [`trading.block_transition`](DBE-001-A2_product_front_office.md#tradingblock_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`trading.compliance_result_ref`](DBE-001-A2_product_front_office.md#tradingcompliance_result_ref) | table | IO | CONFIDENTIAL | TRADE_RECORD | EVENT | 8 | fixture |
| [`trading.order`](DBE-001-A2_product_front_office.md#tradingorder) | table | SM | CONFIDENTIAL | TRADE_RECORD | FULL | 21 | fixture |
| [`trading.order_event`](DBE-001-A2_product_front_office.md#tradingorder_event) | table | IO | CONFIDENTIAL | TRADE_RECORD | EVENT | 10 | fixture |
| [`trading.order_state_transition`](DBE-001-A2_product_front_office.md#tradingorder_state_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`trading.order_version`](DBE-001-A2_product_front_office.md#tradingorder_version) | table | IO | CONFIDENTIAL | TRADE_RECORD | EVENT | 11 | fixture |
| [`trading.override_ref`](DBE-001-A2_product_front_office.md#tradingoverride_ref) | table | IO | CONFIDENTIAL | TRADE_RECORD | EVENT | 8 | fixture |
| [`trading.rfq_quote`](DBE-001-A2_product_front_office.md#tradingrfq_quote) | table | IO | CONFIDENTIAL | TRADE_RECORD | EVENT | 12 | illustrative |
| [`trading.warn_acknowledgement`](DBE-001-A2_product_front_office.md#tradingwarn_acknowledgement) | table | IO | CONFIDENTIAL | TRADE_RECORD | EVENT | 8 | fixture |
| [`execution.broker`](DBE-001-A2_product_front_office.md#executionbroker) | table | BT | CONFIDENTIAL | TRADE_RECORD | EVENT | 5 | fixture |
| [`execution.broker_evaluation`](DBE-001-A2_product_front_office.md#executionbroker_evaluation) | table | IO | CONFIDENTIAL | TRADE_RECORD | EVENT | 10 | illustrative |
| [`execution.broker_limit`](DBE-001-A2_product_front_office.md#executionbroker_limit) | table | BT | CONFIDENTIAL | TRADE_RECORD | FULL | 8 | fixture |
| [`execution.broker_limit_closure`](DBE-001-A2_product_front_office.md#executionbroker_limit_closure) | table | IO | CONFIDENTIAL | TRADE_RECORD | EVENT | 13 | fixture |
| [`execution.broker_order`](DBE-001-A2_product_front_office.md#executionbroker_order) | table | SM | CONFIDENTIAL | TRADE_RECORD | FULL | 20 | fixture |
| [`execution.broker_order_attempt`](DBE-001-A2_product_front_office.md#executionbroker_order_attempt) | table | LOG | CONFIDENTIAL | TRADE_RECORD | EVENT | 10 | illustrative |
| [`execution.broker_order_business_history`](DBE-001-A2_product_front_office.md#executionbroker_order_business_history) | table | LOG | CONFIDENTIAL | TRADE_RECORD | EVENT | 7 | fixture |
| [`execution.broker_order_business_transition`](DBE-001-A2_product_front_office.md#executionbroker_order_business_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`execution.broker_order_delivery_history`](DBE-001-A2_product_front_office.md#executionbroker_order_delivery_history) | table | LOG | CONFIDENTIAL | TRADE_RECORD | EVENT | 7 | fixture |
| [`execution.broker_order_delivery_transition`](DBE-001-A2_product_front_office.md#executionbroker_order_delivery_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`execution.broker_version`](DBE-001-A2_product_front_office.md#executionbroker_version) | table | BT | CONFIDENTIAL | TRADE_RECORD | FULL | 8 | fixture |
| [`execution.broker_version_closure`](DBE-001-A2_product_front_office.md#executionbroker_version_closure) | table | IO | CONFIDENTIAL | TRADE_RECORD | EVENT | 12 | illustrative |
| [`execution.brokerage_rate`](DBE-001-A2_product_front_office.md#executionbrokerage_rate) | table | BT | CONFIDENTIAL | TRADE_RECORD | FULL | 8 | illustrative |
| [`execution.brokerage_rate_closure`](DBE-001-A2_product_front_office.md#executionbrokerage_rate_closure) | table | IO | CONFIDENTIAL | TRADE_RECORD | EVENT | 13 | illustrative |
| [`execution.contract_note`](DBE-001-A2_product_front_office.md#executioncontract_note) | table | IO | CONFIDENTIAL | TRADE_RECORD | EVENT | 18 | illustrative |
| [`execution.contract_note_match`](DBE-001-A2_product_front_office.md#executioncontract_note_match) | table | IO | CONFIDENTIAL | TRADE_RECORD | EVENT | 8 | illustrative |
| [`execution.external_trade_evidence`](DBE-001-A2_product_front_office.md#executionexternal_trade_evidence) | table | IO | CONFIDENTIAL | TRADE_RECORD | EVENT | 7 | illustrative |
| [`execution.fill`](DBE-001-A2_product_front_office.md#executionfill) | partitioned | IO | CONFIDENTIAL | TRADE_RECORD | EVENT | 12 | fixture |
| [`execution.fill_dedup_key`](DBE-001-A2_product_front_office.md#executionfill_dedup_key) | table | IO | CONFIDENTIAL | TRADE_RECORD | EVENT | 6 | fixture |
| [`execution.load_run`](DBE-001-A2_product_front_office.md#executionload_run) | table | MU | CONFIDENTIAL | RAW_INBOUND | FULL | 13 | illustrative |
| [`execution.raw_message`](DBE-001-A2_product_front_office.md#executionraw_message) | partitioned | LOG | CONFIDENTIAL | RAW_INBOUND | EVENT | 11 | illustrative |
| [`execution.trade_charge_rate`](DBE-001-A2_product_front_office.md#executiontrade_charge_rate) | table | BT | CONFIDENTIAL | TRADE_RECORD | FULL | 9 | illustrative |
| [`execution.trade_charge_rate_closure`](DBE-001-A2_product_front_office.md#executiontrade_charge_rate_closure) | table | IO | CONFIDENTIAL | TRADE_RECORD | EVENT | 14 | illustrative |
| [`execution.trade_exception`](DBE-001-A2_product_front_office.md#executiontrade_exception) | table | SM | CONFIDENTIAL | TRADE_RECORD | FULL | 14 | illustrative |
| [`execution.trade_exception_history`](DBE-001-A2_product_front_office.md#executiontrade_exception_history) | table | LOG | CONFIDENTIAL | TRADE_RECORD | EVENT | 7 | illustrative |
| [`execution.trade_exception_transition`](DBE-001-A2_product_front_office.md#executiontrade_exception_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`settlement.fail`](DBE-001-A2_product_front_office.md#settlementfail) | table | SM | CONFIDENTIAL | TRADE_RECORD | FULL | 14 | illustrative |
| [`settlement.fail_history`](DBE-001-A2_product_front_office.md#settlementfail_history) | table | LOG | CONFIDENTIAL | TRADE_RECORD | EVENT | 7 | illustrative |
| [`settlement.fail_transition`](DBE-001-A2_product_front_office.md#settlementfail_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`settlement.holding_statement`](DBE-001-A2_product_front_office.md#settlementholding_statement) | partitioned | IO | CONFIDENTIAL | TRADE_RECORD | EVENT | 16 | illustrative |
| [`settlement.instruction`](DBE-001-A2_product_front_office.md#settlementinstruction) | table | SM | CONFIDENTIAL | TRADE_RECORD | FULL | 19 | fixture |
| [`settlement.instruction_attempt`](DBE-001-A2_product_front_office.md#settlementinstruction_attempt) | table | LOG | CONFIDENTIAL | TRADE_RECORD | EVENT | 10 | illustrative |
| [`settlement.instruction_business_history`](DBE-001-A2_product_front_office.md#settlementinstruction_business_history) | table | LOG | CONFIDENTIAL | TRADE_RECORD | EVENT | 7 | fixture |
| [`settlement.instruction_business_transition`](DBE-001-A2_product_front_office.md#settlementinstruction_business_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`settlement.instruction_delivery_history`](DBE-001-A2_product_front_office.md#settlementinstruction_delivery_history) | table | LOG | CONFIDENTIAL | TRADE_RECORD | EVENT | 7 | fixture |
| [`settlement.instruction_delivery_transition`](DBE-001-A2_product_front_office.md#settlementinstruction_delivery_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`settlement.instruction_effect`](DBE-001-A2_product_front_office.md#settlementinstruction_effect) | table | VR | INTERNAL | PRODUCT_DEFINITION | FULL | 3 | fixture |
| [`settlement.load_run`](DBE-001-A2_product_front_office.md#settlementload_run) | table | MU | CONFIDENTIAL | RAW_INBOUND | FULL | 13 | illustrative |
| [`settlement.obligation`](DBE-001-A2_product_front_office.md#settlementobligation) | table | IO | CONFIDENTIAL | TRADE_RECORD | EVENT | 21 | illustrative |
| [`settlement.payment_instruction`](DBE-001-A2_product_front_office.md#settlementpayment_instruction) | table | SM | CONFIDENTIAL | TRADE_RECORD | FULL | 21 | fixture |
| [`settlement.payment_instruction_attempt`](DBE-001-A2_product_front_office.md#settlementpayment_instruction_attempt) | table | LOG | CONFIDENTIAL | TRADE_RECORD | EVENT | 10 | illustrative |
| [`settlement.payment_instruction_business_history`](DBE-001-A2_product_front_office.md#settlementpayment_instruction_business_history) | table | LOG | CONFIDENTIAL | TRADE_RECORD | EVENT | 7 | fixture |
| [`settlement.payment_instruction_business_transition`](DBE-001-A2_product_front_office.md#settlementpayment_instruction_business_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`settlement.payment_instruction_delivery_history`](DBE-001-A2_product_front_office.md#settlementpayment_instruction_delivery_history) | table | LOG | CONFIDENTIAL | TRADE_RECORD | EVENT | 7 | fixture |
| [`settlement.payment_instruction_delivery_transition`](DBE-001-A2_product_front_office.md#settlementpayment_instruction_delivery_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`settlement.raw_message`](DBE-001-A2_product_front_office.md#settlementraw_message) | partitioned | LOG | CONFIDENTIAL | RAW_INBOUND | EVENT | 11 | illustrative |
| [`settlement.scheme_bank_account`](DBE-001-A2_product_front_office.md#settlementscheme_bank_account) | table | BT | CONFIDENTIAL | TRADE_RECORD | EVENT | 5 | fixture |
| [`settlement.scheme_bank_account_version`](DBE-001-A2_product_front_office.md#settlementscheme_bank_account_version) | table | BT | CONFIDENTIAL | TRADE_RECORD | FULL | 14 | fixture |
| [`settlement.scheme_bank_account_version_closure`](DBE-001-A2_product_front_office.md#settlementscheme_bank_account_version_closure) | table | IO | CONFIDENTIAL | TRADE_RECORD | EVENT | 12 | fixture |
| [`settlement.settlement_cycle`](DBE-001-A2_product_front_office.md#settlementsettlement_cycle) | table | BT | CONFIDENTIAL | TRADE_RECORD | FULL | 9 | illustrative |
| [`settlement.settlement_cycle_closure`](DBE-001-A2_product_front_office.md#settlementsettlement_cycle_closure) | table | IO | CONFIDENTIAL | TRADE_RECORD | EVENT | 13 | illustrative |
| [`settlement.settlement_history`](DBE-001-A2_product_front_office.md#settlementsettlement_history) | table | LOG | CONFIDENTIAL | TRADE_RECORD | EVENT | 7 | fixture |
| [`settlement.settlement_transition`](DBE-001-A2_product_front_office.md#settlementsettlement_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`settlement.ssi`](DBE-001-A2_product_front_office.md#settlementssi) | table | BT | CONFIDENTIAL | TRADE_RECORD | EVENT | 4 | fixture |
| [`settlement.ssi_version`](DBE-001-A2_product_front_office.md#settlementssi_version) | table | BT | CONFIDENTIAL | TRADE_RECORD | FULL | 13 | fixture |
| [`settlement.ssi_version_closure`](DBE-001-A2_product_front_office.md#settlementssi_version_closure) | table | IO | CONFIDENTIAL | TRADE_RECORD | EVENT | 12 | fixture |
| [`settlement.trade`](DBE-001-A2_product_front_office.md#settlementtrade) | table | SM | CONFIDENTIAL | TRADE_RECORD | FULL | 22 | fixture |
| [`compliance.backtest_result`](DBE-001-A3_compliance_risk_accounting_nav.md#compliancebacktest_result) | table | IO | CONFIDENTIAL | COMPLIANCE_RISK_RECORD | EVENT | 13 | illustrative |
| [`compliance.breach`](DBE-001-A3_compliance_risk_accounting_nav.md#compliancebreach) | table | SM | CONFIDENTIAL | COMPLIANCE_RISK_RECORD | FULL | 15 | fixture |
| [`compliance.breach_history`](DBE-001-A3_compliance_risk_accounting_nav.md#compliancebreach_history) | table | LOG | CONFIDENTIAL | COMPLIANCE_RISK_RECORD | EVENT | 7 | fixture |
| [`compliance.breach_investigation`](DBE-001-A3_compliance_risk_accounting_nav.md#compliancebreach_investigation) | table | VR | CONFIDENTIAL | COMPLIANCE_RISK_RECORD | FULL | 9 | illustrative |
| [`compliance.breach_investigation_history`](DBE-001-A3_compliance_risk_accounting_nav.md#compliancebreach_investigation_history) | table | LOG | CONFIDENTIAL | COMPLIANCE_RISK_RECORD | EVENT | 8 | illustrative |
| [`compliance.breach_investigation_transition`](DBE-001-A3_compliance_risk_accounting_nav.md#compliancebreach_investigation_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`compliance.breach_transition`](DBE-001-A3_compliance_risk_accounting_nav.md#compliancebreach_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`compliance.check_result`](DBE-001-A3_compliance_risk_accounting_nav.md#compliancecheck_result) | partitioned | IO | CONFIDENTIAL | COMPLIANCE_RISK_RECORD | EVENT | 16 | fixture |
| [`compliance.check_run`](DBE-001-A3_compliance_risk_accounting_nav.md#compliancecheck_run) | table | SM | CONFIDENTIAL | COMPLIANCE_RISK_RECORD | EVENT | 14 | fixture |
| [`compliance.check_run_history`](DBE-001-A3_compliance_risk_accounting_nav.md#compliancecheck_run_history) | table | LOG | CONFIDENTIAL | COMPLIANCE_RISK_RECORD | EVENT | 7 | fixture |
| [`compliance.check_run_transition`](DBE-001-A3_compliance_risk_accounting_nav.md#compliancecheck_run_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`compliance.cure_plan`](DBE-001-A3_compliance_risk_accounting_nav.md#compliancecure_plan) | table | VR | CONFIDENTIAL | COMPLIANCE_RISK_RECORD | FULL | 9 | fixture |
| [`compliance.cure_plan_history`](DBE-001-A3_compliance_risk_accounting_nav.md#compliancecure_plan_history) | table | LOG | CONFIDENTIAL | COMPLIANCE_RISK_RECORD | EVENT | 8 | fixture |
| [`compliance.cure_plan_transition`](DBE-001-A3_compliance_risk_accounting_nav.md#compliancecure_plan_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`compliance.evidence_pack`](DBE-001-A3_compliance_risk_accounting_nav.md#complianceevidence_pack) | table | IO | CONFIDENTIAL | COMPLIANCE_RISK_RECORD | EVENT | 8 | illustrative |
| [`compliance.exemption`](DBE-001-A3_compliance_risk_accounting_nav.md#complianceexemption) | table | SM | CONFIDENTIAL | COMPLIANCE_RISK_RECORD | FULL | 14 | fixture |
| [`compliance.exemption_history`](DBE-001-A3_compliance_risk_accounting_nav.md#complianceexemption_history) | table | LOG | CONFIDENTIAL | COMPLIANCE_RISK_RECORD | EVENT | 7 | fixture |
| [`compliance.exemption_transition`](DBE-001-A3_compliance_risk_accounting_nav.md#complianceexemption_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`compliance.impact_assessment`](DBE-001-A3_compliance_risk_accounting_nav.md#complianceimpact_assessment) | table | VR | CONFIDENTIAL | COMPLIANCE_RISK_RECORD | FULL | 10 | illustrative |
| [`compliance.impact_assessment_history`](DBE-001-A3_compliance_risk_accounting_nav.md#complianceimpact_assessment_history) | table | LOG | CONFIDENTIAL | COMPLIANCE_RISK_RECORD | EVENT | 8 | illustrative |
| [`compliance.impact_assessment_link`](DBE-001-A3_compliance_risk_accounting_nav.md#complianceimpact_assessment_link) | table | MU | CONFIDENTIAL | COMPLIANCE_RISK_RECORD | FULL | 4 | illustrative |
| [`compliance.impact_assessment_transition`](DBE-001-A3_compliance_risk_accounting_nav.md#complianceimpact_assessment_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`compliance.load_run`](DBE-001-A3_compliance_risk_accounting_nav.md#complianceload_run) | table | MU | CONFIDENTIAL | RAW_INBOUND | FULL | 13 | illustrative |
| [`compliance.pretrade_override`](DBE-001-A3_compliance_risk_accounting_nav.md#compliancepretrade_override) | table | SM | CONFIDENTIAL | COMPLIANCE_RISK_RECORD | FULL | 13 | fixture |
| [`compliance.pretrade_override_approval`](DBE-001-A3_compliance_risk_accounting_nav.md#compliancepretrade_override_approval) | table | IO | CONFIDENTIAL | COMPLIANCE_RISK_RECORD | EVENT | 7 | fixture |
| [`compliance.pretrade_override_history`](DBE-001-A3_compliance_risk_accounting_nav.md#compliancepretrade_override_history) | table | LOG | CONFIDENTIAL | COMPLIANCE_RISK_RECORD | EVENT | 7 | fixture |
| [`compliance.pretrade_override_result`](DBE-001-A3_compliance_risk_accounting_nav.md#compliancepretrade_override_result) | table | IO | CONFIDENTIAL | COMPLIANCE_RISK_RECORD | EVENT | 4 | fixture |
| [`compliance.pretrade_override_transition`](DBE-001-A3_compliance_risk_accounting_nav.md#compliancepretrade_override_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`compliance.regulation`](DBE-001-A3_compliance_risk_accounting_nav.md#complianceregulation) | table | BT | CONFIDENTIAL | COMPLIANCE_RISK_RECORD | EVENT | 6 | fixture |
| [`compliance.regulation_version`](DBE-001-A3_compliance_risk_accounting_nav.md#complianceregulation_version) | table | BT | CONFIDENTIAL | COMPLIANCE_RISK_RECORD | FULL | 22 | fixture |
| [`compliance.regulation_version_closure`](DBE-001-A3_compliance_risk_accounting_nav.md#complianceregulation_version_closure) | table | IO | CONFIDENTIAL | COMPLIANCE_RISK_RECORD | EVENT | 12 | illustrative |
| [`compliance.report_definition`](DBE-001-A3_compliance_risk_accounting_nav.md#compliancereport_definition) | table | VR | CONFIDENTIAL | COMPLIANCE_RISK_RECORD | FULL | 12 | fixture |
| [`compliance.report_definition_history`](DBE-001-A3_compliance_risk_accounting_nav.md#compliancereport_definition_history) | table | LOG | CONFIDENTIAL | COMPLIANCE_RISK_RECORD | EVENT | 8 | fixture |
| [`compliance.report_definition_transition`](DBE-001-A3_compliance_risk_accounting_nav.md#compliancereport_definition_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`compliance.report_run`](DBE-001-A3_compliance_risk_accounting_nav.md#compliancereport_run) | table | SM | CONFIDENTIAL | COMPLIANCE_RISK_RECORD | FULL | 17 | fixture |
| [`compliance.report_run_history`](DBE-001-A3_compliance_risk_accounting_nav.md#compliancereport_run_history) | table | LOG | CONFIDENTIAL | COMPLIANCE_RISK_RECORD | EVENT | 7 | fixture |
| [`compliance.report_run_transition`](DBE-001-A3_compliance_risk_accounting_nav.md#compliancereport_run_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`compliance.rule`](DBE-001-A3_compliance_risk_accounting_nav.md#compliancerule) | table | MU | CONFIDENTIAL | COMPLIANCE_RISK_RECORD | FULL | 8 | fixture |
| [`compliance.rule_parameter`](DBE-001-A3_compliance_risk_accounting_nav.md#compliancerule_parameter) | table | VR | CONFIDENTIAL | COMPLIANCE_RISK_RECORD | FULL | 6 | fixture |
| [`compliance.rule_test_case`](DBE-001-A3_compliance_risk_accounting_nav.md#compliancerule_test_case) | table | IO | CONFIDENTIAL | COMPLIANCE_RISK_RECORD | EVENT | 9 | fixture |
| [`compliance.rule_test_run`](DBE-001-A3_compliance_risk_accounting_nav.md#compliancerule_test_run) | table | IO | CONFIDENTIAL | COMPLIANCE_RISK_RECORD | EVENT | 10 | fixture |
| [`compliance.rule_version`](DBE-001-A3_compliance_risk_accounting_nav.md#compliancerule_version) | table | VR | CONFIDENTIAL | COMPLIANCE_RISK_RECORD | FULL | 15 | fixture |
| [`compliance.rule_version_history`](DBE-001-A3_compliance_risk_accounting_nav.md#compliancerule_version_history) | table | LOG | CONFIDENTIAL | COMPLIANCE_RISK_RECORD | EVENT | 8 | fixture |
| [`compliance.rule_version_transition`](DBE-001-A3_compliance_risk_accounting_nav.md#compliancerule_version_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`risk.alert_threshold`](DBE-001-A3_compliance_risk_accounting_nav.md#riskalert_threshold) | table | VR | CONFIDENTIAL | COMPLIANCE_RISK_RECORD | FULL | 13 | fixture |
| [`risk.alert_threshold_history`](DBE-001-A3_compliance_risk_accounting_nav.md#riskalert_threshold_history) | table | LOG | CONFIDENTIAL | COMPLIANCE_RISK_RECORD | EVENT | 8 | fixture |
| [`risk.alert_threshold_transition`](DBE-001-A3_compliance_risk_accounting_nav.md#riskalert_threshold_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`risk.attribution_result`](DBE-001-A3_compliance_risk_accounting_nav.md#riskattribution_result) | table | IO | CONFIDENTIAL | COMPLIANCE_RISK_RECORD | EVENT | 5 | illustrative |
| [`risk.counterparty_exposure`](DBE-001-A3_compliance_risk_accounting_nav.md#riskcounterparty_exposure) | table | IO | CONFIDENTIAL | COMPLIANCE_RISK_RECORD | EVENT | 6 | illustrative |
| [`risk.metric_result`](DBE-001-A3_compliance_risk_accounting_nav.md#riskmetric_result) | table | IO | CONFIDENTIAL | COMPLIANCE_RISK_RECORD | EVENT | 9 | fixture |
| [`risk.model_validation`](DBE-001-A3_compliance_risk_accounting_nav.md#riskmodel_validation) | table | IO | CONFIDENTIAL | COMPLIANCE_RISK_RECORD | EVENT | 11 | fixture |
| [`risk.report_pack`](DBE-001-A3_compliance_risk_accounting_nav.md#riskreport_pack) | table | SM | CONFIDENTIAL | COMPLIANCE_RISK_RECORD | FULL | 14 | fixture |
| [`risk.report_pack_history`](DBE-001-A3_compliance_risk_accounting_nav.md#riskreport_pack_history) | table | LOG | CONFIDENTIAL | COMPLIANCE_RISK_RECORD | EVENT | 7 | fixture |
| [`risk.report_pack_transition`](DBE-001-A3_compliance_risk_accounting_nav.md#riskreport_pack_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`risk.risk_alert`](DBE-001-A3_compliance_risk_accounting_nav.md#riskrisk_alert) | table | SM | CONFIDENTIAL | COMPLIANCE_RISK_RECORD | FULL | 16 | fixture |
| [`risk.risk_alert_history`](DBE-001-A3_compliance_risk_accounting_nav.md#riskrisk_alert_history) | table | IO | CONFIDENTIAL | COMPLIANCE_RISK_RECORD | EVENT | 7 | fixture |
| [`risk.risk_alert_transition`](DBE-001-A3_compliance_risk_accounting_nav.md#riskrisk_alert_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`risk.risk_model`](DBE-001-A3_compliance_risk_accounting_nav.md#riskrisk_model) | table | MU | CONFIDENTIAL | COMPLIANCE_RISK_RECORD | FULL | 10 | fixture |
| [`risk.risk_model_version`](DBE-001-A3_compliance_risk_accounting_nav.md#riskrisk_model_version) | table | VR | CONFIDENTIAL | COMPLIANCE_RISK_RECORD | FULL | 12 | fixture |
| [`risk.risk_model_version_history`](DBE-001-A3_compliance_risk_accounting_nav.md#riskrisk_model_version_history) | table | LOG | CONFIDENTIAL | COMPLIANCE_RISK_RECORD | EVENT | 8 | fixture |
| [`risk.risk_model_version_transition`](DBE-001-A3_compliance_risk_accounting_nav.md#riskrisk_model_version_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`risk.risk_run`](DBE-001-A3_compliance_risk_accounting_nav.md#riskrisk_run) | table | SM | CONFIDENTIAL | COMPLIANCE_RISK_RECORD | FULL | 17 | fixture |
| [`risk.risk_run_history`](DBE-001-A3_compliance_risk_accounting_nav.md#riskrisk_run_history) | table | LOG | CONFIDENTIAL | COMPLIANCE_RISK_RECORD | EVENT | 7 | fixture |
| [`risk.risk_run_transition`](DBE-001-A3_compliance_risk_accounting_nav.md#riskrisk_run_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`risk.scenario`](DBE-001-A3_compliance_risk_accounting_nav.md#riskscenario) | table | VR | CONFIDENTIAL | COMPLIANCE_RISK_RECORD | FULL | 10 | fixture |
| [`risk.scenario_history`](DBE-001-A3_compliance_risk_accounting_nav.md#riskscenario_history) | table | LOG | CONFIDENTIAL | COMPLIANCE_RISK_RECORD | EVENT | 8 | fixture |
| [`risk.scenario_shock`](DBE-001-A3_compliance_risk_accounting_nav.md#riskscenario_shock) | table | MU | CONFIDENTIAL | COMPLIANCE_RISK_RECORD | FULL | 6 | fixture |
| [`risk.scenario_transition`](DBE-001-A3_compliance_risk_accounting_nav.md#riskscenario_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`risk.stress_result`](DBE-001-A3_compliance_risk_accounting_nav.md#riskstress_result) | table | IO | CONFIDENTIAL | COMPLIANCE_RISK_RECORD | EVENT | 7 | illustrative |
| [`accounting.account`](DBE-001-A3_compliance_risk_accounting_nav.md#accountingaccount) | table | BT | CONFIDENTIAL | BOOKS_OF_ACCOUNT | EVENT | 4 | fixture |
| [`accounting.account_version`](DBE-001-A3_compliance_risk_accounting_nav.md#accountingaccount_version) | table | BT | CONFIDENTIAL | BOOKS_OF_ACCOUNT | FULL | 12 | fixture |
| [`accounting.account_version_closure`](DBE-001-A3_compliance_risk_accounting_nav.md#accountingaccount_version_closure) | table | IO | CONFIDENTIAL | BOOKS_OF_ACCOUNT | EVENT | 12 | illustrative |
| [`accounting.accrual_run`](DBE-001-A3_compliance_risk_accounting_nav.md#accountingaccrual_run) | table | SM | CONFIDENTIAL | BOOKS_OF_ACCOUNT | FULL | 15 | illustrative |
| [`accounting.accrual_run_history`](DBE-001-A3_compliance_risk_accounting_nav.md#accountingaccrual_run_history) | table | LOG | CONFIDENTIAL | BOOKS_OF_ACCOUNT | EVENT | 7 | illustrative |
| [`accounting.accrual_run_transition`](DBE-001-A3_compliance_risk_accounting_nav.md#accountingaccrual_run_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`accounting.journal_batch`](DBE-001-A3_compliance_risk_accounting_nav.md#accountingjournal_batch) | table | IO | CONFIDENTIAL | BOOKS_OF_ACCOUNT | EVENT | 16 | fixture |
| [`accounting.journal_line`](DBE-001-A3_compliance_risk_accounting_nav.md#accountingjournal_line) | partitioned | IO | CONFIDENTIAL | BOOKS_OF_ACCOUNT | EVENT | 13 | fixture |
| [`accounting.load_run`](DBE-001-A3_compliance_risk_accounting_nav.md#accountingload_run) | table | MU | CONFIDENTIAL | RAW_INBOUND | FULL | 13 | illustrative |
| [`accounting.mirror_ledger_line`](DBE-001-A3_compliance_risk_accounting_nav.md#accountingmirror_ledger_line) | table | IO | CONFIDENTIAL | BOOKS_OF_ACCOUNT | EVENT | 16 | illustrative |
| [`accounting.mirror_trial_balance`](DBE-001-A3_compliance_risk_accounting_nav.md#accountingmirror_trial_balance) | table | IO | CONFIDENTIAL | BOOKS_OF_ACCOUNT | EVENT | 14 | illustrative |
| [`accounting.open_item`](DBE-001-A3_compliance_risk_accounting_nav.md#accountingopen_item) | table | SM | CONFIDENTIAL | BOOKS_OF_ACCOUNT | FULL | 16 | fixture |
| [`accounting.open_item_history`](DBE-001-A3_compliance_risk_accounting_nav.md#accountingopen_item_history) | table | LOG | CONFIDENTIAL | BOOKS_OF_ACCOUNT | EVENT | 7 | fixture |
| [`accounting.open_item_transition`](DBE-001-A3_compliance_risk_accounting_nav.md#accountingopen_item_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`accounting.period`](DBE-001-A3_compliance_risk_accounting_nav.md#accountingperiod) | table | SM | CONFIDENTIAL | BOOKS_OF_ACCOUNT | FULL | 12 | fixture |
| [`accounting.period_history`](DBE-001-A3_compliance_risk_accounting_nav.md#accountingperiod_history) | table | LOG | CONFIDENTIAL | BOOKS_OF_ACCOUNT | EVENT | 9 | fixture |
| [`accounting.period_transition`](DBE-001-A3_compliance_risk_accounting_nav.md#accountingperiod_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`accounting.posting_rule`](DBE-001-A3_compliance_risk_accounting_nav.md#accountingposting_rule) | table | VR | CONFIDENTIAL | BOOKS_OF_ACCOUNT | FULL | 10 | fixture |
| [`accounting.posting_rule_history`](DBE-001-A3_compliance_risk_accounting_nav.md#accountingposting_rule_history) | table | LOG | CONFIDENTIAL | BOOKS_OF_ACCOUNT | EVENT | 8 | fixture |
| [`accounting.posting_rule_test`](DBE-001-A3_compliance_risk_accounting_nav.md#accountingposting_rule_test) | table | IO | CONFIDENTIAL | BOOKS_OF_ACCOUNT | EVENT | 10 | fixture |
| [`accounting.posting_rule_transition`](DBE-001-A3_compliance_risk_accounting_nav.md#accountingposting_rule_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`accounting.scheme_account`](DBE-001-A3_compliance_risk_accounting_nav.md#accountingscheme_account) | table | BT | CONFIDENTIAL | BOOKS_OF_ACCOUNT | FULL | 7 | fixture |
| [`accounting.scheme_account_closure`](DBE-001-A3_compliance_risk_accounting_nav.md#accountingscheme_account_closure) | table | IO | CONFIDENTIAL | BOOKS_OF_ACCOUNT | EVENT | 13 | illustrative |
| [`accounting.suspense_item`](DBE-001-A3_compliance_risk_accounting_nav.md#accountingsuspense_item) | table | SM | CONFIDENTIAL | BOOKS_OF_ACCOUNT | FULL | 14 | fixture |
| [`accounting.suspense_item_history`](DBE-001-A3_compliance_risk_accounting_nav.md#accountingsuspense_item_history) | table | LOG | CONFIDENTIAL | BOOKS_OF_ACCOUNT | EVENT | 7 | fixture |
| [`accounting.suspense_item_transition`](DBE-001-A3_compliance_risk_accounting_nav.md#accountingsuspense_item_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`valuation.deviation_report`](DBE-001-A3_compliance_risk_accounting_nav.md#valuationdeviation_report) | table | IO | CONFIDENTIAL | BOOKS_OF_ACCOUNT | EVENT | 10 | fixture |
| [`valuation.fair_value_case`](DBE-001-A3_compliance_risk_accounting_nav.md#valuationfair_value_case) | table | SM | CONFIDENTIAL | BOOKS_OF_ACCOUNT | FULL | 23 | fixture |
| [`valuation.fair_value_case_history`](DBE-001-A3_compliance_risk_accounting_nav.md#valuationfair_value_case_history) | table | LOG | CONFIDENTIAL | BOOKS_OF_ACCOUNT | EVENT | 7 | fixture |
| [`valuation.fair_value_case_transition`](DBE-001-A3_compliance_risk_accounting_nav.md#valuationfair_value_case_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`valuation.load_run`](DBE-001-A3_compliance_risk_accounting_nav.md#valuationload_run) | table | MU | CONFIDENTIAL | RAW_INBOUND | FULL | 13 | illustrative |
| [`valuation.price`](DBE-001-A3_compliance_risk_accounting_nav.md#valuationprice) | partitioned | IO | CONFIDENTIAL | BOOKS_OF_ACCOUNT | EVENT | 17 | fixture |
| [`valuation.price_override`](DBE-001-A3_compliance_risk_accounting_nav.md#valuationprice_override) | table | SM | CONFIDENTIAL | BOOKS_OF_ACCOUNT | FULL | 14 | fixture |
| [`valuation.price_override_history`](DBE-001-A3_compliance_risk_accounting_nav.md#valuationprice_override_history) | table | LOG | CONFIDENTIAL | BOOKS_OF_ACCOUNT | EVENT | 7 | fixture |
| [`valuation.price_override_transition`](DBE-001-A3_compliance_risk_accounting_nav.md#valuationprice_override_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`valuation.price_set`](DBE-001-A3_compliance_risk_accounting_nav.md#valuationprice_set) | table | SM | CONFIDENTIAL | BOOKS_OF_ACCOUNT | FULL | 12 | fixture |
| [`valuation.price_set_history`](DBE-001-A3_compliance_risk_accounting_nav.md#valuationprice_set_history) | table | LOG | CONFIDENTIAL | BOOKS_OF_ACCOUNT | EVENT | 7 | fixture |
| [`valuation.price_set_member`](DBE-001-A3_compliance_risk_accounting_nav.md#valuationprice_set_member) | table | MU | CONFIDENTIAL | BOOKS_OF_ACCOUNT | FULL | 9 | fixture |
| [`valuation.price_set_transition`](DBE-001-A3_compliance_risk_accounting_nav.md#valuationprice_set_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`valuation.source_hierarchy`](DBE-001-A3_compliance_risk_accounting_nav.md#valuationsource_hierarchy) | table | VR | CONFIDENTIAL | BOOKS_OF_ACCOUNT | FULL | 9 | illustrative |
| [`valuation.source_hierarchy_history`](DBE-001-A3_compliance_risk_accounting_nav.md#valuationsource_hierarchy_history) | table | LOG | CONFIDENTIAL | BOOKS_OF_ACCOUNT | EVENT | 8 | illustrative |
| [`valuation.source_hierarchy_level`](DBE-001-A3_compliance_risk_accounting_nav.md#valuationsource_hierarchy_level) | table | MU | CONFIDENTIAL | BOOKS_OF_ACCOUNT | FULL | 5 | illustrative |
| [`valuation.source_hierarchy_transition`](DBE-001-A3_compliance_risk_accounting_nav.md#valuationsource_hierarchy_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`valuation.valuation_policy`](DBE-001-A3_compliance_risk_accounting_nav.md#valuationvaluation_policy) | table | VR | CONFIDENTIAL | BOOKS_OF_ACCOUNT | FULL | 11 | fixture |
| [`valuation.valuation_policy_history`](DBE-001-A3_compliance_risk_accounting_nav.md#valuationvaluation_policy_history) | table | LOG | CONFIDENTIAL | BOOKS_OF_ACCOUNT | EVENT | 8 | fixture |
| [`valuation.valuation_policy_transition`](DBE-001-A3_compliance_risk_accounting_nav.md#valuationvaluation_policy_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`valuation.valuation_result`](DBE-001-A3_compliance_risk_accounting_nav.md#valuationvaluation_result) | partitioned | IO | CONFIDENTIAL | BOOKS_OF_ACCOUNT | EVENT | 12 | fixture |
| [`valuation.valuation_run`](DBE-001-A3_compliance_risk_accounting_nav.md#valuationvaluation_run) | table | SM | CONFIDENTIAL | BOOKS_OF_ACCOUNT | FULL | 17 | fixture |
| [`valuation.valuation_run_history`](DBE-001-A3_compliance_risk_accounting_nav.md#valuationvaluation_run_history) | table | LOG | CONFIDENTIAL | BOOKS_OF_ACCOUNT | EVENT | 7 | fixture |
| [`valuation.valuation_run_transition`](DBE-001-A3_compliance_risk_accounting_nav.md#valuationvaluation_run_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`nav.custodian_nav`](DBE-001-A3_compliance_risk_accounting_nav.md#navcustodian_nav) | table | IO | CONFIDENTIAL | BOOKS_OF_ACCOUNT | EVENT | 15 | illustrative |
| [`nav.load_run`](DBE-001-A3_compliance_risk_accounting_nav.md#navload_run) | table | MU | CONFIDENTIAL | RAW_INBOUND | FULL | 13 | illustrative |
| [`nav.nav_component`](DBE-001-A3_compliance_risk_accounting_nav.md#navnav_component) | table | IO | CONFIDENTIAL | BOOKS_OF_ACCOUNT | EVENT | 8 | fixture |
| [`nav.nav_movement`](DBE-001-A3_compliance_risk_accounting_nav.md#navnav_movement) | table | IO | CONFIDENTIAL | BOOKS_OF_ACCOUNT | EVENT | 8 | illustrative |
| [`nav.nav_publication`](DBE-001-A3_compliance_risk_accounting_nav.md#navnav_publication) | table | SM | CONFIDENTIAL | BOOKS_OF_ACCOUNT | FULL | 16 | fixture |
| [`nav.nav_publication_attempt`](DBE-001-A3_compliance_risk_accounting_nav.md#navnav_publication_attempt) | table | LOG | CONFIDENTIAL | BOOKS_OF_ACCOUNT | EVENT | 11 | fixture |
| [`nav.nav_publication_business_history`](DBE-001-A3_compliance_risk_accounting_nav.md#navnav_publication_business_history) | table | LOG | CONFIDENTIAL | BOOKS_OF_ACCOUNT | EVENT | 7 | fixture |
| [`nav.nav_publication_business_transition`](DBE-001-A3_compliance_risk_accounting_nav.md#navnav_publication_business_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`nav.nav_publication_delivery_history`](DBE-001-A3_compliance_risk_accounting_nav.md#navnav_publication_delivery_history) | table | LOG | CONFIDENTIAL | BOOKS_OF_ACCOUNT | EVENT | 7 | fixture |
| [`nav.nav_publication_delivery_transition`](DBE-001-A3_compliance_risk_accounting_nav.md#navnav_publication_delivery_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`nav.nav_result`](DBE-001-A3_compliance_risk_accounting_nav.md#navnav_result) | table | IO | CONFIDENTIAL | BOOKS_OF_ACCOUNT | EVENT | 10 | fixture |
| [`nav.nav_run`](DBE-001-A3_compliance_risk_accounting_nav.md#navnav_run) | table | SM | CONFIDENTIAL | BOOKS_OF_ACCOUNT | FULL | 16 | fixture |
| [`nav.nav_run_history`](DBE-001-A3_compliance_risk_accounting_nav.md#navnav_run_history) | table | LOG | CONFIDENTIAL | BOOKS_OF_ACCOUNT | EVENT | 7 | fixture |
| [`nav.nav_run_transition`](DBE-001-A3_compliance_risk_accounting_nav.md#navnav_run_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`nav.nav_validation`](DBE-001-A3_compliance_risk_accounting_nav.md#navnav_validation) | table | MU | CONFIDENTIAL | BOOKS_OF_ACCOUNT | FULL | 9 | fixture |
| [`nav.publication_deadline`](DBE-001-A3_compliance_risk_accounting_nav.md#navpublication_deadline) | table | BT | CONFIDENTIAL | BOOKS_OF_ACCOUNT | FULL | 10 | illustrative |
| [`nav.publication_deadline_closure`](DBE-001-A3_compliance_risk_accounting_nav.md#navpublication_deadline_closure) | table | IO | CONFIDENTIAL | BOOKS_OF_ACCOUNT | EVENT | 13 | illustrative |
| [`nav.shadow_nav`](DBE-001-A3_compliance_risk_accounting_nav.md#navshadow_nav) | table | IO | CONFIDENTIAL | BOOKS_OF_ACCOUNT | EVENT | 10 | fixture |
| [`operations.break_action`](DBE-001-A4_operations_workflow_documents_investor.md#operationsbreak_action) | table | IO | CONFIDENTIAL | OPERATIONS_RECORD | EVENT | 9 | fixture |
| [`operations.checklist_definition`](DBE-001-A4_operations_workflow_documents_investor.md#operationschecklist_definition) | table | VR | CONFIDENTIAL | OPERATIONS_RECORD | FULL | 10 | fixture |
| [`operations.checklist_definition_history`](DBE-001-A4_operations_workflow_documents_investor.md#operationschecklist_definition_history) | table | LOG | CONFIDENTIAL | OPERATIONS_RECORD | EVENT | 8 | fixture |
| [`operations.checklist_definition_transition`](DBE-001-A4_operations_workflow_documents_investor.md#operationschecklist_definition_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`operations.checklist_item`](DBE-001-A4_operations_workflow_documents_investor.md#operationschecklist_item) | table | MU | CONFIDENTIAL | OPERATIONS_RECORD | FULL | 7 | fixture |
| [`operations.connection`](DBE-001-A4_operations_workflow_documents_investor.md#operationsconnection) | table | BT | CONFIDENTIAL | OPERATIONS_RECORD | EVENT | 7 | fixture |
| [`operations.connection_version`](DBE-001-A4_operations_workflow_documents_investor.md#operationsconnection_version) | table | BT | CONFIDENTIAL | OPERATIONS_RECORD | FULL | 10 | fixture |
| [`operations.connection_version_closure`](DBE-001-A4_operations_workflow_documents_investor.md#operationsconnection_version_closure) | table | IO | CONFIDENTIAL | OPERATIONS_RECORD | EVENT | 12 | illustrative |
| [`operations.cutoff`](DBE-001-A4_operations_workflow_documents_investor.md#operationscutoff) | table | BT | CONFIDENTIAL | OPERATIONS_RECORD | FULL | 10 | illustrative |
| [`operations.cutoff_closure`](DBE-001-A4_operations_workflow_documents_investor.md#operationscutoff_closure) | table | IO | CONFIDENTIAL | OPERATIONS_RECORD | EVENT | 12 | illustrative |
| [`operations.day_close`](DBE-001-A4_operations_workflow_documents_investor.md#operationsday_close) | table | SM | CONFIDENTIAL | OPERATIONS_RECORD | FULL | 7 | fixture |
| [`operations.day_close_history`](DBE-001-A4_operations_workflow_documents_investor.md#operationsday_close_history) | table | LOG | CONFIDENTIAL | OPERATIONS_RECORD | EVENT | 7 | fixture |
| [`operations.day_close_item`](DBE-001-A4_operations_workflow_documents_investor.md#operationsday_close_item) | table | MU | CONFIDENTIAL | OPERATIONS_RECORD | FULL | 7 | fixture |
| [`operations.day_close_transition`](DBE-001-A4_operations_workflow_documents_investor.md#operationsday_close_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`operations.day_plan`](DBE-001-A4_operations_workflow_documents_investor.md#operationsday_plan) | table | SM | CONFIDENTIAL | OPERATIONS_RECORD | FULL | 10 | fixture |
| [`operations.day_plan_history`](DBE-001-A4_operations_workflow_documents_investor.md#operationsday_plan_history) | table | LOG | CONFIDENTIAL | OPERATIONS_RECORD | EVENT | 7 | fixture |
| [`operations.day_plan_transition`](DBE-001-A4_operations_workflow_documents_investor.md#operationsday_plan_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`operations.exception`](DBE-001-A4_operations_workflow_documents_investor.md#operationsexception) | table | SM | CONFIDENTIAL | OPERATIONS_RECORD | FULL | 20 | fixture |
| [`operations.exception_history`](DBE-001-A4_operations_workflow_documents_investor.md#operationsexception_history) | table | LOG | CONFIDENTIAL | OPERATIONS_RECORD | EVENT | 7 | fixture |
| [`operations.exception_transition`](DBE-001-A4_operations_workflow_documents_investor.md#operationsexception_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`operations.expected_file`](DBE-001-A4_operations_workflow_documents_investor.md#operationsexpected_file) | table | BT | CONFIDENTIAL | OPERATIONS_RECORD | EVENT | 5 | fixture |
| [`operations.expected_file_status`](DBE-001-A4_operations_workflow_documents_investor.md#operationsexpected_file_status) | table | IO | CONFIDENTIAL | OPERATIONS_RECORD | EVENT | 7 | fixture |
| [`operations.expected_file_version`](DBE-001-A4_operations_workflow_documents_investor.md#operationsexpected_file_version) | table | BT | CONFIDENTIAL | OPERATIONS_RECORD | FULL | 11 | fixture |
| [`operations.expected_file_version_closure`](DBE-001-A4_operations_workflow_documents_investor.md#operationsexpected_file_version_closure) | table | IO | CONFIDENTIAL | OPERATIONS_RECORD | EVENT | 12 | illustrative |
| [`operations.file_load`](DBE-001-A4_operations_workflow_documents_investor.md#operationsfile_load) | table | SM | CONFIDENTIAL | RAW_INBOUND | FULL | 10 | fixture |
| [`operations.file_load_history`](DBE-001-A4_operations_workflow_documents_investor.md#operationsfile_load_history) | table | LOG | CONFIDENTIAL | RAW_INBOUND | EVENT | 9 | fixture |
| [`operations.file_load_transition`](DBE-001-A4_operations_workflow_documents_investor.md#operationsfile_load_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`operations.inbound_file`](DBE-001-A4_operations_workflow_documents_investor.md#operationsinbound_file) | table | SM | CONFIDENTIAL | RAW_INBOUND | FULL | 16 | fixture |
| [`operations.inbound_file_history`](DBE-001-A4_operations_workflow_documents_investor.md#operationsinbound_file_history) | table | LOG | CONFIDENTIAL | RAW_INBOUND | EVENT | 7 | fixture |
| [`operations.inbound_file_transition`](DBE-001-A4_operations_workflow_documents_investor.md#operationsinbound_file_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`operations.load_run`](DBE-001-A4_operations_workflow_documents_investor.md#operationsload_run) | table | MU | CONFIDENTIAL | RAW_INBOUND | FULL | 13 | illustrative |
| [`operations.outbound_file`](DBE-001-A4_operations_workflow_documents_investor.md#operationsoutbound_file) | table | IO | CONFIDENTIAL | RAW_INBOUND | EVENT | 12 | fixture |
| [`operations.recon_break`](DBE-001-A4_operations_workflow_documents_investor.md#operationsrecon_break) | table | SM | CONFIDENTIAL | OPERATIONS_RECORD | FULL | 21 | fixture |
| [`operations.recon_break_history`](DBE-001-A4_operations_workflow_documents_investor.md#operationsrecon_break_history) | table | LOG | CONFIDENTIAL | OPERATIONS_RECORD | EVENT | 7 | fixture |
| [`operations.recon_break_transition`](DBE-001-A4_operations_workflow_documents_investor.md#operationsrecon_break_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`operations.recon_definition`](DBE-001-A4_operations_workflow_documents_investor.md#operationsrecon_definition) | table | VR | CONFIDENTIAL | OPERATIONS_RECORD | FULL | 13 | fixture |
| [`operations.recon_definition_history`](DBE-001-A4_operations_workflow_documents_investor.md#operationsrecon_definition_history) | table | LOG | CONFIDENTIAL | OPERATIONS_RECORD | EVENT | 8 | fixture |
| [`operations.recon_definition_transition`](DBE-001-A4_operations_workflow_documents_investor.md#operationsrecon_definition_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`operations.recon_match`](DBE-001-A4_operations_workflow_documents_investor.md#operationsrecon_match) | table | IO | CONFIDENTIAL | OPERATIONS_RECORD | EVENT | 9 | fixture |
| [`operations.recon_run`](DBE-001-A4_operations_workflow_documents_investor.md#operationsrecon_run) | table | SM | CONFIDENTIAL | OPERATIONS_RECORD | FULL | 15 | fixture |
| [`operations.recon_run_history`](DBE-001-A4_operations_workflow_documents_investor.md#operationsrecon_run_history) | table | LOG | CONFIDENTIAL | OPERATIONS_RECORD | EVENT | 7 | fixture |
| [`operations.recon_run_transition`](DBE-001-A4_operations_workflow_documents_investor.md#operationsrecon_run_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`workflow.approval_chain`](DBE-001-A4_operations_workflow_documents_investor.md#workflowapproval_chain) | table | VR | CONFIDENTIAL | OPERATIONS_RECORD | FULL | 14 | fixture |
| [`workflow.approval_chain_history`](DBE-001-A4_operations_workflow_documents_investor.md#workflowapproval_chain_history) | table | LOG | CONFIDENTIAL | OPERATIONS_RECORD | EVENT | 8 | fixture |
| [`workflow.approval_chain_transition`](DBE-001-A4_operations_workflow_documents_investor.md#workflowapproval_chain_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`workflow.approval_decision`](DBE-001-A4_operations_workflow_documents_investor.md#workflowapproval_decision) | table | IO | CONFIDENTIAL | OPERATIONS_RECORD | EVENT | 8 | fixture |
| [`workflow.approval_request`](DBE-001-A4_operations_workflow_documents_investor.md#workflowapproval_request) | table | SM | CONFIDENTIAL | OPERATIONS_RECORD | FULL | 16 | fixture |
| [`workflow.approval_request_history`](DBE-001-A4_operations_workflow_documents_investor.md#workflowapproval_request_history) | table | LOG | CONFIDENTIAL | OPERATIONS_RECORD | EVENT | 7 | fixture |
| [`workflow.approval_request_transition`](DBE-001-A4_operations_workflow_documents_investor.md#workflowapproval_request_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`workflow.delegation`](DBE-001-A4_operations_workflow_documents_investor.md#workflowdelegation) | table | BT | CONFIDENTIAL | OPERATIONS_RECORD | EVENT | 6 | fixture |
| [`workflow.delegation_version`](DBE-001-A4_operations_workflow_documents_investor.md#workflowdelegation_version) | table | BT | CONFIDENTIAL | OPERATIONS_RECORD | FULL | 7 | fixture |
| [`workflow.delegation_version_closure`](DBE-001-A4_operations_workflow_documents_investor.md#workflowdelegation_version_closure) | table | IO | CONFIDENTIAL | OPERATIONS_RECORD | EVENT | 12 | illustrative |
| [`workflow.task`](DBE-001-A4_operations_workflow_documents_investor.md#workflowtask) | table | SM | CONFIDENTIAL | OPERATIONS_RECORD | FULL | 20 | fixture |
| [`workflow.task_history`](DBE-001-A4_operations_workflow_documents_investor.md#workflowtask_history) | table | LOG | CONFIDENTIAL | OPERATIONS_RECORD | EVENT | 7 | fixture |
| [`workflow.task_transition`](DBE-001-A4_operations_workflow_documents_investor.md#workflowtask_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`documents.disposal_record`](DBE-001-A4_operations_workflow_documents_investor.md#documentsdisposal_record) | table | IO | CONFIDENTIAL | DOCUMENT_RECORD | EVENT | 10 | fixture |
| [`documents.document`](DBE-001-A4_operations_workflow_documents_investor.md#documentsdocument) | table | IO | CONFIDENTIAL | DOCUMENT_RECORD | EVENT | 14 | fixture |
| [`documents.legal_hold`](DBE-001-A4_operations_workflow_documents_investor.md#documentslegal_hold) | table | SM | CONFIDENTIAL | DOCUMENT_RECORD | FULL | 16 | fixture |
| [`documents.legal_hold_history`](DBE-001-A4_operations_workflow_documents_investor.md#documentslegal_hold_history) | table | LOG | CONFIDENTIAL | DOCUMENT_RECORD | EVENT | 7 | fixture |
| [`documents.legal_hold_transition`](DBE-001-A4_operations_workflow_documents_investor.md#documentslegal_hold_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`documents.retention_class`](DBE-001-A4_operations_workflow_documents_investor.md#documentsretention_class) | table | VR | CONFIDENTIAL | DOCUMENT_RECORD | FULL | 12 | fixture |
| [`documents.retention_class_history`](DBE-001-A4_operations_workflow_documents_investor.md#documentsretention_class_history) | table | LOG | CONFIDENTIAL | DOCUMENT_RECORD | EVENT | 8 | fixture |
| [`documents.retention_class_transition`](DBE-001-A4_operations_workflow_documents_investor.md#documentsretention_class_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`investor.bank_account`](DBE-001-A4_operations_workflow_documents_investor.md#investorbank_account) | table | BT | RESTRICTED_PII | INVESTOR_RECORD | ACCESS | 11 | fixture |
| [`investor.bank_account_version`](DBE-001-A4_operations_workflow_documents_investor.md#investorbank_account_version) | table | BT | RESTRICTED_PII | INVESTOR_RECORD | ACCESS | 20 | fixture |
| [`investor.bank_account_version_closure`](DBE-001-A4_operations_workflow_documents_investor.md#investorbank_account_version_closure) | table | IO | RESTRICTED_PII | INVESTOR_RECORD | ACCESS | 12 | illustrative |
| [`investor.code_map`](DBE-001-A4_operations_workflow_documents_investor.md#investorcode_map) | table | VR | CONFIDENTIAL | INVESTOR_RECORD | FULL | 12 | fixture |
| [`investor.code_map_history`](DBE-001-A4_operations_workflow_documents_investor.md#investorcode_map_history) | table | LOG | CONFIDENTIAL | INVESTOR_RECORD | EVENT | 10 | fixture |
| [`investor.code_map_transition`](DBE-001-A4_operations_workflow_documents_investor.md#investorcode_map_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`investor.communication`](DBE-001-A4_operations_workflow_documents_investor.md#investorcommunication) | table | SM | RESTRICTED_PII | INVESTOR_RECORD | ACCESS | 19 | fixture |
| [`investor.communication_history`](DBE-001-A4_operations_workflow_documents_investor.md#investorcommunication_history) | table | LOG | RESTRICTED_PII | INVESTOR_RECORD | ACCESS | 7 | fixture |
| [`investor.communication_transition`](DBE-001-A4_operations_workflow_documents_investor.md#investorcommunication_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`investor.complaint`](DBE-001-A4_operations_workflow_documents_investor.md#investorcomplaint) | table | SM | RESTRICTED_PII | INVESTOR_RECORD | ACCESS | 24 | fixture |
| [`investor.complaint_history`](DBE-001-A4_operations_workflow_documents_investor.md#investorcomplaint_history) | table | LOG | RESTRICTED_PII | INVESTOR_RECORD | ACCESS | 7 | fixture |
| [`investor.complaint_link`](DBE-001-A4_operations_workflow_documents_investor.md#investorcomplaint_link) | table | IO | RESTRICTED_PII | INVESTOR_RECORD | ACCESS | 8 | illustrative |
| [`investor.complaint_transition`](DBE-001-A4_operations_workflow_documents_investor.md#investorcomplaint_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`investor.consent`](DBE-001-A4_operations_workflow_documents_investor.md#investorconsent) | table | BT | RESTRICTED_PII | INVESTOR_RECORD | ACCESS | 5 | fixture |
| [`investor.consent_version`](DBE-001-A4_operations_workflow_documents_investor.md#investorconsent_version) | table | BT | RESTRICTED_PII | INVESTOR_RECORD | ACCESS | 12 | fixture |
| [`investor.consent_version_closure`](DBE-001-A4_operations_workflow_documents_investor.md#investorconsent_version_closure) | table | IO | RESTRICTED_PII | INVESTOR_RECORD | ACCESS | 12 | illustrative |
| [`investor.data_flag`](DBE-001-A4_operations_workflow_documents_investor.md#investordata_flag) | table | SM | RESTRICTED_PII | INVESTOR_RECORD | ACCESS | 17 | fixture |
| [`investor.data_flag_history`](DBE-001-A4_operations_workflow_documents_investor.md#investordata_flag_history) | table | LOG | RESTRICTED_PII | INVESTOR_RECORD | ACCESS | 7 | fixture |
| [`investor.data_flag_transition`](DBE-001-A4_operations_workflow_documents_investor.md#investordata_flag_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`investor.external_identifier`](DBE-001-A4_operations_workflow_documents_investor.md#investorexternal_identifier) | table | BT | RESTRICTED_PII | INVESTOR_RECORD | ACCESS | 16 | illustrative |
| [`investor.external_identifier_closure`](DBE-001-A4_operations_workflow_documents_investor.md#investorexternal_identifier_closure) | table | IO | RESTRICTED_PII | INVESTOR_RECORD | ACCESS | 12 | illustrative |
| [`investor.flow_batch`](DBE-001-A4_operations_workflow_documents_investor.md#investorflow_batch) | table | SM | CONFIDENTIAL | INVESTOR_RECORD | FULL | 16 | illustrative |
| [`investor.flow_batch_history`](DBE-001-A4_operations_workflow_documents_investor.md#investorflow_batch_history) | table | LOG | CONFIDENTIAL | INVESTOR_RECORD | EVENT | 7 | illustrative |
| [`investor.flow_batch_transition`](DBE-001-A4_operations_workflow_documents_investor.md#investorflow_batch_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`investor.folio`](DBE-001-A4_operations_workflow_documents_investor.md#investorfolio) | table | MU | RESTRICTED_PII | INVESTOR_RECORD | ACCESS | 16 | fixture |
| [`investor.folio_holder`](DBE-001-A4_operations_workflow_documents_investor.md#investorfolio_holder) | table | BT | RESTRICTED_PII | INVESTOR_RECORD | ACCESS | 14 | illustrative |
| [`investor.folio_holder_closure`](DBE-001-A4_operations_workflow_documents_investor.md#investorfolio_holder_closure) | table | IO | RESTRICTED_PII | INVESTOR_RECORD | ACCESS | 13 | illustrative |
| [`investor.idcw_expected`](DBE-001-A4_operations_workflow_documents_investor.md#investoridcw_expected) | table | IO | RESTRICTED_PII | INVESTOR_RECORD | ACCESS | 14 | illustrative |
| [`investor.investor`](DBE-001-A4_operations_workflow_documents_investor.md#investorinvestor) | table | BT | RESTRICTED_PII | INVESTOR_RECORD | ACCESS | 13 | fixture |
| [`investor.investor_txn`](DBE-001-A4_operations_workflow_documents_investor.md#investorinvestor_txn) | partitioned | IO | RESTRICTED_PII | INVESTOR_RECORD | ACCESS | 41 | fixture |
| [`investor.investor_version`](DBE-001-A4_operations_workflow_documents_investor.md#investorinvestor_version) | table | BT | RESTRICTED_PII | INVESTOR_RECORD | ACCESS | 22 | fixture |
| [`investor.investor_version_closure`](DBE-001-A4_operations_workflow_documents_investor.md#investorinvestor_version_closure) | table | IO | RESTRICTED_PII | INVESTOR_RECORD | ACCESS | 12 | illustrative |
| [`investor.load_run`](DBE-001-A4_operations_workflow_documents_investor.md#investorload_run) | table | MU | CONFIDENTIAL | RAW_INBOUND | FULL | 14 | fixture |
| [`investor.mandate`](DBE-001-A4_operations_workflow_documents_investor.md#investormandate) | table | SM | RESTRICTED_PII | INVESTOR_RECORD | ACCESS | 20 | illustrative |
| [`investor.mandate_history`](DBE-001-A4_operations_workflow_documents_investor.md#investormandate_history) | table | LOG | RESTRICTED_PII | INVESTOR_RECORD | ACCESS | 7 | illustrative |
| [`investor.mandate_transition`](DBE-001-A4_operations_workflow_documents_investor.md#investormandate_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`investor.nominee`](DBE-001-A4_operations_workflow_documents_investor.md#investornominee) | table | BT | RESTRICTED_PII | INVESTOR_RECORD | ACCESS | 17 | illustrative |
| [`investor.nominee_closure`](DBE-001-A4_operations_workflow_documents_investor.md#investornominee_closure) | table | IO | RESTRICTED_PII | INVESTOR_RECORD | ACCESS | 13 | illustrative |
| [`investor.payout`](DBE-001-A4_operations_workflow_documents_investor.md#investorpayout) | table | SM | RESTRICTED_PII | INVESTOR_RECORD | ACCESS | 16 | fixture |
| [`investor.payout_history`](DBE-001-A4_operations_workflow_documents_investor.md#investorpayout_history) | table | LOG | RESTRICTED_PII | INVESTOR_RECORD | ACCESS | 7 | fixture |
| [`investor.payout_transition`](DBE-001-A4_operations_workflow_documents_investor.md#investorpayout_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`investor.platform_file`](DBE-001-A4_operations_workflow_documents_investor.md#investorplatform_file) | table | SM | CONFIDENTIAL | INVESTOR_RECORD | FULL | 19 | fixture |
| [`investor.platform_file_attempt`](DBE-001-A4_operations_workflow_documents_investor.md#investorplatform_file_attempt) | table | LOG | CONFIDENTIAL | INVESTOR_RECORD | EVENT | 10 | illustrative |
| [`investor.platform_file_business_history`](DBE-001-A4_operations_workflow_documents_investor.md#investorplatform_file_business_history) | table | LOG | CONFIDENTIAL | INVESTOR_RECORD | EVENT | 7 | fixture |
| [`investor.platform_file_business_transition`](DBE-001-A4_operations_workflow_documents_investor.md#investorplatform_file_business_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`investor.platform_file_delivery_history`](DBE-001-A4_operations_workflow_documents_investor.md#investorplatform_file_delivery_history) | table | LOG | CONFIDENTIAL | INVESTOR_RECORD | EVENT | 7 | fixture |
| [`investor.platform_file_delivery_transition`](DBE-001-A4_operations_workflow_documents_investor.md#investorplatform_file_delivery_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`investor.purpose`](DBE-001-A4_operations_workflow_documents_investor.md#investorpurpose) | table | VR | CONFIDENTIAL | INVESTOR_RECORD | FULL | 12 | fixture |
| [`investor.purpose_history`](DBE-001-A4_operations_workflow_documents_investor.md#investorpurpose_history) | table | LOG | CONFIDENTIAL | INVESTOR_RECORD | EVENT | 8 | fixture |
| [`investor.purpose_transition`](DBE-001-A4_operations_workflow_documents_investor.md#investorpurpose_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`investor.rights_request`](DBE-001-A4_operations_workflow_documents_investor.md#investorrights_request) | table | SM | RESTRICTED_PII | INVESTOR_RECORD | ACCESS | 14 | fixture |
| [`investor.rights_request_history`](DBE-001-A4_operations_workflow_documents_investor.md#investorrights_request_history) | table | LOG | RESTRICTED_PII | INVESTOR_RECORD | ACCESS | 7 | fixture |
| [`investor.rights_request_transition`](DBE-001-A4_operations_workflow_documents_investor.md#investorrights_request_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`investor.service_request`](DBE-001-A4_operations_workflow_documents_investor.md#investorservice_request) | table | SM | RESTRICTED_PII | INVESTOR_RECORD | ACCESS | 16 | fixture |
| [`investor.service_request_history`](DBE-001-A4_operations_workflow_documents_investor.md#investorservice_request_history) | table | LOG | RESTRICTED_PII | INVESTOR_RECORD | ACCESS | 7 | fixture |
| [`investor.service_request_transition`](DBE-001-A4_operations_workflow_documents_investor.md#investorservice_request_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`investor.sip_registration`](DBE-001-A4_operations_workflow_documents_investor.md#investorsip_registration) | table | SM | RESTRICTED_PII | INVESTOR_RECORD | ACCESS | 23 | illustrative |
| [`investor.sip_registration_history`](DBE-001-A4_operations_workflow_documents_investor.md#investorsip_registration_history) | table | LOG | RESTRICTED_PII | INVESTOR_RECORD | ACCESS | 7 | illustrative |
| [`investor.sip_registration_transition`](DBE-001-A4_operations_workflow_documents_investor.md#investorsip_registration_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`investor.stp_registration`](DBE-001-A4_operations_workflow_documents_investor.md#investorstp_registration) | table | SM | RESTRICTED_PII | INVESTOR_RECORD | ACCESS | 22 | illustrative |
| [`investor.stp_registration_history`](DBE-001-A4_operations_workflow_documents_investor.md#investorstp_registration_history) | table | LOG | RESTRICTED_PII | INVESTOR_RECORD | ACCESS | 7 | illustrative |
| [`investor.stp_registration_transition`](DBE-001-A4_operations_workflow_documents_investor.md#investorstp_registration_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`investor.swp_registration`](DBE-001-A4_operations_workflow_documents_investor.md#investorswp_registration) | table | SM | RESTRICTED_PII | INVESTOR_RECORD | ACCESS | 22 | illustrative |
| [`investor.swp_registration_history`](DBE-001-A4_operations_workflow_documents_investor.md#investorswp_registration_history) | table | LOG | RESTRICTED_PII | INVESTOR_RECORD | ACCESS | 7 | illustrative |
| [`investor.swp_registration_transition`](DBE-001-A4_operations_workflow_documents_investor.md#investorswp_registration_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`investor.txn_check_result`](DBE-001-A4_operations_workflow_documents_investor.md#investortxn_check_result) | table | IO | RESTRICTED_PII | INVESTOR_RECORD | ACCESS | 12 | fixture |
| [`investor.txn_current`](DBE-001-A4_operations_workflow_documents_investor.md#investortxn_current) | table | IO | RESTRICTED_PII | INVESTOR_RECORD | ACCESS | 7 | fixture |
| [`investor.txn_dedup_key`](DBE-001-A4_operations_workflow_documents_investor.md#investortxn_dedup_key) | table | IO | RESTRICTED_PII | INVESTOR_RECORD | ACCESS | 9 | fixture |
| [`investor.unit_balance`](DBE-001-A4_operations_workflow_documents_investor.md#investorunit_balance) | view | DER | RESTRICTED_PII | INVESTOR_RECORD | ACCESS | 4 | fixture |
| [`investor.unit_lot`](DBE-001-A4_operations_workflow_documents_investor.md#investorunit_lot) | table | IO | RESTRICTED_PII | INVESTOR_RECORD | ACCESS | 11 | fixture |
| [`investor.unit_lot_use`](DBE-001-A4_operations_workflow_documents_investor.md#investorunit_lot_use) | table | IO | RESTRICTED_PII | INVESTOR_RECORD | ACCESS | 8 | illustrative |
| [`distribution.agreement`](DBE-001-A5_distribution_finance_analytics_ai.md#distributionagreement) | table | VR | CONFIDENTIAL | DISTRIBUTION_RECORD | FULL | 12 | fixture |
| [`distribution.agreement_history`](DBE-001-A5_distribution_finance_analytics_ai.md#distributionagreement_history) | table | LOG | CONFIDENTIAL | DISTRIBUTION_RECORD | EVENT | 8 | fixture |
| [`distribution.agreement_transition`](DBE-001-A5_distribution_finance_analytics_ai.md#distributionagreement_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`distribution.brokerage_comparison`](DBE-001-A5_distribution_finance_analytics_ai.md#distributionbrokerage_comparison) | table | IO | CONFIDENTIAL | DISTRIBUTION_RECORD | EVENT | 12 | fixture |
| [`distribution.carry_forward_balance`](DBE-001-A5_distribution_finance_analytics_ai.md#distributioncarry_forward_balance) | table | IO | CONFIDENTIAL | DISTRIBUTION_RECORD | EVENT | 6 | fixture |
| [`distribution.certification`](DBE-001-A5_distribution_finance_analytics_ai.md#distributioncertification) | table | BT | CONFIDENTIAL | DISTRIBUTION_RECORD | FULL | 14 | fixture |
| [`distribution.certification_closure`](DBE-001-A5_distribution_finance_analytics_ai.md#distributioncertification_closure) | table | IO | CONFIDENTIAL | DISTRIBUTION_RECORD | EVENT | 13 | fixture |
| [`distribution.channel`](DBE-001-A5_distribution_finance_analytics_ai.md#distributionchannel) | table | BT | CONFIDENTIAL | DISTRIBUTION_RECORD | EVENT | 3 | fixture |
| [`distribution.channel_assignment`](DBE-001-A5_distribution_finance_analytics_ai.md#distributionchannel_assignment) | table | BT | CONFIDENTIAL | DISTRIBUTION_RECORD | FULL | 7 | illustrative |
| [`distribution.channel_assignment_closure`](DBE-001-A5_distribution_finance_analytics_ai.md#distributionchannel_assignment_closure) | table | IO | CONFIDENTIAL | DISTRIBUTION_RECORD | EVENT | 12 | illustrative |
| [`distribution.channel_version`](DBE-001-A5_distribution_finance_analytics_ai.md#distributionchannel_version) | table | BT | CONFIDENTIAL | DISTRIBUTION_RECORD | FULL | 8 | fixture |
| [`distribution.channel_version_closure`](DBE-001-A5_distribution_finance_analytics_ai.md#distributionchannel_version_closure) | table | IO | CONFIDENTIAL | DISTRIBUTION_RECORD | EVENT | 12 | illustrative |
| [`distribution.commission_line`](DBE-001-A5_distribution_finance_analytics_ai.md#distributioncommission_line) | table | IO | CONFIDENTIAL | DISTRIBUTION_RECORD | EVENT | 24 | fixture |
| [`distribution.commission_rate`](DBE-001-A5_distribution_finance_analytics_ai.md#distributioncommission_rate) | table | BT | CONFIDENTIAL | DISTRIBUTION_RECORD | FULL | 10 | fixture |
| [`distribution.commission_rate_closure`](DBE-001-A5_distribution_finance_analytics_ai.md#distributioncommission_rate_closure) | table | IO | CONFIDENTIAL | DISTRIBUTION_RECORD | EVENT | 14 | illustrative |
| [`distribution.commission_run`](DBE-001-A5_distribution_finance_analytics_ai.md#distributioncommission_run) | table | SM | CONFIDENTIAL | DISTRIBUTION_RECORD | FULL | 17 | fixture |
| [`distribution.commission_run_history`](DBE-001-A5_distribution_finance_analytics_ai.md#distributioncommission_run_history) | table | LOG | CONFIDENTIAL | DISTRIBUTION_RECORD | EVENT | 7 | fixture |
| [`distribution.commission_run_transition`](DBE-001-A5_distribution_finance_analytics_ai.md#distributioncommission_run_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`distribution.dispute`](DBE-001-A5_distribution_finance_analytics_ai.md#distributiondispute) | table | SM | CONFIDENTIAL | DISTRIBUTION_RECORD | FULL | 15 | fixture |
| [`distribution.dispute_history`](DBE-001-A5_distribution_finance_analytics_ai.md#distributiondispute_history) | table | LOG | CONFIDENTIAL | DISTRIBUTION_RECORD | EVENT | 7 | fixture |
| [`distribution.dispute_transition`](DBE-001-A5_distribution_finance_analytics_ai.md#distributiondispute_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`distribution.distributor`](DBE-001-A5_distribution_finance_analytics_ai.md#distributiondistributor) | table | SM | RESTRICTED_PII | DISTRIBUTION_RECORD | ACCESS | 16 | fixture |
| [`distribution.distributor_flow`](DBE-001-A5_distribution_finance_analytics_ai.md#distributiondistributor_flow) | table | IO | CONFIDENTIAL | DISTRIBUTION_RECORD | EVENT | 11 | fixture |
| [`distribution.distributor_history`](DBE-001-A5_distribution_finance_analytics_ai.md#distributiondistributor_history) | table | LOG | RESTRICTED_PII | DISTRIBUTION_RECORD | ACCESS | 7 | fixture |
| [`distribution.distributor_transition`](DBE-001-A5_distribution_finance_analytics_ai.md#distributiondistributor_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`distribution.due_diligence_review`](DBE-001-A5_distribution_finance_analytics_ai.md#distributiondue_diligence_review) | table | IO | CONFIDENTIAL | DISTRIBUTION_RECORD | EVENT | 10 | fixture |
| [`distribution.euin`](DBE-001-A5_distribution_finance_analytics_ai.md#distributioneuin) | table | BT | RESTRICTED_PII | DISTRIBUTION_RECORD | ACCESS | 14 | fixture |
| [`distribution.euin_closure`](DBE-001-A5_distribution_finance_analytics_ai.md#distributioneuin_closure) | table | IO | RESTRICTED_PII | DISTRIBUTION_RECORD | ACCESS | 13 | illustrative |
| [`distribution.external_identifier`](DBE-001-A5_distribution_finance_analytics_ai.md#distributionexternal_identifier) | table | BT | RESTRICTED_PII | DISTRIBUTION_RECORD | ACCESS | 16 | fixture |
| [`distribution.external_identifier_closure`](DBE-001-A5_distribution_finance_analytics_ai.md#distributionexternal_identifier_closure) | table | IO | RESTRICTED_PII | DISTRIBUTION_RECORD | ACCESS | 12 | illustrative |
| [`distribution.hierarchy_link`](DBE-001-A5_distribution_finance_analytics_ai.md#distributionhierarchy_link) | table | BT | CONFIDENTIAL | DISTRIBUTION_RECORD | FULL | 7 | fixture |
| [`distribution.hierarchy_link_closure`](DBE-001-A5_distribution_finance_analytics_ai.md#distributionhierarchy_link_closure) | table | IO | CONFIDENTIAL | DISTRIBUTION_RECORD | EVENT | 13 | illustrative |
| [`distribution.incentive_rule`](DBE-001-A5_distribution_finance_analytics_ai.md#distributionincentive_rule) | table | VR | CONFIDENTIAL | DISTRIBUTION_RECORD | FULL | 14 | fixture |
| [`distribution.incentive_rule_history`](DBE-001-A5_distribution_finance_analytics_ai.md#distributionincentive_rule_history) | table | LOG | CONFIDENTIAL | DISTRIBUTION_RECORD | EVENT | 8 | fixture |
| [`distribution.incentive_rule_transition`](DBE-001-A5_distribution_finance_analytics_ai.md#distributionincentive_rule_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`distribution.kyd_record`](DBE-001-A5_distribution_finance_analytics_ai.md#distributionkyd_record) | table | BT | CONFIDENTIAL | DISTRIBUTION_RECORD | FULL | 13 | illustrative |
| [`distribution.kyd_record_closure`](DBE-001-A5_distribution_finance_analytics_ai.md#distributionkyd_record_closure) | table | IO | CONFIDENTIAL | DISTRIBUTION_RECORD | EVENT | 12 | illustrative |
| [`distribution.load_run`](DBE-001-A5_distribution_finance_analytics_ai.md#distributionload_run) | table | MU | CONFIDENTIAL | RAW_INBOUND | FULL | 13 | fixture |
| [`distribution.opportunity`](DBE-001-A5_distribution_finance_analytics_ai.md#distributionopportunity) | table | SM | RESTRICTED_PII | DISTRIBUTION_RECORD | ACCESS | 13 | fixture |
| [`distribution.opportunity_history`](DBE-001-A5_distribution_finance_analytics_ai.md#distributionopportunity_history) | table | LOG | RESTRICTED_PII | DISTRIBUTION_RECORD | ACCESS | 7 | fixture |
| [`distribution.opportunity_transition`](DBE-001-A5_distribution_finance_analytics_ai.md#distributionopportunity_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`distribution.payment_file`](DBE-001-A5_distribution_finance_analytics_ai.md#distributionpayment_file) | table | SM | CONFIDENTIAL | DISTRIBUTION_RECORD | FULL | 18 | fixture |
| [`distribution.payment_file_attempt`](DBE-001-A5_distribution_finance_analytics_ai.md#distributionpayment_file_attempt) | table | LOG | CONFIDENTIAL | DISTRIBUTION_RECORD | EVENT | 10 | illustrative |
| [`distribution.payment_file_business_history`](DBE-001-A5_distribution_finance_analytics_ai.md#distributionpayment_file_business_history) | table | LOG | CONFIDENTIAL | DISTRIBUTION_RECORD | EVENT | 7 | fixture |
| [`distribution.payment_file_business_transition`](DBE-001-A5_distribution_finance_analytics_ai.md#distributionpayment_file_business_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`distribution.payment_file_delivery_history`](DBE-001-A5_distribution_finance_analytics_ai.md#distributionpayment_file_delivery_history) | table | LOG | CONFIDENTIAL | DISTRIBUTION_RECORD | EVENT | 7 | fixture |
| [`distribution.payment_file_delivery_transition`](DBE-001-A5_distribution_finance_analytics_ai.md#distributionpayment_file_delivery_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`distribution.rm_mapping`](DBE-001-A5_distribution_finance_analytics_ai.md#distributionrm_mapping) | table | BT | CONFIDENTIAL | DISTRIBUTION_RECORD | FULL | 11 | fixture |
| [`distribution.rm_mapping_closure`](DBE-001-A5_distribution_finance_analytics_ai.md#distributionrm_mapping_closure) | table | IO | CONFIDENTIAL | DISTRIBUTION_RECORD | EVENT | 12 | illustrative |
| [`distribution.rta_brokerage_line`](DBE-001-A5_distribution_finance_analytics_ai.md#distributionrta_brokerage_line) | table | IO | CONFIDENTIAL | DISTRIBUTION_RECORD | EVENT | 14 | fixture |
| [`distribution.sales_forecast`](DBE-001-A5_distribution_finance_analytics_ai.md#distributionsales_forecast) | table | VR | CONFIDENTIAL | DISTRIBUTION_RECORD | FULL | 15 | fixture |
| [`distribution.sales_forecast_history`](DBE-001-A5_distribution_finance_analytics_ai.md#distributionsales_forecast_history) | table | LOG | CONFIDENTIAL | DISTRIBUTION_RECORD | EVENT | 8 | fixture |
| [`distribution.sales_forecast_line`](DBE-001-A5_distribution_finance_analytics_ai.md#distributionsales_forecast_line) | table | MU | CONFIDENTIAL | DISTRIBUTION_RECORD | FULL | 8 | fixture |
| [`distribution.sales_forecast_transition`](DBE-001-A5_distribution_finance_analytics_ai.md#distributionsales_forecast_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`distribution.segment_member`](DBE-001-A5_distribution_finance_analytics_ai.md#distributionsegment_member) | table | IO | CONFIDENTIAL | DISTRIBUTION_RECORD | EVENT | 7 | illustrative |
| [`distribution.segment_rule`](DBE-001-A5_distribution_finance_analytics_ai.md#distributionsegment_rule) | table | VR | CONFIDENTIAL | DISTRIBUTION_RECORD | FULL | 12 | illustrative |
| [`distribution.segment_rule_history`](DBE-001-A5_distribution_finance_analytics_ai.md#distributionsegment_rule_history) | table | LOG | CONFIDENTIAL | DISTRIBUTION_RECORD | EVENT | 8 | illustrative |
| [`distribution.segment_rule_transition`](DBE-001-A5_distribution_finance_analytics_ai.md#distributionsegment_rule_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`distribution.staff_incentive_result`](DBE-001-A5_distribution_finance_analytics_ai.md#distributionstaff_incentive_result) | table | VR | RESTRICTED_PII | DISTRIBUTION_RECORD | ACCESS | 19 | fixture |
| [`distribution.staff_incentive_result_history`](DBE-001-A5_distribution_finance_analytics_ai.md#distributionstaff_incentive_result_history) | table | LOG | RESTRICTED_PII | DISTRIBUTION_RECORD | ACCESS | 7 | fixture |
| [`distribution.staff_incentive_result_transition`](DBE-001-A5_distribution_finance_analytics_ai.md#distributionstaff_incentive_result_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`distribution.staff_incentive_scheme`](DBE-001-A5_distribution_finance_analytics_ai.md#distributionstaff_incentive_scheme) | table | VR | CONFIDENTIAL | DISTRIBUTION_RECORD | FULL | 13 | fixture |
| [`distribution.staff_incentive_scheme_history`](DBE-001-A5_distribution_finance_analytics_ai.md#distributionstaff_incentive_scheme_history) | table | LOG | CONFIDENTIAL | DISTRIBUTION_RECORD | EVENT | 8 | fixture |
| [`distribution.staff_incentive_scheme_transition`](DBE-001-A5_distribution_finance_analytics_ai.md#distributionstaff_incentive_scheme_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`distribution.statement`](DBE-001-A5_distribution_finance_analytics_ai.md#distributionstatement) | table | IO | CONFIDENTIAL | DISTRIBUTION_RECORD | EVENT | 12 | fixture |
| [`finance.allocation_key`](DBE-001-A5_distribution_finance_analytics_ai.md#financeallocation_key) | table | VR | CONFIDENTIAL | FINANCE_RECORD | FULL | 13 | fixture |
| [`finance.allocation_key_history`](DBE-001-A5_distribution_finance_analytics_ai.md#financeallocation_key_history) | table | LOG | CONFIDENTIAL | FINANCE_RECORD | EVENT | 8 | fixture |
| [`finance.allocation_key_transition`](DBE-001-A5_distribution_finance_analytics_ai.md#financeallocation_key_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`finance.allocation_key_weight`](DBE-001-A5_distribution_finance_analytics_ai.md#financeallocation_key_weight) | table | MU | CONFIDENTIAL | FINANCE_RECORD | FULL | 5 | fixture |
| [`finance.allocation_result`](DBE-001-A5_distribution_finance_analytics_ai.md#financeallocation_result) | table | IO | CONFIDENTIAL | FINANCE_RECORD | EVENT | 9 | fixture |
| [`finance.aum_bridge_result`](DBE-001-A5_distribution_finance_analytics_ai.md#financeaum_bridge_result) | table | IO | CONFIDENTIAL | FINANCE_RECORD | EVENT | 12 | fixture |
| [`finance.board_pack`](DBE-001-A5_distribution_finance_analytics_ai.md#financeboard_pack) | table | VR | CONFIDENTIAL | FINANCE_RECORD | FULL | 12 | fixture |
| [`finance.board_pack_commentary`](DBE-001-A5_distribution_finance_analytics_ai.md#financeboard_pack_commentary) | table | MU | CONFIDENTIAL | FINANCE_RECORD | FULL | 8 | fixture |
| [`finance.board_pack_history`](DBE-001-A5_distribution_finance_analytics_ai.md#financeboard_pack_history) | table | LOG | CONFIDENTIAL | FINANCE_RECORD | EVENT | 8 | fixture |
| [`finance.board_pack_transition`](DBE-001-A5_distribution_finance_analytics_ai.md#financeboard_pack_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`finance.budget_line`](DBE-001-A5_distribution_finance_analytics_ai.md#financebudget_line) | table | VR | CONFIDENTIAL | FINANCE_RECORD | FULL | 8 | fixture |
| [`finance.budget_version`](DBE-001-A5_distribution_finance_analytics_ai.md#financebudget_version) | table | VR | CONFIDENTIAL | FINANCE_RECORD | FULL | 11 | fixture |
| [`finance.budget_version_history`](DBE-001-A5_distribution_finance_analytics_ai.md#financebudget_version_history) | table | LOG | CONFIDENTIAL | FINANCE_RECORD | EVENT | 8 | fixture |
| [`finance.budget_version_transition`](DBE-001-A5_distribution_finance_analytics_ai.md#financebudget_version_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`finance.calc_run`](DBE-001-A5_distribution_finance_analytics_ai.md#financecalc_run) | table | SM | CONFIDENTIAL | FINANCE_RECORD | FULL | 18 | fixture |
| [`finance.calc_run_history`](DBE-001-A5_distribution_finance_analytics_ai.md#financecalc_run_history) | table | LOG | CONFIDENTIAL | FINANCE_RECORD | EVENT | 7 | fixture |
| [`finance.calc_run_transition`](DBE-001-A5_distribution_finance_analytics_ai.md#financecalc_run_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`finance.erp_export`](DBE-001-A5_distribution_finance_analytics_ai.md#financeerp_export) | table | IO | CONFIDENTIAL | FINANCE_RECORD | EVENT | 14 | fixture |
| [`finance.erp_export_check`](DBE-001-A5_distribution_finance_analytics_ai.md#financeerp_export_check) | view | DER | CONFIDENTIAL | FINANCE_RECORD | — | 9 | fixture |
| [`finance.expense_actual`](DBE-001-A5_distribution_finance_analytics_ai.md#financeexpense_actual) | table | IO | CONFIDENTIAL | FINANCE_RECORD | EVENT | 14 | fixture |
| [`finance.forecast_accuracy`](DBE-001-A5_distribution_finance_analytics_ai.md#financeforecast_accuracy) | table | IO | CONFIDENTIAL | FINANCE_RECORD | EVENT | 9 | fixture |
| [`finance.forecast_version`](DBE-001-A5_distribution_finance_analytics_ai.md#financeforecast_version) | table | VR | CONFIDENTIAL | FINANCE_RECORD | FULL | 13 | fixture |
| [`finance.forecast_version_history`](DBE-001-A5_distribution_finance_analytics_ai.md#financeforecast_version_history) | table | LOG | CONFIDENTIAL | FINANCE_RECORD | EVENT | 8 | fixture |
| [`finance.forecast_version_transition`](DBE-001-A5_distribution_finance_analytics_ai.md#financeforecast_version_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`finance.load_run`](DBE-001-A5_distribution_finance_analytics_ai.md#financeload_run) | table | MU | CONFIDENTIAL | RAW_INBOUND | FULL | 13 | fixture |
| [`finance.management_period`](DBE-001-A5_distribution_finance_analytics_ai.md#financemanagement_period) | table | SM | CONFIDENTIAL | FINANCE_RECORD | FULL | 17 | fixture |
| [`finance.management_period_history`](DBE-001-A5_distribution_finance_analytics_ai.md#financemanagement_period_history) | table | LOG | CONFIDENTIAL | FINANCE_RECORD | EVENT | 8 | fixture |
| [`finance.management_period_transition`](DBE-001-A5_distribution_finance_analytics_ai.md#financemanagement_period_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`finance.period_check`](DBE-001-A5_distribution_finance_analytics_ai.md#financeperiod_check) | table | IO | CONFIDENTIAL | FINANCE_RECORD | EVENT | 11 | fixture |
| [`finance.plan_driver`](DBE-001-A5_distribution_finance_analytics_ai.md#financeplan_driver) | table | VR | CONFIDENTIAL | FINANCE_RECORD | FULL | 8 | illustrative |
| [`finance.plan_version`](DBE-001-A5_distribution_finance_analytics_ai.md#financeplan_version) | table | VR | CONFIDENTIAL | FINANCE_RECORD | FULL | 13 | illustrative |
| [`finance.plan_version_history`](DBE-001-A5_distribution_finance_analytics_ai.md#financeplan_version_history) | table | LOG | CONFIDENTIAL | FINANCE_RECORD | EVENT | 8 | illustrative |
| [`finance.plan_version_transition`](DBE-001-A5_distribution_finance_analytics_ai.md#financeplan_version_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`finance.revenue_result`](DBE-001-A5_distribution_finance_analytics_ai.md#financerevenue_result) | table | IO | CONFIDENTIAL | FINANCE_RECORD | EVENT | 11 | illustrative |
| [`finance.scheme_expense_borne`](DBE-001-A5_distribution_finance_analytics_ai.md#financescheme_expense_borne) | table | IO | CONFIDENTIAL | FINANCE_RECORD | EVENT | 12 | fixture |
| [`analytics.access_request`](DBE-001-A5_distribution_finance_analytics_ai.md#analyticsaccess_request) | table | SM | CONFIDENTIAL | ANALYTICS_RECORD | FULL | 14 | fixture |
| [`analytics.access_request_history`](DBE-001-A5_distribution_finance_analytics_ai.md#analyticsaccess_request_history) | table | LOG | CONFIDENTIAL | ANALYTICS_RECORD | EVENT | 7 | fixture |
| [`analytics.access_request_transition`](DBE-001-A5_distribution_finance_analytics_ai.md#analyticsaccess_request_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`analytics.catalogue_entry`](DBE-001-A5_distribution_finance_analytics_ai.md#analyticscatalogue_entry) | table | VR | CONFIDENTIAL | ANALYTICS_RECORD | FULL | 13 | illustrative |
| [`analytics.catalogue_entry_history`](DBE-001-A5_distribution_finance_analytics_ai.md#analyticscatalogue_entry_history) | table | LOG | CONFIDENTIAL | ANALYTICS_RECORD | EVENT | 8 | illustrative |
| [`analytics.catalogue_entry_transition`](DBE-001-A5_distribution_finance_analytics_ai.md#analyticscatalogue_entry_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`analytics.commission_break_open`](DBE-001-A5_distribution_finance_analytics_ai.md#analyticscommission_break_open) | view | DER | CONFIDENTIAL | ANALYTICS_RECORD | — | 11 | fixture |
| [`analytics.commission_payment_mismatch`](DBE-001-A5_distribution_finance_analytics_ai.md#analyticscommission_payment_mismatch) | view | DER | CONFIDENTIAL | ANALYTICS_RECORD | — | 7 | fixture |
| [`analytics.dataset`](DBE-001-A5_distribution_finance_analytics_ai.md#analyticsdataset) | table | VR | CONFIDENTIAL | ANALYTICS_RECORD | FULL | 15 | fixture |
| [`analytics.dataset_certification`](DBE-001-A5_distribution_finance_analytics_ai.md#analyticsdataset_certification) | table | SM | CONFIDENTIAL | ANALYTICS_RECORD | FULL | 8 | fixture |
| [`analytics.dataset_certification_history`](DBE-001-A5_distribution_finance_analytics_ai.md#analyticsdataset_certification_history) | table | LOG | CONFIDENTIAL | ANALYTICS_RECORD | EVENT | 8 | fixture |
| [`analytics.dataset_certification_transition`](DBE-001-A5_distribution_finance_analytics_ai.md#analyticsdataset_certification_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`analytics.dataset_history`](DBE-001-A5_distribution_finance_analytics_ai.md#analyticsdataset_history) | table | LOG | CONFIDENTIAL | ANALYTICS_RECORD | EVENT | 8 | fixture |
| [`analytics.dataset_transition`](DBE-001-A5_distribution_finance_analytics_ai.md#analyticsdataset_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`analytics.dq_exception`](DBE-001-A5_distribution_finance_analytics_ai.md#analyticsdq_exception) | table | SM | CONFIDENTIAL | ANALYTICS_RECORD | FULL | 12 | fixture |
| [`analytics.dq_exception_history`](DBE-001-A5_distribution_finance_analytics_ai.md#analyticsdq_exception_history) | table | LOG | CONFIDENTIAL | ANALYTICS_RECORD | EVENT | 7 | fixture |
| [`analytics.dq_exception_transition`](DBE-001-A5_distribution_finance_analytics_ai.md#analyticsdq_exception_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`analytics.dq_result`](DBE-001-A5_distribution_finance_analytics_ai.md#analyticsdq_result) | partitioned | IO | CONFIDENTIAL | ANALYTICS_RECORD | EVENT | 11 | fixture |
| [`analytics.dq_rule`](DBE-001-A5_distribution_finance_analytics_ai.md#analyticsdq_rule) | table | VR | CONFIDENTIAL | ANALYTICS_RECORD | FULL | 13 | fixture |
| [`analytics.dq_rule_history`](DBE-001-A5_distribution_finance_analytics_ai.md#analyticsdq_rule_history) | table | LOG | CONFIDENTIAL | ANALYTICS_RECORD | EVENT | 8 | fixture |
| [`analytics.dq_rule_transition`](DBE-001-A5_distribution_finance_analytics_ai.md#analyticsdq_rule_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`analytics.lineage_pointer`](DBE-001-A5_distribution_finance_analytics_ai.md#analyticslineage_pointer) | table | IO | CONFIDENTIAL | ANALYTICS_RECORD | EVENT | 7 | illustrative |
| [`analytics.metric_definition`](DBE-001-A5_distribution_finance_analytics_ai.md#analyticsmetric_definition) | table | VR | CONFIDENTIAL | ANALYTICS_RECORD | FULL | 15 | fixture |
| [`analytics.metric_definition_history`](DBE-001-A5_distribution_finance_analytics_ai.md#analyticsmetric_definition_history) | table | LOG | CONFIDENTIAL | ANALYTICS_RECORD | EVENT | 8 | fixture |
| [`analytics.metric_definition_transition`](DBE-001-A5_distribution_finance_analytics_ai.md#analyticsmetric_definition_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`analytics.mv_daily_aum`](DBE-001-A5_distribution_finance_analytics_ai.md#analyticsmv_daily_aum) | mat. view | DER | CONFIDENTIAL | ANALYTICS_RECORD | — | 7 | illustrative |
| [`analytics.order_approval_mismatch`](DBE-001-A5_distribution_finance_analytics_ai.md#analyticsorder_approval_mismatch) | view | DER | CONFIDENTIAL | ANALYTICS_RECORD | — | 7 | fixture |
| [`analytics.order_compliance_mismatch`](DBE-001-A5_distribution_finance_analytics_ai.md#analyticsorder_compliance_mismatch) | view | DER | CONFIDENTIAL | ANALYTICS_RECORD | — | 8 | fixture |
| [`analytics.pipeline_run`](DBE-001-A5_distribution_finance_analytics_ai.md#analyticspipeline_run) | table | LOG | CONFIDENTIAL | ANALYTICS_RECORD | EVENT | 12 | fixture |
| [`analytics.v_daily_aum`](DBE-001-A5_distribution_finance_analytics_ai.md#analyticsv_daily_aum) | view | DER | CONFIDENTIAL | ANALYTICS_RECORD | — | 7 | illustrative |
| [`ai.agent`](DBE-001-A5_distribution_finance_analytics_ai.md#aiagent) | table | SM | CONFIDENTIAL | AI_RECORD | FULL | 12 | fixture |
| [`ai.agent_history`](DBE-001-A5_distribution_finance_analytics_ai.md#aiagent_history) | table | LOG | CONFIDENTIAL | AI_RECORD | EVENT | 7 | fixture |
| [`ai.agent_transition`](DBE-001-A5_distribution_finance_analytics_ai.md#aiagent_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`ai.anomaly`](DBE-001-A5_distribution_finance_analytics_ai.md#aianomaly) | table | SM | CONFIDENTIAL | AI_RECORD | FULL | 17 | fixture |
| [`ai.anomaly_history`](DBE-001-A5_distribution_finance_analytics_ai.md#aianomaly_history) | table | LOG | CONFIDENTIAL | AI_RECORD | EVENT | 7 | fixture |
| [`ai.anomaly_transition`](DBE-001-A5_distribution_finance_analytics_ai.md#aianomaly_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`ai.assistant_version`](DBE-001-A5_distribution_finance_analytics_ai.md#aiassistant_version) | table | VR | CONFIDENTIAL | AI_RECORD | FULL | 25 | fixture |
| [`ai.assistant_version_history`](DBE-001-A5_distribution_finance_analytics_ai.md#aiassistant_version_history) | table | LOG | CONFIDENTIAL | AI_RECORD | EVENT | 8 | fixture |
| [`ai.assistant_version_transition`](DBE-001-A5_distribution_finance_analytics_ai.md#aiassistant_version_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`ai.corpus_document`](DBE-001-A5_distribution_finance_analytics_ai.md#aicorpus_document) | table | VR | CONFIDENTIAL | AI_RECORD | FULL | 17 | fixture |
| [`ai.corpus_document_history`](DBE-001-A5_distribution_finance_analytics_ai.md#aicorpus_document_history) | table | LOG | CONFIDENTIAL | AI_RECORD | EVENT | 8 | fixture |
| [`ai.corpus_document_transition`](DBE-001-A5_distribution_finance_analytics_ai.md#aicorpus_document_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`ai.evaluation_result`](DBE-001-A5_distribution_finance_analytics_ai.md#aievaluation_result) | table | IO | CONFIDENTIAL | AI_RECORD | EVENT | 16 | fixture |
| [`ai.evaluation_suite`](DBE-001-A5_distribution_finance_analytics_ai.md#aievaluation_suite) | table | VR | CONFIDENTIAL | AI_RECORD | FULL | 14 | fixture |
| [`ai.evaluation_suite_history`](DBE-001-A5_distribution_finance_analytics_ai.md#aievaluation_suite_history) | table | LOG | CONFIDENTIAL | AI_RECORD | EVENT | 8 | fixture |
| [`ai.evaluation_suite_transition`](DBE-001-A5_distribution_finance_analytics_ai.md#aievaluation_suite_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`ai.feedback`](DBE-001-A5_distribution_finance_analytics_ai.md#aifeedback) | table | IO | CONFIDENTIAL | AI_RECORD | EVENT | 10 | fixture |
| [`ai.inventory_snapshot`](DBE-001-A5_distribution_finance_analytics_ai.md#aiinventory_snapshot) | table | IO | CONFIDENTIAL | AI_RECORD | EVENT | 8 | illustrative |
| [`ai.kill_switch`](DBE-001-A5_distribution_finance_analytics_ai.md#aikill_switch) | table | SM | CONFIDENTIAL | AI_RECORD | FULL | 14 | fixture |
| [`ai.kill_switch_history`](DBE-001-A5_distribution_finance_analytics_ai.md#aikill_switch_history) | table | LOG | CONFIDENTIAL | AI_RECORD | EVENT | 7 | fixture |
| [`ai.kill_switch_transition`](DBE-001-A5_distribution_finance_analytics_ai.md#aikill_switch_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`ai.message`](DBE-001-A5_distribution_finance_analytics_ai.md#aimessage) | table | LOG | CONFIDENTIAL | AI_RECORD | EVENT | 8 | fixture |
| [`ai.model_registry`](DBE-001-A5_distribution_finance_analytics_ai.md#aimodel_registry) | table | VR | CONFIDENTIAL | AI_RECORD | FULL | 16 | fixture |
| [`ai.model_registry_history`](DBE-001-A5_distribution_finance_analytics_ai.md#aimodel_registry_history) | table | LOG | CONFIDENTIAL | AI_RECORD | EVENT | 8 | fixture |
| [`ai.model_registry_transition`](DBE-001-A5_distribution_finance_analytics_ai.md#aimodel_registry_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`ai.prompt_version`](DBE-001-A5_distribution_finance_analytics_ai.md#aiprompt_version) | table | VR | CONFIDENTIAL | AI_RECORD | FULL | 12 | fixture |
| [`ai.prompt_version_history`](DBE-001-A5_distribution_finance_analytics_ai.md#aiprompt_version_history) | table | LOG | CONFIDENTIAL | AI_RECORD | EVENT | 8 | fixture |
| [`ai.prompt_version_transition`](DBE-001-A5_distribution_finance_analytics_ai.md#aiprompt_version_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`ai.proposal`](DBE-001-A5_distribution_finance_analytics_ai.md#aiproposal) | table | SM | CONFIDENTIAL | AI_RECORD | FULL | 20 | fixture |
| [`ai.proposal_history`](DBE-001-A5_distribution_finance_analytics_ai.md#aiproposal_history) | table | LOG | CONFIDENTIAL | AI_RECORD | EVENT | 7 | fixture |
| [`ai.proposal_transition`](DBE-001-A5_distribution_finance_analytics_ai.md#aiproposal_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`ai.retrieval_log`](DBE-001-A5_distribution_finance_analytics_ai.md#airetrieval_log) | partitioned | LOG | CONFIDENTIAL | AI_RECORD | EVENT | 10 | illustrative |
| [`ai.session`](DBE-001-A5_distribution_finance_analytics_ai.md#aisession) | table | LOG | CONFIDENTIAL | AI_RECORD | EVENT | 7 | fixture |
| [`ai.tool`](DBE-001-A5_distribution_finance_analytics_ai.md#aitool) | table | VR | CONFIDENTIAL | AI_RECORD | FULL | 16 | fixture |
| [`ai.tool_call_log`](DBE-001-A5_distribution_finance_analytics_ai.md#aitool_call_log) | partitioned | LOG | CONFIDENTIAL | AI_RECORD | EVENT | 11 | fixture |
| [`ai.tool_history`](DBE-001-A5_distribution_finance_analytics_ai.md#aitool_history) | table | LOG | CONFIDENTIAL | AI_RECORD | EVENT | 8 | fixture |
| [`ai.tool_transition`](DBE-001-A5_distribution_finance_analytics_ai.md#aitool_transition) | table | M3 | INTERNAL | PRODUCT_DEFINITION | EVENT | 3 | fixture |
| [`ai.usage_counter`](DBE-001-A5_distribution_finance_analytics_ai.md#aiusage_counter) | table | IO | CONFIDENTIAL | AI_RECORD | EVENT | 11 | fixture |

## 7. Completeness check against DA-001

### 7.1 Every built table is documented

The annexes are generated from the catalogue, so every table and view the DDL builds has an entry; the generator stops with an error if a schema is not in an annex group. Result on 12 Dec 2026: 691 of 691.

### 7.2 Built tables that DA-001 §4 does not name (for the next DA-001 revision)

34 tables and views are built but not named in DA-001 §4, and do not belong to a family of a named entity (§3.3). Most were added by Step 16 and are explained in DA-001 §11; all have a purpose in their annex entry. The next DA-001 revision should add them to §4:

| Group | Tables and views |
| --- | --- |
| DDL-000 shared tables, replaced per schema under ADR-0020 (DA-001 §3.2) | `platform.outbox_event`, `platform.idempotency_key` |
| Lines of a parent version or run | `portfolio.model_portfolio_line`, `portfolio.rebalance_proposal_line`, `compliance.impact_assessment_link`, `risk.scenario_shock`, `valuation.source_hierarchy_level`, `valuation.price_set_member`, `operations.checklist_item`, `operations.day_close_item`, `distribution.sales_forecast_line`, `finance.allocation_key_weight`, `finance.board_pack_commentary`, `finance.forecast_accuracy`, `finance.period_check`, `investor.complaint_link`, `investor.unit_lot_use` |
| Gate records added by Step 16 (DA-001 §11) | `identity.request_use`, `trading.approval_ref`, `trading.override_ref`, `compliance.pretrade_override_result`, `compliance.pretrade_override_approval`, `operations.file_load` (with `_history`, `_transition`) |
| Engine runs of Finance (DA-001 §4.21 names `finance.allocation_run`; built as `finance.calc_run`, DA-001 §11 row 16e) | `finance.calc_run` (with `_history`, `_transition`) |
| Reconciliation and control views | `analytics.order_compliance_mismatch`, `analytics.order_approval_mismatch`, `analytics.commission_break_open`, `analytics.commission_payment_mismatch`, `finance.erp_export_check`, `analytics.v_daily_aum` |

### 7.3 DA-001 §4 entities not built yet

13 entities in DA-001 §4 have no table yet. None is missing by mistake:

| Entity | Why not built |
| --- | --- |
| `execution.trade`, `execution.allocation`, `settlement.settlement` | Table moves of ADR-0020 (DM-7); today `settlement.trade` and `trading.block_allocation` hold the data |
| `operations.corporate_action`, `operations.corporate_action_source`, `operations.ca_entitlement`, `operations.election` | Corporate actions move to `operations` under ADR-0020 (EA-003 T3) |
| `workflow.actor_ref` | Read model of DM-20, waits for ADR-0020 |
| `platform.tenant_removal_authorisation`, `identity.break_glass_grant`, `audit.import_run` | DM-17 and DM-18, wait for ADR-0020 |
| `finance.allocation_run` | Built as `finance.calc_run` (kind `ALLOCATION`), DA-001 §11 |
| `accounting.trial_balance` | Built as a function (`accounting.trial_balance()`), not a table, as DA-001 §4.13 says |

### 7.4 Time model differs from DA-001 §4

For 19 tables the code read from the built triggers differs from DA-001 §4. The annex entry shows both. None changes what the table stores; they are for the next DA-001 revision:

| Tables | DA-001 §4 | As built | Note |
| --- | --- | --- | --- |
| The 12 `<schema>.load_run` tables | IO | MU | A load run's status moves from `RUNNING` to its end state; its identity, file and business date never change (DA-001 §11 row 16a) |
| `platform.feature_flag`, `platform.schedule_entry` | VR | MU | Built as audited mutable rows with an approval reference (DA-001 §11 row 16a) |
| `identity.session` | LOG | MU | The end of a session is set once on the same row |
| `investment.research_note` | VR | IO | Insert-only anchor; its versions are in `investment.research_note_version` (VR) |
| `compliance.check_run` | IO | SM | Has a run status (`RUNNING → COMPLETED / FAILED`) and is otherwise fixed (DA-001 §11 row 16c) |
| `accounting.open_item` | MU | SM | Open items move through states with a history (D-43) |
| `nav.nav_validation` | IO | MU | A check is recorded only while the run is `CALCULATED`; a failed check may later be waived on the same row by someone other than the preparer; never deleted |
| `investor.txn_current` | MU | IO | Written only by the transaction trigger, insert-only (DM-13) |

## 8. Gaps and open points

| # | Gap | Closed by |
| --- | --- | --- |
| G1 | Retention **periods** for all 18 classes | REG-001 (Step 25) **[VAL]** |
| G2 | Whether every read of `RESTRICTED_PII` tables is logged (`ACCESS` on all 59, rule U1 with C2, C3, C6), including the audit trail and the 33 investor tables that hold no name | Owner question **Q104** |
| G3 | 186 tables and views have only an illustrative example | Later DBT tests; the generator picks fixtures up automatically |
| G4 | ~~No DBT check yet proves that audit images, event payloads and AI logs hold no unmasked personal data (DA-001 M22)~~ | **Closed in Step 18 as a guard:** DBT-006 R8 / R8b scan the six payload columns for personal-data key names — the marked column names and plain names such as `pan`, `mobile`, `date_of_birth` (limits: DBE-003 §5.4 L1–L5; the fixtures leave few payload rows) |
| G5 | ~~The personal-data column list of rule C2 went by column name~~ (known misses `distribution.external_identifier.value`, `platform.notification_channel.address`) | **Closed in Step 18:** DDL-006 marks the 36 personal-data columns with `PII:` comments, the generator reads them, DBT-006 R7 fails on an unmarked column named like personal data (C2 pattern or plain name; DBE-003 §6) |
| G6 | Index strategy, partition plan and capacity | DBE-002 (Step 19) |
| G7 | JSON Schemas of the INT-001 canonical families (DA-001 §10 G6) | Owner: `contracts/schemas/` is owner-only; the column lists they need are now in the annexes |
| G8 | The retention-class list (§4.2) is a proposal | Owner question **Q105** |
| G9 | Corporate distributors are classed with individual ones (`distribution.distributor`, rule C2) because one table holds both | Accept the over-classification **[DES]**, or split the name column by distributor type in a later migration |
| G10 | The annex ID form `DBE-001-A1` … `A5` is not defined in GOV-001 §2 (review STEP-17 round 1, finding 7) | Owner: add an annex-suffix rule to GOV-001 §2 (owner-only file) |
| G11 | `audit.audit_event.client_ip` and `identity.session.client_ip` hold staff IP addresses unencrypted, against DA-001 M22 and DM-19 (review STEP-17 round 2, finding 1) | Owner question **Q106**; DA-001 revision (§9) |

## 9. Effects on other documents

| Document | Change | When |
| --- | --- | --- |
| DA-001 | §10 G7 closed by this document; §4 to add the 34 tables of §7.2 and take the 19 time-model codes of §7.4; M22 to say how staff IP addresses in `audit` and `identity.session` are treated (G11, Q106) | Next DA-001 revision |
| REG-001 (Step 25) | Set a period for each of the 18 retention classes of §4.2 | Step 25 |
| Step 18 (migrations) | Column-comment convention of G5 added (DDL-006, annexes A1 and A5 regenerated: 3 tables now `RESTRICTED_PII`). Regenerating the annexes in CI as an exact diff is not possible yet: fixture rows carry clock times and random IDs (DBE-003 G4) | Done in Step 18, except the CI regeneration (DBE-003 G4) |
| DBE-002 (Step 19) | Index and partition strategy from the annexes' index and partition rows | Step 19 |
| `docs/06_database_engineering/README.md` | Lists DBE-001 and its annexes | This step |

## 10. Non-functional requirements

No new NFR is proposed. The rules apply existing ones: NFR-RET-001 … NFR-RET-008 and NFR-AUD-015 … NFR-AUD-017 (retention classes), NFR-AUD-001 (audit rules), NFR-PRIV-001, NFR-PRIV-002 and NFR-PRIV-004 (personal data).

## Sources

All internal to this repository; no external facts are used.

- Master build prompt §7 "Required database documentation", §14 Stage C, §21.
- [DA-001](../05_data_architecture/DA-001_canonical_enterprise_data_model.md) §1 (M2, M3, M17, M19, M22), §3.1, §4, §7, §10, §11.
- DDL-000 … DDL-005 and DBT-000 … DBT-005 in `database/` (run locally on PostgreSQL 16.15 on 12 Dec 2026).
- [PRD-016](../03_product_requirements/PRD-016_enterprise_data_platform.md) FR-D16-008, NFR-RET-007, NFR-AUD-016, NFR-PRIV-004; [PRD-015](../03_product_requirements/PRD-015_finance_and_management_reporting.md) NFR-AUD-015; [PRD-017](../03_product_requirements/PRD-017_ai_and_decision_intelligence.md) NFR-AUD-017; [PRD-012](../03_product_requirements/PRD-012_fund_operations.md) C12; [PRD-001](../03_product_requirements/PRD-001_platform_administration.md) NFR-RET-001; [PRD-002](../03_product_requirements/PRD-002_product_and_scheme_management.md) NFR-RET-002; [PRD-006](../03_product_requirements/PRD-006_trading_and_execution.md) NFR-RET-003; [PRD-010](../03_product_requirements/PRD-010_fund_accounting.md) NFR-RET-004; [PRD-013](../03_product_requirements/PRD-013_investor_management.md) NFR-RET-005, NFR-PRIV-002; [PRD-014](../03_product_requirements/PRD-014_distribution_management.md) NFR-RET-006; [INT-001](../07_api_and_integrations/INT-001_integration_architecture.md) NFR-RET-008.
- [EA-007](../04_enterprise_architecture/EA-007_event_architecture_and_process_workflows.md) D8 (event keeping, Q75).
