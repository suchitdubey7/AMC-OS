---
id: DBE-001-A2
title: Data dictionary annex A2 — Product, investment, portfolio, OMS, execution, settlement (D02–D07)
status: Draft
version: 0.1
owner: Data Architect
approver: Project owner (interim ARB)
work_package: WP4
last_updated: 2026-12-12
---

# DBE-001-A2 — Data dictionary: Product, investment, portfolio, OMS, execution, settlement (D02–D07)

Annex of [DBE-001](DBE-001_data_dictionary.md). **Generated** from the PostgreSQL catalogue of the reference database (every `database/ddl/*.sql` applied, every `database/tests/*.sql` run) by [`tools/dbe001_generate.py`](tools/dbe001_generate.py); do not edit by hand — change the DDL or the rules in DBE-001 §4 and generate again. Rules (C…, R…, U…, T…) are DBE-001 §4. Retention periods are **[VAL — REG-001, Step 25]**. Everything here is **[DES]** unless labelled otherwise.

Schemas: [`product`](#product), [`investment`](#investment), [`portfolio`](#portfolio), [`trading`](#trading), [`execution`](#execution), [`settlement`](#settlement).

## product

### `product.benchmark_mapping`

| Attribute | Value |
| --- | --- |
| Purpose | Benchmark(s) per scheme, effective-dated (T18: data from Security master, mapping here) *(source: DA-001 §4.5)* |
| First created in | DDL-002 |
| Time model | BT *(bi-temporal triggers (rule T5))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `valid_period` (business validity); `recorded_at` / `superseded_at` (system time) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | PRODUCT_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `scheme_id` | uuid | NOT NULL |  |  | 30000000-0000-0000-0000-000000000001 |
| 3 | `benchmark_role` | text | NOT NULL |  |  | ADDITIONAL |
| 4 | `valid_period` | daterange | NOT NULL |  |  | [2026-01-01,) |
| 5 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.412732+05:30 |
| 6 | `superseded_at` | timestamp with time zone | null |  |  | 2026-12-12T20:25:05.417823+05:30 |
| 7 | `benchmark_id` | uuid | NOT NULL |  |  | 20000000-0000-0000-0000-000000000001 |
| 8 | `approval_request_id` | uuid | NOT NULL |  |  | f0000000-0000-0000-0000-0000000000f2 |

- **Primary key:** `PRIMARY KEY (tenant_id, scheme_id, benchmark_role, valid_period, recorded_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, benchmark_id) REFERENCES master.benchmark(tenant_id, benchmark_id)`; `FOREIGN KEY (tenant_id, scheme_id) REFERENCES product.scheme(tenant_id, scheme_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING gist (tenant_id WITH =, scheme_id WITH =, benchmark_role WITH =, valid_period WITH &&) WHERE ((superseded_at IS NULL)) DEFERRABLE INITIALLY DEFERRED`
- **Other indexes:** none
- **Check constraints:** 2 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_guard`, `platform.tg_bt_stamp`, `platform.tg_bt_supersede`

### `product.benchmark_mapping_closure`

| Attribute | Value |
| --- | --- |
| Purpose | Ends (END) or retracts (RETRACT) versions of product.benchmark_mapping, with who, when, why and under which request (DA-001 §11, BT-3, BT-4, D-76). Insert-only. *(source: table comment in the DDL)* |
| First created in | DDL-002 |
| Time model | IO *(BT closure rows, D-76 (rule T4))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `end_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | PRODUCT_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `scheme_id` | uuid | NOT NULL |  |  | 30000000-0000-0000-0000-000000000001 |
| 3 | `benchmark_role` | text | NOT NULL |  |  | ADDITIONAL |
| 4 | `closure_id` | uuid | NOT NULL | `gen_random_uuid()` |  | a855c935-2f7c-4e81-a7fb-b6739a0e1fe4 |
| 5 | `closure_kind` | text | NOT NULL |  |  | RETRACT |
| 6 | `end_date` | date | null |  |  | NULL |
| 7 | `target_valid_period` | daterange | null |  |  | [2026-01-01,) |
| 8 | `target_recorded_at` | timestamp with time zone | null |  |  | 2026-12-12T20:25:05.412732+05:30 |
| 9 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.417823+05:30 |
| 10 | `closing_xact` | xid8 | NOT NULL | `pg_current_xact_id()` |  | 1223 |
| 11 | `closed_by` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000002 |
| 12 | `request_id` | uuid | NOT NULL |  |  | f0000000-0000-0000-0000-0000000000f4 |
| 13 | `reason` | text | NOT NULL |  |  | Entered by mistake |

- **Primary key:** `PRIMARY KEY (tenant_id, closure_id)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** `btree (tenant_id, scheme_id, benchmark_role, recorded_at)`
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_close`, `platform.tg_bt_closure_stamp`, `platform.tg_immutable`

### `product.category`

| Attribute | Value |
| --- | --- |
| Purpose | SEBI category list and its versions *(source: DA-001 §4.5)* |
| First created in | DDL-002 |
| Time model | VR *(frozen-version trigger; its status is a state machine (rule T6))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `valid_period` (business validity) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | PRODUCT_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `category_code` | text | NOT NULL |  |  | LARGE_CAP |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `name` | text | NOT NULL |  |  | Large Cap Fund |
| 5 | `category_group` | text | NOT NULL |  |  | EQUITY |
| 6 | `description` | text | null |  |  | NULL |
| 7 | `valid_period` | daterange | NOT NULL |  |  | [2026-01-01,) |
| 8 | `status` | text | NOT NULL | `'DRAFT'::text` |  | APPROVED |
| 9 | `maker_user_id` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000002 |
| 10 | `approval_request_id` | uuid | null |  |  | f0000000-0000-0000-0000-000000000002 |
| 11 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:04.846903+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, category_code, version_no)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING gist (tenant_id WITH =, category_code WITH =, valid_period WITH &&) WHERE ((status = 'APPROVED'::text))`
- **Other indexes:** none
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_set_actor`, `platform.tg_state_history`, `platform.tg_state_machine`, `platform.tg_vr_frozen`

### `product.category_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `product.category` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-002 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | PRODUCT_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `category_code` | text | NOT NULL |  |  | LARGE_CAP |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:04.85904+05:30 |
| 5 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 6 | `to_state` | text | NOT NULL |  |  | DRAFT |
| 7 | `cause` | text | NOT NULL |  |  | CREATE |
| 8 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000002 |

- **Primary key:** `PRIMARY KEY (tenant_id, category_code, version_no, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, category_code, version_no) REFERENCES product.category(tenant_id, category_code, version_no)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `product.category_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of product.category.status (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-002 |
| Time model | M3 *(transition table (rule T2))* |
| Tenant ownership | no tenant column — product-level list (DA-001 M3) |
| Effective date | none (system timestamps only) |
| Data classification | INTERNAL *(product-level list or record of this cell, no tenant data (rule C4))* |
| Retention class | PRODUCT_DEFINITION — period **[VAL — REG-001]** *(product-level list shipped with a release (rule R2))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 2 | `to_state` | text | NOT NULL |  |  | DRAFT |
| 3 | `cause` | text | NOT NULL |  |  | CREATE |

- **Primary key:** `PRIMARY KEY (from_state, to_state, cause)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** none

### `product.exit_load_slab`

| Attribute | Value |
| --- | --- |
| Purpose | Exit-load slabs per plan *(source: DA-001 §4.5)* |
| First created in | DDL-000 |
| Time model | BT *(bi-temporal triggers (rule T5))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `valid_period` (business validity); `recorded_at` / `superseded_at` (system time) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | PRODUCT_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `plan_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `valid_period` | daterange | NOT NULL |  |  | [2026-04-01,) |
| 4 | `min_days_held` | integer | NOT NULL |  |  | 1 |
| 5 | `max_days_held` | integer | null |  |  | NULL |
| 6 | `load_pct` | numeric(7,4) | NOT NULL |  |  | 1.0000 |
| 7 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |
| 8 | `superseded_at` | timestamp with time zone | null |  |  | NULL |
| 9 | `approval_request_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, plan_id, min_days_held, valid_period, recorded_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, plan_id) REFERENCES product.plan(tenant_id, plan_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING gist (tenant_id WITH =, plan_id WITH =, min_days_held WITH =, valid_period WITH &&) WHERE ((superseded_at IS NULL)) DEFERRABLE INITIALLY DEFERRED`; `EXCLUDE USING gist (tenant_id WITH =, plan_id WITH =, int4range(min_days_held, max_days_held, '[)'::text) WITH &&, valid_period WITH &&) WHERE ((superseded_at IS NULL)) DEFERRABLE INITIALLY DEFERRED`
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_guard`, `platform.tg_bt_stamp`, `platform.tg_bt_supersede`

### `product.exit_load_slab_closure`

| Attribute | Value |
| --- | --- |
| Purpose | Ends (END) or retracts (RETRACT) versions of product.exit_load_slab, with who, when, why and under which request (DA-001 §11, BT-3, BT-4, D-76). Insert-only. *(source: table comment in the DDL)* |
| First created in | DDL-002 |
| Time model | IO *(BT closure rows, D-76 (rule T4))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `end_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | PRODUCT_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `plan_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `min_days_held` | integer | NOT NULL |  |  | 1 |
| 4 | `closure_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 00000000-0000-4000-8000-000000000001 |
| 5 | `closure_kind` | text | NOT NULL |  |  | EXAMPLE |
| 6 | `end_date` | date | null |  |  | NULL |
| 7 | `target_valid_period` | daterange | null |  |  | NULL |
| 8 | `target_recorded_at` | timestamp with time zone | null |  |  | NULL |
| 9 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |
| 10 | `closing_xact` | xid8 | NOT NULL | `pg_current_xact_id()` |  | … |
| 11 | `closed_by` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 12 | `request_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 13 | `reason` | text | NOT NULL |  |  | EXAMPLE |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, closure_id)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** `btree (tenant_id, plan_id, min_days_held, recorded_at)`
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_close`, `platform.tg_bt_closure_stamp`, `platform.tg_immutable`

### `product.external_identifier`

| Attribute | Value |
| --- | --- |
| Purpose | AMFI scheme code, RTA scheme and plan codes, ISIN per plan option (§3.4) *(source: DA-001 §4.5)* |
| First created in | DDL-002 |
| Time model | BT *(bi-temporal triggers (rule T5))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `valid_period` (business validity); `recorded_at` / `superseded_at` (system time) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | PRODUCT_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `external_identifier_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 00282ca0-7d80-4fa0-a060-1d3da3fd94c8 |
| 3 | `valid_period` | daterange | NOT NULL |  |  | [2026-01-01,) |
| 4 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.420847+05:30 |
| 5 | `superseded_at` | timestamp with time zone | null |  |  | NULL |
| 6 | `entity_type` | text | NOT NULL |  |  | PLAN |
| 7 | `entity_id` | uuid | NOT NULL |  |  | 31000000-0000-0000-0000-000000000001 |
| 8 | `scheme_code` | text | NOT NULL |  |  | AMFI_CODE |
| 9 | `value` | text | NOT NULL |  |  | 123456 |
| 10 | `load_run_id` | uuid | null |  |  | NULL |
| 11 | `source_system` | text | NOT NULL | `'AMC_OS_MANUAL'::text` |  | AMC_OS_MANUAL |
| 12 | `source_record_ref` | text | null |  |  | NULL |
| 13 | `source_as_of` | timestamp with time zone | null |  |  | NULL |
| 14 | `licence_tag` | text | null |  |  | NULL |
| 15 | `data_classification` | text | NOT NULL | `'INTERNAL'::text` |  | INTERNAL |
| 16 | `approval_request_id` | uuid | null |  |  | f0000000-0000-0000-0000-0000000000f5 |

- **Primary key:** `PRIMARY KEY (tenant_id, external_identifier_id, valid_period, recorded_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, scheme_code) REFERENCES master.identifier_scheme(tenant_id, scheme_code)`; `FOREIGN KEY (tenant_id, load_run_id) REFERENCES product.load_run(tenant_id, load_run_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING gist (tenant_id WITH =, external_identifier_id WITH =, valid_period WITH &&) WHERE ((superseded_at IS NULL)) DEFERRABLE INITIALLY DEFERRED`; `EXCLUDE USING gist (tenant_id WITH =, scheme_code WITH =, value WITH =, valid_period WITH &&) WHERE ((superseded_at IS NULL)) DEFERRABLE INITIALLY DEFERRED`
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_guard`, `platform.tg_bt_stamp`, `platform.tg_bt_supersede`, `platform.tg_load_run_open`, `product.tg_external_identifier_check`

### `product.external_identifier_closure`

| Attribute | Value |
| --- | --- |
| Purpose | Ends (END) or retracts (RETRACT) versions of product.external_identifier, with who, when, why and under which request (DA-001 §11, BT-3, BT-4, D-76). Insert-only. *(source: table comment in the DDL)* |
| First created in | DDL-002 |
| Time model | IO *(BT closure rows, D-76 (rule T4))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `end_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | PRODUCT_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `external_identifier_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `closure_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 00000000-0000-4000-8000-000000000001 |
| 4 | `closure_kind` | text | NOT NULL |  |  | EXAMPLE |
| 5 | `end_date` | date | null |  |  | NULL |
| 6 | `target_valid_period` | daterange | null |  |  | NULL |
| 7 | `target_recorded_at` | timestamp with time zone | null |  |  | NULL |
| 8 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |
| 9 | `closing_xact` | xid8 | NOT NULL | `pg_current_xact_id()` |  | … |
| 10 | `closed_by` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 11 | `request_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 12 | `reason` | text | NOT NULL |  |  | EXAMPLE |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, closure_id)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** `btree (tenant_id, external_identifier_id, recorded_at)`
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_close`, `platform.tg_bt_closure_stamp`, `platform.tg_immutable`

### `product.fee_schedule`

| Attribute | Value |
| --- | --- |
| Purpose | TER and fee rates per plan *(source: DA-001 §4.5)* |
| First created in | DDL-000 |
| Time model | BT *(bi-temporal triggers (rule T5))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `valid_period` (business validity); `recorded_at` / `superseded_at` (system time) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | PRODUCT_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `plan_id` | uuid | NOT NULL |  |  | 31000000-0000-0000-0000-000000000001 |
| 3 | `fee_type` | text | NOT NULL |  |  | TER_TOTAL |
| 4 | `rate_pct_pa` | numeric(9,6) | NOT NULL |  |  | 1.050000 |
| 5 | `valid_period` | daterange | NOT NULL |  |  | [2026-01-01,) |
| 6 | `approval_request_id` | uuid | NOT NULL |  |  | f0000000-0000-0000-0000-000000000005 |
| 7 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:04.889178+05:30 |
| 8 | `superseded_at` | timestamp with time zone | null |  |  | 2026-12-12T20:25:04.891697+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, plan_id, fee_type, valid_period, recorded_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, plan_id) REFERENCES product.plan(tenant_id, plan_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING gist (tenant_id WITH =, plan_id WITH =, fee_type WITH =, valid_period WITH &&) WHERE ((superseded_at IS NULL)) DEFERRABLE INITIALLY DEFERRED`
- **Other indexes:** none
- **Check constraints:** 3 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_guard`, `platform.tg_bt_stamp`, `platform.tg_bt_supersede`

### `product.fee_schedule_closure`

| Attribute | Value |
| --- | --- |
| Purpose | Ends (END) or retracts (RETRACT) versions of product.fee_schedule, with who, when, why and under which request (DA-001 §11, BT-3, BT-4, D-76). Insert-only. *(source: table comment in the DDL)* |
| First created in | DDL-002 |
| Time model | IO *(BT closure rows, D-76 (rule T4))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `end_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | PRODUCT_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `plan_id` | uuid | NOT NULL |  |  | 31000000-0000-0000-0000-000000000001 |
| 3 | `fee_type` | text | NOT NULL |  |  | TER_TOTAL |
| 4 | `closure_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 538ff388-9d14-4804-a9af-2522d3d039a0 |
| 5 | `closure_kind` | text | NOT NULL |  |  | END |
| 6 | `end_date` | date | null |  |  | 2027-01-01 |
| 7 | `target_valid_period` | daterange | null |  |  | NULL |
| 8 | `target_recorded_at` | timestamp with time zone | null |  |  | NULL |
| 9 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:04.896221+05:30 |
| 10 | `closing_xact` | xid8 | NOT NULL | `pg_current_xact_id()` |  | 1055 |
| 11 | `closed_by` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000002 |
| 12 | `request_id` | uuid | NOT NULL |  |  | f0000000-0000-0000-0000-000000000007 |
| 13 | `reason` | text | NOT NULL |  |  | Plan closes |

- **Primary key:** `PRIMARY KEY (tenant_id, closure_id)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** `btree (tenant_id, plan_id, fee_type, recorded_at)`
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_close`, `platform.tg_bt_closure_stamp`, `platform.tg_immutable`

### `product.load_run`

| Attribute | Value |
| --- | --- |
| Purpose | Load runs of the `product` schema: provider, file, adapter version and checksum for every loaded row (M9, DA-001 §3.3) *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-002 |
| Time model | MU *(no insert-only, state or version trigger (rule T10))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `business_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | RAW_INBOUND — period **[VAL — REG-001]** *(provenance or raw inbound / outbound file (rule R4))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `load_run_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `inbound_file_id` | uuid | null |  |  | NULL |
| 4 | `message_session_ref` | text | null |  |  | NULL |
| 5 | `adapter_name` | text | NOT NULL |  |  | EXAMPLE |
| 6 | `adapter_version` | text | NOT NULL |  |  | EXAMPLE |
| 7 | `canonical_family` | text | NOT NULL |  |  | EXAMPLE |
| 8 | `business_date` | date | NOT NULL |  |  | 2026-11-30 |
| 9 | `started_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-11-30T10:00:00+00:00 |
| 10 | `finished_at` | timestamp with time zone | null |  |  | NULL |
| 11 | `rows_loaded` | integer | null |  |  | NULL |
| 12 | `rows_quarantined` | integer | null |  |  | NULL |
| 13 | `status` | text | NOT NULL | `'RUNNING'::text` |  | EXAMPLE |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, load_run_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_load_run_guard`

### `product.nfo`

| Attribute | Value |
| --- | --- |
| Purpose | New fund offer record and the collections mirror *(source: DA-001 §4.5)* |
| First created in | DDL-002 |
| Time model | SM *(state-machine trigger (rule T7))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `open_date`, `close_date`, `allotment_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | PRODUCT_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `nfo_id` | uuid | NOT NULL | `gen_random_uuid()` |  | b1000000-0000-0000-0000-000000000001 |
| 3 | `scheme_id` | uuid | NOT NULL |  |  | 30000000-0000-0000-0000-000000000001 |
| 4 | `open_date` | date | NOT NULL |  |  | 2026-12-10 |
| 5 | `close_date` | date | NOT NULL |  |  | 2026-12-24 |
| 6 | `allotment_date` | date | null |  |  | 2026-12-28 |
| 7 | `minimum_subscription_amount` | numeric(24,4) | null |  |  | NULL |
| 8 | `collected_amount` | numeric(24,4) | null |  |  | NULL |
| 9 | `collected_as_of` | timestamp with time zone | null |  |  | NULL |
| 10 | `state` | text | NOT NULL | `'PLANNED'::text` |  | ALLOTTED |
| 11 | `approval_request_id` | uuid | null |  |  | f0000000-0000-0000-0000-0000000000f6 |
| 12 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.425518+05:30 |
| 13 | `created_by` | uuid | null | `platform.current_user_id()` |  | 10000000-0000-0000-0000-000000000002 |
| 14 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.429513+05:30 |
| 15 | `row_version` | integer | NOT NULL | `1` |  | 4 |

- **Primary key:** `PRIMARY KEY (tenant_id, nfo_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, scheme_id) REFERENCES product.scheme(tenant_id, scheme_id)`
- **Unique and exclusion constraints:** `UNIQUE (tenant_id, scheme_id)`
- **Other indexes:** none
- **Check constraints:** 7 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bump_version`, `platform.tg_state_history`, `platform.tg_state_machine`

### `product.nfo_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `product.nfo` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-002 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | PRODUCT_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `nfo_id` | uuid | NOT NULL |  |  | b1000000-0000-0000-0000-000000000001 |
| 3 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.428831+05:30 |
| 4 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 5 | `to_state` | text | NOT NULL |  |  | PLANNED |
| 6 | `cause` | text | NOT NULL |  |  | CREATE |
| 7 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000002 |

- **Primary key:** `PRIMARY KEY (tenant_id, nfo_id, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, nfo_id) REFERENCES product.nfo(tenant_id, nfo_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `product.nfo_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of product.nfo.state (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-002 |
| Time model | M3 *(transition table (rule T2))* |
| Tenant ownership | no tenant column — product-level list (DA-001 M3) |
| Effective date | none (system timestamps only) |
| Data classification | INTERNAL *(product-level list or record of this cell, no tenant data (rule C4))* |
| Retention class | PRODUCT_DEFINITION — period **[VAL — REG-001]** *(product-level list shipped with a release (rule R2))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 2 | `to_state` | text | NOT NULL |  |  | PLANNED |
| 3 | `cause` | text | NOT NULL |  |  | CREATE |

- **Primary key:** `PRIMARY KEY (from_state, to_state, cause)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** none

### `product.plan`

| Attribute | Value |
| --- | --- |
| Purpose | Plans and options (regular / direct, growth / IDCW) with NAV decimals *(source: DA-001 §4.5)* |
| First created in | DDL-000 |
| Time model | MU *(no insert-only, state or version trigger (rule T10))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | PRODUCT_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `plan_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 31000000-0000-0000-0000-000000000001 |
| 3 | `scheme_id` | uuid | NOT NULL |  |  | 30000000-0000-0000-0000-000000000001 |
| 4 | `plan_type` | text | NOT NULL |  |  | DIRECT |
| 5 | `option_type` | text | NOT NULL |  |  | GROWTH |
| 6 | `isin` | character(12) | NOT NULL |  |  | INF000A01011 |
| 7 | `nav_decimals` | smallint | NOT NULL | `4` |  | 4 |
| 8 | `unit_decimals` | smallint | NOT NULL | `3` |  | 3 |
| 9 | `face_value` | numeric(12,4) | NOT NULL | `10` |  | 10.0000 |

- **Primary key:** `PRIMARY KEY (tenant_id, plan_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, scheme_id) REFERENCES product.scheme(tenant_id, scheme_id)`
- **Unique and exclusion constraints:** `UNIQUE (tenant_id, isin)`; `UNIQUE (tenant_id, scheme_id, plan_type, option_type)`
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** none

### `product.scheme`

| Attribute | Value |
| --- | --- |
| Purpose | Scheme master and lifecycle state *(source: DA-001 §4.5)* |
| First created in | DDL-000 |
| Time model | SM *(state-machine trigger (rule T7))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | PRODUCT_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `scheme_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 30000000-0000-0000-0000-000000000001 |
| 3 | `scheme_code` | text | NOT NULL |  |  | ALPHA_LC |
| 4 | `amfi_scheme_code` | text | null |  |  | NULL |
| 5 | `legal_name` | text | NOT NULL |  |  | Alpha Large Cap Fund |
| 6 | `structure` | text | NOT NULL |  |  | OPEN_ENDED |
| 7 | `lifecycle_state` | text | NOT NULL | `'DRAFT'::text` |  | DRAFT |
| 8 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:04.221197+05:30 |
| 9 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:04.221197+05:30 |
| 10 | `row_version` | integer | NOT NULL | `1` |  | 1 |
| 11 | `created_by` | uuid | null | `platform.current_user_id()` |  | NULL |

- **Primary key:** `PRIMARY KEY (tenant_id, scheme_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** `UNIQUE (tenant_id, scheme_code)`
- **Other indexes:** none
- **Check constraints:** 2 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bump_version`, `platform.tg_state_history`, `platform.tg_state_machine`, `product.tg_scheme_merger_back`

### `product.scheme_change_request`

| Attribute | Value |
| --- | --- |
| Purpose | Change request with fundamental-attribute flags and approvals *(source: DA-001 §4.5)* |
| First created in | DDL-002 |
| Time model | SM *(state-machine trigger (rule T7))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `effective_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | PRODUCT_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `change_request_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `scheme_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 4 | `proposed_version_no` | integer | null |  |  | NULL |
| 5 | `is_fundamental` | boolean | NOT NULL |  |  | false |
| 6 | `changed_fields` | text[] | NOT NULL |  |  | {} |
| 7 | `effective_date` | date | NOT NULL |  |  | 2026-11-30 |
| 8 | `reason` | text | NOT NULL |  |  | EXAMPLE |
| 9 | `state` | text | NOT NULL | `'DRAFT'::text` |  | EXAMPLE |
| 10 | `approval_request_id` | uuid | null |  |  | NULL |
| 11 | `requested_by` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 12 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-11-30T10:00:00+00:00 |
| 13 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-11-30T10:00:00+00:00 |
| 14 | `row_version` | integer | NOT NULL | `1` |  | 1 |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, change_request_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, scheme_id) REFERENCES product.scheme(tenant_id, scheme_id)`; `FOREIGN KEY (tenant_id, scheme_id, proposed_version_no) REFERENCES product.scheme_version(tenant_id, scheme_id, version_no)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bump_version`, `platform.tg_set_actor`, `platform.tg_state_history`, `platform.tg_state_machine`

### `product.scheme_change_request_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `product.scheme_change_request` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-002 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | PRODUCT_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `change_request_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |
| 4 | `from_state` | text | NOT NULL |  |  | EXAMPLE |
| 5 | `to_state` | text | NOT NULL |  |  | EXAMPLE |
| 6 | `cause` | text | NOT NULL |  |  | EXAMPLE |
| 7 | `changed_by` | uuid | null |  |  | NULL |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, change_request_id, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, change_request_id) REFERENCES product.scheme_change_request(tenant_id, change_request_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `product.scheme_change_request_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of product.scheme_change_request.state (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-002 |
| Time model | M3 *(transition table (rule T2))* |
| Tenant ownership | no tenant column — product-level list (DA-001 M3) |
| Effective date | none (system timestamps only) |
| Data classification | INTERNAL *(product-level list or record of this cell, no tenant data (rule C4))* |
| Retention class | PRODUCT_DEFINITION — period **[VAL — REG-001]** *(product-level list shipped with a release (rule R2))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 2 | `to_state` | text | NOT NULL |  |  | DRAFT |
| 3 | `cause` | text | NOT NULL |  |  | CREATE |

- **Primary key:** `PRIMARY KEY (from_state, to_state, cause)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** none

### `product.scheme_document_link`

| Attribute | Value |
| --- | --- |
| Purpose | Which `documents.document` version is the scheme's SID, KIM or SAI from when (content stays in Documents, BA-001 §4) *(source: DA-001 §4.5)* |
| First created in | DDL-002 |
| Time model | BT *(bi-temporal triggers (rule T5))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `valid_period` (business validity); `recorded_at` / `superseded_at` (system time) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | PRODUCT_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `scheme_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `document_type` | text | NOT NULL |  |  | EXAMPLE |
| 4 | `valid_period` | daterange | NOT NULL |  |  | [2026-04-01,) |
| 5 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |
| 6 | `superseded_at` | timestamp with time zone | null |  |  | NULL |
| 7 | `document_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 8 | `document_version_no` | integer | NOT NULL |  |  | 1 |
| 9 | `approval_request_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, scheme_id, document_type, valid_period, recorded_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, scheme_id) REFERENCES product.scheme(tenant_id, scheme_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING gist (tenant_id WITH =, scheme_id WITH =, document_type WITH =, valid_period WITH &&) WHERE ((superseded_at IS NULL)) DEFERRABLE INITIALLY DEFERRED`
- **Other indexes:** none
- **Check constraints:** 3 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_guard`, `platform.tg_bt_stamp`, `platform.tg_bt_supersede`

### `product.scheme_document_link_closure`

| Attribute | Value |
| --- | --- |
| Purpose | Ends (END) or retracts (RETRACT) versions of product.scheme_document_link, with who, when, why and under which request (DA-001 §11, BT-3, BT-4, D-76). Insert-only. *(source: table comment in the DDL)* |
| First created in | DDL-002 |
| Time model | IO *(BT closure rows, D-76 (rule T4))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `end_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | PRODUCT_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `scheme_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `document_type` | text | NOT NULL |  |  | EXAMPLE |
| 4 | `closure_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 00000000-0000-4000-8000-000000000001 |
| 5 | `closure_kind` | text | NOT NULL |  |  | EXAMPLE |
| 6 | `end_date` | date | null |  |  | NULL |
| 7 | `target_valid_period` | daterange | null |  |  | NULL |
| 8 | `target_recorded_at` | timestamp with time zone | null |  |  | NULL |
| 9 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |
| 10 | `closing_xact` | xid8 | NOT NULL | `pg_current_xact_id()` |  | … |
| 11 | `closed_by` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 12 | `request_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 13 | `reason` | text | NOT NULL |  |  | EXAMPLE |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, closure_id)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** `btree (tenant_id, scheme_id, document_type, recorded_at)`
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_close`, `platform.tg_bt_closure_stamp`, `platform.tg_immutable`

### `product.scheme_event`

| Attribute | Value |
| --- | --- |
| Purpose | Lifecycle events: suspension, merger, winding-up, maturity, with effective dates *(source: DA-001 §4.5)* |
| First created in | DDL-002 |
| Time model | IO *(insert-only, log-shaped (rule T8); IO / LOG split as DA-001)* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `effective_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | PRODUCT_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `scheme_event_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `scheme_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 4 | `plan_id` | uuid | null |  |  | NULL |
| 5 | `event_type` | text | NOT NULL |  |  | EXAMPLE |
| 6 | `effective_date` | date | NOT NULL |  |  | 2026-11-30 |
| 7 | `target_scheme_id` | uuid | null |  |  | NULL |
| 8 | `reason` | text | NOT NULL |  |  | EXAMPLE |
| 9 | `approval_request_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 10 | `corrects_event_id` | uuid | null |  |  | NULL |
| 11 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |
| 12 | `recorded_by` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, scheme_event_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, corrects_event_id) REFERENCES product.scheme_event(tenant_id, scheme_event_id)`; `FOREIGN KEY (tenant_id, plan_id) REFERENCES product.plan(tenant_id, plan_id)`; `FOREIGN KEY (tenant_id, scheme_id) REFERENCES product.scheme(tenant_id, scheme_id)`; `FOREIGN KEY (tenant_id, target_scheme_id) REFERENCES product.scheme(tenant_id, scheme_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`, `platform.tg_set_actor`

### `product.scheme_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `product.scheme` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-002 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | PRODUCT_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `scheme_id` | uuid | NOT NULL |  |  | 30000000-0000-0000-0000-000000000001 |
| 3 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:04.228256+05:30 |
| 4 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 5 | `to_state` | text | NOT NULL |  |  | DRAFT |
| 6 | `cause` | text | NOT NULL |  |  | CREATE |
| 7 | `changed_by` | uuid | null |  |  | NULL |

- **Primary key:** `PRIMARY KEY (tenant_id, scheme_id, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, scheme_id) REFERENCES product.scheme(tenant_id, scheme_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `product.scheme_mandate`

| Attribute | Value |
| --- | --- |
| Purpose | Asset-allocation ranges and permitted instruments per scheme version *(source: DA-001 §4.5)* |
| First created in | DDL-002 |
| Time model | VR *(rows of a parent record, changeable only while the parent is in its open state (rule T9))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | PRODUCT_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `scheme_id` | uuid | NOT NULL |  |  | 30000000-0000-0000-0000-000000000001 |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `line_no` | integer | NOT NULL |  |  | 1 |
| 5 | `line_kind` | text | NOT NULL |  |  | ASSET_ALLOCATION |
| 6 | `asset_class` | text | NOT NULL |  |  | LARGE_CAP_EQUITY |
| 7 | `min_pct` | numeric(9,6) | null |  |  | 80.000000 |
| 8 | `max_pct` | numeric(9,6) | null |  |  | 100.000000 |
| 9 | `note` | text | null |  |  | NULL |

- **Primary key:** `PRIMARY KEY (tenant_id, scheme_id, version_no, line_no)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, scheme_id, version_no) REFERENCES product.scheme_version(tenant_id, scheme_id, version_no)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 6 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_parent_state_guard`

### `product.scheme_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of product.scheme.lifecycle_state (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-002 |
| Time model | M3 *(transition table (rule T2))* |
| Tenant ownership | no tenant column — product-level list (DA-001 M3) |
| Effective date | none (system timestamps only) |
| Data classification | INTERNAL *(product-level list or record of this cell, no tenant data (rule C4))* |
| Retention class | PRODUCT_DEFINITION — period **[VAL — REG-001]** *(product-level list shipped with a release (rule R2))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 2 | `to_state` | text | NOT NULL |  |  | DRAFT |
| 3 | `cause` | text | NOT NULL |  |  | CREATE |

- **Primary key:** `PRIMARY KEY (from_state, to_state, cause)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** none

### `product.scheme_version`

| Attribute | Value |
| --- | --- |
| Purpose | Versioned scheme attributes (category, benchmark, fund managers, fundamental attributes) *(source: DA-001 §4.5)* |
| First created in | DDL-000 |
| Time model | VR *(frozen-version trigger; its status is a state machine (rule T6))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `valid_period` (business validity) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | PRODUCT_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `scheme_id` | uuid | NOT NULL |  |  | 30000000-0000-0000-0000-000000000001 |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `valid_period` | daterange | NOT NULL |  |  | [2026-12-01,) |
| 5 | `primary_benchmark_id` | uuid | NOT NULL |  |  | 20000000-0000-0000-0000-000000000001 |
| 6 | `custodian_name` | text | NOT NULL |  |  | Custodian A |
| 7 | `rta_name` | text | NOT NULL |  |  | CAMS |
| 8 | `is_fundamental_change` | boolean | NOT NULL | `false` |  | false |
| 9 | `status` | text | NOT NULL | `'DRAFT'::text` |  | APPROVED |
| 10 | `approval_request_id` | uuid | null |  |  | f0000000-0000-0000-0000-000000000004 |
| 11 | `maker_user_id` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000002 |
| 12 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:04.880565+05:30 |
| 13 | `category_code` | text | NOT NULL |  |  | LARGE_CAP |
| 14 | `category_version_no` | integer | NOT NULL |  |  | 1 |

- **Primary key:** `PRIMARY KEY (tenant_id, scheme_id, version_no)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, category_code, category_version_no) REFERENCES product.category(tenant_id, category_code, version_no)`; `FOREIGN KEY (tenant_id, primary_benchmark_id) REFERENCES master.benchmark(tenant_id, benchmark_id)`; `FOREIGN KEY (tenant_id, scheme_id) REFERENCES product.scheme(tenant_id, scheme_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING gist (tenant_id WITH =, scheme_id WITH =, valid_period WITH &&) WHERE ((status = 'APPROVED'::text))`
- **Other indexes:** none
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_set_actor`, `platform.tg_state_history`, `platform.tg_state_machine`, `platform.tg_vr_frozen`, `product.tg_scheme_version_category`

### `product.scheme_version_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `product.scheme_version` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-002 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | PRODUCT_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `scheme_id` | uuid | NOT NULL |  |  | 30000000-0000-0000-0000-000000000001 |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:04.884069+05:30 |
| 5 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 6 | `to_state` | text | NOT NULL |  |  | DRAFT |
| 7 | `cause` | text | NOT NULL |  |  | CREATE |
| 8 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000002 |

- **Primary key:** `PRIMARY KEY (tenant_id, scheme_id, version_no, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, scheme_id, version_no) REFERENCES product.scheme_version(tenant_id, scheme_id, version_no)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `product.scheme_version_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of product.scheme_version.status (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-002 |
| Time model | M3 *(transition table (rule T2))* |
| Tenant ownership | no tenant column — product-level list (DA-001 M3) |
| Effective date | none (system timestamps only) |
| Data classification | INTERNAL *(product-level list or record of this cell, no tenant data (rule C4))* |
| Retention class | PRODUCT_DEFINITION — period **[VAL — REG-001]** *(product-level list shipped with a release (rule R2))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 2 | `to_state` | text | NOT NULL |  |  | DRAFT |
| 3 | `cause` | text | NOT NULL |  |  | CREATE |

- **Primary key:** `PRIMARY KEY (from_state, to_state, cause)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** none

## investment

### `investment.coverage`

| Attribute | Value |
| --- | --- |
| Purpose | Which analyst covers which issuer or security *(source: DA-001 §4.6)* |
| First created in | DDL-002 |
| Time model | BT *(bi-temporal triggers (rule T5))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `valid_period` (business validity); `recorded_at` / `superseded_at` (system time) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `analyst_user_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `issuer_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 4 | `valid_period` | daterange | NOT NULL |  |  | [2026-04-01,) |
| 5 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |
| 6 | `superseded_at` | timestamp with time zone | null |  |  | NULL |
| 7 | `coverage_role` | text | NOT NULL |  |  | EXAMPLE |
| 8 | `approval_request_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, analyst_user_id, issuer_id, valid_period, recorded_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, issuer_id) REFERENCES master.issuer(tenant_id, issuer_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING gist (tenant_id WITH =, analyst_user_id WITH =, issuer_id WITH =, valid_period WITH &&) WHERE ((superseded_at IS NULL)) DEFERRABLE INITIALLY DEFERRED`
- **Other indexes:** none
- **Check constraints:** 2 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_guard`, `platform.tg_bt_stamp`, `platform.tg_bt_supersede`

### `investment.coverage_closure`

| Attribute | Value |
| --- | --- |
| Purpose | Ends (END) or retracts (RETRACT) versions of investment.coverage, with who, when, why and under which request (DA-001 §11, BT-3, BT-4, D-76). Insert-only. *(source: table comment in the DDL)* |
| First created in | DDL-002 |
| Time model | IO *(BT closure rows, D-76 (rule T4))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `end_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `analyst_user_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `issuer_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 4 | `closure_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 00000000-0000-4000-8000-000000000001 |
| 5 | `closure_kind` | text | NOT NULL |  |  | EXAMPLE |
| 6 | `end_date` | date | null |  |  | NULL |
| 7 | `target_valid_period` | daterange | null |  |  | NULL |
| 8 | `target_recorded_at` | timestamp with time zone | null |  |  | NULL |
| 9 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |
| 10 | `closing_xact` | xid8 | NOT NULL | `pg_current_xact_id()` |  | … |
| 11 | `closed_by` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 12 | `request_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 13 | `reason` | text | NOT NULL |  |  | EXAMPLE |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, closure_id)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** `btree (tenant_id, analyst_user_id, issuer_id, recorded_at)`
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_close`, `platform.tg_bt_closure_stamp`, `platform.tg_immutable`

### `investment.credit_approval`

| Attribute | Value |
| --- | --- |
| Purpose | Approved credit limit per issuer with review date *(source: DA-001 §4.6)* |
| First created in | DDL-002 |
| Time model | VR *(frozen-version trigger; its status is a state machine (rule T6))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `valid_period` (business validity); business date: `review_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `issuer_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `limit_amount` | numeric(24,4) | NOT NULL |  |  | 1.0000 |
| 5 | `currency_code` | character(3) | NOT NULL | `'INR'::bpchar` |  | … |
| 6 | `review_date` | date | NOT NULL |  |  | 2026-11-30 |
| 7 | `valid_period` | daterange | NOT NULL |  |  | [2026-04-01,) |
| 8 | `status` | text | NOT NULL | `'DRAFT'::text` |  | EXAMPLE |
| 9 | `maker_user_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 10 | `approval_request_id` | uuid | null |  |  | NULL |
| 11 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-11-30T10:00:00+00:00 |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, issuer_id, version_no)`
- **Foreign keys:** `FOREIGN KEY (currency_code) REFERENCES master.currency(currency_code)`; `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`; `FOREIGN KEY (tenant_id, issuer_id) REFERENCES master.issuer(tenant_id, issuer_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING gist (tenant_id WITH =, issuer_id WITH =, valid_period WITH &&) WHERE ((status = 'APPROVED'::text))`
- **Other indexes:** none
- **Check constraints:** 6 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_set_actor`, `platform.tg_state_history`, `platform.tg_state_machine`, `platform.tg_vr_frozen`

### `investment.credit_approval_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `investment.credit_approval` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-002 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `issuer_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |
| 5 | `from_state` | text | NOT NULL |  |  | EXAMPLE |
| 6 | `to_state` | text | NOT NULL |  |  | EXAMPLE |
| 7 | `cause` | text | NOT NULL |  |  | EXAMPLE |
| 8 | `changed_by` | uuid | null |  |  | NULL |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, issuer_id, version_no, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, issuer_id, version_no) REFERENCES investment.credit_approval(tenant_id, issuer_id, version_no)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `investment.credit_approval_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of investment.credit_approval.status (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-002 |
| Time model | M3 *(transition table (rule T2))* |
| Tenant ownership | no tenant column — product-level list (DA-001 M3) |
| Effective date | none (system timestamps only) |
| Data classification | INTERNAL *(product-level list or record of this cell, no tenant data (rule C4))* |
| Retention class | PRODUCT_DEFINITION — period **[VAL — REG-001]** *(product-level list shipped with a release (rule R2))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 2 | `to_state` | text | NOT NULL |  |  | DRAFT |
| 3 | `cause` | text | NOT NULL |  |  | CREATE |

- **Primary key:** `PRIMARY KEY (from_state, to_state, cause)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** none

### `investment.decision_record`

| Attribute | Value |
| --- | --- |
| Purpose | An investment decision that justifies orders *(source: DA-001 §4.6)* |
| First created in | DDL-000 |
| Time model | IO *(insert-only trigger (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `decision_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 60000000-0000-0000-0000-000000000001 |
| 3 | `scheme_id` | uuid | NOT NULL |  |  | 30000000-0000-0000-0000-000000000001 |
| 4 | `author_user_id` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000001 |
| 5 | `rationale` | text | NOT NULL |  |  | Add on valuation comfort after Q2 results; within limits. |
| 6 | `decided_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:04.258635+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, decision_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, scheme_id) REFERENCES product.scheme(tenant_id, scheme_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 1 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`

### `investment.house_view`

| Attribute | Value |
| --- | --- |
| Purpose | House view and per-scheme strategy versions *(source: DA-001 §4.6)* |
| First created in | DDL-002 |
| Time model | VR *(frozen-version trigger; its status is a state machine (rule T6))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `valid_period` (business validity) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `view_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `title` | text | NOT NULL |  |  | EXAMPLE |
| 5 | `asset_class` | text | NOT NULL |  |  | EXAMPLE |
| 6 | `stance` | text | NOT NULL |  |  | EXAMPLE |
| 7 | `document_id` | uuid | null |  |  | NULL |
| 8 | `valid_period` | daterange | NOT NULL |  |  | [2026-04-01,) |
| 9 | `status` | text | NOT NULL | `'DRAFT'::text` |  | EXAMPLE |
| 10 | `maker_user_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 11 | `approval_request_id` | uuid | null |  |  | NULL |
| 12 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-11-30T10:00:00+00:00 |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, view_id, version_no)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING gist (tenant_id WITH =, view_id WITH =, valid_period WITH &&) WHERE ((status = 'APPROVED'::text))`
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_set_actor`, `platform.tg_state_history`, `platform.tg_state_machine`, `platform.tg_vr_frozen`

### `investment.house_view_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `investment.house_view` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-002 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `view_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |
| 5 | `from_state` | text | NOT NULL |  |  | EXAMPLE |
| 6 | `to_state` | text | NOT NULL |  |  | EXAMPLE |
| 7 | `cause` | text | NOT NULL |  |  | EXAMPLE |
| 8 | `changed_by` | uuid | null |  |  | NULL |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, view_id, version_no, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, view_id, version_no) REFERENCES investment.house_view(tenant_id, view_id, version_no)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `investment.house_view_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of investment.house_view.status (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-002 |
| Time model | M3 *(transition table (rule T2))* |
| Tenant ownership | no tenant column — product-level list (DA-001 M3) |
| Effective date | none (system timestamps only) |
| Data classification | INTERNAL *(product-level list or record of this cell, no tenant data (rule C4))* |
| Retention class | PRODUCT_DEFINITION — period **[VAL — REG-001]** *(product-level list shipped with a release (rule R2))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 2 | `to_state` | text | NOT NULL |  |  | DRAFT |
| 3 | `cause` | text | NOT NULL |  |  | CREATE |

- **Primary key:** `PRIMARY KEY (from_state, to_state, cause)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** none

### `investment.ic_agenda_item`

| Attribute | Value |
| --- | --- |
| Purpose | Items on an IC agenda *(source: DA-001 §4.6)* |
| First created in | DDL-002 |
| Time model | MU *(rows of a parent record, changeable only while the parent is in its open state (rule T9))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `meeting_id` | uuid | NOT NULL |  |  | 47000000-0000-0000-0000-000000000001 |
| 3 | `item_no` | integer | NOT NULL |  |  | 1 |
| 4 | `subject` | text | NOT NULL |  |  | Alpha Corp credit limit |
| 5 | `linked_object_type` | text | null |  |  | NULL |
| 6 | `linked_object_id` | uuid | null |  |  | NULL |
| 7 | `outcome` | text | null |  |  | NULL |
| 8 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:04.908679+05:30 |
| 9 | `created_by` | uuid | null | `platform.current_user_id()` |  | 10000000-0000-0000-0000-000000000002 |
| 10 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:04.908679+05:30 |
| 11 | `row_version` | integer | NOT NULL | `1` |  | 1 |

- **Primary key:** `PRIMARY KEY (tenant_id, meeting_id, item_no)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, meeting_id) REFERENCES investment.ic_meeting(tenant_id, meeting_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 3 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bump_version`, `platform.tg_parent_state_guard`

### `investment.ic_meeting`

| Attribute | Value |
| --- | --- |
| Purpose | Investment committee meeting with agenda items and minutes link *(source: DA-001 §4.6)* |
| First created in | DDL-002 |
| Time model | SM *(state-machine trigger (rule T7))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `meeting_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `meeting_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 47000000-0000-0000-0000-000000000001 |
| 3 | `committee_code` | text | NOT NULL |  |  | IC |
| 4 | `meeting_date` | date | NOT NULL |  |  | 2026-11-25 |
| 5 | `chair_user_id` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000004 |
| 6 | `minutes_document_id` | uuid | null |  |  | NULL |
| 7 | `state` | text | NOT NULL | `'SCHEDULED'::text` |  | CONCLUDED |
| 8 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:04.908679+05:30 |
| 9 | `created_by` | uuid | null | `platform.current_user_id()` |  | 10000000-0000-0000-0000-000000000002 |
| 10 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:04.911362+05:30 |
| 11 | `row_version` | integer | NOT NULL | `1` |  | 3 |

- **Primary key:** `PRIMARY KEY (tenant_id, meeting_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 1 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bump_version`, `platform.tg_state_history`, `platform.tg_state_machine`

### `investment.ic_meeting_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `investment.ic_meeting` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-002 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `meeting_id` | uuid | NOT NULL |  |  | 47000000-0000-0000-0000-000000000001 |
| 3 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:04.909799+05:30 |
| 4 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 5 | `to_state` | text | NOT NULL |  |  | SCHEDULED |
| 6 | `cause` | text | NOT NULL |  |  | CREATE |
| 7 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000002 |

- **Primary key:** `PRIMARY KEY (tenant_id, meeting_id, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, meeting_id) REFERENCES investment.ic_meeting(tenant_id, meeting_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `investment.ic_meeting_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of investment.ic_meeting.state (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-002 |
| Time model | M3 *(transition table (rule T2))* |
| Tenant ownership | no tenant column — product-level list (DA-001 M3) |
| Effective date | none (system timestamps only) |
| Data classification | INTERNAL *(product-level list or record of this cell, no tenant data (rule C4))* |
| Retention class | PRODUCT_DEFINITION — period **[VAL — REG-001]** *(product-level list shipped with a release (rule R2))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 2 | `to_state` | text | NOT NULL |  |  | SCHEDULED |
| 3 | `cause` | text | NOT NULL |  |  | CREATE |

- **Primary key:** `PRIMARY KEY (from_state, to_state, cause)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** none

### `investment.ic_vote`

| Attribute | Value |
| --- | --- |
| Purpose | Each member's vote and conflict declaration *(source: DA-001 §4.6)* |
| First created in | DDL-002 |
| Time model | IO *(insert-only trigger (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `meeting_id` | uuid | NOT NULL |  |  | 47000000-0000-0000-0000-000000000001 |
| 3 | `item_no` | integer | NOT NULL |  |  | 1 |
| 4 | `member_user_id` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000002 |
| 5 | `vote` | text | NOT NULL |  |  | FOR |
| 6 | `conflict_declared` | boolean | NOT NULL |  |  | false |
| 7 | `conflict_note` | text | null |  |  | NULL |
| 8 | `voted_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:04.913315+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, meeting_id, item_no, member_user_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, meeting_id, item_no) REFERENCES investment.ic_agenda_item(tenant_id, meeting_id, item_no)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 2 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`, `platform.tg_parent_state_guard`, `platform.tg_set_actor`

### `investment.internal_limit_request`

| Attribute | Value |
| --- | --- |
| Purpose | Request to set a house limit, passed to Compliance as a rule change (WF-034) *(source: DA-001 §4.6)* |
| First created in | DDL-002 |
| Time model | SM *(state-machine trigger (rule T7))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `request_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `scheme_id` | uuid | null |  |  | NULL |
| 4 | `limit_description` | text | NOT NULL |  |  | EXAMPLE |
| 5 | `proposed_rule` | jsonb | NOT NULL |  |  | {} |
| 6 | `rationale` | text | NOT NULL |  |  | EXAMPLE |
| 7 | `compliance_rule_id` | uuid | null |  |  | NULL |
| 8 | `state` | text | NOT NULL | `'DRAFT'::text` |  | EXAMPLE |
| 9 | `requested_by` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 10 | `approval_request_id` | uuid | null |  |  | NULL |
| 11 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-11-30T10:00:00+00:00 |
| 12 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-11-30T10:00:00+00:00 |
| 13 | `row_version` | integer | NOT NULL | `1` |  | 1 |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, request_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`; `FOREIGN KEY (tenant_id, scheme_id) REFERENCES product.scheme(tenant_id, scheme_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bump_version`, `platform.tg_set_actor`, `platform.tg_state_history`, `platform.tg_state_machine`

### `investment.internal_limit_request_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `investment.internal_limit_request` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-002 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `request_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |
| 4 | `from_state` | text | NOT NULL |  |  | EXAMPLE |
| 5 | `to_state` | text | NOT NULL |  |  | EXAMPLE |
| 6 | `cause` | text | NOT NULL |  |  | EXAMPLE |
| 7 | `changed_by` | uuid | null |  |  | NULL |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, request_id, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, request_id) REFERENCES investment.internal_limit_request(tenant_id, request_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `investment.internal_limit_request_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of investment.internal_limit_request.state (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-002 |
| Time model | M3 *(transition table (rule T2))* |
| Tenant ownership | no tenant column — product-level list (DA-001 M3) |
| Effective date | none (system timestamps only) |
| Data classification | INTERNAL *(product-level list or record of this cell, no tenant data (rule C4))* |
| Retention class | PRODUCT_DEFINITION — period **[VAL — REG-001]** *(product-level list shipped with a release (rule R2))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 2 | `to_state` | text | NOT NULL |  |  | DRAFT |
| 3 | `cause` | text | NOT NULL |  |  | CREATE |

- **Primary key:** `PRIMARY KEY (from_state, to_state, cause)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** none

### `investment.investment_policy`

| Attribute | Value |
| --- | --- |
| Purpose | Investment policy versions (WF-031) *(source: DA-001 §4.6)* |
| First created in | DDL-002 |
| Time model | VR *(frozen-version trigger; its status is a state machine (rule T6))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `valid_period` (business validity) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `policy_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `title` | text | NOT NULL |  |  | EXAMPLE |
| 5 | `document_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 6 | `document_version_no` | integer | NOT NULL |  |  | 1 |
| 7 | `valid_period` | daterange | NOT NULL |  |  | [2026-04-01,) |
| 8 | `status` | text | NOT NULL | `'DRAFT'::text` |  | EXAMPLE |
| 9 | `maker_user_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 10 | `approval_request_id` | uuid | null |  |  | NULL |
| 11 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-11-30T10:00:00+00:00 |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, policy_id, version_no)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING gist (tenant_id WITH =, policy_id WITH =, valid_period WITH &&) WHERE ((status = 'APPROVED'::text))`
- **Other indexes:** none
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_set_actor`, `platform.tg_state_history`, `platform.tg_state_machine`, `platform.tg_vr_frozen`

### `investment.investment_policy_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `investment.investment_policy` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-002 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `policy_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |
| 5 | `from_state` | text | NOT NULL |  |  | EXAMPLE |
| 6 | `to_state` | text | NOT NULL |  |  | EXAMPLE |
| 7 | `cause` | text | NOT NULL |  |  | EXAMPLE |
| 8 | `changed_by` | uuid | null |  |  | NULL |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, policy_id, version_no, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, policy_id, version_no) REFERENCES investment.investment_policy(tenant_id, policy_id, version_no)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `investment.investment_policy_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of investment.investment_policy.status (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-002 |
| Time model | M3 *(transition table (rule T2))* |
| Tenant ownership | no tenant column — product-level list (DA-001 M3) |
| Effective date | none (system timestamps only) |
| Data classification | INTERNAL *(product-level list or record of this cell, no tenant data (rule C4))* |
| Retention class | PRODUCT_DEFINITION — period **[VAL — REG-001]** *(product-level list shipped with a release (rule R2))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 2 | `to_state` | text | NOT NULL |  |  | DRAFT |
| 3 | `cause` | text | NOT NULL |  |  | CREATE |

- **Primary key:** `PRIMARY KEY (from_state, to_state, cause)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** none

### `investment.recommendation`

| Attribute | Value |
| --- | --- |
| Purpose | Buy / sell / hold recommendation with versions and thesis *(source: DA-001 §4.6)* |
| First created in | DDL-002 |
| Time model | VR *(frozen-version trigger; its status is a state machine (rule T6))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `valid_period` (business validity) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `recommendation_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `security_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 5 | `call` | text | NOT NULL |  |  | EXAMPLE |
| 6 | `thesis` | text | NOT NULL |  |  | EXAMPLE |
| 7 | `target_price` | numeric(24,8) | null |  |  | 1.00000000 |
| 8 | `note_id` | uuid | null |  |  | NULL |
| 9 | `valid_period` | daterange | NOT NULL |  |  | [2026-04-01,) |
| 10 | `status` | text | NOT NULL | `'DRAFT'::text` |  | EXAMPLE |
| 11 | `maker_user_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 12 | `approval_request_id` | uuid | null |  |  | NULL |
| 13 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-11-30T10:00:00+00:00 |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, recommendation_id, version_no)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`; `FOREIGN KEY (tenant_id, note_id) REFERENCES investment.research_note(tenant_id, note_id)`; `FOREIGN KEY (tenant_id, security_id) REFERENCES master.security(tenant_id, security_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING gist (tenant_id WITH =, recommendation_id WITH =, valid_period WITH &&) WHERE ((status = 'APPROVED'::text))`
- **Other indexes:** none
- **Check constraints:** 7 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_set_actor`, `platform.tg_state_history`, `platform.tg_state_machine`, `platform.tg_vr_frozen`

### `investment.recommendation_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `investment.recommendation` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-002 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `recommendation_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |
| 5 | `from_state` | text | NOT NULL |  |  | EXAMPLE |
| 6 | `to_state` | text | NOT NULL |  |  | EXAMPLE |
| 7 | `cause` | text | NOT NULL |  |  | EXAMPLE |
| 8 | `changed_by` | uuid | null |  |  | NULL |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, recommendation_id, version_no, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, recommendation_id, version_no) REFERENCES investment.recommendation(tenant_id, recommendation_id, version_no)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `investment.recommendation_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of investment.recommendation.status (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-002 |
| Time model | M3 *(transition table (rule T2))* |
| Tenant ownership | no tenant column — product-level list (DA-001 M3) |
| Effective date | none (system timestamps only) |
| Data classification | INTERNAL *(product-level list or record of this cell, no tenant data (rule C4))* |
| Retention class | PRODUCT_DEFINITION — period **[VAL — REG-001]** *(product-level list shipped with a release (rule R2))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 2 | `to_state` | text | NOT NULL |  |  | DRAFT |
| 3 | `cause` | text | NOT NULL |  |  | CREATE |

- **Primary key:** `PRIMARY KEY (from_state, to_state, cause)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** none

### `investment.research_note`

| Attribute | Value |
| --- | --- |
| Purpose | Research notes and their versions (content in Documents) *(source: DA-001 §4.6)* |
| First created in | DDL-002 |
| Time model | IO *(insert-only trigger (rule T8); DA-001 §4.6 says VR — see DBE-001 §7)* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `note_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `issuer_id` | uuid | null |  |  | NULL |
| 4 | `security_id` | uuid | null |  |  | NULL |
| 5 | `author_user_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 6 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-11-30T10:00:00+00:00 |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, note_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`; `FOREIGN KEY (tenant_id, issuer_id) REFERENCES master.issuer(tenant_id, issuer_id)`; `FOREIGN KEY (tenant_id, security_id) REFERENCES master.security(tenant_id, security_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 1 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`, `platform.tg_set_actor`

### `investment.research_note_version`

| Attribute | Value |
| --- | --- |
| Purpose | Research notes and their versions (content in Documents) *(source: DA-001 §4.6)* |
| First created in | DDL-002 |
| Time model | VR *(frozen-version trigger; its status is a state machine (rule T6))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `note_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `title` | text | NOT NULL |  |  | EXAMPLE |
| 5 | `summary` | text | null |  |  | NULL |
| 6 | `document_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 7 | `document_version_no` | integer | NOT NULL |  |  | 1 |
| 8 | `status` | text | NOT NULL | `'DRAFT'::text` |  | EXAMPLE |
| 9 | `maker_user_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 10 | `approval_request_id` | uuid | null |  |  | NULL |
| 11 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-11-30T10:00:00+00:00 |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, note_id, version_no)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, note_id) REFERENCES investment.research_note(tenant_id, note_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_set_actor`, `platform.tg_state_history`, `platform.tg_state_machine`, `platform.tg_vr_frozen`

### `investment.research_note_version_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `investment.research_note_version` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-002 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `note_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |
| 5 | `from_state` | text | NOT NULL |  |  | EXAMPLE |
| 6 | `to_state` | text | NOT NULL |  |  | EXAMPLE |
| 7 | `cause` | text | NOT NULL |  |  | EXAMPLE |
| 8 | `changed_by` | uuid | null |  |  | NULL |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, note_id, version_no, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, note_id, version_no) REFERENCES investment.research_note_version(tenant_id, note_id, version_no)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `investment.research_note_version_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of investment.research_note_version.status (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-002 |
| Time model | M3 *(transition table (rule T2))* |
| Tenant ownership | no tenant column — product-level list (DA-001 M3) |
| Effective date | none (system timestamps only) |
| Data classification | INTERNAL *(product-level list or record of this cell, no tenant data (rule C4))* |
| Retention class | PRODUCT_DEFINITION — period **[VAL — REG-001]** *(product-level list shipped with a release (rule R2))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 2 | `to_state` | text | NOT NULL |  |  | DRAFT |
| 3 | `cause` | text | NOT NULL |  |  | CREATE |

- **Primary key:** `PRIMARY KEY (from_state, to_state, cause)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** none

### `investment.restricted_list_entry`

| Attribute | Value |
| --- | --- |
| Purpose | Securities nobody may trade, with reason *(source: DA-001 §4.6)* |
| First created in | DDL-000 |
| Time model | BT *(anchor of a bi-temporal entity; versions in `investment.restricted_list_entry_version` (DA-001 §3.1))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `entry_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 46000000-0000-0000-0000-000000000001 |
| 3 | `security_id` | uuid | null |  |  | 40000000-0000-0000-0000-000000000002 |
| 4 | `issuer_id` | uuid | null |  |  | NULL |
| 5 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:04.902525+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, entry_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, issuer_id) REFERENCES master.issuer(tenant_id, issuer_id)`; `FOREIGN KEY (tenant_id, security_id) REFERENCES master.security(tenant_id, security_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 1 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`

### `investment.restricted_list_entry_version`

| Attribute | Value |
| --- | --- |
| Purpose | Versions of `investment.restricted_list_entry` (anchor and versions, DA-001 §3.1) *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-002 |
| Time model | BT *(bi-temporal triggers (rule T5))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `valid_period` (business validity); `recorded_at` / `superseded_at` (system time) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `entry_id` | uuid | NOT NULL |  |  | 46000000-0000-0000-0000-000000000001 |
| 3 | `valid_period` | daterange | NOT NULL |  |  | [2026-11-01,) |
| 4 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:04.903413+05:30 |
| 5 | `superseded_at` | timestamp with time zone | null |  |  | NULL |
| 6 | `restriction` | text | NOT NULL |  |  | BLOCK |
| 7 | `reason_code` | text | NOT NULL |  |  | UPSI |
| 8 | `approval_request_id` | uuid | NOT NULL |  |  | f0000000-0000-0000-0000-000000000009 |

- **Primary key:** `PRIMARY KEY (tenant_id, entry_id, valid_period, recorded_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, entry_id) REFERENCES investment.restricted_list_entry(tenant_id, entry_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING gist (tenant_id WITH =, entry_id WITH =, valid_period WITH &&) WHERE ((superseded_at IS NULL)) DEFERRABLE INITIALLY DEFERRED`
- **Other indexes:** none
- **Check constraints:** 2 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_guard`, `platform.tg_bt_stamp`, `platform.tg_bt_supersede`

### `investment.restricted_list_entry_version_closure`

| Attribute | Value |
| --- | --- |
| Purpose | Ends (END) or retracts (RETRACT) versions of investment.restricted_list_entry_version, with who, when, why and under which request (DA-001 §11, BT-3, BT-4, D-76). Insert-only. *(source: table comment in the DDL)* |
| First created in | DDL-002 |
| Time model | IO *(BT closure rows, D-76 (rule T4))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `end_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `entry_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `closure_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 00000000-0000-4000-8000-000000000001 |
| 4 | `closure_kind` | text | NOT NULL |  |  | EXAMPLE |
| 5 | `end_date` | date | null |  |  | NULL |
| 6 | `target_valid_period` | daterange | null |  |  | NULL |
| 7 | `target_recorded_at` | timestamp with time zone | null |  |  | NULL |
| 8 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |
| 9 | `closing_xact` | xid8 | NOT NULL | `pg_current_xact_id()` |  | … |
| 10 | `closed_by` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 11 | `request_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 12 | `reason` | text | NOT NULL |  |  | EXAMPLE |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, closure_id)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** `btree (tenant_id, entry_id, recorded_at)`
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_close`, `platform.tg_bt_closure_stamp`, `platform.tg_immutable`

### `investment.scheme_strategy`

| Attribute | Value |
| --- | --- |
| Purpose | House view and per-scheme strategy versions *(source: DA-001 §4.6)* |
| First created in | DDL-002 |
| Time model | VR *(frozen-version trigger; its status is a state machine (rule T6))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `valid_period` (business validity) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `scheme_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `strategy_text` | text | NOT NULL |  |  | EXAMPLE |
| 5 | `document_id` | uuid | null |  |  | NULL |
| 6 | `valid_period` | daterange | NOT NULL |  |  | [2026-04-01,) |
| 7 | `status` | text | NOT NULL | `'DRAFT'::text` |  | EXAMPLE |
| 8 | `maker_user_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 9 | `approval_request_id` | uuid | null |  |  | NULL |
| 10 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-11-30T10:00:00+00:00 |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, scheme_id, version_no)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, scheme_id) REFERENCES product.scheme(tenant_id, scheme_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING gist (tenant_id WITH =, scheme_id WITH =, valid_period WITH &&) WHERE ((status = 'APPROVED'::text))`
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_set_actor`, `platform.tg_state_history`, `platform.tg_state_machine`, `platform.tg_vr_frozen`

### `investment.scheme_strategy_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `investment.scheme_strategy` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-002 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `scheme_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |
| 5 | `from_state` | text | NOT NULL |  |  | EXAMPLE |
| 6 | `to_state` | text | NOT NULL |  |  | EXAMPLE |
| 7 | `cause` | text | NOT NULL |  |  | EXAMPLE |
| 8 | `changed_by` | uuid | null |  |  | NULL |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, scheme_id, version_no, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, scheme_id, version_no) REFERENCES investment.scheme_strategy(tenant_id, scheme_id, version_no)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `investment.scheme_strategy_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of investment.scheme_strategy.status (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-002 |
| Time model | M3 *(transition table (rule T2))* |
| Tenant ownership | no tenant column — product-level list (DA-001 M3) |
| Effective date | none (system timestamps only) |
| Data classification | INTERNAL *(product-level list or record of this cell, no tenant data (rule C4))* |
| Retention class | PRODUCT_DEFINITION — period **[VAL — REG-001]** *(product-level list shipped with a release (rule R2))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 2 | `to_state` | text | NOT NULL |  |  | DRAFT |
| 3 | `cause` | text | NOT NULL |  |  | CREATE |

- **Primary key:** `PRIMARY KEY (from_state, to_state, cause)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** none

### `investment.universe_member`

| Attribute | Value |
| --- | --- |
| Purpose | Securities a scheme may hold *(source: DA-001 §4.6)* |
| First created in | DDL-000 |
| Time model | BT *(bi-temporal triggers (rule T5))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `valid_period` (business validity); `recorded_at` / `superseded_at` (system time) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `scheme_id` | uuid | NOT NULL |  |  | 30000000-0000-0000-0000-000000000001 |
| 3 | `security_id` | uuid | NOT NULL |  |  | 40000000-0000-0000-0000-000000000001 |
| 4 | `status` | text | NOT NULL |  |  | APPROVED |
| 5 | `valid_period` | daterange | NOT NULL |  |  | [2026-01-01,) |
| 6 | `approval_request_id` | uuid | null |  |  | f0000000-0000-0000-0000-00000000000a |
| 7 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:04.905287+05:30 |
| 8 | `superseded_at` | timestamp with time zone | null |  |  | NULL |

- **Primary key:** `PRIMARY KEY (tenant_id, scheme_id, security_id, valid_period, recorded_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, scheme_id) REFERENCES product.scheme(tenant_id, scheme_id)`; `FOREIGN KEY (tenant_id, security_id) REFERENCES master.security(tenant_id, security_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING gist (tenant_id WITH =, scheme_id WITH =, security_id WITH =, valid_period WITH &&) WHERE ((superseded_at IS NULL)) DEFERRABLE INITIALLY DEFERRED`
- **Other indexes:** none
- **Check constraints:** 3 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_guard`, `platform.tg_bt_stamp`, `platform.tg_bt_supersede`

### `investment.universe_member_closure`

| Attribute | Value |
| --- | --- |
| Purpose | Ends (END) or retracts (RETRACT) versions of investment.universe_member, with who, when, why and under which request (DA-001 §11, BT-3, BT-4, D-76). Insert-only. *(source: table comment in the DDL)* |
| First created in | DDL-002 |
| Time model | IO *(BT closure rows, D-76 (rule T4))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `end_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `scheme_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `security_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 4 | `closure_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 00000000-0000-4000-8000-000000000001 |
| 5 | `closure_kind` | text | NOT NULL |  |  | EXAMPLE |
| 6 | `end_date` | date | null |  |  | NULL |
| 7 | `target_valid_period` | daterange | null |  |  | NULL |
| 8 | `target_recorded_at` | timestamp with time zone | null |  |  | NULL |
| 9 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |
| 10 | `closing_xact` | xid8 | NOT NULL | `pg_current_xact_id()` |  | … |
| 11 | `closed_by` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 12 | `request_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 13 | `reason` | text | NOT NULL |  |  | EXAMPLE |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, closure_id)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** `btree (tenant_id, scheme_id, security_id, recorded_at)`
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_close`, `platform.tg_bt_closure_stamp`, `platform.tg_immutable`

## portfolio

### `portfolio.attribution_result`

| Attribute | Value |
| --- | --- |
| Purpose | Attribution per scheme, period and factor (FE-10) *(source: DA-001 §4.7)* |
| First created in | DDL-002 |
| Time model | IO *(insert-only trigger (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `result_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `factor_code` | text | NOT NULL |  |  | EXAMPLE |
| 4 | `contribution` | numeric(20,10) | NOT NULL |  |  | 1.0000000000 |
| 5 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, result_id, factor_code)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, result_id) REFERENCES portfolio.performance_result(tenant_id, result_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`, `portfolio.tg_attribution_while_running`

### `portfolio.cash_ladder_entry`

| Attribute | Value |
| --- | --- |
| Purpose | Expected cash in and out per scheme and date *(source: DA-001 §4.7)* |
| First created in | DDL-002 |
| Time model | MU *(no insert-only, state or version trigger (rule T10))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `value_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `entry_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `scheme_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 4 | `value_date` | date | NOT NULL |  |  | 2026-11-30 |
| 5 | `flow_type` | text | NOT NULL |  |  | EXAMPLE |
| 6 | `amount` | numeric(24,4) | NOT NULL |  |  | 1.0000 |
| 7 | `currency_code` | character(3) | NOT NULL | `'INR'::bpchar` |  | … |
| 8 | `source_type` | text | null |  |  | NULL |
| 9 | `source_id` | uuid | null |  |  | NULL |
| 10 | `status` | text | NOT NULL | `'EXPECTED'::text` |  | EXAMPLE |
| 11 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-11-30T10:00:00+00:00 |
| 12 | `created_by` | uuid | null | `platform.current_user_id()` |  | NULL |
| 13 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-11-30T10:00:00+00:00 |
| 14 | `row_version` | integer | NOT NULL | `1` |  | 1 |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, entry_id)`
- **Foreign keys:** `FOREIGN KEY (currency_code) REFERENCES master.currency(currency_code)`; `FOREIGN KEY (tenant_id, scheme_id) REFERENCES product.scheme(tenant_id, scheme_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** `btree (tenant_id, scheme_id, value_date) WHERE (status <> 'CANCELLED'::text)`
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bump_version`

### `portfolio.exposure_view`

| Attribute | Value |
| --- | --- |
| Purpose | Exposure by issuer, group, sector, rating (derived) *(source: DA-001 §4.7)* |
| First created in | DDL-002 |
| Time model | DER *(view (rule T1))* |
| Tenant ownership | view over tenant tables (row-level security of the base tables applies) |
| Effective date | business date: `as_of_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | — *(view: rows are audited in their base tables (rule U4))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | null |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `scheme_id` | uuid | null |  |  | 30000000-0000-0000-0000-000000000001 |
| 3 | `as_of_date` | date | null |  |  | 2026-11-20 |
| 4 | `snapshot_id` | uuid | null |  |  | 49000000-0000-0000-0000-000000000001 |
| 5 | `issuer_id` | uuid | null |  |  | NULL |
| 6 | `group_id` | uuid | null |  |  | NULL |
| 7 | `sector_code` | text | null |  |  | NULL |
| 8 | `market_cap_class` | text | null |  |  | NULL |
| 9 | `market_value` | numeric | null |  |  | 153000.0000 |
| 10 | `pct_net_assets` | numeric | null |  |  | 1.00000000 |

### `portfolio.model_portfolio`

| Attribute | Value |
| --- | --- |
| Purpose | Targets and model portfolios with versions *(source: DA-001 §4.7)* |
| First created in | DDL-002 |
| Time model | VR *(frozen-version trigger; its status is a state machine (rule T6))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `valid_period` (business validity) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `model_id` | uuid | NOT NULL |  |  | b2000000-0000-0000-0000-000000000001 |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `name` | text | NOT NULL |  |  | Large cap model |
| 5 | `valid_period` | daterange | NOT NULL |  |  | [2026-01-01,) |
| 6 | `status` | text | NOT NULL | `'DRAFT'::text` |  | APPROVED |
| 7 | `maker_user_id` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000002 |
| 8 | `approval_request_id` | uuid | null |  |  | f0000000-0000-0000-0000-0000000000f7 |
| 9 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.432874+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, model_id, version_no)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING gist (tenant_id WITH =, model_id WITH =, valid_period WITH &&) WHERE ((status = 'APPROVED'::text))`
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_set_actor`, `platform.tg_state_history`, `platform.tg_state_machine`, `platform.tg_vr_frozen`

### `portfolio.model_portfolio_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `portfolio.model_portfolio` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-002 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `model_id` | uuid | NOT NULL |  |  | b2000000-0000-0000-0000-000000000001 |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.434682+05:30 |
| 5 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 6 | `to_state` | text | NOT NULL |  |  | DRAFT |
| 7 | `cause` | text | NOT NULL |  |  | CREATE |
| 8 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000002 |

- **Primary key:** `PRIMARY KEY (tenant_id, model_id, version_no, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, model_id, version_no) REFERENCES portfolio.model_portfolio(tenant_id, model_id, version_no)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `portfolio.model_portfolio_line`

| Attribute | Value |
| --- | --- |
| Purpose | Target weight per security in one model-portfolio version; rows change only while the version is `DRAFT` *(source: written for DBE-001 from the DDL)* |
| First created in | DDL-002 |
| Time model | MU *(rows of a parent record, changeable only while the parent is in its open state (rule T9))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `model_id` | uuid | NOT NULL |  |  | b2000000-0000-0000-0000-000000000001 |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `security_id` | uuid | NOT NULL |  |  | 40000000-0000-0000-0000-000000000001 |
| 5 | `target_weight_pct` | numeric(12,8) | NOT NULL |  |  | 5.00000000 |

- **Primary key:** `PRIMARY KEY (tenant_id, model_id, version_no, security_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, model_id, version_no) REFERENCES portfolio.model_portfolio(tenant_id, model_id, version_no)`; `FOREIGN KEY (tenant_id, security_id) REFERENCES master.security(tenant_id, security_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 1 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_parent_state_guard`

### `portfolio.model_portfolio_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of portfolio.model_portfolio.status (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-002 |
| Time model | M3 *(transition table (rule T2))* |
| Tenant ownership | no tenant column — product-level list (DA-001 M3) |
| Effective date | none (system timestamps only) |
| Data classification | INTERNAL *(product-level list or record of this cell, no tenant data (rule C4))* |
| Retention class | PRODUCT_DEFINITION — period **[VAL — REG-001]** *(product-level list shipped with a release (rule R2))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 2 | `to_state` | text | NOT NULL |  |  | DRAFT |
| 3 | `cause` | text | NOT NULL |  |  | CREATE |

- **Primary key:** `PRIMARY KEY (from_state, to_state, cause)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** none

### `portfolio.performance_result`

| Attribute | Value |
| --- | --- |
| Purpose | Returns per scheme, plan and period with input and engine versions (FE-10) *(source: DA-001 §4.7)* |
| First created in | DDL-002 |
| Time model | IO *(insert-only trigger (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `result_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `performance_run_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 4 | `scheme_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 5 | `plan_id` | uuid | null |  |  | NULL |
| 6 | `period` | daterange | NOT NULL |  |  | [2026-04-01,) |
| 7 | `return_kind` | text | NOT NULL |  |  | EXAMPLE |
| 8 | `return_value` | numeric(20,10) | NOT NULL |  |  | 1.0000000000 |
| 9 | `benchmark_id` | uuid | null |  |  | NULL |
| 10 | `benchmark_return` | numeric(20,10) | null |  |  | 1.0000000000 |
| 11 | `engine_version` | text | NOT NULL |  |  | EXAMPLE |
| 12 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, result_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, benchmark_id) REFERENCES master.benchmark(tenant_id, benchmark_id)`; `FOREIGN KEY (tenant_id, performance_run_id) REFERENCES portfolio.performance_run(tenant_id, performance_run_id)`; `FOREIGN KEY (tenant_id, plan_id) REFERENCES product.plan(tenant_id, plan_id)`; `FOREIGN KEY (tenant_id, scheme_id) REFERENCES product.scheme(tenant_id, scheme_id)`
- **Unique and exclusion constraints:** `UNIQUE NULLS NOT DISTINCT (tenant_id, performance_run_id, scheme_id, plan_id, period, return_kind)`
- **Other indexes:** none
- **Check constraints:** 3 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`, `platform.tg_parent_state_guard`, `portfolio.tg_performance_result_engine`

### `portfolio.performance_run`

| Attribute | Value |
| --- | --- |
| Purpose | One performance calculation run with input manifest and engine version (FE-10; event `PERFORMANCE_CALCULATED`) *(source: DA-001 §4.7)* |
| First created in | DDL-002 |
| Time model | SM *(state-machine trigger (rule T7))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `performance_run_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 4e000000-0000-0000-0000-000000000001 |
| 3 | `period` | daterange | NOT NULL |  |  | [2026-10-01,2026-11-01) |
| 4 | `input_manifest` | jsonb | NOT NULL |  |  | {"snapshot":"x"} |
| 5 | `engine_version` | text | NOT NULL |  |  | FE-10@0.1.0 |
| 6 | `state` | text | NOT NULL | `'REQUESTED'::text` |  | RUNNING |
| 7 | `requested_by` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000002 |
| 8 | `started_at` | timestamp with time zone | null |  |  | 2026-12-12T20:25:05.020325+05:30 |
| 9 | `finished_at` | timestamp with time zone | null |  |  | NULL |
| 10 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.018249+05:30 |
| 11 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.020325+05:30 |
| 12 | `row_version` | integer | NOT NULL | `1` |  | 2 |

- **Primary key:** `PRIMARY KEY (tenant_id, performance_run_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bump_version`, `platform.tg_set_actor`, `platform.tg_state_history`, `platform.tg_state_machine`, `portfolio.tg_performance_run_fixed`

### `portfolio.performance_run_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `portfolio.performance_run` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-002 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `performance_run_id` | uuid | NOT NULL |  |  | 4e000000-0000-0000-0000-000000000001 |
| 3 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.019683+05:30 |
| 4 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 5 | `to_state` | text | NOT NULL |  |  | REQUESTED |
| 6 | `cause` | text | NOT NULL |  |  | CREATE |
| 7 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000002 |

- **Primary key:** `PRIMARY KEY (tenant_id, performance_run_id, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, performance_run_id) REFERENCES portfolio.performance_run(tenant_id, performance_run_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `portfolio.performance_run_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of portfolio.performance_run.state (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-002 |
| Time model | M3 *(transition table (rule T2))* |
| Tenant ownership | no tenant column — product-level list (DA-001 M3) |
| Effective date | none (system timestamps only) |
| Data classification | INTERNAL *(product-level list or record of this cell, no tenant data (rule C4))* |
| Retention class | PRODUCT_DEFINITION — period **[VAL — REG-001]** *(product-level list shipped with a release (rule R2))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 2 | `to_state` | text | NOT NULL |  |  | REQUESTED |
| 3 | `cause` | text | NOT NULL |  |  | CREATE |

- **Primary key:** `PRIMARY KEY (from_state, to_state, cause)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** none

### `portfolio.portfolio`

| Attribute | Value |
| --- | --- |
| Purpose | Portfolio and sub-portfolio per scheme *(source: DA-001 §4.7)* |
| First created in | DDL-002 |
| Time model | MU *(no insert-only, state or version trigger (rule T10))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `portfolio_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 45000000-0000-0000-0000-000000000001 |
| 3 | `scheme_id` | uuid | NOT NULL |  |  | 30000000-0000-0000-0000-000000000001 |
| 4 | `parent_portfolio_id` | uuid | null |  |  | NULL |
| 5 | `portfolio_code` | text | NOT NULL |  |  | MAIN |
| 6 | `name` | text | NOT NULL |  |  | Main book |
| 7 | `status` | text | NOT NULL | `'ACTIVE'::text` |  | ACTIVE |
| 8 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:04.846903+05:30 |
| 9 | `created_by` | uuid | null | `platform.current_user_id()` |  | 10000000-0000-0000-0000-000000000002 |
| 10 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:04.846903+05:30 |
| 11 | `row_version` | integer | NOT NULL | `1` |  | 1 |

- **Primary key:** `PRIMARY KEY (tenant_id, portfolio_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, scheme_id) REFERENCES product.scheme(tenant_id, scheme_id)`; `FOREIGN KEY (tenant_id, scheme_id, parent_portfolio_id) REFERENCES portfolio.portfolio(tenant_id, scheme_id, portfolio_id)`
- **Unique and exclusion constraints:** `UNIQUE (tenant_id, scheme_id, portfolio_code)`; `UNIQUE (tenant_id, scheme_id, portfolio_id)`
- **Other indexes:** `btree (tenant_id, scheme_id) WHERE (parent_portfolio_id IS NULL)`
- **Check constraints:** 2 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bump_version`, `portfolio.tg_portfolio_fixed`

### `portfolio.position`

| Attribute | Value |
| --- | --- |
| Purpose | Current position per portfolio and security, kept in step with the lots in the same transaction (event `HOLDINGS_UPDATED`) *(source: DA-001 §4.7)* |
| First created in | DDL-002 |
| Time model | MU *(no insert-only, state or version trigger (rule T10))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `position_id` | uuid | NOT NULL | `gen_random_uuid()` |  | fe247c1a-3ad1-4801-b627-d35a365ffc40 |
| 3 | `portfolio_id` | uuid | NOT NULL |  |  | 45000000-0000-0000-0000-000000000001 |
| 4 | `security_id` | uuid | NOT NULL |  |  | 40000000-0000-0000-0000-000000000001 |
| 5 | `quantity` | numeric(24,6) | NOT NULL | `0` |  | 100.000000 |
| 6 | `cost_amount` | numeric(24,4) | NOT NULL | `0` |  | 152065.2050 |
| 7 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:04.919345+05:30 |
| 8 | `row_version` | integer | NOT NULL | `1` |  | 1 |

- **Primary key:** `PRIMARY KEY (tenant_id, position_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, portfolio_id) REFERENCES portfolio.portfolio(tenant_id, portfolio_id)`; `FOREIGN KEY (tenant_id, security_id) REFERENCES master.security(tenant_id, security_id)`
- **Unique and exclusion constraints:** `UNIQUE (tenant_id, portfolio_id, security_id)`
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bump_version`, `portfolio.tg_position_consistent`

### `portfolio.position_event`

| Attribute | Value |
| --- | --- |
| Purpose | Every change to a position, linked to its source event (trade, corporate action, transfer) *(source: DA-001 §4.7)* |
| First created in | DDL-002 |
| Time model | IO *(insert-only, log-shaped (rule T8); IO / LOG split as DA-001)* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `event_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | RANGE (event_date); 3 partitions in the reference database after the DBT run (partition plan: DBE-002, Step 19) |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `event_date` | date | NOT NULL |  |  | 2026-11-20 |
| 3 | `position_event_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 1935ce9e-5648-4e9f-89c5-dd637a4d3533 |
| 4 | `lot_id` | uuid | NOT NULL |  |  | 48000000-0000-0000-0000-000000000001 |
| 5 | `source_type` | text | NOT NULL |  |  | TRADE |
| 6 | `source_id` | uuid | NOT NULL |  |  | 44000000-0000-0000-0000-000000000001 |
| 7 | `quantity_change` | numeric(24,6) | NOT NULL |  |  | 100.000000 |
| 8 | `cost_change` | numeric(24,4) | NOT NULL |  |  | 152065.2050 |
| 9 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:04.920008+05:30 |
| 10 | `recorded_by` | uuid | null | `platform.current_user_id()` |  | 10000000-0000-0000-0000-000000000002 |

- **Primary key:** `PRIMARY KEY (tenant_id, event_date, position_event_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, lot_id) REFERENCES portfolio.position_lot(tenant_id, lot_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** `btree (tenant_id, lot_id)`
- **Check constraints:** 2 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`, `portfolio.tg_position_consistent`

### `portfolio.position_lot`

| Attribute | Value |
| --- | --- |
| Purpose | Open lots per security (quantity, cost, acquisition date) *(source: DA-001 §4.7)* |
| First created in | DDL-002 |
| Time model | MU *(no insert-only, state or version trigger (rule T10))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `acquired_on` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `lot_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 48000000-0000-0000-0000-000000000001 |
| 3 | `portfolio_id` | uuid | NOT NULL |  |  | 45000000-0000-0000-0000-000000000001 |
| 4 | `security_id` | uuid | NOT NULL |  |  | 40000000-0000-0000-0000-000000000001 |
| 5 | `quantity` | numeric(24,6) | NOT NULL |  |  | 100.000000 |
| 6 | `cost_amount` | numeric(24,4) | NOT NULL |  |  | 152065.2050 |
| 7 | `acquired_on` | date | NOT NULL |  |  | 2026-11-20 |
| 8 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:04.919345+05:30 |
| 9 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:04.919345+05:30 |
| 10 | `row_version` | integer | NOT NULL | `1` |  | 1 |

- **Primary key:** `PRIMARY KEY (tenant_id, lot_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, portfolio_id, security_id) REFERENCES portfolio."position"(tenant_id, portfolio_id, security_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** `btree (tenant_id, portfolio_id, security_id)`
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bump_version`, `portfolio.tg_lot_fixed`, `portfolio.tg_position_consistent`

### `portfolio.rebalance_proposal`

| Attribute | Value |
| --- | --- |
| Purpose | Proposed orders from a rebalance, before they become OMS orders *(source: DA-001 §4.7)* |
| First created in | DDL-002 |
| Time model | SM *(state-machine trigger (rule T7))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `proposal_id` | uuid | NOT NULL | `gen_random_uuid()` |  | b3000000-0000-0000-0000-000000000001 |
| 3 | `portfolio_id` | uuid | NOT NULL |  |  | 45000000-0000-0000-0000-000000000001 |
| 4 | `model_id` | uuid | NOT NULL |  |  | b2000000-0000-0000-0000-000000000001 |
| 5 | `model_version_no` | integer | NOT NULL |  |  | 1 |
| 6 | `snapshot_id` | uuid | null |  |  | NULL |
| 7 | `state` | text | NOT NULL | `'DRAFT'::text` |  | ACCEPTED |
| 8 | `proposed_by` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000002 |
| 9 | `approval_request_id` | uuid | null |  |  | f0000000-0000-0000-0000-0000000000f8 |
| 10 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.432874+05:30 |
| 11 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.444033+05:30 |
| 12 | `row_version` | integer | NOT NULL | `1` |  | 3 |

- **Primary key:** `PRIMARY KEY (tenant_id, proposal_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, model_id, model_version_no) REFERENCES portfolio.model_portfolio(tenant_id, model_id, version_no)`; `FOREIGN KEY (tenant_id, portfolio_id) REFERENCES portfolio.portfolio(tenant_id, portfolio_id)`; `FOREIGN KEY (tenant_id, snapshot_id) REFERENCES portfolio.snapshot(tenant_id, snapshot_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 1 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bump_version`, `platform.tg_set_actor`, `platform.tg_state_history`, `platform.tg_state_machine`

### `portfolio.rebalance_proposal_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `portfolio.rebalance_proposal` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-002 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `proposal_id` | uuid | NOT NULL |  |  | b3000000-0000-0000-0000-000000000001 |
| 3 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.441178+05:30 |
| 4 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 5 | `to_state` | text | NOT NULL |  |  | DRAFT |
| 6 | `cause` | text | NOT NULL |  |  | CREATE |
| 7 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000002 |

- **Primary key:** `PRIMARY KEY (tenant_id, proposal_id, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, proposal_id) REFERENCES portfolio.rebalance_proposal(tenant_id, proposal_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `portfolio.rebalance_proposal_line`

| Attribute | Value |
| --- | --- |
| Purpose | One proposed buy or sell (quantity or amount) per security in a rebalance proposal; `order_id` points at the OMS order once it is raised (ID reference, M4) *(source: written for DBE-001 from the DDL)* |
| First created in | DDL-002 |
| Time model | MU *(rows of a parent record, changeable only while the parent is in its open state (rule T9))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `proposal_id` | uuid | NOT NULL |  |  | b3000000-0000-0000-0000-000000000001 |
| 3 | `line_no` | integer | NOT NULL |  |  | 1 |
| 4 | `security_id` | uuid | NOT NULL |  |  | 40000000-0000-0000-0000-000000000001 |
| 5 | `side` | text | NOT NULL |  |  | BUY |
| 6 | `quantity` | numeric(24,6) | null |  |  | 100.000000 |
| 7 | `amount` | numeric(24,4) | null |  |  | NULL |
| 8 | `order_id` | uuid | null |  |  | 70000000-0000-0000-0000-000000000010 |

- **Primary key:** `PRIMARY KEY (tenant_id, proposal_id, line_no)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, proposal_id) REFERENCES portfolio.rebalance_proposal(tenant_id, proposal_id)`; `FOREIGN KEY (tenant_id, security_id) REFERENCES master.security(tenant_id, security_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_parent_state_guard`, `portfolio.tg_rebalance_line_update`

### `portfolio.rebalance_proposal_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of portfolio.rebalance_proposal.state (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-002 |
| Time model | M3 *(transition table (rule T2))* |
| Tenant ownership | no tenant column — product-level list (DA-001 M3) |
| Effective date | none (system timestamps only) |
| Data classification | INTERNAL *(product-level list or record of this cell, no tenant data (rule C4))* |
| Retention class | PRODUCT_DEFINITION — period **[VAL — REG-001]** *(product-level list shipped with a release (rule R2))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 2 | `to_state` | text | NOT NULL |  |  | DRAFT |
| 3 | `cause` | text | NOT NULL |  |  | CREATE |

- **Primary key:** `PRIMARY KEY (from_state, to_state, cause)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** none

### `portfolio.snapshot`

| Attribute | Value |
| --- | --- |
| Purpose | End-of-day book per scheme and date, frozen when NAV is approved *(source: DA-001 §4.7)* |
| First created in | DDL-000 |
| Time model | SM *(state-machine trigger (rule T7))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `as_of_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `snapshot_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 49000000-0000-0000-0000-000000000001 |
| 3 | `scheme_id` | uuid | NOT NULL |  |  | 30000000-0000-0000-0000-000000000001 |
| 4 | `as_of_date` | date | NOT NULL |  |  | 2026-11-20 |
| 5 | `snapshot_version` | integer | NOT NULL | `1` |  | 1 |
| 6 | `status` | text | NOT NULL | `'DRAFT'::text` |  | FROZEN |
| 7 | `nav_run_id` | uuid | null |  |  | NULL |
| 8 | `content_hash` | bytea | null |  |  | (bytea, 1 bytes) |
| 9 | `frozen_at` | timestamp with time zone | null |  |  | 2026-12-12T20:25:04.929818+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, snapshot_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, scheme_id) REFERENCES product.scheme(tenant_id, scheme_id)`
- **Unique and exclusion constraints:** `UNIQUE (tenant_id, scheme_id, as_of_date, snapshot_version)`
- **Other indexes:** `btree (tenant_id, scheme_id, as_of_date) WHERE (status = 'FROZEN'::text)`
- **Check constraints:** 2 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_state_history`, `platform.tg_state_machine`, `portfolio.tg_snapshot_frozen`

### `portfolio.snapshot_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `portfolio.snapshot` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-002 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `snapshot_id` | uuid | NOT NULL |  |  | 49000000-0000-0000-0000-000000000001 |
| 3 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:04.927926+05:30 |
| 4 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 5 | `to_state` | text | NOT NULL |  |  | DRAFT |
| 6 | `cause` | text | NOT NULL |  |  | CREATE |
| 7 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000002 |

- **Primary key:** `PRIMARY KEY (tenant_id, snapshot_id, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, snapshot_id) REFERENCES portfolio.snapshot(tenant_id, snapshot_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `portfolio.snapshot_position`

| Attribute | Value |
| --- | --- |
| Purpose | Positions in a snapshot *(source: DA-001 §4.7)* |
| First created in | DDL-000 |
| Time model | IO *(rows of a parent record, changeable only while the parent is in its open state (rule T9))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `as_of_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | RANGE (as_of_date); 2 partitions in the reference database after the DBT run (partition plan: DBE-002, Step 19) |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `as_of_date` | date | NOT NULL |  |  | 2026-11-20 |
| 3 | `snapshot_id` | uuid | NOT NULL |  |  | 49000000-0000-0000-0000-000000000001 |
| 4 | `security_id` | uuid | NOT NULL |  |  | 40000000-0000-0000-0000-000000000001 |
| 5 | `quantity` | numeric(24,6) | NOT NULL |  |  | 100.000000 |
| 6 | `settled_quantity` | numeric(24,6) | NOT NULL |  |  | 0.000000 |
| 7 | `book_cost` | numeric(24,4) | NOT NULL |  |  | 152065.2050 |
| 8 | `price` | numeric(24,8) | NOT NULL |  |  | 1530.00000000 |
| 9 | `accrued_interest` | numeric(24,4) | NOT NULL | `0` |  | 0.0000 |
| 10 | `market_value` | numeric(24,4) | NOT NULL |  |  | 153000.0000 |
| 11 | `pct_net_assets` | numeric(12,8) | null |  |  | 1.00000000 |

- **Primary key:** `PRIMARY KEY (tenant_id, as_of_date, snapshot_id, security_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, security_id) REFERENCES master.security(tenant_id, security_id)`; `FOREIGN KEY (tenant_id, snapshot_id) REFERENCES portfolio.snapshot(tenant_id, snapshot_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 1 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_parent_state_guard`

### `portfolio.snapshot_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of portfolio.snapshot.status (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-002 |
| Time model | M3 *(transition table (rule T2))* |
| Tenant ownership | no tenant column — product-level list (DA-001 M3) |
| Effective date | none (system timestamps only) |
| Data classification | INTERNAL *(product-level list or record of this cell, no tenant data (rule C4))* |
| Retention class | PRODUCT_DEFINITION — period **[VAL — REG-001]** *(product-level list shipped with a release (rule R2))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 2 | `to_state` | text | NOT NULL |  |  | DRAFT |
| 3 | `cause` | text | NOT NULL |  |  | CREATE |

- **Primary key:** `PRIMARY KEY (from_state, to_state, cause)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** none

## trading

### `trading.approval_ref`

| Attribute | Value |
| --- | --- |
| Purpose | 02  trading - addition of Step 16d (OMS module, D05) The OMS's own copy of the approval of an order version (PRD-005 CAP-D05-003, FR-D05-006, BRL-D05-008).  Two bases: * APPROVAL_REQUEST: the Workflow module's request for object type 'trading.order', the order and its version, with its outcome (APPROVED or REJECTED) - ID references (M4); * WITHIN_AUTHORITY: FR-D05-006 "auto-approve within the fund manager's authority"; recorded by the order's owner (D-80) and naming the configuration version whose approval matrix put the order within that authority (BRL-D05-008).  Whether the order really is within the matrix is the application's check; the database records who claimed it under which configuration [ASSUMPTION — owner Q100]. Insert-only; at most one APPROVED and one REJECTED copy per order version.  recorded_by is the acting user.  A copy that differs from the Workflow module's record is found by the view in 06. *(source: comment above the table in DDL-004)* |
| First created in | DDL-004 |
| Time model | IO *(insert-only trigger (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `approval_ref_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 888d25bd-23bc-48c0-bb04-78216fd417ac |
| 3 | `order_id` | uuid | NOT NULL |  |  | d4000000-0000-0000-0000-000000002001 |
| 4 | `order_version` | integer | NOT NULL |  |  | 1 |
| 5 | `basis` | text | NOT NULL |  |  | APPROVAL_REQUEST |
| 6 | `request_id` | uuid | null |  |  | d4000000-0000-0000-0000-000000002101 |
| 7 | `config_version_id` | uuid | null |  |  | NULL |
| 8 | `decision` | text | NOT NULL |  |  | APPROVED |
| 9 | `decided_at` | timestamp with time zone | NOT NULL |  |  | 2026-12-12T20:25:05.647668+05:30 |
| 10 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.650966+05:30 |
| 11 | `recorded_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000009 |

- **Primary key:** `PRIMARY KEY (tenant_id, approval_ref_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, order_id, order_version) REFERENCES trading.order_version(tenant_id, order_id, order_version)`
- **Unique and exclusion constraints:** none
- **Other indexes:** `btree (tenant_id, order_id, order_version, decision)`
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`, `platform.tg_set_actor`, `trading.tg_approval_ref_rules`

### `trading.block`

| Attribute | Value |
| --- | --- |
| Purpose | A block of orders sent together *(source: DA-001 §4.8)* |
| First created in | DDL-002 |
| Time model | SM *(state-machine trigger (rule T7))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `trade_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `block_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `security_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 4 | `side` | text | NOT NULL |  |  | EXAMPLE |
| 5 | `trade_date` | date | NOT NULL |  |  | 2026-11-30 |
| 6 | `state` | text | NOT NULL | `'OPEN'::text` |  | EXAMPLE |
| 7 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-11-30T10:00:00+00:00 |
| 8 | `created_by` | uuid | null | `platform.current_user_id()` |  | NULL |
| 9 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-11-30T10:00:00+00:00 |
| 10 | `row_version` | integer | NOT NULL | `1` |  | 1 |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, block_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, security_id) REFERENCES master.security(tenant_id, security_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 1 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bump_version`, `platform.tg_state_history`, `platform.tg_state_machine`

### `trading.block_allocation`

| Attribute | Value |
| --- | --- |
| Purpose | Which orders are in a block and the intended split (`intent_pct`); results move to `execution.allocation` *(source: DA-001 §4.8)* |
| First created in | DDL-000 |
| Time model | MU *(no insert-only, state or version trigger (rule T10))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `allocation_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `block_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 4 | `order_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 5 | `intent_pct` | numeric(9,6) | NOT NULL |  |  | 1.000000 |
| 6 | `allocated_quantity` | numeric(24,6) | null |  |  | 1.000000 |
| 7 | `average_price` | numeric(24,8) | null |  |  | 1.00000000 |
| 8 | `deviation_approval_id` | uuid | null |  |  | NULL |
| 9 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-11-30T10:00:00+00:00 |
| 10 | `created_by` | uuid | null | `platform.current_user_id()` |  | NULL |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, allocation_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, block_id) REFERENCES trading.block(tenant_id, block_id)`; `FOREIGN KEY (tenant_id, order_id) REFERENCES trading."order"(tenant_id, order_id)`
- **Unique and exclusion constraints:** `UNIQUE (tenant_id, block_id, order_id)`
- **Other indexes:** none
- **Check constraints:** 1 (see the DDL)
- **Triggers (rules enforced in the database):** none

### `trading.block_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `trading.block` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-002 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `block_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |
| 4 | `from_state` | text | NOT NULL |  |  | EXAMPLE |
| 5 | `to_state` | text | NOT NULL |  |  | EXAMPLE |
| 6 | `cause` | text | NOT NULL |  |  | EXAMPLE |
| 7 | `changed_by` | uuid | null |  |  | NULL |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, block_id, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, block_id) REFERENCES trading.block(tenant_id, block_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `trading.block_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of trading.block.state (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-002 |
| Time model | M3 *(transition table (rule T2))* |
| Tenant ownership | no tenant column — product-level list (DA-001 M3) |
| Effective date | none (system timestamps only) |
| Data classification | INTERNAL *(product-level list or record of this cell, no tenant data (rule C4))* |
| Retention class | PRODUCT_DEFINITION — period **[VAL — REG-001]** *(product-level list shipped with a release (rule R2))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 2 | `to_state` | text | NOT NULL |  |  | OPEN |
| 3 | `cause` | text | NOT NULL |  |  | CREATE |

- **Primary key:** `PRIMARY KEY (from_state, to_state, cause)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** none

### `trading.compliance_result_ref`

| Attribute | Value |
| --- | --- |
| Purpose | Reference to the Compliance check result for each order version (ID reference, M4) *(source: DA-001 §4.8)* |
| First created in | DDL-002 |
| Time model | IO *(insert-only trigger (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `checked_on` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `order_id` | uuid | NOT NULL |  |  | 70000000-0000-0000-0000-000000000002 |
| 3 | `order_version` | integer | NOT NULL |  |  | 2 |
| 4 | `check_kind` | text | NOT NULL |  |  | PRE_TRADE |
| 5 | `check_result_id` | uuid | NOT NULL |  |  | 3779883a-4ff5-48a5-8e69-3e86c7025a94 |
| 6 | `checked_on` | date | NOT NULL |  |  | 2026-11-24 |
| 7 | `outcome` | text | NOT NULL |  |  | PASS |
| 8 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:04.940124+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, order_id, order_version, check_kind)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, order_id, order_version) REFERENCES trading.order_version(tenant_id, order_id, order_version)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 2 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`

### `trading.order`

| Attribute | Value |
| --- | --- |
| Purpose | Order header and current state *(source: DA-001 §4.8)* |
| First created in | DDL-000 |
| Time model | SM *(state-machine trigger (rule T7))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `trade_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `order_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 70000000-0000-0000-0000-000000000001 |
| 3 | `order_version` | integer | NOT NULL | `1` |  | 1 |
| 4 | `scheme_id` | uuid | NOT NULL |  |  | 30000000-0000-0000-0000-000000000001 |
| 5 | `security_id` | uuid | NOT NULL |  |  | 40000000-0000-0000-0000-000000000001 |
| 6 | `side` | text | NOT NULL |  |  | BUY |
| 7 | `order_type` | text | NOT NULL |  |  | LIMIT |
| 8 | `quantity` | numeric(24,6) | null |  |  | 10000.000000 |
| 9 | `amount` | numeric(24,4) | null |  |  | NULL |
| 10 | `limit_price` | numeric(24,8) | null |  |  | 1520.50000000 |
| 11 | `time_in_force` | text | NOT NULL | `'DAY'::text` |  | DAY |
| 12 | `filled_quantity` | numeric(24,6) | NOT NULL | `0` |  | 0.000000 |
| 13 | `state` | text | NOT NULL | `'DRAFT'::text` |  | PENDING_COMPLIANCE |
| 14 | `decision_id` | uuid | NOT NULL |  |  | 60000000-0000-0000-0000-000000000001 |
| 15 | `created_by` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000001 |
| 16 | `trade_date` | date | NOT NULL |  |  | 2026-11-19 |
| 17 | `idempotency_key` | text | NOT NULL |  |  | idem-001 |
| 18 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:04.258635+05:30 |
| 19 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:04.258635+05:30 |
| 20 | `row_version` | integer | NOT NULL | `1` |  | 2 |
| 21 | `owner_user_id` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000001 |

- **Primary key:** `PRIMARY KEY (tenant_id, order_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, decision_id) REFERENCES investment.decision_record(tenant_id, decision_id)`; `FOREIGN KEY (tenant_id, scheme_id) REFERENCES product.scheme(tenant_id, scheme_id)`; `FOREIGN KEY (tenant_id, security_id) REFERENCES master.security(tenant_id, security_id)`
- **Unique and exclusion constraints:** `UNIQUE (tenant_id, idempotency_key)`
- **Other indexes:** `btree (tenant_id, scheme_id, state) WHERE (state <> ALL (ARRAY['CLOSED'::text, 'CANCELLED'::text, 'REJECTED'::text, 'EXPIRED'::text, 'REJECTED_BY_BROKER'::text]))`; `btree (tenant_id, trade_date)`
- **Check constraints:** 10 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bump_version`, `platform.tg_set_actor`, `platform.tg_tenant_fixed`, `trading.tg_order_approval_gate`, `trading.tg_order_override_gate`, `trading.tg_order_owner`, `trading.tg_order_state`, `trading.tg_order_version_row`

### `trading.order_event`

| Attribute | Value |
| --- | --- |
| Purpose | Every state move of the order *(source: DA-001 §4.8)* |
| First created in | DDL-000 |
| Time model | IO *(insert-only, log-shaped (rule T8); IO / LOG split as DA-001)* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `event_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 4b7fb1ae-e474-496f-8b48-e95781e7af8f |
| 3 | `order_id` | uuid | NOT NULL |  |  | 70000000-0000-0000-0000-000000000001 |
| 4 | `order_version` | integer | NOT NULL |  |  | 1 |
| 5 | `from_state` | text | null |  |  | DRAFT |
| 6 | `to_state` | text | NOT NULL |  |  | PENDING_COMPLIANCE |
| 7 | `actor_user_id` | uuid | null |  |  | 10000000-0000-0000-0000-000000000001 |
| 8 | `detail` | jsonb | null |  |  | NULL |
| 9 | `occurred_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:04.258635+05:30 |
| 10 | `cause` | text | null |  |  | STATE_CHANGE |

- **Primary key:** `PRIMARY KEY (tenant_id, event_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, order_id) REFERENCES trading."order"(tenant_id, order_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** `btree (tenant_id, order_id, occurred_at)`
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`

### `trading.order_state_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Allowed moves, now with the cause (`STATE_CHANGE`, `AMEND`, `REROUTE`) and initial-state rows *(source: DA-001 §4.8)* |
| First created in | DDL-000 |
| Time model | M3 *(transition table (rule T2))* |
| Tenant ownership | no tenant column — product-level list (DA-001 M3) |
| Effective date | none (system timestamps only) |
| Data classification | INTERNAL *(product-level list or record of this cell, no tenant data (rule C4))* |
| Retention class | PRODUCT_DEFINITION — period **[VAL — REG-001]** *(product-level list shipped with a release (rule R2))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `from_state` | text | NOT NULL |  |  | DRAFT |
| 2 | `to_state` | text | NOT NULL |  |  | PENDING_COMPLIANCE |
| 3 | `cause` | text | NOT NULL |  |  | STATE_CHANGE |

- **Primary key:** `PRIMARY KEY (from_state, to_state, cause)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 2 (see the DDL)
- **Triggers (rules enforced in the database):** none

### `trading.order_version`

| Attribute | Value |
| --- | --- |
| Purpose | Each version of the order's terms; a new version on every amend (BRL-D05-004) *(source: DA-001 §4.8)* |
| First created in | DDL-002 |
| Time model | IO *(insert-only trigger (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `order_id` | uuid | NOT NULL |  |  | 70000000-0000-0000-0000-000000000001 |
| 3 | `order_version` | integer | NOT NULL |  |  | 1 |
| 4 | `order_type` | text | NOT NULL |  |  | LIMIT |
| 5 | `quantity` | numeric(24,6) | null |  |  | 10000.000000 |
| 6 | `amount` | numeric(24,4) | null |  |  | NULL |
| 7 | `limit_price` | numeric(24,8) | null |  |  | 1520.50000000 |
| 8 | `time_in_force` | text | NOT NULL |  |  | DAY |
| 9 | `cause` | text | NOT NULL |  |  | CREATE |
| 10 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:04.261011+05:30 |
| 11 | `recorded_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000001 |

- **Primary key:** `PRIMARY KEY (tenant_id, order_id, order_version)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, order_id) REFERENCES trading."order"(tenant_id, order_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 2 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`, `platform.tg_written_by_trigger_only`

### `trading.override_ref`

| Attribute | Value |
| --- | --- |
| Purpose | 02  trading - additions of Step 16c (OMS module, D05) The OMS's own copy of Compliance's decision on a pre-trade override (EA-003 T7: Compliance owns the record; the OMS acts on the outcome).  Written by the OMS from Compliance's interface (ID references, M4).  Insert-only; at most one APPROVED decision per order version. *(source: comment above the table in DDL-003)* |
| First created in | DDL-003 |
| Time model | IO *(insert-only trigger (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `override_id` | uuid | NOT NULL |  |  | c6000000-0000-0000-0000-000000000001 |
| 3 | `order_id` | uuid | NOT NULL |  |  | 70000000-0000-0000-0000-000000000010 |
| 4 | `order_version` | integer | NOT NULL |  |  | 1 |
| 5 | `decision` | text | NOT NULL |  |  | APPROVED |
| 6 | `decided_at` | timestamp with time zone | NOT NULL |  |  | 2026-12-12T20:25:05.20901+05:30 |
| 7 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.218887+05:30 |
| 8 | `recorded_by` | uuid | null | `platform.current_user_id()` |  | 10000000-0000-0000-0000-000000000002 |

- **Primary key:** `PRIMARY KEY (tenant_id, override_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, order_id, order_version) REFERENCES trading.order_version(tenant_id, order_id, order_version)`
- **Unique and exclusion constraints:** none
- **Other indexes:** `btree (tenant_id, order_id, order_version) WHERE (decision = 'APPROVED'::text)`
- **Check constraints:** 1 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`, `platform.tg_set_actor`

### `trading.rfq_quote`

| Attribute | Value |
| --- | --- |
| Purpose | Quotes received in a request for quote *(source: DA-001 §4.8)* |
| First created in | DDL-002 |
| Time model | IO *(insert-only trigger (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `quote_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `order_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 4 | `order_version` | integer | NOT NULL |  |  | 1 |
| 5 | `broker_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 6 | `price` | numeric(24,8) | NOT NULL |  |  | 1.00000000 |
| 7 | `quantity` | numeric(24,6) | NOT NULL |  |  | 1.000000 |
| 8 | `yield_pct` | numeric(12,8) | null |  |  | 1.00000000 |
| 9 | `quoted_at` | timestamp with time zone | NOT NULL |  |  | 2026-11-30T10:00:00+00:00 |
| 10 | `valid_until` | timestamp with time zone | null |  |  | NULL |
| 11 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |
| 12 | `recorded_by` | uuid | null | `platform.current_user_id()` |  | NULL |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, quote_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, order_id, order_version) REFERENCES trading.order_version(tenant_id, order_id, order_version)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 3 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`

### `trading.warn_acknowledgement`

| Attribute | Value |
| --- | --- |
| Purpose | A person's acknowledgement of a WARN result *(source: DA-001 §4.8)* |
| First created in | DDL-002 |
| Time model | IO *(insert-only trigger (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `ack_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 6d8ebc44-01cf-4731-9591-6cbe3a19be43 |
| 3 | `order_id` | uuid | NOT NULL |  |  | 70000000-0000-0000-0000-000000000003 |
| 4 | `order_version` | integer | NOT NULL |  |  | 1 |
| 5 | `check_kind` | text | NOT NULL |  |  | PRE_TRADE |
| 6 | `user_id` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000002 |
| 7 | `reason` | text | NOT NULL |  |  | Within house view |
| 8 | `acknowledged_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:04.952006+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, ack_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, order_id, order_version, check_kind) REFERENCES trading.compliance_result_ref(tenant_id, order_id, order_version, check_kind)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 1 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`, `platform.tg_set_actor`, `trading.tg_warn_ack_check`

## execution

### `execution.broker`

| Attribute | Value |
| --- | --- |
| Purpose | Broker-specific data keyed to the counterparty record: empanelment, codes *(source: DA-001 §4.9)* |
| First created in | DDL-002 |
| Time model | BT *(anchor of a bi-temporal entity; versions in `execution.broker_version` (DA-001 §3.1))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `broker_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 43000000-0000-0000-0000-000000000001 |
| 3 | `counterparty_id` | uuid | NOT NULL |  |  | 42000000-0000-0000-0000-000000000001 |
| 4 | `broker_code` | text | NOT NULL |  |  | BRK1 |
| 5 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:04.846903+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, broker_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, counterparty_id) REFERENCES master.counterparty(tenant_id, counterparty_id)`; `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** `UNIQUE (tenant_id, broker_code)`
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`

### `execution.broker_evaluation`

| Attribute | Value |
| --- | --- |
| Purpose | Periodic broker evaluations *(source: DA-001 §4.9)* |
| First created in | DDL-002 |
| Time model | IO *(insert-only trigger (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `period_start`, `period_end` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `evaluation_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `broker_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 4 | `period_start` | date | NOT NULL |  |  | 2026-11-30 |
| 5 | `period_end` | date | NOT NULL |  |  | 2026-11-30 |
| 6 | `outcome` | text | NOT NULL |  |  | EXAMPLE |
| 7 | `document_id` | uuid | null |  |  | NULL |
| 8 | `evaluated_by` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 9 | `approval_request_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 10 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, evaluation_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, broker_id) REFERENCES execution.broker(tenant_id, broker_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 1 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`, `platform.tg_set_actor`

### `execution.broker_limit`

| Attribute | Value |
| --- | --- |
| Purpose | Broker limits and brokerage rate schedules, versioned *(source: DA-001 §4.9)* |
| First created in | DDL-002 |
| Time model | BT *(bi-temporal triggers (rule T5))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `valid_period` (business validity); `recorded_at` / `superseded_at` (system time) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `broker_id` | uuid | NOT NULL |  |  | 43000000-0000-0000-0000-000000000001 |
| 3 | `limit_type` | text | NOT NULL |  |  | DAILY_GROSS |
| 4 | `valid_period` | daterange | NOT NULL |  |  | [2026-01-01,) |
| 5 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.41089+05:30 |
| 6 | `superseded_at` | timestamp with time zone | null |  |  | 2026-12-12T20:25:05.414969+05:30 |
| 7 | `limit_amount` | numeric(24,4) | NOT NULL |  |  | 50000000.0000 |
| 8 | `approval_request_id` | uuid | NOT NULL |  |  | f0000000-0000-0000-0000-0000000000f1 |

- **Primary key:** `PRIMARY KEY (tenant_id, broker_id, limit_type, valid_period, recorded_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, broker_id) REFERENCES execution.broker(tenant_id, broker_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING gist (tenant_id WITH =, broker_id WITH =, limit_type WITH =, valid_period WITH &&) WHERE ((superseded_at IS NULL)) DEFERRABLE INITIALLY DEFERRED`
- **Other indexes:** none
- **Check constraints:** 3 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_guard`, `platform.tg_bt_stamp`, `platform.tg_bt_supersede`

### `execution.broker_limit_closure`

| Attribute | Value |
| --- | --- |
| Purpose | Ends (END) or retracts (RETRACT) versions of execution.broker_limit, with who, when, why and under which request (DA-001 §11, BT-3, BT-4, D-76). Insert-only. *(source: table comment in the DDL)* |
| First created in | DDL-002 |
| Time model | IO *(BT closure rows, D-76 (rule T4))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `end_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `broker_id` | uuid | NOT NULL |  |  | 43000000-0000-0000-0000-000000000001 |
| 3 | `limit_type` | text | NOT NULL |  |  | DAILY_GROSS |
| 4 | `closure_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 4de4bcd7-99c1-4b17-9604-552114e40fb0 |
| 5 | `closure_kind` | text | NOT NULL |  |  | END |
| 6 | `end_date` | date | null |  |  | 2026-12-31 |
| 7 | `target_valid_period` | daterange | null |  |  | NULL |
| 8 | `target_recorded_at` | timestamp with time zone | null |  |  | NULL |
| 9 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.414969+05:30 |
| 10 | `closing_xact` | xid8 | NOT NULL | `pg_current_xact_id()` |  | 1223 |
| 11 | `closed_by` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000002 |
| 12 | `request_id` | uuid | NOT NULL |  |  | f0000000-0000-0000-0000-0000000000f3 |
| 13 | `reason` | text | NOT NULL |  |  | Broker empanelment ends with the year |

- **Primary key:** `PRIMARY KEY (tenant_id, closure_id)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** `btree (tenant_id, broker_id, limit_type, recorded_at)`
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_close`, `platform.tg_bt_closure_stamp`, `platform.tg_immutable`

### `execution.broker_order`

| Attribute | Value |
| --- | --- |
| Purpose | The broker leg of an order, with the outbound-instruction states incl. unknown outcome (§3.5; EA-007 §10.6) *(source: DA-001 §4.9)* |
| First created in | DDL-002 |
| Time model | SM *(state-machine trigger (rule T7))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `broker_order_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 4a000000-0000-0000-0000-000000000001 |
| 3 | `order_id` | uuid | null |  |  | 70000000-0000-0000-0000-000000000002 |
| 4 | `order_version` | integer | null |  |  | 3 |
| 5 | `block_id` | uuid | null |  |  | NULL |
| 6 | `broker_id` | uuid | NOT NULL |  |  | 43000000-0000-0000-0000-000000000001 |
| 7 | `side` | text | NOT NULL |  |  | BUY |
| 8 | `quantity` | numeric(24,6) | NOT NULL |  |  | 600.000000 |
| 9 | `limit_price` | numeric(24,8) | null |  |  | NULL |
| 10 | `connection_id` | uuid | NOT NULL |  |  | 4b000000-0000-0000-0000-000000000001 |
| 11 | `idempotency_key` | text | NOT NULL |  |  | wf-1:send:1 |
| 12 | `client_reference` | text | NOT NULL |  |  | CL-1 |
| 13 | `ack_deadline` | timestamp with time zone | null |  |  | NULL |
| 14 | `delivery_state` | text | NOT NULL | `'READY'::text` |  | READY |
| 15 | `business_status` | text | NOT NULL | `'PENDING'::text` |  | CANCELLED |
| 16 | `approval_request_id` | uuid | null |  |  | f0000000-0000-0000-0000-00000000000b |
| 17 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:04.967499+05:30 |
| 18 | `created_by` | uuid | null | `platform.current_user_id()` |  | 10000000-0000-0000-0000-000000000002 |
| 19 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:04.970896+05:30 |
| 20 | `row_version` | integer | NOT NULL | `1` |  | 8 |

- **Primary key:** `PRIMARY KEY (tenant_id, broker_order_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, broker_id) REFERENCES execution.broker(tenant_id, broker_id)`
- **Unique and exclusion constraints:** `UNIQUE (tenant_id, broker_id, client_reference)`; `UNIQUE (tenant_id, idempotency_key)`
- **Other indexes:** none
- **Check constraints:** 6 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bump_version`, `platform.tg_instruction_keys_fixed`, `platform.tg_state_history`, `platform.tg_state_machine`

### `execution.broker_order_attempt`

| Attribute | Value |
| --- | --- |
| Purpose | Every send, ack, status query and decision (§3.5) *(source: DA-001 §4.9)* |
| First created in | DDL-002 |
| Time model | LOG *(insert-only, log-shaped (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `attempt_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `broker_order_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 4 | `action` | text | NOT NULL |  |  | EXAMPLE |
| 5 | `outcome` | text | NOT NULL |  |  | EXAMPLE |
| 6 | `idempotency_key` | text | NOT NULL |  |  | EXAMPLE |
| 7 | `client_reference` | text | NOT NULL |  |  | EXAMPLE |
| 8 | `detail` | text | null |  |  | NULL |
| 9 | `actor_user_id` | uuid | null | `platform.current_user_id()` |  | NULL |
| 10 | `attempted_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, attempt_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, broker_order_id) REFERENCES execution.broker_order(tenant_id, broker_order_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** `btree (tenant_id, broker_order_id, attempted_at)`
- **Check constraints:** 2 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`

### `execution.broker_order_business_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted move of the business state of `execution.broker_order` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-002 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `broker_order_id` | uuid | NOT NULL |  |  | 4a000000-0000-0000-0000-000000000001 |
| 3 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:04.96888+05:30 |
| 4 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 5 | `to_state` | text | NOT NULL |  |  | PENDING |
| 6 | `cause` | text | NOT NULL |  |  | CREATE |
| 7 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000002 |

- **Primary key:** `PRIMARY KEY (tenant_id, broker_order_id, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, broker_order_id) REFERENCES execution.broker_order(tenant_id, broker_order_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `execution.broker_order_business_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of execution.broker_order.business_status (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-002 |
| Time model | M3 *(transition table (rule T2))* |
| Tenant ownership | no tenant column — product-level list (DA-001 M3) |
| Effective date | none (system timestamps only) |
| Data classification | INTERNAL *(product-level list or record of this cell, no tenant data (rule C4))* |
| Retention class | PRODUCT_DEFINITION — period **[VAL — REG-001]** *(product-level list shipped with a release (rule R2))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 2 | `to_state` | text | NOT NULL |  |  | PENDING |
| 3 | `cause` | text | NOT NULL |  |  | CREATE |

- **Primary key:** `PRIMARY KEY (from_state, to_state, cause)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** none

### `execution.broker_order_delivery_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted move of the delivery state of `execution.broker_order` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-002 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `broker_order_id` | uuid | NOT NULL |  |  | 4a000000-0000-0000-0000-000000000001 |
| 3 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:04.970097+05:30 |
| 4 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 5 | `to_state` | text | NOT NULL |  |  | READY |
| 6 | `cause` | text | NOT NULL |  |  | CREATE |
| 7 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000002 |

- **Primary key:** `PRIMARY KEY (tenant_id, broker_order_id, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, broker_order_id) REFERENCES execution.broker_order(tenant_id, broker_order_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `execution.broker_order_delivery_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of execution.broker_order.delivery_state (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-002 |
| Time model | M3 *(transition table (rule T2))* |
| Tenant ownership | no tenant column — product-level list (DA-001 M3) |
| Effective date | none (system timestamps only) |
| Data classification | INTERNAL *(product-level list or record of this cell, no tenant data (rule C4))* |
| Retention class | PRODUCT_DEFINITION — period **[VAL — REG-001]** *(product-level list shipped with a release (rule R2))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 2 | `to_state` | text | NOT NULL |  |  | READY |
| 3 | `cause` | text | NOT NULL |  |  | CREATE |

- **Primary key:** `PRIMARY KEY (from_state, to_state, cause)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** none

### `execution.broker_version`

| Attribute | Value |
| --- | --- |
| Purpose | Versions of `execution.broker` (anchor and versions, DA-001 §3.1) *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-002 |
| Time model | BT *(bi-temporal triggers (rule T5))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `valid_period` (business validity); `recorded_at` / `superseded_at` (system time) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `broker_id` | uuid | NOT NULL |  |  | 43000000-0000-0000-0000-000000000001 |
| 3 | `valid_period` | daterange | NOT NULL |  |  | [2026-01-01,) |
| 4 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:04.863854+05:30 |
| 5 | `superseded_at` | timestamp with time zone | null |  |  | NULL |
| 6 | `empanelment_status` | text | NOT NULL |  |  | EMPANELLED |
| 7 | `segments` | text[] | NOT NULL | `'{}'::text[]` |  | [] |
| 8 | `approval_request_id` | uuid | NOT NULL |  |  | f0000000-0000-0000-0000-000000000003 |

- **Primary key:** `PRIMARY KEY (tenant_id, broker_id, valid_period, recorded_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, broker_id) REFERENCES execution.broker(tenant_id, broker_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING gist (tenant_id WITH =, broker_id WITH =, valid_period WITH &&) WHERE ((superseded_at IS NULL)) DEFERRABLE INITIALLY DEFERRED`
- **Other indexes:** none
- **Check constraints:** 2 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_guard`, `platform.tg_bt_stamp`, `platform.tg_bt_supersede`

### `execution.broker_version_closure`

| Attribute | Value |
| --- | --- |
| Purpose | Ends (END) or retracts (RETRACT) versions of execution.broker_version, with who, when, why and under which request (DA-001 §11, BT-3, BT-4, D-76). Insert-only. *(source: table comment in the DDL)* |
| First created in | DDL-002 |
| Time model | IO *(BT closure rows, D-76 (rule T4))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `end_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `broker_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `closure_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 00000000-0000-4000-8000-000000000001 |
| 4 | `closure_kind` | text | NOT NULL |  |  | EXAMPLE |
| 5 | `end_date` | date | null |  |  | NULL |
| 6 | `target_valid_period` | daterange | null |  |  | NULL |
| 7 | `target_recorded_at` | timestamp with time zone | null |  |  | NULL |
| 8 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |
| 9 | `closing_xact` | xid8 | NOT NULL | `pg_current_xact_id()` |  | … |
| 10 | `closed_by` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 11 | `request_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 12 | `reason` | text | NOT NULL |  |  | EXAMPLE |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, closure_id)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** `btree (tenant_id, broker_id, recorded_at)`
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_close`, `platform.tg_bt_closure_stamp`, `platform.tg_immutable`

### `execution.brokerage_rate`

| Attribute | Value |
| --- | --- |
| Purpose | Broker limits and brokerage rate schedules, versioned *(source: DA-001 §4.9)* |
| First created in | DDL-002 |
| Time model | BT *(bi-temporal triggers (rule T5))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `valid_period` (business validity); `recorded_at` / `superseded_at` (system time) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `broker_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `instrument_class` | text | NOT NULL |  |  | EXAMPLE |
| 4 | `valid_period` | daterange | NOT NULL |  |  | [2026-04-01,) |
| 5 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |
| 6 | `superseded_at` | timestamp with time zone | null |  |  | NULL |
| 7 | `rate_pct` | numeric(12,8) | NOT NULL |  |  | 1.00000000 |
| 8 | `approval_request_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, broker_id, instrument_class, valid_period, recorded_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, broker_id) REFERENCES execution.broker(tenant_id, broker_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING gist (tenant_id WITH =, broker_id WITH =, instrument_class WITH =, valid_period WITH &&) WHERE ((superseded_at IS NULL)) DEFERRABLE INITIALLY DEFERRED`
- **Other indexes:** none
- **Check constraints:** 2 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_guard`, `platform.tg_bt_stamp`, `platform.tg_bt_supersede`

### `execution.brokerage_rate_closure`

| Attribute | Value |
| --- | --- |
| Purpose | Ends (END) or retracts (RETRACT) versions of execution.brokerage_rate, with who, when, why and under which request (DA-001 §11, BT-3, BT-4, D-76). Insert-only. *(source: table comment in the DDL)* |
| First created in | DDL-002 |
| Time model | IO *(BT closure rows, D-76 (rule T4))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `end_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `broker_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `instrument_class` | text | NOT NULL |  |  | EXAMPLE |
| 4 | `closure_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 00000000-0000-4000-8000-000000000001 |
| 5 | `closure_kind` | text | NOT NULL |  |  | EXAMPLE |
| 6 | `end_date` | date | null |  |  | NULL |
| 7 | `target_valid_period` | daterange | null |  |  | NULL |
| 8 | `target_recorded_at` | timestamp with time zone | null |  |  | NULL |
| 9 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |
| 10 | `closing_xact` | xid8 | NOT NULL | `pg_current_xact_id()` |  | … |
| 11 | `closed_by` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 12 | `request_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 13 | `reason` | text | NOT NULL |  |  | EXAMPLE |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, closure_id)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** `btree (tenant_id, broker_id, instrument_class, recorded_at)`
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_close`, `platform.tg_bt_closure_stamp`, `platform.tg_immutable`

### `execution.contract_note`

| Attribute | Value |
| --- | --- |
| Purpose | Contract notes received (document link and parsed fields) *(source: DA-001 §4.9)* |
| First created in | DDL-002 |
| Time model | IO *(insert-only trigger (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `trade_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `contract_note_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `broker_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 4 | `contract_note_no` | text | NOT NULL |  |  | EXAMPLE |
| 5 | `revision_no` | integer | NOT NULL | `1` |  | 1 |
| 6 | `trade_date` | date | NOT NULL |  |  | 2026-11-30 |
| 7 | `document_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 8 | `gross_amount` | numeric(24,4) | null |  |  | 1.0000 |
| 9 | `total_charges` | numeric(24,4) | null |  |  | 1.0000 |
| 10 | `net_amount` | numeric(24,4) | null |  |  | 1.0000 |
| 11 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |
| 12 | `load_run_id` | uuid | null |  |  | NULL |
| 13 | `source_system` | text | NOT NULL | `'AMC_OS_MANUAL'::text` |  | EXAMPLE |
| 14 | `source_record_ref` | text | null |  |  | NULL |
| 15 | `source_as_of` | timestamp with time zone | null |  |  | NULL |
| 16 | `licence_tag` | text | null |  |  | NULL |
| 17 | `data_classification` | text | NOT NULL | `'INTERNAL'::text` |  | EXAMPLE |
| 18 | `approval_request_id` | uuid | null |  |  | NULL |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, contract_note_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, broker_id) REFERENCES execution.broker(tenant_id, broker_id)`; `FOREIGN KEY (tenant_id, load_run_id) REFERENCES execution.load_run(tenant_id, load_run_id)`
- **Unique and exclusion constraints:** `UNIQUE (tenant_id, broker_id, contract_note_no, trade_date, revision_no)`
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`, `platform.tg_load_run_open`

### `execution.contract_note_match`

| Attribute | Value |
| --- | --- |
| Purpose | Result of matching a contract note with trades and expected charges *(source: DA-001 §4.9)* |
| First created in | DDL-002 |
| Time model | IO *(insert-only trigger (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `match_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `contract_note_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 4 | `trade_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 5 | `outcome` | text | NOT NULL |  |  | EXAMPLE |
| 6 | `difference_amount` | numeric(24,4) | null |  |  | 1.0000 |
| 7 | `matcher_version` | text | NOT NULL |  |  | EXAMPLE |
| 8 | `matched_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, match_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, contract_note_id) REFERENCES execution.contract_note(tenant_id, contract_note_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 1 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`

### `execution.external_trade_evidence`

| Attribute | Value |
| --- | --- |
| Purpose | Links to evidence for trades done outside the OMS *(source: DA-001 §4.9)* |
| First created in | DDL-002 |
| Time model | IO *(insert-only trigger (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `evidence_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `trade_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 4 | `evidence_kind` | text | NOT NULL |  |  | EXAMPLE |
| 5 | `document_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 6 | `captured_by` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 7 | `captured_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, evidence_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`, `platform.tg_set_actor`

### `execution.fill`

| Attribute | Value |
| --- | --- |
| Purpose | Executions from the broker *(source: DA-001 §4.9)* |
| First created in | DDL-000 |
| Time model | IO *(insert-only, log-shaped (rule T8); IO / LOG split as DA-001)* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | RANGE (executed_at); 3 partitions in the reference database after the DBT run (partition plan: DBE-002, Step 19) |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `executed_at` | timestamp with time zone | NOT NULL |  |  | 2026-11-30T10:00:00+05:30 |
| 3 | `fill_id` | uuid | NOT NULL | `gen_random_uuid()` |  | b3770b05-0acb-4072-8eab-2fe819056854 |
| 4 | `broker_exec_id` | text | NOT NULL |  |  | EX-1 |
| 5 | `broker_code` | text | NOT NULL |  |  | BRK1 |
| 6 | `order_id` | uuid | NOT NULL |  |  | 70000000-0000-0000-0000-000000000002 |
| 7 | `block_id` | uuid | null |  |  | NULL |
| 8 | `exchange` | text | null |  |  | NULL |
| 9 | `quantity` | numeric(24,6) | NOT NULL |  |  | 100.000000 |
| 10 | `price` | numeric(24,8) | NOT NULL |  |  | 1489.50000000 |
| 11 | `raw_message_ref` | text | null |  |  | NULL |
| 12 | `broker_order_id` | uuid | null |  |  | NULL |

- **Primary key:** `PRIMARY KEY (tenant_id, executed_at, fill_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, broker_order_id) REFERENCES execution.broker_order(tenant_id, broker_order_id)`
- **Unique and exclusion constraints:** `UNIQUE (tenant_id, executed_at, broker_code, broker_exec_id)`
- **Other indexes:** `btree (tenant_id, order_id)`
- **Check constraints:** 2 (see the DDL)
- **Triggers (rules enforced in the database):** `execution.tg_fill_dedup`, `platform.tg_immutable`

### `execution.fill_dedup_key`

| Attribute | Value |
| --- | --- |
| Purpose | One row per `(broker_code, broker_exec_id)`; stops the same report being stored twice across partitions *(source: DA-001 §4.9)* |
| First created in | DDL-002 |
| Time model | IO *(insert-only trigger (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `broker_code` | text | NOT NULL |  |  | BRK1 |
| 3 | `broker_exec_id` | text | NOT NULL |  |  | EX-1 |
| 4 | `executed_at` | timestamp with time zone | NOT NULL |  |  | 2026-11-30T10:00:00+05:30 |
| 5 | `fill_id` | uuid | NOT NULL |  |  | b3770b05-0acb-4072-8eab-2fe819056854 |
| 6 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:04.964909+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, broker_code, broker_exec_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, executed_at, fill_id) REFERENCES execution.fill(tenant_id, executed_at, fill_id) DEFERRABLE INITIALLY DEFERRED`; `FOREIGN KEY (tenant_id, executed_at, fill_id) REFERENCES execution.fill_2026_11(tenant_id, executed_at, fill_id) DEFERRABLE INITIALLY DEFERRED`; `FOREIGN KEY (tenant_id, executed_at, fill_id) REFERENCES execution.fill_2026_12(tenant_id, executed_at, fill_id) DEFERRABLE INITIALLY DEFERRED`; `FOREIGN KEY (tenant_id, executed_at, fill_id) REFERENCES execution.fill_default(tenant_id, executed_at, fill_id) DEFERRABLE INITIALLY DEFERRED`
- **Unique and exclusion constraints:** `UNIQUE (tenant_id, executed_at, fill_id)`
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`, `platform.tg_written_by_trigger_only`

### `execution.load_run`

| Attribute | Value |
| --- | --- |
| Purpose | Provenance of broker loads (§3.3) *(source: DA-001 §4.9)* |
| First created in | DDL-002 |
| Time model | MU *(no insert-only, state or version trigger (rule T10); DA-001 §4.9 says IO — see DBE-001 §7)* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `business_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | RAW_INBOUND — period **[VAL — REG-001]** *(provenance or raw inbound / outbound file (rule R4))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `load_run_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `inbound_file_id` | uuid | null |  |  | NULL |
| 4 | `message_session_ref` | text | null |  |  | NULL |
| 5 | `adapter_name` | text | NOT NULL |  |  | EXAMPLE |
| 6 | `adapter_version` | text | NOT NULL |  |  | EXAMPLE |
| 7 | `canonical_family` | text | NOT NULL |  |  | EXAMPLE |
| 8 | `business_date` | date | NOT NULL |  |  | 2026-11-30 |
| 9 | `started_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-11-30T10:00:00+00:00 |
| 10 | `finished_at` | timestamp with time zone | null |  |  | NULL |
| 11 | `rows_loaded` | integer | null |  |  | NULL |
| 12 | `rows_quarantined` | integer | null |  |  | NULL |
| 13 | `status` | text | NOT NULL | `'RUNNING'::text` |  | EXAMPLE |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, load_run_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_load_run_guard`

### `execution.raw_message`

| Attribute | Value |
| --- | --- |
| Purpose | Raw FIX and broker messages, unchanged *(source: DA-001 §4.9)* |
| First created in | DDL-002 |
| Time model | LOG *(insert-only, log-shaped (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | RAW_INBOUND — period **[VAL — REG-001]** *(provenance or raw inbound / outbound file (rule R4))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | RANGE (received_at); 3 partitions in the reference database after the DBT run (partition plan: DBE-002, Step 19) |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `received_at` | timestamp with time zone | NOT NULL |  |  | 2026-11-30T10:00:00+00:00 |
| 3 | `message_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 00000000-0000-4000-8000-000000000001 |
| 4 | `connection_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 5 | `session_ref` | text | null |  |  | NULL |
| 6 | `direction` | text | NOT NULL |  |  | EXAMPLE |
| 7 | `message_type` | text | NOT NULL |  |  | EXAMPLE |
| 8 | `provider_message_id` | text | null |  |  | NULL |
| 9 | `body_ref` | text | NOT NULL |  |  | EXAMPLE |
| 10 | `body_sha256` | bytea | NOT NULL |  |  | (bytea) |
| 11 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, received_at, message_id)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** `btree (tenant_id, connection_id, received_at)`
- **Check constraints:** 2 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`

### `execution.trade_charge_rate`

| Attribute | Value |
| --- | --- |
| Purpose | STT, stamp duty, GST and exchange-fee rates, maker Operations, checker Compliance (D-29, T6) *(source: DA-001 §4.9)* |
| First created in | DDL-002 |
| Time model | BT *(bi-temporal triggers (rule T5))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `valid_period` (business validity); `recorded_at` / `superseded_at` (system time) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `charge_type` | text | NOT NULL |  |  | EXAMPLE |
| 3 | `instrument_class` | text | NOT NULL |  |  | EXAMPLE |
| 4 | `side` | text | NOT NULL |  |  | EXAMPLE |
| 5 | `valid_period` | daterange | NOT NULL |  |  | [2026-04-01,) |
| 6 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |
| 7 | `superseded_at` | timestamp with time zone | null |  |  | NULL |
| 8 | `rate_pct` | numeric(12,8) | NOT NULL |  |  | 1.00000000 |
| 9 | `approval_request_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, charge_type, instrument_class, side, valid_period, recorded_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING gist (tenant_id WITH =, charge_type WITH =, instrument_class WITH =, side WITH =, valid_period WITH &&) WHERE ((superseded_at IS NULL)) DEFERRABLE INITIALLY DEFERRED`
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_guard`, `platform.tg_bt_stamp`, `platform.tg_bt_supersede`

### `execution.trade_charge_rate_closure`

| Attribute | Value |
| --- | --- |
| Purpose | Ends (END) or retracts (RETRACT) versions of execution.trade_charge_rate, with who, when, why and under which request (DA-001 §11, BT-3, BT-4, D-76). Insert-only. *(source: table comment in the DDL)* |
| First created in | DDL-002 |
| Time model | IO *(BT closure rows, D-76 (rule T4))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `end_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `charge_type` | text | NOT NULL |  |  | EXAMPLE |
| 3 | `instrument_class` | text | NOT NULL |  |  | EXAMPLE |
| 4 | `side` | text | NOT NULL |  |  | EXAMPLE |
| 5 | `closure_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 00000000-0000-4000-8000-000000000001 |
| 6 | `closure_kind` | text | NOT NULL |  |  | EXAMPLE |
| 7 | `end_date` | date | null |  |  | NULL |
| 8 | `target_valid_period` | daterange | null |  |  | NULL |
| 9 | `target_recorded_at` | timestamp with time zone | null |  |  | NULL |
| 10 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |
| 11 | `closing_xact` | xid8 | NOT NULL | `pg_current_xact_id()` |  | … |
| 12 | `closed_by` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 13 | `request_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 14 | `reason` | text | NOT NULL |  |  | EXAMPLE |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, closure_id)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** `btree (tenant_id, charge_type, instrument_class, side, recorded_at)`
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_close`, `platform.tg_bt_closure_stamp`, `platform.tg_immutable`

### `execution.trade_exception`

| Attribute | Value |
| --- | --- |
| Purpose | Trade exceptions and breaks queue (event `TRADE_EXCEPTION_RAISED`) *(source: DA-001 §4.9)* |
| First created in | DDL-002 |
| Time model | SM *(state-machine trigger (rule T7))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `break_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `trade_id` | uuid | null |  |  | NULL |
| 4 | `contract_note_id` | uuid | null |  |  | NULL |
| 5 | `exception_type` | text | NOT NULL |  |  | EXAMPLE |
| 6 | `description` | text | NOT NULL |  |  | EXAMPLE |
| 7 | `owner_user_id` | uuid | null |  |  | NULL |
| 8 | `state` | text | NOT NULL | `'OPEN'::text` |  | EXAMPLE |
| 9 | `resolution` | text | null |  |  | NULL |
| 10 | `raised_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |
| 11 | `resolved_at` | timestamp with time zone | null |  |  | NULL |
| 12 | `created_by` | uuid | null | `platform.current_user_id()` |  | NULL |
| 13 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-11-30T10:00:00+00:00 |
| 14 | `row_version` | integer | NOT NULL | `1` |  | 1 |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, break_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, contract_note_id) REFERENCES execution.contract_note(tenant_id, contract_note_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** `btree (tenant_id, state) WHERE (state <> 'RESOLVED'::text)`
- **Check constraints:** 2 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bump_version`, `platform.tg_state_history`, `platform.tg_state_machine`

### `execution.trade_exception_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `execution.trade_exception` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-002 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `break_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |
| 4 | `from_state` | text | NOT NULL |  |  | EXAMPLE |
| 5 | `to_state` | text | NOT NULL |  |  | EXAMPLE |
| 6 | `cause` | text | NOT NULL |  |  | EXAMPLE |
| 7 | `changed_by` | uuid | null |  |  | NULL |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, break_id, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, break_id) REFERENCES execution.trade_exception(tenant_id, break_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `execution.trade_exception_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of execution.trade_exception.state (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-002 |
| Time model | M3 *(transition table (rule T2))* |
| Tenant ownership | no tenant column — product-level list (DA-001 M3) |
| Effective date | none (system timestamps only) |
| Data classification | INTERNAL *(product-level list or record of this cell, no tenant data (rule C4))* |
| Retention class | PRODUCT_DEFINITION — period **[VAL — REG-001]** *(product-level list shipped with a release (rule R2))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 2 | `to_state` | text | NOT NULL |  |  | OPEN |
| 3 | `cause` | text | NOT NULL |  |  | CREATE |

- **Primary key:** `PRIMARY KEY (from_state, to_state, cause)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** none

## settlement

### `settlement.fail`

| Attribute | Value |
| --- | --- |
| Purpose | Failed settlement: reason, owner, ageing, penalty, close-out *(source: DA-001 §4.10)* |
| First created in | DDL-002 |
| Time model | SM *(state-machine trigger (rule T7))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `failed_on`, `closed_on` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `fail_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `trade_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 4 | `reason_code` | text | NOT NULL |  |  | EXAMPLE |
| 5 | `failed_on` | date | NOT NULL |  |  | 2026-11-30 |
| 6 | `owner_user_id` | uuid | null |  |  | NULL |
| 7 | `penalty_amount` | numeric(24,4) | null |  |  | 1.0000 |
| 8 | `state` | text | NOT NULL | `'OPEN'::text` |  | EXAMPLE |
| 9 | `close_outcome` | text | null |  |  | NULL |
| 10 | `closed_on` | date | null |  |  | NULL |
| 11 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-11-30T10:00:00+00:00 |
| 12 | `created_by` | uuid | null | `platform.current_user_id()` |  | NULL |
| 13 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-11-30T10:00:00+00:00 |
| 14 | `row_version` | integer | NOT NULL | `1` |  | 1 |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, fail_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, trade_id) REFERENCES settlement.trade(tenant_id, trade_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** `btree (tenant_id, trade_id) WHERE (state <> 'CLOSED'::text)`
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bump_version`, `platform.tg_state_history`, `platform.tg_state_machine`

### `settlement.fail_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `settlement.fail` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-002 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `fail_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |
| 4 | `from_state` | text | NOT NULL |  |  | EXAMPLE |
| 5 | `to_state` | text | NOT NULL |  |  | EXAMPLE |
| 6 | `cause` | text | NOT NULL |  |  | EXAMPLE |
| 7 | `changed_by` | uuid | null |  |  | NULL |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, fail_id, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, fail_id) REFERENCES settlement.fail(tenant_id, fail_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `settlement.fail_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of settlement.fail.state (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-002 |
| Time model | M3 *(transition table (rule T2))* |
| Tenant ownership | no tenant column — product-level list (DA-001 M3) |
| Effective date | none (system timestamps only) |
| Data classification | INTERNAL *(product-level list or record of this cell, no tenant data (rule C4))* |
| Retention class | PRODUCT_DEFINITION — period **[VAL — REG-001]** *(product-level list shipped with a release (rule R2))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 2 | `to_state` | text | NOT NULL |  |  | OPEN |
| 3 | `cause` | text | NOT NULL |  |  | CREATE |

- **Primary key:** `PRIMARY KEY (from_state, to_state, cause)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** none

### `settlement.holding_statement`

| Attribute | Value |
| --- | --- |
| Purpose | Custodian, depository and bank holdings and cash statements as loaded (reconciled by Operations) *(source: DA-001 §4.10)* |
| First created in | DDL-002 |
| Time model | IO *(insert-only, log-shaped (rule T8); IO / LOG split as DA-001)* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `statement_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | RANGE (statement_date); 3 partitions in the reference database after the DBT run (partition plan: DBE-002, Step 19) |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `statement_date` | date | NOT NULL |  |  | 2026-11-30 |
| 3 | `statement_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 00000000-0000-4000-8000-000000000001 |
| 4 | `account_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 5 | `statement_kind` | text | NOT NULL |  |  | EXAMPLE |
| 6 | `security_id` | uuid | null |  |  | NULL |
| 7 | `quantity` | numeric(24,6) | null |  |  | 1.000000 |
| 8 | `amount` | numeric(24,4) | null |  |  | 1.0000 |
| 9 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |
| 10 | `load_run_id` | uuid | null |  |  | NULL |
| 11 | `source_system` | text | NOT NULL | `'AMC_OS_MANUAL'::text` |  | EXAMPLE |
| 12 | `source_record_ref` | text | null |  |  | NULL |
| 13 | `source_as_of` | timestamp with time zone | null |  |  | NULL |
| 14 | `licence_tag` | text | null |  |  | NULL |
| 15 | `data_classification` | text | NOT NULL | `'INTERNAL'::text` |  | EXAMPLE |
| 16 | `approval_request_id` | uuid | null |  |  | NULL |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, statement_date, statement_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, account_id) REFERENCES settlement.scheme_bank_account(tenant_id, account_id)`; `FOREIGN KEY (tenant_id, security_id) REFERENCES master.security(tenant_id, security_id)`; `FOREIGN KEY (tenant_id, load_run_id) REFERENCES settlement.load_run(tenant_id, load_run_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`, `platform.tg_load_run_open`

### `settlement.instruction`

| Attribute | Value |
| --- | --- |
| Purpose | Instruction to the custodian, with delivery and business status (§3.5) *(source: DA-001 §4.10)* |
| First created in | DDL-000 |
| Time model | SM *(state-machine trigger (rule T7))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `instruction_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 4f000000-0000-0000-0000-000000000001 |
| 3 | `trade_id` | uuid | NOT NULL |  |  | 44000000-0000-0000-0000-000000000001 |
| 4 | `custodian_code` | text | NOT NULL |  |  | CUST1 |
| 5 | `message_type` | text | NOT NULL |  |  | MT541 |
| 6 | `client_reference` | text | NOT NULL |  |  | SI-1 |
| 7 | `sent_at` | timestamp with time zone | null |  |  | NULL |
| 8 | `status_reason` | text | null |  |  | NULL |
| 9 | `ssi_id` | uuid | null |  |  | NULL |
| 10 | `connection_id` | uuid | NOT NULL |  |  | 9ab28fe6-e9f3-4acc-9085-8823a6eef0c4 |
| 11 | `idempotency_key` | text | NOT NULL |  |  | wf-s:send:1 |
| 12 | `ack_deadline` | timestamp with time zone | null |  |  | NULL |
| 13 | `delivery_state` | text | NOT NULL | `'READY'::text` |  | READY |
| 14 | `business_status` | text | NOT NULL | `'PENDING'::text` |  | CANCELLED |
| 15 | `approval_request_id` | uuid | NOT NULL |  |  | f0000000-0000-0000-0000-00000000000d |
| 16 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:04.984467+05:30 |
| 17 | `created_by` | uuid | null | `platform.current_user_id()` |  | 10000000-0000-0000-0000-000000000002 |
| 18 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:04.984467+05:30 |
| 19 | `row_version` | integer | NOT NULL | `1` |  | 2 |

- **Primary key:** `PRIMARY KEY (tenant_id, instruction_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, ssi_id) REFERENCES settlement.ssi(tenant_id, ssi_id)`; `FOREIGN KEY (tenant_id, trade_id) REFERENCES settlement.trade(tenant_id, trade_id)`
- **Unique and exclusion constraints:** `UNIQUE (tenant_id, idempotency_key)`; `UNIQUE (tenant_id, custodian_code, client_reference)`
- **Other indexes:** none
- **Check constraints:** 1 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bump_version`, `platform.tg_instruction_keys_fixed`, `platform.tg_state_history`, `platform.tg_state_machine`, `settlement.tg_valid_on_date`

### `settlement.instruction_attempt`

| Attribute | Value |
| --- | --- |
| Purpose | Attempt log (§3.5) *(source: DA-001 §4.10)* |
| First created in | DDL-002 |
| Time model | LOG *(insert-only, log-shaped (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `attempt_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `instruction_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 4 | `action` | text | NOT NULL |  |  | EXAMPLE |
| 5 | `outcome` | text | NOT NULL |  |  | EXAMPLE |
| 6 | `idempotency_key` | text | NOT NULL |  |  | EXAMPLE |
| 7 | `client_reference` | text | NOT NULL |  |  | EXAMPLE |
| 8 | `detail` | text | null |  |  | NULL |
| 9 | `actor_user_id` | uuid | null | `platform.current_user_id()` |  | NULL |
| 10 | `attempted_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, attempt_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, instruction_id) REFERENCES settlement.instruction(tenant_id, instruction_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** `btree (tenant_id, instruction_id, attempted_at)`
- **Check constraints:** 2 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`

### `settlement.instruction_business_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted move of the business state of `settlement.instruction` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-002 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `instruction_id` | uuid | NOT NULL |  |  | 4f000000-0000-0000-0000-000000000001 |
| 3 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:04.987956+05:30 |
| 4 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 5 | `to_state` | text | NOT NULL |  |  | PENDING |
| 6 | `cause` | text | NOT NULL |  |  | CREATE |
| 7 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000002 |

- **Primary key:** `PRIMARY KEY (tenant_id, instruction_id, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, instruction_id) REFERENCES settlement.instruction(tenant_id, instruction_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `settlement.instruction_business_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of settlement.instruction.business_status (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-002 |
| Time model | M3 *(transition table (rule T2))* |
| Tenant ownership | no tenant column — product-level list (DA-001 M3) |
| Effective date | none (system timestamps only) |
| Data classification | INTERNAL *(product-level list or record of this cell, no tenant data (rule C4))* |
| Retention class | PRODUCT_DEFINITION — period **[VAL — REG-001]** *(product-level list shipped with a release (rule R2))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 2 | `to_state` | text | NOT NULL |  |  | PENDING |
| 3 | `cause` | text | NOT NULL |  |  | CREATE |

- **Primary key:** `PRIMARY KEY (from_state, to_state, cause)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** none

### `settlement.instruction_delivery_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted move of the delivery state of `settlement.instruction` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-002 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `instruction_id` | uuid | NOT NULL |  |  | 4f000000-0000-0000-0000-000000000001 |
| 3 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:04.988747+05:30 |
| 4 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 5 | `to_state` | text | NOT NULL |  |  | READY |
| 6 | `cause` | text | NOT NULL |  |  | CREATE |
| 7 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000002 |

- **Primary key:** `PRIMARY KEY (tenant_id, instruction_id, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, instruction_id) REFERENCES settlement.instruction(tenant_id, instruction_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `settlement.instruction_delivery_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of settlement.instruction.delivery_state (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-002 |
| Time model | M3 *(transition table (rule T2))* |
| Tenant ownership | no tenant column — product-level list (DA-001 M3) |
| Effective date | none (system timestamps only) |
| Data classification | INTERNAL *(product-level list or record of this cell, no tenant data (rule C4))* |
| Retention class | PRODUCT_DEFINITION — period **[VAL — REG-001]** *(product-level list shipped with a release (rule R2))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 2 | `to_state` | text | NOT NULL |  |  | READY |
| 3 | `cause` | text | NOT NULL |  |  | CREATE |

- **Primary key:** `PRIMARY KEY (from_state, to_state, cause)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** none

### `settlement.instruction_effect`

| Attribute | Value |
| --- | --- |
| Purpose | Which settlement move each instruction status causes; one row per status column and value (DM-10) *(source: DA-001 §4.10)* |
| First created in | DDL-002 |
| Time model | VR *(DA-001 §4.10; product-level table without tenant column (M3))* |
| Tenant ownership | no tenant column — product-level list (DA-001 M3) |
| Effective date | none (system timestamps only) |
| Data classification | INTERNAL *(product-level list or record of this cell, no tenant data (rule C4))* |
| Retention class | PRODUCT_DEFINITION — period **[VAL — REG-001]** *(product-level list shipped with a release (rule R2))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `status_kind` | text | NOT NULL |  |  | DELIVERY |
| 2 | `status_value` | text | NOT NULL |  |  | SENT |
| 3 | `settlement_to_state` | text | NOT NULL |  |  | INSTRUCTED |

- **Primary key:** `PRIMARY KEY (status_kind, status_value)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 1 (see the DDL)
- **Triggers (rules enforced in the database):** none

### `settlement.load_run`

| Attribute | Value |
| --- | --- |
| Purpose | Provenance (§3.3) *(source: DA-001 §4.10)* |
| First created in | DDL-002 |
| Time model | MU *(no insert-only, state or version trigger (rule T10); DA-001 §4.10 says IO — see DBE-001 §7)* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `business_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | RAW_INBOUND — period **[VAL — REG-001]** *(provenance or raw inbound / outbound file (rule R4))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `load_run_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `inbound_file_id` | uuid | null |  |  | NULL |
| 4 | `message_session_ref` | text | null |  |  | NULL |
| 5 | `adapter_name` | text | NOT NULL |  |  | EXAMPLE |
| 6 | `adapter_version` | text | NOT NULL |  |  | EXAMPLE |
| 7 | `canonical_family` | text | NOT NULL |  |  | EXAMPLE |
| 8 | `business_date` | date | NOT NULL |  |  | 2026-11-30 |
| 9 | `started_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-11-30T10:00:00+00:00 |
| 10 | `finished_at` | timestamp with time zone | null |  |  | NULL |
| 11 | `rows_loaded` | integer | null |  |  | NULL |
| 12 | `rows_quarantined` | integer | null |  |  | NULL |
| 13 | `status` | text | NOT NULL | `'RUNNING'::text` |  | EXAMPLE |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, load_run_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_load_run_guard`

### `settlement.obligation`

| Attribute | Value |
| --- | --- |
| Purpose | Gross and net obligations per clearing cycle *(source: DA-001 §4.10)* |
| First created in | DDL-002 |
| Time model | IO *(insert-only trigger (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `settlement_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `obligation_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `scheme_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 4 | `market` | text | NOT NULL |  |  | EXAMPLE |
| 5 | `clearing_cycle` | text | NOT NULL |  |  | EXAMPLE |
| 6 | `settlement_date` | date | NOT NULL |  |  | 2026-11-30 |
| 7 | `obligation_kind` | text | NOT NULL |  |  | EXAMPLE |
| 8 | `security_id` | uuid | null |  |  | NULL |
| 9 | `quantity` | numeric(24,6) | null |  |  | 1.000000 |
| 10 | `direction` | text | NOT NULL |  |  | EXAMPLE |
| 11 | `gross_amount` | numeric(24,4) | null |  |  | 1.0000 |
| 12 | `net_amount` | numeric(24,4) | null |  |  | 1.0000 |
| 13 | `supersedes_obligation_id` | uuid | null |  |  | NULL |
| 14 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |
| 15 | `load_run_id` | uuid | null |  |  | NULL |
| 16 | `source_system` | text | NOT NULL | `'AMC_OS_MANUAL'::text` |  | EXAMPLE |
| 17 | `source_record_ref` | text | null |  |  | NULL |
| 18 | `source_as_of` | timestamp with time zone | null |  |  | NULL |
| 19 | `licence_tag` | text | null |  |  | NULL |
| 20 | `data_classification` | text | NOT NULL | `'INTERNAL'::text` |  | EXAMPLE |
| 21 | `approval_request_id` | uuid | null |  |  | NULL |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, obligation_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, scheme_id) REFERENCES product.scheme(tenant_id, scheme_id)`; `FOREIGN KEY (tenant_id, security_id) REFERENCES master.security(tenant_id, security_id)`; `FOREIGN KEY (tenant_id, supersedes_obligation_id) REFERENCES settlement.obligation(tenant_id, obligation_id)`; `FOREIGN KEY (tenant_id, load_run_id) REFERENCES settlement.load_run(tenant_id, load_run_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** `btree (tenant_id, supersedes_obligation_id) WHERE (supersedes_obligation_id IS NOT NULL)`
- **Check constraints:** 6 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`, `platform.tg_load_run_open`

### `settlement.payment_instruction`

| Attribute | Value |
| --- | --- |
| Purpose | Funding payments where routed through AMC OS, with A2 states *(source: DA-001 §4.10)* |
| First created in | DDL-002 |
| Time model | SM *(state-machine trigger (rule T7))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `value_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `payment_instruction_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 4f000000-0000-0000-0000-000000000002 |
| 3 | `obligation_id` | uuid | null |  |  | NULL |
| 4 | `account_id` | uuid | NOT NULL |  |  | 4d000000-0000-0000-0000-000000000002 |
| 5 | `amount` | numeric(24,4) | NOT NULL |  |  | 1000.0000 |
| 6 | `currency_code` | character(3) | NOT NULL | `'INR'::bpchar` |  | INR |
| 7 | `value_date` | date | NOT NULL |  |  | 2026-11-25 |
| 8 | `beneficiary_ssi_id` | uuid | null |  |  | NULL |
| 9 | `connection_id` | uuid | NOT NULL |  |  | 84d317b9-c55a-42d6-8b35-ad03d1f17bcf |
| 10 | `idempotency_key` | text | NOT NULL |  |  | wf-p:send:2 |
| 11 | `client_reference` | text | NOT NULL |  |  | PAY-2 |
| 12 | `ack_deadline` | timestamp with time zone | null |  |  | NULL |
| 13 | `delivery_state` | text | NOT NULL | `'READY'::text` |  | READY |
| 14 | `business_status` | text | NOT NULL | `'PENDING'::text` |  | CANCELLED |
| 15 | `status_reason` | text | null |  |  | NULL |
| 16 | `sent_at` | timestamp with time zone | null |  |  | NULL |
| 17 | `approval_request_id` | uuid | NOT NULL |  |  | f0000000-0000-0000-0000-00000000000f |
| 18 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:04.992173+05:30 |
| 19 | `created_by` | uuid | null | `platform.current_user_id()` |  | 10000000-0000-0000-0000-000000000002 |
| 20 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.002809+05:30 |
| 21 | `row_version` | integer | NOT NULL | `1` |  | 2 |

- **Primary key:** `PRIMARY KEY (tenant_id, payment_instruction_id)`
- **Foreign keys:** `FOREIGN KEY (currency_code) REFERENCES master.currency(currency_code)`; `FOREIGN KEY (tenant_id, account_id) REFERENCES settlement.scheme_bank_account(tenant_id, account_id)`; `FOREIGN KEY (tenant_id, beneficiary_ssi_id) REFERENCES settlement.ssi(tenant_id, ssi_id)`; `FOREIGN KEY (tenant_id, obligation_id) REFERENCES settlement.obligation(tenant_id, obligation_id)`
- **Unique and exclusion constraints:** `UNIQUE (tenant_id, connection_id, client_reference)`; `UNIQUE (tenant_id, idempotency_key)`
- **Other indexes:** none
- **Check constraints:** 2 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bump_version`, `platform.tg_instruction_keys_fixed`, `platform.tg_state_history`, `platform.tg_state_machine`, `settlement.tg_valid_on_date`

### `settlement.payment_instruction_attempt`

| Attribute | Value |
| --- | --- |
| Purpose | Attempt log (§3.5) *(source: DA-001 §4.10)* |
| First created in | DDL-002 |
| Time model | LOG *(insert-only, log-shaped (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `attempt_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `payment_instruction_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 4 | `action` | text | NOT NULL |  |  | EXAMPLE |
| 5 | `outcome` | text | NOT NULL |  |  | EXAMPLE |
| 6 | `idempotency_key` | text | NOT NULL |  |  | EXAMPLE |
| 7 | `client_reference` | text | NOT NULL |  |  | EXAMPLE |
| 8 | `detail` | text | null |  |  | NULL |
| 9 | `actor_user_id` | uuid | null | `platform.current_user_id()` |  | NULL |
| 10 | `attempted_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, attempt_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, payment_instruction_id) REFERENCES settlement.payment_instruction(tenant_id, payment_instruction_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** `btree (tenant_id, payment_instruction_id, attempted_at)`
- **Check constraints:** 2 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`

### `settlement.payment_instruction_business_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted move of the business state of `settlement.payment_instruction` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-002 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `payment_instruction_id` | uuid | NOT NULL |  |  | 4f000000-0000-0000-0000-000000000002 |
| 3 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:04.999348+05:30 |
| 4 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 5 | `to_state` | text | NOT NULL |  |  | PENDING |
| 6 | `cause` | text | NOT NULL |  |  | CREATE |
| 7 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000002 |

- **Primary key:** `PRIMARY KEY (tenant_id, payment_instruction_id, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, payment_instruction_id) REFERENCES settlement.payment_instruction(tenant_id, payment_instruction_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `settlement.payment_instruction_business_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of settlement.payment_instruction.business_status (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-002 |
| Time model | M3 *(transition table (rule T2))* |
| Tenant ownership | no tenant column — product-level list (DA-001 M3) |
| Effective date | none (system timestamps only) |
| Data classification | INTERNAL *(product-level list or record of this cell, no tenant data (rule C4))* |
| Retention class | PRODUCT_DEFINITION — period **[VAL — REG-001]** *(product-level list shipped with a release (rule R2))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 2 | `to_state` | text | NOT NULL |  |  | PENDING |
| 3 | `cause` | text | NOT NULL |  |  | CREATE |

- **Primary key:** `PRIMARY KEY (from_state, to_state, cause)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** none

### `settlement.payment_instruction_delivery_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted move of the delivery state of `settlement.payment_instruction` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-002 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `payment_instruction_id` | uuid | NOT NULL |  |  | 4f000000-0000-0000-0000-000000000002 |
| 3 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.000041+05:30 |
| 4 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 5 | `to_state` | text | NOT NULL |  |  | READY |
| 6 | `cause` | text | NOT NULL |  |  | CREATE |
| 7 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000002 |

- **Primary key:** `PRIMARY KEY (tenant_id, payment_instruction_id, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, payment_instruction_id) REFERENCES settlement.payment_instruction(tenant_id, payment_instruction_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `settlement.payment_instruction_delivery_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of settlement.payment_instruction.delivery_state (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-002 |
| Time model | M3 *(transition table (rule T2))* |
| Tenant ownership | no tenant column — product-level list (DA-001 M3) |
| Effective date | none (system timestamps only) |
| Data classification | INTERNAL *(product-level list or record of this cell, no tenant data (rule C4))* |
| Retention class | PRODUCT_DEFINITION — period **[VAL — REG-001]** *(product-level list shipped with a release (rule R2))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 2 | `to_state` | text | NOT NULL |  |  | READY |
| 3 | `cause` | text | NOT NULL |  |  | CREATE |

- **Primary key:** `PRIMARY KEY (from_state, to_state, cause)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** none

### `settlement.raw_message`

| Attribute | Value |
| --- | --- |
| Purpose | Custodian and bank messages, unchanged *(source: DA-001 §4.10)* |
| First created in | DDL-002 |
| Time model | LOG *(insert-only, log-shaped (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | RAW_INBOUND — period **[VAL — REG-001]** *(provenance or raw inbound / outbound file (rule R4))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | RANGE (received_at); 3 partitions in the reference database after the DBT run (partition plan: DBE-002, Step 19) |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `received_at` | timestamp with time zone | NOT NULL |  |  | 2026-11-30T10:00:00+00:00 |
| 3 | `message_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 00000000-0000-4000-8000-000000000001 |
| 4 | `connection_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 5 | `session_ref` | text | null |  |  | NULL |
| 6 | `direction` | text | NOT NULL |  |  | EXAMPLE |
| 7 | `message_type` | text | NOT NULL |  |  | EXAMPLE |
| 8 | `provider_message_id` | text | null |  |  | NULL |
| 9 | `body_ref` | text | NOT NULL |  |  | EXAMPLE |
| 10 | `body_sha256` | bytea | NOT NULL |  |  | (bytea) |
| 11 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, received_at, message_id)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** `btree (tenant_id, connection_id, received_at)`
- **Check constraints:** 2 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`

### `settlement.scheme_bank_account`

| Attribute | Value |
| --- | --- |
| Purpose | Scheme bank and demat accounts, with call-back record *(source: DA-001 §4.10)* |
| First created in | DDL-002 |
| Time model | BT *(anchor of a bi-temporal entity; versions in `settlement.scheme_bank_account_version` (DA-001 §3.1))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `account_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 4d000000-0000-0000-0000-000000000002 |
| 3 | `scheme_id` | uuid | NOT NULL |  |  | 30000000-0000-0000-0000-000000000001 |
| 4 | `account_type` | text | NOT NULL |  |  | BANK |
| 5 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:04.984467+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, account_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, scheme_id) REFERENCES product.scheme(tenant_id, scheme_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 1 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`

### `settlement.scheme_bank_account_version`

| Attribute | Value |
| --- | --- |
| Purpose | Versions of `settlement.scheme_bank_account` (anchor and versions, DA-001 §3.1) *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-002 |
| Time model | BT *(bi-temporal triggers (rule T5))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `valid_period` (business validity); `recorded_at` / `superseded_at` (system time) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `account_id` | uuid | NOT NULL |  |  | 4d000000-0000-0000-0000-000000000002 |
| 3 | `valid_period` | daterange | NOT NULL |  |  | [2026-11-01,) |
| 4 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:04.992581+05:30 |
| 5 | `superseded_at` | timestamp with time zone | null |  |  | 2026-12-12T20:25:05.001316+05:30 |
| 6 | `provider_counterparty_id` | uuid | NOT NULL |  |  | 42000000-0000-0000-0000-000000000002 |
| 7 | `account_number` | text | NOT NULL |  |  | 000123456789 |
| 8 | `branch_code` | text | null |  |  | NULL |
| 9 | `account_purpose` | text | NOT NULL |  |  | Scheme collections |
| 10 | `maker_user_id` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000002 |
| 11 | `callback_by` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000004 |
| 12 | `callback_at` | timestamp with time zone | NOT NULL |  |  | 2026-12-12T19:25:04.992173+05:30 |
| 13 | `callback_evidence_document_id` | uuid | null |  |  | NULL |
| 14 | `approval_request_id` | uuid | NOT NULL |  |  | f0000000-0000-0000-0000-00000000000e |

- **Primary key:** `PRIMARY KEY (tenant_id, account_id, valid_period, recorded_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, account_id) REFERENCES settlement.scheme_bank_account(tenant_id, account_id)`; `FOREIGN KEY (tenant_id, provider_counterparty_id) REFERENCES master.counterparty(tenant_id, counterparty_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING gist (tenant_id WITH =, account_id WITH =, valid_period WITH &&) WHERE ((superseded_at IS NULL)) DEFERRABLE INITIALLY DEFERRED`
- **Other indexes:** none
- **Check constraints:** 2 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_guard`, `platform.tg_bt_stamp`, `platform.tg_bt_supersede`, `settlement.tg_version_maker`

### `settlement.scheme_bank_account_version_closure`

| Attribute | Value |
| --- | --- |
| Purpose | Ends (END) or retracts (RETRACT) versions of settlement.scheme_bank_account_version, with who, when, why and under which request (DA-001 §11, BT-3, BT-4, D-76). Insert-only. *(source: table comment in the DDL)* |
| First created in | DDL-002 |
| Time model | IO *(BT closure rows, D-76 (rule T4))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `end_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `account_id` | uuid | NOT NULL |  |  | 4d000000-0000-0000-0000-000000000002 |
| 3 | `closure_id` | uuid | NOT NULL | `gen_random_uuid()` |  | fedd835b-e148-4237-826b-ced5f027af3e |
| 4 | `closure_kind` | text | NOT NULL |  |  | RETRACT |
| 5 | `end_date` | date | null |  |  | NULL |
| 6 | `target_valid_period` | daterange | null |  |  | [2026-11-01,) |
| 7 | `target_recorded_at` | timestamp with time zone | null |  |  | 2026-12-12T20:25:04.992581+05:30 |
| 8 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.001316+05:30 |
| 9 | `closing_xact` | xid8 | NOT NULL | `pg_current_xact_id()` |  | 1116 |
| 10 | `closed_by` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000002 |
| 11 | `request_id` | uuid | NOT NULL |  |  | f0000000-0000-0000-0000-000000000010 |
| 12 | `reason` | text | NOT NULL |  |  | Account details found wrong |

- **Primary key:** `PRIMARY KEY (tenant_id, closure_id)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** `btree (tenant_id, account_id, recorded_at)`
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_close`, `platform.tg_bt_closure_stamp`, `platform.tg_immutable`

### `settlement.settlement_cycle`

| Attribute | Value |
| --- | --- |
| Purpose | Settlement cycle and cut-off configuration per market and instrument *(source: DA-001 §4.10)* |
| First created in | DDL-002 |
| Time model | BT *(bi-temporal triggers (rule T5))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `valid_period` (business validity); `recorded_at` / `superseded_at` (system time) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `market` | text | NOT NULL |  |  | EXAMPLE |
| 3 | `instrument_class` | text | NOT NULL |  |  | EXAMPLE |
| 4 | `valid_period` | daterange | NOT NULL |  |  | [2026-04-01,) |
| 5 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |
| 6 | `superseded_at` | timestamp with time zone | null |  |  | NULL |
| 7 | `cycle` | text | NOT NULL |  |  | EXAMPLE |
| 8 | `cut_off_time` | time without time zone | null |  |  | NULL |
| 9 | `approval_request_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, market, instrument_class, valid_period, recorded_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING gist (tenant_id WITH =, market WITH =, instrument_class WITH =, valid_period WITH &&) WHERE ((superseded_at IS NULL)) DEFERRABLE INITIALLY DEFERRED`
- **Other indexes:** none
- **Check constraints:** 2 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_guard`, `platform.tg_bt_stamp`, `platform.tg_bt_supersede`

### `settlement.settlement_cycle_closure`

| Attribute | Value |
| --- | --- |
| Purpose | Ends (END) or retracts (RETRACT) versions of settlement.settlement_cycle, with who, when, why and under which request (DA-001 §11, BT-3, BT-4, D-76). Insert-only. *(source: table comment in the DDL)* |
| First created in | DDL-002 |
| Time model | IO *(BT closure rows, D-76 (rule T4))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `end_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `market` | text | NOT NULL |  |  | EXAMPLE |
| 3 | `instrument_class` | text | NOT NULL |  |  | EXAMPLE |
| 4 | `closure_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 00000000-0000-4000-8000-000000000001 |
| 5 | `closure_kind` | text | NOT NULL |  |  | EXAMPLE |
| 6 | `end_date` | date | null |  |  | NULL |
| 7 | `target_valid_period` | daterange | null |  |  | NULL |
| 8 | `target_recorded_at` | timestamp with time zone | null |  |  | NULL |
| 9 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |
| 10 | `closing_xact` | xid8 | NOT NULL | `pg_current_xact_id()` |  | … |
| 11 | `closed_by` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 12 | `request_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 13 | `reason` | text | NOT NULL |  |  | EXAMPLE |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, closure_id)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** `btree (tenant_id, market, instrument_class, recorded_at)`
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_close`, `platform.tg_bt_closure_stamp`, `platform.tg_immutable`

### `settlement.settlement_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `settlement.settlement` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-002 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `trade_id` | uuid | NOT NULL |  |  | 44000000-0000-0000-0000-000000000001 |
| 3 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:04.868176+05:30 |
| 4 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 5 | `to_state` | text | NOT NULL |  |  | PENDING_INSTRUCTION |
| 6 | `cause` | text | NOT NULL |  |  | CREATE |
| 7 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000002 |

- **Primary key:** `PRIMARY KEY (tenant_id, trade_id, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, trade_id) REFERENCES settlement.trade(tenant_id, trade_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `settlement.settlement_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Allowed moves of the settlement record, with cause (M14) *(source: DA-001 §4.10)* |
| First created in | DDL-002 |
| Time model | M3 *(transition table (rule T2))* |
| Tenant ownership | no tenant column — product-level list (DA-001 M3) |
| Effective date | none (system timestamps only) |
| Data classification | INTERNAL *(product-level list or record of this cell, no tenant data (rule C4))* |
| Retention class | PRODUCT_DEFINITION — period **[VAL — REG-001]** *(product-level list shipped with a release (rule R2))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 2 | `to_state` | text | NOT NULL |  |  | PENDING_INSTRUCTION |
| 3 | `cause` | text | NOT NULL |  |  | CREATE |

- **Primary key:** `PRIMARY KEY (from_state, to_state, cause)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** none

### `settlement.ssi`

| Attribute | Value |
| --- | --- |
| Purpose | Standing settlement instructions per counterparty, with call-back record *(source: DA-001 §4.10)* |
| First created in | DDL-002 |
| Time model | BT *(anchor of a bi-temporal entity; versions in `settlement.ssi_version` (DA-001 §3.1))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `ssi_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 4c000000-0000-0000-0000-000000000004 |
| 3 | `counterparty_id` | uuid | NOT NULL |  |  | 42000000-0000-0000-0000-000000000001 |
| 4 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.005253+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, ssi_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, counterparty_id) REFERENCES master.counterparty(tenant_id, counterparty_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`

### `settlement.ssi_version`

| Attribute | Value |
| --- | --- |
| Purpose | Versions of `settlement.ssi` (anchor and versions, DA-001 §3.1) *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-002 |
| Time model | BT *(bi-temporal triggers (rule T5))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `valid_period` (business validity); `recorded_at` / `superseded_at` (system time) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `ssi_id` | uuid | NOT NULL |  |  | 4c000000-0000-0000-0000-000000000004 |
| 3 | `valid_period` | daterange | NOT NULL |  |  | [2026-11-01,) |
| 4 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.007756+05:30 |
| 5 | `superseded_at` | timestamp with time zone | null |  |  | 2026-12-12T20:25:05.015521+05:30 |
| 6 | `market` | text | NOT NULL |  |  | NSE |
| 7 | `instrument_class` | text | NOT NULL |  |  | EQUITY |
| 8 | `settlement_details` | text | NOT NULL |  |  | CM pool a/c |
| 9 | `maker_user_id` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000002 |
| 10 | `callback_by` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000004 |
| 11 | `callback_at` | timestamp with time zone | NOT NULL |  |  | 2026-12-12T19:25:05.005253+05:30 |
| 12 | `callback_evidence_document_id` | uuid | null |  |  | NULL |
| 13 | `approval_request_id` | uuid | NOT NULL |  |  | f0000000-0000-0000-0000-000000000013 |

- **Primary key:** `PRIMARY KEY (tenant_id, ssi_id, valid_period, recorded_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, ssi_id) REFERENCES settlement.ssi(tenant_id, ssi_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING gist (tenant_id WITH =, ssi_id WITH =, valid_period WITH &&) WHERE ((superseded_at IS NULL)) DEFERRABLE INITIALLY DEFERRED`
- **Other indexes:** none
- **Check constraints:** 2 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_guard`, `platform.tg_bt_stamp`, `platform.tg_bt_supersede`, `settlement.tg_version_maker`

### `settlement.ssi_version_closure`

| Attribute | Value |
| --- | --- |
| Purpose | Ends (END) or retracts (RETRACT) versions of settlement.ssi_version, with who, when, why and under which request (DA-001 §11, BT-3, BT-4, D-76). Insert-only. *(source: table comment in the DDL)* |
| First created in | DDL-002 |
| Time model | IO *(BT closure rows, D-76 (rule T4))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `end_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `ssi_id` | uuid | NOT NULL |  |  | 4c000000-0000-0000-0000-000000000004 |
| 3 | `closure_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 9cd8587d-4483-4932-a4ae-9c039c1ebb3f |
| 4 | `closure_kind` | text | NOT NULL |  |  | RETRACT |
| 5 | `end_date` | date | null |  |  | NULL |
| 6 | `target_valid_period` | daterange | null |  |  | [2026-11-01,) |
| 7 | `target_recorded_at` | timestamp with time zone | null |  |  | 2026-12-12T20:25:05.007756+05:30 |
| 8 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.015521+05:30 |
| 9 | `closing_xact` | xid8 | NOT NULL | `pg_current_xact_id()` |  | 1122 |
| 10 | `closed_by` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000002 |
| 11 | `request_id` | uuid | NOT NULL |  |  | f0000000-0000-0000-0000-000000000016 |
| 12 | `reason` | text | NOT NULL |  |  | SSI details found wrong |

- **Primary key:** `PRIMARY KEY (tenant_id, closure_id)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** `btree (tenant_id, ssi_id, recorded_at)`
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_close`, `platform.tg_bt_closure_stamp`, `platform.tg_immutable`

### `settlement.trade`

| Attribute | Value |
| --- | --- |
| Purpose | The trade record of DDL-000: one executed and allocated trade per scheme with its charges and settlement status. Under ADR-0020 it becomes `execution.trade` plus `settlement.settlement` (DA-001 DM-7); until then it stays here *(source: written for DBE-001 from the DDL)* |
| First created in | DDL-000 |
| Time model | SM *(state-machine trigger (rule T7))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `trade_date`, `settlement_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | TRADE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `trade_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 44000000-0000-0000-0000-000000000001 |
| 3 | `order_id` | uuid | null |  |  | NULL |
| 4 | `scheme_id` | uuid | NOT NULL |  |  | 30000000-0000-0000-0000-000000000001 |
| 5 | `security_id` | uuid | NOT NULL |  |  | 40000000-0000-0000-0000-000000000001 |
| 6 | `side` | text | NOT NULL |  |  | BUY |
| 7 | `trade_date` | date | NOT NULL |  |  | 2026-11-20 |
| 8 | `settlement_date` | date | NOT NULL |  |  | 2026-11-21 |
| 9 | `quantity` | numeric(24,6) | NOT NULL |  |  | 100.000000 |
| 10 | `price` | numeric(24,8) | NOT NULL |  |  | 1520.50000000 |
| 11 | `gross_amount` | numeric(24,4) | NOT NULL |  |  | 152050.0000 |
| 12 | `brokerage` | numeric(24,4) | NOT NULL | `0` |  | 15.2050 |
| 13 | `stt` | numeric(24,4) | NOT NULL | `0` |  | 0.0000 |
| 14 | `stamp_duty` | numeric(24,4) | NOT NULL | `0` |  | 0.0000 |
| 15 | `gst` | numeric(24,4) | NOT NULL | `0` |  | 0.0000 |
| 16 | `other_charges` | numeric(24,4) | NOT NULL | `0` |  | 0.0000 |
| 17 | `net_amount` | numeric(24,4) | NOT NULL |  |  | 152065.2050 |
| 18 | `accrued_interest` | numeric(24,4) | NOT NULL | `0` |  | 0.0000 |
| 19 | `counterparty_code` | text | NOT NULL |  |  | BRK1 |
| 20 | `status` | text | NOT NULL | `'PENDING_INSTRUCTION'::text` |  | ACKNOWLEDGED |
| 21 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:04.979202+05:30 |
| 22 | `row_version` | integer | NOT NULL | `1` |  | 3 |

- **Primary key:** `PRIMARY KEY (tenant_id, trade_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, scheme_id) REFERENCES product.scheme(tenant_id, scheme_id)`; `FOREIGN KEY (tenant_id, security_id) REFERENCES master.security(tenant_id, security_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** `btree (tenant_id, settlement_date, status)`
- **Check constraints:** 12 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bump_version`, `platform.tg_state_history`, `platform.tg_state_machine`
