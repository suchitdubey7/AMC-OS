---
id: DBE-001-A1
title: Data dictionary annex A1 — Platform, identity, audit and master data (D01, D16)
status: Draft
version: 0.2
owner: Data Architect
approver: Project owner (interim ARB)
work_package: WP4
last_updated: 2026-12-13
---

# DBE-001-A1 — Data dictionary: Platform, identity, audit and master data (D01, D16)

Annex of [DBE-001](DBE-001_data_dictionary.md). **Generated** from the PostgreSQL catalogue of the reference database (every `database/ddl/*.sql` applied, every `database/tests/*.sql` run) by [`tools/dbe001_generate.py`](tools/dbe001_generate.py); do not edit by hand — change the DDL or the rules in DBE-001 §4 and generate again. Rules (C…, R…, U…, T…) are DBE-001 §4. Retention periods are **[VAL — REG-001, Step 25]**. Everything here is **[DES]** unless labelled otherwise.

Schemas: [`platform`](#platform), [`identity`](#identity), [`audit`](#audit), [`master`](#master).

## platform

### `platform.business_calendar`

| Attribute | Value |
| --- | --- |
| Purpose | The one holiday calendar per calendar code (T17) *(source: DA-001 §4.1)* |
| First created in | DDL-000 |
| Time model | BT *(bi-temporal triggers (rule T5))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `recorded_at` / `superseded_at` (system time); business date: `cal_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | CONFIGURATION — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `calendar_code` | text | NOT NULL |  |  | NSE_EQ |
| 3 | `cal_date` | date | NOT NULL |  |  | 2026-12-25 |
| 4 | `is_business_day` | boolean | NOT NULL |  |  | false |
| 5 | `description` | text | null |  |  | holiday (corrected) |
| 6 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:04.546736+05:30 |
| 7 | `superseded_at` | timestamp with time zone | null |  |  | NULL |
| 8 | `approval_request_id` | uuid | null |  |  | f0000000-0000-0000-0000-000000000012 |

- **Primary key:** `PRIMARY KEY (tenant_id, calendar_code, cal_date, recorded_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING gist (tenant_id WITH =, calendar_code WITH =, cal_date WITH =) WHERE ((superseded_at IS NULL)) DEFERRABLE INITIALLY DEFERRED`
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_guard`, `platform.tg_bt_stamp`, `platform.tg_bt_supersede`

### `platform.business_calendar_closure`

| Attribute | Value |
| --- | --- |
| Purpose | Ends (END) or retracts (RETRACT) versions of platform.business_calendar, with who, when, why and under which request (DA-001 §11, BT-3, BT-4, D-76). Insert-only. *(source: table comment in the DDL)* |
| First created in | DDL-001 |
| Time model | IO *(BT closure rows, D-76 (rule T4))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `cal_date`, `end_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | CONFIGURATION — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `calendar_code` | text | NOT NULL |  |  | EXAMPLE |
| 3 | `cal_date` | date | NOT NULL |  |  | 2026-11-30 |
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
- **Other indexes:** `btree (tenant_id, calendar_code, cal_date, recorded_at)`
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_close`, `platform.tg_bt_closure_stamp`, `platform.tg_immutable`

### `platform.cell`

| Attribute | Value |
| --- | --- |
| Purpose | This cell's own identity: cell ID, kind (production, non-production, vendor test), shape (shared, dedicated), region. One row per cell *(source: DA-001 §4.1)* |
| First created in | DDL-001 |
| Time model | MU *(DA-001 §4.1; product-level table without tenant column (M3))* |
| Tenant ownership | no tenant column — product-level list (DA-001 M3) |
| Effective date | none (system timestamps only) |
| Data classification | INTERNAL *(product-level list or record of this cell, no tenant data (rule C4))* |
| Retention class | CONFIGURATION — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `cell_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 0c000000-0000-0000-0000-000000000001 |
| 2 | `cell_code` | text | NOT NULL |  |  | TEST-CELL-1 |
| 3 | `cell_kind` | text | NOT NULL |  |  | VENDOR_TEST |
| 4 | `cell_shape` | text | NOT NULL |  |  | SHARED |
| 5 | `region` | text | NOT NULL |  |  | ap-south-1 |
| 6 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:04.211109+05:30 |
| 7 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:04.211109+05:30 |
| 8 | `row_version` | integer | NOT NULL | `1` |  | 1 |

- **Primary key:** `PRIMARY KEY (cell_id)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** `UNIQUE (cell_code)`
- **Other indexes:** none
- **Check constraints:** 3 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bump_version`

### `platform.code_list`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level reference code lists (countries, states, reason codes) shipped with releases *(source: DA-001 §4.1)* |
| First created in | DDL-001 |
| Time model | VR *(DA-001 §4.1; product-level table without tenant column (M3))* |
| Tenant ownership | no tenant column — product-level list (DA-001 M3) |
| Effective date | none (system timestamps only) |
| Data classification | INTERNAL *(product-level list or record of this cell, no tenant data (rule C4))* |
| Retention class | PRODUCT_DEFINITION — period **[VAL — REG-001]** *(product-level list shipped with a release (rule R2))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `list_code` | text | NOT NULL |  |  | EXAMPLE |
| 2 | `version_no` | integer | NOT NULL |  |  | 1 |
| 3 | `description` | text | NOT NULL |  |  | EXAMPLE |
| 4 | `release` | text | NOT NULL |  |  | EXAMPLE |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (list_code, version_no)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 2 (see the DDL)
- **Triggers (rules enforced in the database):** none

### `platform.code_value`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level reference code lists (countries, states, reason codes) shipped with releases *(source: DA-001 §4.1)* |
| First created in | DDL-001 |
| Time model | VR *(DA-001 §4.1; product-level table without tenant column (M3))* |
| Tenant ownership | no tenant column — product-level list (DA-001 M3) |
| Effective date | none (system timestamps only) |
| Data classification | INTERNAL *(product-level list or record of this cell, no tenant data (rule C4))* |
| Retention class | PRODUCT_DEFINITION — period **[VAL — REG-001]** *(product-level list shipped with a release (rule R2))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `list_code` | text | NOT NULL |  |  | EXAMPLE |
| 2 | `version_no` | integer | NOT NULL |  |  | 1 |
| 3 | `value` | text | NOT NULL |  |  | EXAMPLE |
| 4 | `label` | text | NOT NULL |  |  | EXAMPLE |
| 5 | `sort_order` | integer | null |  |  | NULL |
| 6 | `is_active` | boolean | NOT NULL | `true` |  | false |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (list_code, version_no, value)`
- **Foreign keys:** `FOREIGN KEY (list_code, version_no) REFERENCES platform.code_list(list_code, version_no)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** none

### `platform.config_item`

| Attribute | Value |
| --- | --- |
| Purpose | The configuration catalogue: one row per setting, loaded with each release *(source: DA-001 §4.1)* |
| First created in | DDL-001 |
| Time model | VR *(DA-001 §4.1; product-level table without tenant column (M3))* |
| Tenant ownership | no tenant column — product-level list (DA-001 M3) |
| Effective date | none (system timestamps only) |
| Data classification | INTERNAL *(product-level list or record of this cell, no tenant data (rule C4))* |
| Retention class | PRODUCT_DEFINITION — period **[VAL — REG-001]** *(product-level list shipped with a release (rule R2))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `item_key` | text | NOT NULL |  |  | EXAMPLE |
| 2 | `release` | text | NOT NULL |  |  | EXAMPLE |
| 3 | `owning_module` | text | NOT NULL |  |  | EXAMPLE |
| 4 | `owning_department` | text | NOT NULL |  |  | EXAMPLE |
| 5 | `value_type` | text | NOT NULL |  |  | EXAMPLE |
| 6 | `value_schema` | jsonb | NOT NULL |  |  | {} |
| 7 | `default_value` | jsonb | null |  |  | NULL |
| 8 | `required_before_use` | boolean | NOT NULL |  |  | false |
| 9 | `allowed_scopes` | text[] | NOT NULL |  |  | {} |
| 10 | `is_regulatory` | boolean | NOT NULL |  |  | false |
| 11 | `is_technical` | boolean | NOT NULL |  |  | false |
| 12 | `is_sensitive` | boolean | NOT NULL | `false` |  | false |
| 13 | `introduced_in` | text | NOT NULL |  |  | EXAMPLE |
| 14 | `deprecated_in` | text | null |  |  | NULL |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (item_key, release)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** none

### `platform.config_promotion`

| Attribute | Value |
| --- | --- |
| Purpose | Each promotion between the tenant's UAT and production environments: bundle hash, source, target, time *(source: DA-001 §4.1)* |
| First created in | DDL-001 |
| Time model | IO *(insert-only trigger (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | CONFIGURATION — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `promotion_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `config_version_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 4 | `bundle_hash` | bytea | NOT NULL |  |  | (bytea) |
| 5 | `source_environment` | text | NOT NULL |  |  | EXAMPLE |
| 6 | `target_environment` | text | NOT NULL |  |  | EXAMPLE |
| 7 | `promoted_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-11-30T10:00:00+00:00 |
| 8 | `promoted_by` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, promotion_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, config_version_id) REFERENCES platform.config_version(tenant_id, config_version_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 1 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`

### `platform.config_value`

| Attribute | Value |
| --- | --- |
| Purpose | Value per setting key, scope (tenant or scheme) and version *(source: DA-001 §4.1)* |
| First created in | DDL-001 |
| Time model | VR *(rows of a parent record, changeable only while the parent is in its open state (rule T9))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | CONFIGURATION — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `config_version_id` | uuid | NOT NULL |  |  | c4000000-0000-0000-0000-000000000001 |
| 3 | `item_key` | text | NOT NULL |  |  | d11.price.tolerance_day_move |
| 4 | `scope_type` | text | NOT NULL |  |  | TENANT |
| 5 | `scope_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 6 | `value` | jsonb | NOT NULL |  |  | 5 |

- **Primary key:** `PRIMARY KEY (tenant_id, config_version_id, item_key, scope_type, scope_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, config_version_id) REFERENCES platform.config_version(tenant_id, config_version_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 2 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_config_value_draft_only`

### `platform.config_version`

| Attribute | Value |
| --- | --- |
| Purpose | One approved version of a tenant's configuration: maker, checker, approval reference, state, effective date *(source: DA-001 §4.1)* |
| First created in | DDL-001 |
| Time model | VR *(state-machine trigger (rule T7); a version with a state-machine status)* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `valid_period` (business validity); business date: `approved_on` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | CONFIGURATION — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `config_version_id` | uuid | NOT NULL | `gen_random_uuid()` |  | c4000000-0000-0000-0000-000000000001 |
| 3 | `release` | text | NOT NULL |  |  | REL-TEST |
| 4 | `status` | text | NOT NULL | `'DRAFT'::text` |  | APPROVED |
| 5 | `valid_period` | daterange | NOT NULL |  |  | [2026-12-19,) |
| 6 | `maker_user_id` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000001 |
| 7 | `approval_request_id` | uuid | null |  |  | f0000000-0000-0000-0000-000000000007 |
| 8 | `approved_on` | date | null |  |  | 2026-12-12 |
| 9 | `values_hash` | text | null |  |  | b9b8b2ffbe038b06b79e8d6cb42f027aa156552bbbbc763bc6434a9c07b89897 |
| 10 | `supersedes_version_id` | uuid | null |  |  | NULL |
| 11 | `withdrawal_request_id` | uuid | null |  |  | NULL |
| 12 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:04.708898+05:30 |
| 13 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:04.708898+05:30 |
| 14 | `row_version` | integer | NOT NULL | `1` |  | 5 |

- **Primary key:** `PRIMARY KEY (tenant_id, config_version_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`; `FOREIGN KEY (tenant_id, supersedes_version_id) REFERENCES platform.config_version(tenant_id, config_version_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING gist (tenant_id WITH =, lower(valid_period) WITH =) WHERE ((status = ANY (ARRAY['APPROVED'::text, 'EFFECTIVE'::text, 'SUPERSEDED'::text]))) DEFERRABLE INITIALLY DEFERRED`
- **Other indexes:** none
- **Check constraints:** 7 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bump_version`, `platform.tg_config_version_frozen`, `platform.tg_config_version_moves`, `platform.tg_state_history`, `platform.tg_state_machine`

### `platform.config_version_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `platform.config_version` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-001 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | CONFIGURATION — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `config_version_id` | uuid | NOT NULL |  |  | c4000000-0000-0000-0000-000000000001 |
| 3 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:04.710874+05:30 |
| 4 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 5 | `to_state` | text | NOT NULL |  |  | DRAFT |
| 6 | `cause` | text | NOT NULL |  |  | CREATE |
| 7 | `changed_by` | uuid | null |  |  | NULL |

- **Primary key:** `PRIMARY KEY (tenant_id, config_version_id, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, config_version_id) REFERENCES platform.config_version(tenant_id, config_version_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `platform.config_version_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed state moves (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-001 |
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

### `platform.environment_release`

| Attribute | Value |
| --- | --- |
| Purpose | Releases and migration steps applied in this cell, as reported to the control plane *(source: DA-001 §4.1)* |
| First created in | DDL-001 |
| Time model | IO *(DA-001 §4.1; product-level table without tenant column (M3))* |
| Tenant ownership | no tenant column — product-level list (DA-001 M3) |
| Effective date | none (system timestamps only) |
| Data classification | INTERNAL *(product-level list or record of this cell, no tenant data (rule C4))* |
| Retention class | CONFIGURATION — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `release_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 00000000-0000-4000-8000-000000000001 |
| 2 | `cell_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `release` | text | NOT NULL |  |  | EXAMPLE |
| 4 | `migration_step` | text | NOT NULL |  |  | EXAMPLE |
| 5 | `artefact_digest` | bytea | NOT NULL |  |  | (bytea) |
| 6 | `applied_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-11-30T10:00:00+00:00 |
| 7 | `outcome` | text | NOT NULL |  |  | EXAMPLE |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (release_id)`
- **Foreign keys:** `FOREIGN KEY (cell_id) REFERENCES platform.cell(cell_id)`
- **Unique and exclusion constraints:** `UNIQUE (cell_id, release, migration_step, applied_at)`
- **Other indexes:** none
- **Check constraints:** 1 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`

### `platform.feature_flag`

| Attribute | Value |
| --- | --- |
| Purpose | Release-delivered flags and the tenant's state for each *(source: DA-001 §4.1)* |
| First created in | DDL-001 |
| Time model | MU *(no insert-only, state or version trigger (rule T10); DA-001 §4.1 says VR — see DBE-001 §7)* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | CONFIGURATION — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `flag_key` | text | NOT NULL |  |  | EXAMPLE |
| 3 | `introduced_in` | text | NOT NULL |  |  | EXAMPLE |
| 4 | `is_enabled` | boolean | NOT NULL | `false` |  | false |
| 5 | `approval_request_id` | uuid | null |  |  | NULL |
| 6 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-11-30T10:00:00+00:00 |
| 7 | `row_version` | integer | NOT NULL | `1` |  | 1 |
| 8 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-11-30T10:00:00+00:00 |
| 9 | `created_by` | uuid | null | `platform.current_user_id()` |  | NULL |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, flag_key)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 2 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bump_version`

### `platform.idempotency_key`

| Attribute | Value |
| --- | --- |
| Purpose | API replay protection from DDL-000: one row per idempotency key with the request hash and the stored response; expires after 7 days by default. To be replaced by one table per module schema under ADR-0020 (DA-001 §3.2) *(source: written for DBE-001 from the DDL)* |
| First created in | DDL-000 |
| Time model | MU *(no insert-only, state or version trigger (rule T10))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | MESSAGING — period **[VAL — REG-001]** *(event delivery and replay protection (rule R3))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `idem_key` | text | NOT NULL |  |  | EXAMPLE |
| 3 | `request_hash` | bytea | NOT NULL |  |  | (bytea) |
| 4 | `response_code` | integer | null |  |  | NULL |
| 5 | `response_body` | jsonb | null |  |  | NULL |
| 6 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-11-30T10:00:00+00:00 |
| 7 | `expires_at` | timestamp with time zone | NOT NULL | `(now() + '7 days'::interval)` |  | 2026-11-30T10:00:00+00:00 |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, idem_key)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** none

### `platform.notification_channel`

| Attribute | Value |
| --- | --- |
| Purpose | Where the tenant wants operational notices sent (role mailboxes, not personal data) *(source: DA-001 §4.1)* |
| First created in | DDL-001 |
| Time model | MU *(no insert-only, state or version trigger (rule T10))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | RESTRICTED_PII *(holds personal-data columns (rule C2))* |
| Retention class | CONFIGURATION — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | ACCESS *(RESTRICTED_PII (rule U1))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `channel_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `channel_type` | text | NOT NULL |  |  | EXAMPLE |
| 4 | `purpose_code` | text | NOT NULL |  |  | EXAMPLE |
| 5 | `address` | text | NOT NULL |  | yes | (masked: personal data, DA-001 M22) |
| 6 | `status` | text | NOT NULL | `'ACTIVE'::text` |  | EXAMPLE |
| 7 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-11-30T10:00:00+00:00 |
| 8 | `row_version` | integer | NOT NULL | `1` |  | 1 |
| 9 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-11-30T10:00:00+00:00 |
| 10 | `created_by` | uuid | null | `platform.current_user_id()` |  | NULL |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, channel_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** `UNIQUE (tenant_id, purpose_code, channel_type, address)`
- **Other indexes:** none
- **Check constraints:** 2 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bump_version`

### `platform.organisation_unit`

| Attribute | Value |
| --- | --- |
| Purpose | Legal entities, departments, branches, cost centres in one tree, effective-dated *(source: DA-001 §4.1)* |
| First created in | DDL-001 |
| Time model | BT *(anchor of a bi-temporal entity; versions in `platform.organisation_unit_version` (DA-001 §3.1))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | CONFIGURATION — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `org_unit_id` | uuid | NOT NULL | `gen_random_uuid()` |  | c6000000-0000-0000-0000-000000000011 |
| 3 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:04.705998+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, org_unit_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** none

### `platform.organisation_unit_version`

| Attribute | Value |
| --- | --- |
| Purpose | Versions of `platform.organisation_unit` (anchor and versions, DA-001 §3.1) *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-001 |
| Time model | BT *(bi-temporal triggers (rule T5))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `valid_period` (business validity); `recorded_at` / `superseded_at` (system time) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | CONFIGURATION — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `org_unit_id` | uuid | NOT NULL |  |  | c6000000-0000-0000-0000-000000000012 |
| 3 | `valid_period` | daterange | NOT NULL |  |  | [2026-01-01,2027-01-01) |
| 4 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:04.706486+05:30 |
| 5 | `superseded_at` | timestamp with time zone | null |  |  | NULL |
| 6 | `unit_code` | text | NOT NULL |  |  | U12 |
| 7 | `unit_name` | text | NOT NULL |  |  | Unit 12 |
| 8 | `unit_type` | text | NOT NULL |  |  | DEPARTMENT |
| 9 | `parent_org_unit_id` | uuid | null |  |  | c6000000-0000-0000-0000-000000000011 |
| 10 | `department_code` | text | null |  |  | NULL |
| 11 | `approval_request_id` | uuid | NOT NULL |  |  | f0000000-0000-0000-0000-000000000015 |

- **Primary key:** `PRIMARY KEY (tenant_id, org_unit_id, valid_period, recorded_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, org_unit_id) REFERENCES platform.organisation_unit(tenant_id, org_unit_id)`; `FOREIGN KEY (tenant_id, parent_org_unit_id) REFERENCES platform.organisation_unit(tenant_id, org_unit_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING gist (tenant_id WITH =, org_unit_id WITH =, valid_period WITH &&) WHERE ((superseded_at IS NULL)) DEFERRABLE INITIALLY DEFERRED`; `EXCLUDE USING gist (tenant_id WITH =, unit_code WITH =, valid_period WITH &&) WHERE ((superseded_at IS NULL)) DEFERRABLE INITIALLY DEFERRED`
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_guard`, `platform.tg_bt_stamp`, `platform.tg_bt_supersede`, `platform.tg_org_unit_no_cycle`

### `platform.organisation_unit_version_closure`

| Attribute | Value |
| --- | --- |
| Purpose | Ends (END) or retracts (RETRACT) versions of platform.organisation_unit_version, with who, when, why and under which request (DA-001 §11, BT-3, BT-4, D-76). Insert-only. *(source: table comment in the DDL)* |
| First created in | DDL-001 |
| Time model | IO *(BT closure rows, D-76 (rule T4))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `end_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | CONFIGURATION — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `org_unit_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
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
- **Other indexes:** `btree (tenant_id, org_unit_id, recorded_at)`
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_close`, `platform.tg_bt_closure_stamp`, `platform.tg_immutable`

### `platform.outbox_event`

| Attribute | Value |
| --- | --- |
| Purpose | Transactional outbox: written in the same transaction as the business row. *(source: comment above the table in DDL-000)* |
| First created in | DDL-000 |
| Time model | MU *(no insert-only, state or version trigger (rule T10))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | MESSAGING — period **[VAL — REG-001]** *(event delivery and replay protection (rule R3))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `event_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `aggregate_type` | text | NOT NULL |  |  | EXAMPLE |
| 4 | `aggregate_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 5 | `event_type` | text | NOT NULL |  |  | EXAMPLE |
| 6 | `payload` | jsonb | NOT NULL |  |  | {} |
| 7 | `schema_version` | integer | NOT NULL | `1` |  | 1 |
| 8 | `occurred_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-11-30T10:00:00+00:00 |
| 9 | `published_at` | timestamp with time zone | null |  |  | NULL |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, event_id)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** `btree (occurred_at) WHERE (published_at IS NULL)`
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** none

### `platform.reporting_line`

| Attribute | Value |
| --- | --- |
| Purpose | Who reports to whom (person or unit), effective-dated *(source: DA-001 §4.1)* |
| First created in | DDL-001 |
| Time model | BT *(anchor of a bi-temporal entity; versions in `platform.reporting_line_version` (DA-001 §3.1))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | CONFIGURATION — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `reporting_line_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-11-30T10:00:00+00:00 |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, reporting_line_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** none

### `platform.reporting_line_version`

| Attribute | Value |
| --- | --- |
| Purpose | Versions of `platform.reporting_line` (anchor and versions, DA-001 §3.1) *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-001 |
| Time model | BT *(bi-temporal triggers (rule T5))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `valid_period` (business validity); `recorded_at` / `superseded_at` (system time) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | CONFIGURATION — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `reporting_line_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `valid_period` | daterange | NOT NULL |  |  | [2026-04-01,) |
| 4 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |
| 5 | `superseded_at` | timestamp with time zone | null |  |  | NULL |
| 6 | `subject_type` | text | NOT NULL |  |  | EXAMPLE |
| 7 | `subject_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 8 | `manager_type` | text | NOT NULL |  |  | EXAMPLE |
| 9 | `manager_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 10 | `approval_request_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, reporting_line_id, valid_period, recorded_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, reporting_line_id) REFERENCES platform.reporting_line(tenant_id, reporting_line_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING gist (tenant_id WITH =, reporting_line_id WITH =, valid_period WITH &&) WHERE ((superseded_at IS NULL)) DEFERRABLE INITIALLY DEFERRED`; `EXCLUDE USING gist (tenant_id WITH =, subject_type WITH =, subject_id WITH =, valid_period WITH &&) WHERE ((superseded_at IS NULL)) DEFERRABLE INITIALLY DEFERRED`
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_guard`, `platform.tg_bt_stamp`, `platform.tg_bt_supersede`

### `platform.reporting_line_version_closure`

| Attribute | Value |
| --- | --- |
| Purpose | Ends (END) or retracts (RETRACT) versions of platform.reporting_line_version, with who, when, why and under which request (DA-001 §11, BT-3, BT-4, D-76). Insert-only. *(source: table comment in the DDL)* |
| First created in | DDL-001 |
| Time model | IO *(BT closure rows, D-76 (rule T4))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `end_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | CONFIGURATION — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `reporting_line_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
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
- **Other indexes:** `btree (tenant_id, reporting_line_id, recorded_at)`
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_close`, `platform.tg_bt_closure_stamp`, `platform.tg_immutable`

### `platform.schedule_entry`

| Attribute | Value |
| --- | --- |
| Purpose | Tenant-scoped schedule rows that start calendar-driven jobs (accrual run, expected files); created by an approved action; carries the tenant for the scheduler (EA-005 §2) *(source: DA-001 §4.1)* |
| First created in | DDL-001 |
| Time model | MU *(no insert-only, state or version trigger (rule T10); DA-001 §4.1 says VR — see DBE-001 §7)* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `valid_period` (business validity) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | CONFIGURATION — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `schedule_entry_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `job_code` | text | NOT NULL |  |  | EXAMPLE |
| 4 | `owning_module` | text | NOT NULL |  |  | EXAMPLE |
| 5 | `calendar_code` | text | NOT NULL |  |  | EXAMPLE |
| 6 | `run_rule` | jsonb | NOT NULL |  |  | {} |
| 7 | `valid_period` | daterange | NOT NULL |  |  | [2026-04-01,) |
| 8 | `status` | text | NOT NULL | `'ACTIVE'::text` |  | EXAMPLE |
| 9 | `approval_request_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 10 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-11-30T10:00:00+00:00 |
| 11 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-11-30T10:00:00+00:00 |
| 12 | `row_version` | integer | NOT NULL | `1` |  | 1 |
| 13 | `created_by` | uuid | null | `platform.current_user_id()` |  | NULL |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, schedule_entry_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 3 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bump_version`

### `platform.subscription`

| Attribute | Value |
| --- | --- |
| Purpose | Plan and modules the tenant has, as received from the control plane (signed desired state) *(source: DA-001 §4.1)* |
| First created in | DDL-001 |
| Time model | BT *(anchor of a bi-temporal entity; versions in `platform.subscription_version` (DA-001 §3.1))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | CONFIGURATION — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `subscription_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-11-30T10:00:00+00:00 |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, subscription_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** none

### `platform.subscription_version`

| Attribute | Value |
| --- | --- |
| Purpose | Versions of `platform.subscription` (anchor and versions, DA-001 §3.1) *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-001 |
| Time model | BT *(bi-temporal triggers (rule T5))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `valid_period` (business validity); `recorded_at` / `superseded_at` (system time) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | CONFIGURATION — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `subscription_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `valid_period` | daterange | NOT NULL |  |  | [2026-04-01,) |
| 4 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |
| 5 | `superseded_at` | timestamp with time zone | null |  |  | NULL |
| 6 | `plan_code` | text | NOT NULL |  |  | EXAMPLE |
| 7 | `desired_state_ref` | text | NOT NULL |  |  | EXAMPLE |
| 8 | `desired_state_hash` | bytea | NOT NULL |  |  | (bytea) |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, subscription_id, valid_period, recorded_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, subscription_id) REFERENCES platform.subscription(tenant_id, subscription_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING gist (tenant_id WITH =, subscription_id WITH =, valid_period WITH &&) WHERE ((superseded_at IS NULL)) DEFERRABLE INITIALLY DEFERRED`
- **Other indexes:** none
- **Check constraints:** 1 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_guard`, `platform.tg_bt_stamp`, `platform.tg_bt_supersede`

### `platform.subscription_version_closure`

| Attribute | Value |
| --- | --- |
| Purpose | Ends (END) or retracts (RETRACT) versions of platform.subscription_version, with who, when, why and under which request (DA-001 §11, BT-3, BT-4, D-76). Insert-only. *(source: table comment in the DDL)* |
| First created in | DDL-001 |
| Time model | IO *(BT closure rows, D-76 (rule T4))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `end_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | CONFIGURATION — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `subscription_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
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
- **Other indexes:** `btree (tenant_id, subscription_id, recorded_at)`
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_close`, `platform.tg_bt_closure_stamp`, `platform.tg_immutable`

### `platform.tenant`

| Attribute | Value |
| --- | --- |
| Purpose | The AMC environment in this cell: legal names, isolation tier, hosting account, cell, region, plan, status (adds `MIGRATED_OUT`, DM-16), tenant key reference *(source: DA-001 §4.1)* |
| First created in | DDL-000 |
| Time model | MU *(no insert-only, state or version trigger (rule T10))* |
| Tenant ownership | `tenant_id`, first column of the primary key; **RLS not forced** |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | CONFIGURATION — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `tenant_code` | text | NOT NULL |  |  | AMC_ALPHA |
| 3 | `legal_name` | text | NOT NULL |  |  | Alpha AMC Ltd |
| 4 | `sebi_reg_no` | text | null |  |  | NULL |
| 5 | `isolation_tier` | text | NOT NULL | `'SHARED'::text` |  | SHARED |
| 6 | `status` | text | NOT NULL | `'ONBOARDING'::text` |  | ACTIVE |
| 7 | `kms_key_ref` | text | NOT NULL |  |  | kms/alpha |
| 8 | `data_region` | text | NOT NULL | `'ap-south-1'::text` |  | ap-south-1 |
| 9 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:04.215622+05:30 |
| 10 | `row_version` | integer | NOT NULL | `1` |  | 1 |
| 11 | `hosting_account` | text | NOT NULL | `'VENDOR'::text` |  | VENDOR |
| 12 | `cell_id` | uuid | null |  |  | 0c000000-0000-0000-0000-000000000001 |
| 13 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:04.215622+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id)`
- **Foreign keys:** `FOREIGN KEY (cell_id) REFERENCES platform.cell(cell_id)`
- **Unique and exclusion constraints:** `UNIQUE (tenant_code)`
- **Other indexes:** none
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bump_version`, `platform.tg_tenant_status_history`

### `platform.tenant_entitlement`

| Attribute | Value |
| --- | --- |
| Purpose | Per module and limit: what the tenant may use, from when *(source: DA-001 §4.1)* |
| First created in | DDL-001 |
| Time model | BT *(bi-temporal triggers (rule T5))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `valid_period` (business validity); `recorded_at` / `superseded_at` (system time) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | CONFIGURATION — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `module_code` | text | NOT NULL |  |  | EXAMPLE |
| 3 | `valid_period` | daterange | NOT NULL |  |  | [2026-04-01,) |
| 4 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |
| 5 | `superseded_at` | timestamp with time zone | null |  |  | NULL |
| 6 | `access_mode` | text | NOT NULL |  |  | EXAMPLE |
| 7 | `max_users` | integer | null |  |  | NULL |
| 8 | `max_schemes` | integer | null |  |  | NULL |
| 9 | `max_api_calls_per_day` | bigint | null |  |  | NULL |
| 10 | `max_storage_gb` | numeric(24,6) | null |  |  | 1.000000 |
| 11 | `desired_state_ref` | text | NOT NULL |  |  | EXAMPLE |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, module_code, valid_period, recorded_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING gist (tenant_id WITH =, module_code WITH =, valid_period WITH &&) WHERE ((superseded_at IS NULL)) DEFERRABLE INITIALLY DEFERRED`
- **Other indexes:** none
- **Check constraints:** 7 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_guard`, `platform.tg_bt_stamp`, `platform.tg_bt_supersede`

### `platform.tenant_entitlement_closure`

| Attribute | Value |
| --- | --- |
| Purpose | Ends (END) or retracts (RETRACT) versions of platform.tenant_entitlement, with who, when, why and under which request (DA-001 §11, BT-3, BT-4, D-76). Insert-only. *(source: table comment in the DDL)* |
| First created in | DDL-001 |
| Time model | IO *(BT closure rows, D-76 (rule T4))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `end_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | CONFIGURATION — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `module_code` | text | NOT NULL |  |  | EXAMPLE |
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
- **Other indexes:** `btree (tenant_id, module_code, recorded_at)`
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_close`, `platform.tg_bt_closure_stamp`, `platform.tg_immutable`

### `platform.tenant_status_history`

| Attribute | Value |
| --- | --- |
| Purpose | Every tenant status change, with who confirmed it in the cell (EA-006 §1.3) *(source: DA-001 §4.1)* |
| First created in | DDL-001 |
| Time model | IO *(insert-only trigger (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | CONFIGURATION — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:04.218869+05:30 |
| 3 | `from_status` | text | null |  |  | NULL |
| 4 | `to_status` | text | NOT NULL |  |  | ACTIVE |
| 5 | `confirmed_by` | uuid | null |  |  | NULL |
| 6 | `desired_state_ref` | text | null |  |  | NULL |

- **Primary key:** `PRIMARY KEY (tenant_id, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`

### `platform.usage_meter`

| Attribute | Value |
| --- | --- |
| Purpose | Usage counts per tenant, module and day (counts only, sent to the control plane, EA-006 CP-4) *(source: DA-001 §4.1)* |
| First created in | DDL-001 |
| Time model | IO *(insert-only trigger (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `usage_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | CONFIGURATION — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `meter_code` | text | NOT NULL |  |  | EXAMPLE |
| 3 | `usage_date` | date | NOT NULL |  |  | 2026-11-30 |
| 4 | `module_code` | text | NOT NULL | `'ALL'::text` |  | EXAMPLE |
| 5 | `quantity` | numeric(24,6) | NOT NULL |  |  | 1.000000 |
| 6 | `recorded_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-11-30T10:00:00+00:00 |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, meter_code, usage_date, module_code)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 2 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`

## identity

### `identity.api_client`

| Attribute | Value |
| --- | --- |
| Purpose | Service accounts per integration and tenant (EA-002 §4.1) *(source: DA-001 §4.2)* |
| First created in | DDL-001 |
| Time model | MU *(no insert-only, state or version trigger (rule T10))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `rotate_by` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | ACCESS_CONTROL — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `client_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `client_name` | text | NOT NULL |  |  | EXAMPLE |
| 4 | `service_user_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 5 | `owner_user_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 6 | `credentials_ref` | text | NOT NULL |  |  | EXAMPLE |
| 7 | `rotate_by` | date | null |  |  | NULL |
| 8 | `status` | text | NOT NULL | `'ACTIVE'::text` |  | EXAMPLE |
| 9 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-11-30T10:00:00+00:00 |
| 10 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-11-30T10:00:00+00:00 |
| 11 | `row_version` | integer | NOT NULL | `1` |  | 1 |
| 12 | `created_by` | uuid | null | `platform.current_user_id()` |  | NULL |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, client_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, owner_user_id) REFERENCES identity.app_user(tenant_id, user_id)`; `FOREIGN KEY (tenant_id, service_user_id) REFERENCES identity.app_user(tenant_id, user_id)`
- **Unique and exclusion constraints:** `UNIQUE (tenant_id, client_name)`
- **Other indexes:** none
- **Check constraints:** 2 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bump_version`

### `identity.app_user`

| Attribute | Value |
| --- | --- |
| Purpose | A person or service identity (integration, AI assistant, system worker) known to the tenant; linked to the IdP subject. Users pushed from the AMC's identity provider (INT-001 §3, INT-015) carry provenance (M9): IdP connection, `provisioned_via`, the IdP's message or change ID and time — no load run, because changes arrive one at a time. `is_service_identity` is fixed at creation (DM-20) *(source: DA-001 §4.2)* |
| First created in | DDL-000 |
| Time model | MU *(no insert-only, state or version trigger (rule T10))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | RESTRICTED_PII *(holds personal-data columns (rule C2))* |
| Retention class | ACCESS_CONTROL — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | ACCESS *(RESTRICTED_PII (rule U1))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `user_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 10000000-0000-0000-0000-000000000001 |
| 3 | `external_subject` | text | NOT NULL |  | yes | (masked: personal data, DA-001 M22) |
| 4 | `email` | text | NOT NULL |  | yes | (masked: personal data, DA-001 M22) |
| 5 | `display_name` | text | NOT NULL |  | yes | (masked: personal data, DA-001 M22) |
| 6 | `employee_code` | text | null |  |  | NULL |
| 7 | `status` | text | NOT NULL | `'ACTIVE'::text` |  | ACTIVE |
| 8 | `is_service_identity` | boolean | NOT NULL | `false` |  | false |
| 9 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:04.221197+05:30 |
| 10 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:04.221197+05:30 |
| 11 | `row_version` | integer | NOT NULL | `1` |  | 1 |
| 12 | `provisioned_via` | text | NOT NULL | `'MANUAL'::text` |  | MANUAL |
| 13 | `idp_connection_id` | uuid | null |  |  | NULL |
| 14 | `source_change_ref` | text | null |  |  | NULL |
| 15 | `source_changed_at` | timestamp with time zone | null |  |  | NULL |

- **Primary key:** `PRIMARY KEY (tenant_id, user_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** `UNIQUE (tenant_id, email)`; `UNIQUE (tenant_id, external_subject)`
- **Other indexes:** none
- **Check constraints:** 3 (see the DDL)
- **Triggers (rules enforced in the database):** none

### `identity.approval_authority`

| Attribute | Value |
| --- | --- |
| Purpose | Who may approve what, up to which limit, effective-dated (BA-005 approval authorities) *(source: DA-001 §4.2)* |
| First created in | DDL-001 |
| Time model | BT *(anchor of a bi-temporal entity; versions in `identity.approval_authority_version` (DA-001 §3.1))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | ACCESS_CONTROL — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `authority_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-11-30T10:00:00+00:00 |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, authority_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** none

### `identity.approval_authority_version`

| Attribute | Value |
| --- | --- |
| Purpose | Versions of `identity.approval_authority` (anchor and versions, DA-001 §3.1) *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-001 |
| Time model | BT *(bi-temporal triggers (rule T5))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `valid_period` (business validity); `recorded_at` / `superseded_at` (system time) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | ACCESS_CONTROL — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `authority_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `valid_period` | daterange | NOT NULL |  |  | [2026-04-01,) |
| 4 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |
| 5 | `superseded_at` | timestamp with time zone | null |  |  | NULL |
| 6 | `permission_code` | text | NOT NULL |  |  | EXAMPLE |
| 7 | `holder_type` | text | NOT NULL |  |  | EXAMPLE |
| 8 | `role_code` | text | null |  |  | NULL |
| 9 | `user_id` | uuid | null |  |  | NULL |
| 10 | `limit_amount` | numeric(24,4) | null |  |  | 1.0000 |
| 11 | `limit_currency` | character(3) | null |  |  | NULL |
| 12 | `scope_attribute` | text | null |  |  | NULL |
| 13 | `scope_value` | text | null |  |  | NULL |
| 14 | `approval_request_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, authority_id, valid_period, recorded_at)`
- **Foreign keys:** `FOREIGN KEY (limit_currency) REFERENCES master.currency(currency_code)`; `FOREIGN KEY (permission_code) REFERENCES identity.permission(permission_code)`; `FOREIGN KEY (tenant_id, authority_id) REFERENCES identity.approval_authority(tenant_id, authority_id)`; `FOREIGN KEY (tenant_id, role_code) REFERENCES identity.role(tenant_id, role_code)`; `FOREIGN KEY (tenant_id, user_id) REFERENCES identity.app_user(tenant_id, user_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING gist (tenant_id WITH =, authority_id WITH =, valid_period WITH &&) WHERE ((superseded_at IS NULL)) DEFERRABLE INITIALLY DEFERRED`
- **Other indexes:** none
- **Check constraints:** 7 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_guard`, `platform.tg_bt_stamp`, `platform.tg_bt_supersede`

### `identity.approval_authority_version_closure`

| Attribute | Value |
| --- | --- |
| Purpose | Ends (END) or retracts (RETRACT) versions of identity.approval_authority_version, with who, when, why and under which request (DA-001 §11, BT-3, BT-4, D-76). Insert-only. *(source: table comment in the DDL)* |
| First created in | DDL-001 |
| Time model | IO *(BT closure rows, D-76 (rule T4))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `end_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | ACCESS_CONTROL — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `authority_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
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
- **Other indexes:** `btree (tenant_id, authority_id, recorded_at)`
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_close`, `platform.tg_bt_closure_stamp`, `platform.tg_immutable`

### `identity.permission`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of rights, flags for approval rights and AI-forbidden rights *(source: DA-001 §4.2)* |
| First created in | DDL-000 |
| Time model | VR *(DA-001 §4.2; product-level table without tenant column (M3))* |
| Tenant ownership | no tenant column — product-level list (DA-001 M3) |
| Effective date | none (system timestamps only) |
| Data classification | INTERNAL *(product-level list or record of this cell, no tenant data (rule C4))* |
| Retention class | PRODUCT_DEFINITION — period **[VAL — REG-001]** *(product-level list shipped with a release (rule R2))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `permission_code` | text | NOT NULL |  |  | oms.order.release |
| 2 | `description` | text | NOT NULL |  |  | Release orders |
| 3 | `is_approval` | boolean | NOT NULL | `false` |  | false |
| 4 | `ai_forbidden` | boolean | NOT NULL | `false` |  | false |

- **Primary key:** `PRIMARY KEY (permission_code)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 1 (see the DDL)
- **Triggers (rules enforced in the database):** none

### `identity.recertification_campaign`

| Attribute | Value |
| --- | --- |
| Purpose | Periodic review of grants and each decision *(source: DA-001 §4.2)* |
| First created in | DDL-001 |
| Time model | SM *(state-machine trigger (rule T7))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `due_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | ACCESS_CONTROL — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `campaign_id` | uuid | NOT NULL | `gen_random_uuid()` |  | c3000000-0000-0000-0000-000000000001 |
| 3 | `title` | text | NOT NULL |  |  | Q4 review |
| 4 | `due_date` | date | NOT NULL |  |  | 2026-12-31 |
| 5 | `status` | text | NOT NULL | `'OPEN'::text` |  | OPEN |
| 6 | `created_by` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000002 |
| 7 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:04.694577+05:30 |
| 8 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:04.694577+05:30 |
| 9 | `row_version` | integer | NOT NULL | `1` |  | 1 |

- **Primary key:** `PRIMARY KEY (tenant_id, campaign_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bump_version`, `platform.tg_state_history`, `platform.tg_state_machine`

### `identity.recertification_campaign_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `identity.recertification_campaign` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-001 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | ACCESS_CONTROL — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `campaign_id` | uuid | NOT NULL |  |  | c3000000-0000-0000-0000-000000000001 |
| 3 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:04.697883+05:30 |
| 4 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 5 | `to_state` | text | NOT NULL |  |  | OPEN |
| 6 | `cause` | text | NOT NULL |  |  | CREATE |
| 7 | `changed_by` | uuid | null |  |  | NULL |

- **Primary key:** `PRIMARY KEY (tenant_id, campaign_id, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, campaign_id) REFERENCES identity.recertification_campaign(tenant_id, campaign_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `identity.recertification_campaign_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed state moves (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-001 |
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

### `identity.recertification_item`

| Attribute | Value |
| --- | --- |
| Purpose | Periodic review of grants and each decision *(source: DA-001 §4.2)* |
| First created in | DDL-001 |
| Time model | SM *(state-machine trigger (rule T7))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | ACCESS_CONTROL — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `campaign_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `grant_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 4 | `reviewer_user_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 5 | `status` | text | NOT NULL | `'PENDING'::text` |  | EXAMPLE |
| 6 | `decided_at` | timestamp with time zone | null |  |  | NULL |
| 7 | `decision_reason` | text | null |  |  | NULL |
| 8 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-11-30T10:00:00+00:00 |
| 9 | `row_version` | integer | NOT NULL | `1` |  | 1 |
| 10 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-11-30T10:00:00+00:00 |
| 11 | `created_by` | uuid | null | `platform.current_user_id()` |  | NULL |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, campaign_id, grant_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, campaign_id) REFERENCES identity.recertification_campaign(tenant_id, campaign_id)`; `FOREIGN KEY (tenant_id, grant_id) REFERENCES identity.user_role(tenant_id, grant_id)`; `FOREIGN KEY (tenant_id, reviewer_user_id) REFERENCES identity.app_user(tenant_id, user_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 1 (see the DDL)
- **Triggers (rules enforced in the database):** `identity.tg_recert_not_self`, `platform.tg_bump_version`, `platform.tg_state_history`, `platform.tg_state_machine`

### `identity.recertification_item_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `identity.recertification_item` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-001 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | ACCESS_CONTROL — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `campaign_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `grant_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 4 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |
| 5 | `from_state` | text | NOT NULL |  |  | EXAMPLE |
| 6 | `to_state` | text | NOT NULL |  |  | EXAMPLE |
| 7 | `cause` | text | NOT NULL |  |  | EXAMPLE |
| 8 | `changed_by` | uuid | null |  |  | NULL |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, campaign_id, grant_id, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, campaign_id, grant_id) REFERENCES identity.recertification_item(tenant_id, campaign_id, grant_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `identity.recertification_item_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed state moves (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-001 |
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

### `identity.request_use`

| Attribute | Value |
| --- | --- |
| Purpose | At commit, every request used in this transaction must have been applied in full, and it then moves APPROVED -> APPLIED (single use).  "Used" is decided at insert time, not at commit: the rows that passed the BEFORE request checks above (tg_user_role_no_self_grant, tg_scope_attribute_request, tg_grant_closure_request; never a continuation, BT-5) record their request in identity.request_use with this transaction's ID (tg_record_request_use).  One row per request and transaction; its deferred trigger runs the check once.  The database's own continuation rows, which keep the request_id of the row they continue, are therefore never taken as a new use of an old request. What "in full" means: GRANT         a grant version naming the request, and every "add" entry as a current scope row CHANGE_SCOPE  every "add" entry as a current scope row, and every "remove" entry as an END row of that scope row on the request's date (a RETRACT alone does not remove it) REVOKE        an END row of the grant on the request's date (RETRACT rows of later versions may come in addition, never instead) *(source: comment above the table in DDL-001)* |
| First created in | DDL-001 |
| Time model | MU *(no insert-only, state or version trigger (rule T10))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | ACCESS_CONTROL — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `request_id` | uuid | NOT NULL |  |  | c1000000-0000-0000-0000-0000000000a1 |
| 3 | `xact_id` | xid8 | NOT NULL |  |  | 964 |
| 4 | `used_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:04.572729+05:30 |
| 5 | `used_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000004 |

- **Primary key:** `PRIMARY KEY (tenant_id, request_id, xact_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, request_id) REFERENCES identity.role_grant_request(tenant_id, request_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `identity.tg_mark_request_applied`, `identity.tg_request_use_guard`

### `identity.role`

| Attribute | Value |
| --- | --- |
| Purpose | Roles of the tenant (ROLE-01…ROLE-27 seeded, BA-005) *(source: DA-001 §4.2)* |
| First created in | DDL-000 |
| Time model | MU *(no insert-only, state or version trigger (rule T10))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | ACCESS_CONTROL — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `role_code` | text | NOT NULL |  |  | DEALER |
| 3 | `description` | text | NOT NULL |  |  | Dealer |

- **Primary key:** `PRIMARY KEY (tenant_id, role_code)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** none

### `identity.role_grant_request`

| Attribute | Value |
| --- | --- |
| Purpose | Request to grant or revoke a role, through WF-020 *(source: DA-001 §4.2)* |
| First created in | DDL-001 |
| Time model | SM *(state-machine trigger (rule T7))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `effective_from` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | ACCESS_CONTROL — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `request_id` | uuid | NOT NULL | `gen_random_uuid()` |  | c1000000-0000-0000-0000-0000000000a4 |
| 3 | `request_type` | text | NOT NULL |  |  | REVOKE |
| 4 | `user_id` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000001 |
| 5 | `role_code` | text | NOT NULL |  |  | DEALER |
| 6 | `grant_id` | uuid | null |  |  | c2000000-0000-0000-0000-0000000000a1 |
| 7 | `requested_by` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000002 |
| 8 | `reason` | text | NOT NULL |  |  | not yet approved |
| 9 | `effective_from` | date | NOT NULL |  |  | 2026-12-01 |
| 10 | `requested_scope` | jsonb | null |  |  | NULL |
| 11 | `sod_result` | text | null |  |  | NULL |
| 12 | `status` | text | NOT NULL | `'SUBMITTED'::text` |  | SUBMITTED |
| 13 | `approval_request_id` | uuid | null |  |  | NULL |
| 14 | `approved_by` | uuid | null |  |  | NULL |
| 15 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:04.554574+05:30 |
| 16 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:04.554574+05:30 |
| 17 | `row_version` | integer | NOT NULL | `1` |  | 1 |
| 18 | `created_by` | uuid | null | `platform.current_user_id()` |  | 10000000-0000-0000-0000-000000000002 |

- **Primary key:** `PRIMARY KEY (tenant_id, request_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, approved_by) REFERENCES identity.app_user(tenant_id, user_id)`; `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`; `FOREIGN KEY (tenant_id, grant_id) REFERENCES identity.user_role(tenant_id, grant_id)`; `FOREIGN KEY (tenant_id, role_code) REFERENCES identity.role(tenant_id, role_code)`; `FOREIGN KEY (tenant_id, user_id) REFERENCES identity.app_user(tenant_id, user_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 9 (see the DDL)
- **Triggers (rules enforced in the database):** `identity.tg_role_grant_request_guard`, `platform.tg_bump_version`, `platform.tg_state_history`, `platform.tg_state_machine`

### `identity.role_grant_request_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `identity.role_grant_request` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-001 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | ACCESS_CONTROL — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `request_id` | uuid | NOT NULL |  |  | c1000000-0000-0000-0000-0000000000a1 |
| 3 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:04.561819+05:30 |
| 4 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 5 | `to_state` | text | NOT NULL |  |  | SUBMITTED |
| 6 | `cause` | text | NOT NULL |  |  | CREATE |
| 7 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000002 |

- **Primary key:** `PRIMARY KEY (tenant_id, request_id, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, request_id) REFERENCES identity.role_grant_request(tenant_id, request_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `identity.role_grant_request_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed state moves (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-001 |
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
| 2 | `to_state` | text | NOT NULL |  |  | SUBMITTED |
| 3 | `cause` | text | NOT NULL |  |  | CREATE |

- **Primary key:** `PRIMARY KEY (from_state, to_state, cause)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** none

### `identity.role_permission`

| Attribute | Value |
| --- | --- |
| Purpose | Rights per role *(source: DA-001 §4.2)* |
| First created in | DDL-000 |
| Time model | BT *(bi-temporal triggers (rule T5))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `valid_period` (business validity); `recorded_at` / `superseded_at` (system time) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | ACCESS_CONTROL — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `role_code` | text | NOT NULL |  |  | DEALER |
| 3 | `permission_code` | text | NOT NULL |  |  | oms.order.release |
| 4 | `valid_period` | daterange | NOT NULL | `daterange(platform.today_ist(), NULL::date)` |  | [2026-11-01,) |
| 5 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:04.612312+05:30 |
| 6 | `superseded_at` | timestamp with time zone | null |  |  | 2026-12-12T20:25:04.613562+05:30 |
| 7 | `approval_request_id` | uuid | null |  |  | f0000000-0000-0000-0000-000000000019 |

- **Primary key:** `PRIMARY KEY (tenant_id, role_code, permission_code, valid_period, recorded_at)`
- **Foreign keys:** `FOREIGN KEY (permission_code) REFERENCES identity.permission(permission_code)`; `FOREIGN KEY (tenant_id, role_code) REFERENCES identity.role(tenant_id, role_code)`
- **Unique and exclusion constraints:** `EXCLUDE USING gist (tenant_id WITH =, role_code WITH =, permission_code WITH =, valid_period WITH &&) WHERE ((superseded_at IS NULL)) DEFERRABLE INITIALLY DEFERRED`
- **Other indexes:** none
- **Check constraints:** 1 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_guard`, `platform.tg_bt_stamp`, `platform.tg_bt_supersede`

### `identity.role_permission_closure`

| Attribute | Value |
| --- | --- |
| Purpose | Ends (END) or retracts (RETRACT) versions of identity.role_permission, with who, when, why and under which request (DA-001 §11, BT-3, BT-4, D-76). Insert-only. *(source: table comment in the DDL)* |
| First created in | DDL-001 |
| Time model | IO *(BT closure rows, D-76 (rule T4))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `end_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | ACCESS_CONTROL — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `role_code` | text | NOT NULL |  |  | DEALER |
| 3 | `permission_code` | text | NOT NULL |  |  | oms.order.release |
| 4 | `closure_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 58c4ce5b-06e3-485f-bcc4-42875d04a437 |
| 5 | `closure_kind` | text | NOT NULL |  |  | END |
| 6 | `end_date` | date | null |  |  | 2026-12-01 |
| 7 | `target_valid_period` | daterange | null |  |  | NULL |
| 8 | `target_recorded_at` | timestamp with time zone | null |  |  | NULL |
| 9 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:04.615036+05:30 |
| 10 | `closing_xact` | xid8 | NOT NULL | `pg_current_xact_id()` |  | 984 |
| 11 | `closed_by` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000002 |
| 12 | `request_id` | uuid | NOT NULL |  |  | f0000000-0000-0000-0000-000000000020 |
| 13 | `reason` | text | NOT NULL |  |  | right removed |

- **Primary key:** `PRIMARY KEY (tenant_id, closure_id)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** `btree (tenant_id, role_code, permission_code, recorded_at)`
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_close`, `platform.tg_bt_closure_stamp`, `platform.tg_immutable`

### `identity.scope_attribute`

| Attribute | Value |
| --- | --- |
| Purpose | Named scope values a grant may carry (scheme, desk, branch, region) replacing free JSON in `user_role.scope` *(source: DA-001 §4.2)* |
| First created in | DDL-001 |
| Time model | BT *(bi-temporal triggers (rule T5))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `valid_period` (business validity); `recorded_at` / `superseded_at` (system time) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | ACCESS_CONTROL — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `grant_id` | uuid | NOT NULL |  |  | c2000000-0000-0000-0000-0000000000a1 |
| 3 | `attribute` | text | NOT NULL |  |  | DESK |
| 4 | `value` | text | NOT NULL |  |  | EQ |
| 5 | `valid_period` | daterange | NOT NULL |  |  | [2026-11-01,) |
| 6 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:04.576886+05:30 |
| 7 | `superseded_at` | timestamp with time zone | null |  |  | 2026-12-12T20:25:04.584074+05:30 |
| 8 | `request_id` | uuid | NOT NULL |  |  | c1000000-0000-0000-0000-0000000000a2 |

- **Primary key:** `PRIMARY KEY (tenant_id, grant_id, attribute, value, valid_period, recorded_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, grant_id) REFERENCES identity.user_role(tenant_id, grant_id)`; `FOREIGN KEY (tenant_id, request_id) REFERENCES identity.role_grant_request(tenant_id, request_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING gist (tenant_id WITH =, grant_id WITH =, attribute WITH =, value WITH =, valid_period WITH &&) WHERE ((superseded_at IS NULL)) DEFERRABLE INITIALLY DEFERRED`
- **Other indexes:** none
- **Check constraints:** 2 (see the DDL)
- **Triggers (rules enforced in the database):** `identity.tg_record_request_use`, `identity.tg_scope_attribute_request`, `platform.tg_bt_guard`, `platform.tg_bt_stamp`, `platform.tg_bt_supersede`

### `identity.scope_attribute_closure`

| Attribute | Value |
| --- | --- |
| Purpose | Ends (END) or retracts (RETRACT) versions of identity.scope_attribute, with who, when, why and under which request (DA-001 §11, BT-3, BT-4, D-76). Insert-only. *(source: table comment in the DDL)* |
| First created in | DDL-001 |
| Time model | IO *(BT closure rows, D-76 (rule T4))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `end_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | ACCESS_CONTROL — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `grant_id` | uuid | NOT NULL |  |  | c2000000-0000-0000-0000-0000000000a1 |
| 3 | `attribute` | text | NOT NULL |  |  | DESK |
| 4 | `value` | text | NOT NULL |  |  | EQ |
| 5 | `closure_id` | uuid | NOT NULL | `gen_random_uuid()` |  | a6dc5656-4a1e-4935-96bd-6b2e20ba2b98 |
| 6 | `closure_kind` | text | NOT NULL |  |  | END |
| 7 | `end_date` | date | null |  |  | 2026-11-01 |
| 8 | `target_valid_period` | daterange | null |  |  | NULL |
| 9 | `target_recorded_at` | timestamp with time zone | null |  |  | NULL |
| 10 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:04.584074+05:30 |
| 11 | `closing_xact` | xid8 | NOT NULL | `pg_current_xact_id()` |  | 972 |
| 12 | `closed_by` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000002 |
| 13 | `request_id` | uuid | NOT NULL |  |  | c1000000-0000-0000-0000-0000000000a6 |
| 14 | `reason` | text | NOT NULL |  |  | typed in error |

- **Primary key:** `PRIMARY KEY (tenant_id, closure_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, grant_id) REFERENCES identity.user_role(tenant_id, grant_id)`; `FOREIGN KEY (tenant_id, request_id) REFERENCES identity.role_grant_request(tenant_id, request_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** `btree (tenant_id, grant_id, attribute, value, recorded_at)`
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `identity.tg_grant_closure_request`, `identity.tg_record_request_use`, `platform.tg_bt_close`, `platform.tg_bt_closure_stamp`, `platform.tg_immutable`

### `identity.session`

| Attribute | Value |
| --- | --- |
| Purpose | Sign-in sessions (no tokens stored) *(source: DA-001 §4.2)* |
| First created in | DDL-001 |
| Time model | MU *(no insert-only, state or version trigger (rule T10); DA-001 §4.2 says LOG — see DBE-001 §7)* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | RESTRICTED_PII *(holds personal-data columns (rule C2))* |
| Retention class | ACCESS_CONTROL — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | ACCESS *(RESTRICTED_PII (rule U1))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `session_id` | uuid | NOT NULL | `gen_random_uuid()` |  | c5000000-0000-0000-0000-000000000001 |
| 3 | `user_id` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000001 |
| 4 | `idp_session_ref` | text | NOT NULL |  |  | idp-s-1 |
| 5 | `started_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:04.699413+05:30 |
| 6 | `client_ip` | inet | null |  | yes | (masked: personal data, DA-001 M22) |
| 7 | `ended_at` | timestamp with time zone | null |  |  | 2026-12-12T20:25:04.699413+05:30 |
| 8 | `end_reason` | text | null |  |  | SIGN_OUT |

- **Primary key:** `PRIMARY KEY (tenant_id, session_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, user_id) REFERENCES identity.app_user(tenant_id, user_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 3 (see the DDL)
- **Triggers (rules enforced in the database):** `identity.tg_session_end_once`

### `identity.user_role`

| Attribute | Value |
| --- | --- |
| Purpose | Role grant to a user with scope attributes, granted and approved by two people (SOD-05); anchor per grant, versions per validity period (§3.1 rule 1) *(source: DA-001 §4.2)* |
| First created in | DDL-000 |
| Time model | BT *(anchor of a bi-temporal entity; versions in `identity.user_role_version` (DA-001 §3.1))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | ACCESS_CONTROL — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `user_id` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000001 |
| 3 | `role_code` | text | NOT NULL |  |  | DEALER |
| 4 | `grant_id` | uuid | NOT NULL | `gen_random_uuid()` |  | c2000000-0000-0000-0000-0000000000a1 |
| 5 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:04.554574+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, grant_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, role_code) REFERENCES identity.role(tenant_id, role_code)`; `FOREIGN KEY (tenant_id, user_id) REFERENCES identity.app_user(tenant_id, user_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`

### `identity.user_role_version`

| Attribute | Value |
| --- | --- |
| Purpose | Versions of `identity.user_role` (anchor and versions, DA-001 §3.1) *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-001 |
| Time model | BT *(bi-temporal triggers (rule T5))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `valid_period` (business validity); `recorded_at` / `superseded_at` (system time) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | ACCESS_CONTROL — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `grant_id` | uuid | NOT NULL |  |  | c2000000-0000-0000-0000-0000000000a1 |
| 3 | `valid_period` | daterange | NOT NULL |  |  | [2026-11-01,) |
| 4 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:04.555982+05:30 |
| 5 | `superseded_at` | timestamp with time zone | null |  |  | 2026-12-12T20:25:04.557871+05:30 |
| 6 | `granted_by` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000002 |
| 7 | `approved_by` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000003 |
| 8 | `request_id` | uuid | null |  |  | NULL |

- **Primary key:** `PRIMARY KEY (tenant_id, grant_id, valid_period, recorded_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, grant_id) REFERENCES identity.user_role(tenant_id, grant_id)`; `FOREIGN KEY (tenant_id, request_id) REFERENCES identity.role_grant_request(tenant_id, request_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING gist (tenant_id WITH =, grant_id WITH =, valid_period WITH &&) WHERE ((superseded_at IS NULL)) DEFERRABLE INITIALLY DEFERRED`
- **Other indexes:** none
- **Check constraints:** 2 (see the DDL)
- **Triggers (rules enforced in the database):** `identity.tg_record_request_use`, `identity.tg_user_role_no_self_grant`, `platform.tg_bt_guard`, `platform.tg_bt_stamp`, `platform.tg_bt_supersede`

### `identity.user_role_version_closure`

| Attribute | Value |
| --- | --- |
| Purpose | Ends (END) or retracts (RETRACT) versions of identity.user_role_version, with who, when, why and under which request (DA-001 §11, BT-3, BT-4, D-76). Insert-only. *(source: table comment in the DDL)* |
| First created in | DDL-001 |
| Time model | IO *(BT closure rows, D-76 (rule T4))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `end_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | ACCESS_CONTROL — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `grant_id` | uuid | NOT NULL |  |  | c2000000-0000-0000-0000-0000000000a1 |
| 3 | `closure_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 55c71d33-96b6-42da-bc7a-03c0f9af38ed |
| 4 | `closure_kind` | text | NOT NULL |  |  | END |
| 5 | `end_date` | date | null |  |  | 2026-12-01 |
| 6 | `target_valid_period` | daterange | null |  |  | NULL |
| 7 | `target_recorded_at` | timestamp with time zone | null |  |  | NULL |
| 8 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:04.57049+05:30 |
| 9 | `closing_xact` | xid8 | NOT NULL | `pg_current_xact_id()` |  | 964 |
| 10 | `closed_by` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000004 |
| 11 | `request_id` | uuid | NOT NULL |  |  | c1000000-0000-0000-0000-0000000000a1 |
| 12 | `reason` | text | NOT NULL |  |  | leaver |

- **Primary key:** `PRIMARY KEY (tenant_id, closure_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, grant_id) REFERENCES identity.user_role(tenant_id, grant_id)`; `FOREIGN KEY (tenant_id, request_id) REFERENCES identity.role_grant_request(tenant_id, request_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** `btree (tenant_id, grant_id, recorded_at)`
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `identity.tg_grant_closure_request`, `identity.tg_record_request_use`, `platform.tg_bt_close`, `platform.tg_bt_closure_stamp`, `platform.tg_immutable`

## audit

### `audit.access_log`

| Attribute | Value |
| --- | --- |
| Purpose | Reads of sensitive data (unmask, export, break-glass reads) *(source: DA-001 §4.3)* |
| First created in | DDL-001 |
| Time model | LOG *(insert-only, log-shaped (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | AUDIT_LOG — period **[VAL — REG-001]** *(audit schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | RANGE (accessed_at); 3 partitions in the reference database after the DBT run (partition plan: DBE-002, Step 19) |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `accessed_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-11-24T10:00:00+05:30 |
| 3 | `access_id` | uuid | NOT NULL | `gen_random_uuid()` |  | bf6af3d8-8907-405b-b287-a714c60b0dfd |
| 4 | `actor_user_id` | uuid | null |  |  | NULL |
| 5 | `actor_type` | text | NOT NULL |  |  | USER |
| 6 | `access_kind` | text | NOT NULL |  |  | UNMASK |
| 7 | `object_type` | text | NOT NULL |  |  | investor.investor |
| 8 | `object_id` | uuid | null |  |  | NULL |
| 9 | `purpose_code` | text | NOT NULL |  |  | SERVICE_REQUEST |
| 10 | `reason` | text | null |  |  | NULL |
| 11 | `correlation_id` | uuid | null |  |  | NULL |

- **Primary key:** `PRIMARY KEY (tenant_id, accessed_at, access_id)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** `btree (tenant_id, object_type, object_id, accessed_at)`
- **Check constraints:** 2 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`

### `audit.audit_event`

| Attribute | Value |
| --- | --- |
| Purpose | Hash-chained, append-only record of every action; written only through the audit write function (EA-003 B8) *(source: DA-001 §4.3)* |
| First created in | DDL-000 |
| Time model | LOG *(insert-only, log-shaped (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | RESTRICTED_PII *(holds personal-data columns (rule C2))* |
| Retention class | AUDIT_LOG — period **[VAL — REG-001]** *(audit schema (rule R1))* |
| Audit rule | ACCESS *(RESTRICTED_PII (rule U1))* |
| Partitioning | RANGE (occurred_at); 3 partitions in the reference database after the DBT run (partition plan: DBE-002, Step 19) |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `event_seq` | bigint | NOT NULL | `nextval('audit.audit_seq'::regclass)` |  | 1 |
| 3 | `occurred_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:04.255383+05:30 |
| 4 | `actor_user_id` | uuid | null |  |  | NULL |
| 5 | `actor_type` | text | NOT NULL |  |  | USER |
| 6 | `action` | text | NOT NULL |  |  | scheme.scheme.update |
| 7 | `object_type` | text | NOT NULL |  |  | product.scheme |
| 8 | `object_id` | uuid | null |  |  | NULL |
| 9 | `reason` | text | null |  |  | NULL |
| 10 | `before_state` | jsonb | null |  |  | NULL |
| 11 | `after_state` | jsonb | null |  |  | NULL |
| 12 | `client_ip` | inet | null |  | yes | (masked: personal data, DA-001 M22) |
| 13 | `correlation_id` | uuid | null |  |  | NULL |
| 14 | `prev_hash` | bytea | null |  |  | NULL |
| 15 | `row_hash` | bytea | null |  |  | (bytea, 32 bytes) |

- **Primary key:** `PRIMARY KEY (tenant_id, occurred_at, event_seq)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** `btree (tenant_id, object_type, object_id, occurred_at)`
- **Check constraints:** 1 (see the DDL)
- **Triggers (rules enforced in the database):** `audit.tg_hash_chain`, `platform.tg_immutable`

### `audit.chain_anchor`

| Attribute | Value |
| --- | --- |
| Purpose | Daily chain head per tenant, also written to WORM object storage *(source: DA-001 §4.3)* |
| First created in | DDL-001 |
| Time model | IO *(insert-only trigger (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `anchor_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | AUDIT_LOG — period **[VAL — REG-001]** *(audit schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `anchor_date` | date | NOT NULL |  |  | 2026-11-30 |
| 3 | `last_event_seq` | bigint | NOT NULL |  |  | 1 |
| 4 | `chain_head_hash` | bytea | NOT NULL |  |  | (bytea) |
| 5 | `worm_object_ref` | text | NOT NULL |  |  | EXAMPLE |
| 6 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-11-30T10:00:00+00:00 |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, anchor_date)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`

## master

### `master.benchmark`

| Attribute | Value |
| --- | --- |
| Purpose | Benchmark and index definitions *(source: DA-001 §4.4)* |
| First created in | DDL-000 |
| Time model | BT *(anchor of a bi-temporal entity; versions in `master.benchmark_version` (DA-001 §3.1))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | REFERENCE_DATA — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `benchmark_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 20000000-0000-0000-0000-000000000001 |
| 3 | `variant` | text | NOT NULL |  |  | TRI |
| 4 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:04.221197+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, benchmark_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 1 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`

### `master.benchmark_constituent`

| Attribute | Value |
| --- | --- |
| Purpose | Constituents and weights per date *(source: DA-001 §4.4)* |
| First created in | DDL-001 |
| Time model | IO *(insert-only trigger (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `as_of_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | REFERENCE_DATA — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `benchmark_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `as_of_date` | date | NOT NULL |  |  | 2026-11-30 |
| 4 | `security_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 5 | `version_no` | integer | NOT NULL | `1` |  | 1 |
| 6 | `weight_pct` | numeric(12,8) | NOT NULL |  |  | 1.00000000 |
| 7 | `recorded_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-11-30T10:00:00+00:00 |
| 8 | `load_run_id` | uuid | null |  |  | NULL |
| 9 | `source_system` | text | NOT NULL | `'AMC_OS_MANUAL'::text` |  | EXAMPLE |
| 10 | `source_record_ref` | text | null |  |  | NULL |
| 11 | `source_as_of` | timestamp with time zone | null |  |  | NULL |
| 12 | `licence_tag` | text | null |  |  | NULL |
| 13 | `data_classification` | text | NOT NULL | `'INTERNAL'::text` |  | EXAMPLE |
| 14 | `approval_request_id` | uuid | null |  |  | NULL |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, benchmark_id, as_of_date, security_id, version_no)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, benchmark_id) REFERENCES master.benchmark(tenant_id, benchmark_id)`; `FOREIGN KEY (tenant_id, security_id) REFERENCES master.security(tenant_id, security_id)`; `FOREIGN KEY (tenant_id, load_run_id) REFERENCES master.load_run(tenant_id, load_run_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`, `platform.tg_load_run_open`

### `master.benchmark_level`

| Attribute | Value |
| --- | --- |
| Purpose | Daily index levels (price and total return) *(source: DA-001 §4.4)* |
| First created in | DDL-001 |
| Time model | IO *(insert-only trigger (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `level_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | REFERENCE_DATA — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `benchmark_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `level_date` | date | NOT NULL |  |  | 2026-11-30 |
| 4 | `level_type` | text | NOT NULL |  |  | EXAMPLE |
| 5 | `version_no` | integer | NOT NULL | `1` |  | 1 |
| 6 | `level_value` | numeric(24,8) | NOT NULL |  |  | 1.00000000 |
| 7 | `recorded_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-11-30T10:00:00+00:00 |
| 8 | `load_run_id` | uuid | null |  |  | NULL |
| 9 | `source_system` | text | NOT NULL | `'AMC_OS_MANUAL'::text` |  | EXAMPLE |
| 10 | `source_record_ref` | text | null |  |  | NULL |
| 11 | `source_as_of` | timestamp with time zone | null |  |  | NULL |
| 12 | `licence_tag` | text | null |  |  | NULL |
| 13 | `data_classification` | text | NOT NULL | `'INTERNAL'::text` |  | EXAMPLE |
| 14 | `approval_request_id` | uuid | null |  |  | NULL |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, benchmark_id, level_date, level_type, version_no)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, benchmark_id) REFERENCES master.benchmark(tenant_id, benchmark_id)`; `FOREIGN KEY (tenant_id, load_run_id) REFERENCES master.load_run(tenant_id, load_run_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`, `platform.tg_load_run_open`

### `master.benchmark_version`

| Attribute | Value |
| --- | --- |
| Purpose | Versions of `master.benchmark` (anchor and versions, DA-001 §3.1) *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-001 |
| Time model | BT *(bi-temporal triggers (rule T5))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `valid_period` (business validity); `recorded_at` / `superseded_at` (system time) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | REFERENCE_DATA — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `benchmark_id` | uuid | NOT NULL |  |  | 20000000-0000-0000-0000-000000000001 |
| 3 | `valid_period` | daterange | NOT NULL |  |  | [2026-01-01,) |
| 4 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:04.22411+05:30 |
| 5 | `superseded_at` | timestamp with time zone | null |  |  | 2026-12-12T20:25:04.540527+05:30 |
| 6 | `name` | text | NOT NULL |  |  | Nifty 100 |
| 7 | `provider` | text | NOT NULL |  |  | NSE Indices |
| 8 | `load_run_id` | uuid | null |  |  | NULL |
| 9 | `source_system` | text | NOT NULL | `'AMC_OS_MANUAL'::text` |  | AMC_OS_MANUAL |
| 10 | `source_record_ref` | text | null |  |  | NULL |
| 11 | `source_as_of` | timestamp with time zone | null |  |  | NULL |
| 12 | `licence_tag` | text | null |  |  | NULL |
| 13 | `data_classification` | text | NOT NULL | `'INTERNAL'::text` |  | INTERNAL |
| 14 | `approval_request_id` | uuid | null |  |  | f0000000-0000-0000-0000-000000000001 |

- **Primary key:** `PRIMARY KEY (tenant_id, benchmark_id, valid_period, recorded_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, benchmark_id) REFERENCES master.benchmark(tenant_id, benchmark_id)`; `FOREIGN KEY (tenant_id, load_run_id) REFERENCES master.load_run(tenant_id, load_run_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING gist (tenant_id WITH =, benchmark_id WITH =, valid_period WITH &&) WHERE ((superseded_at IS NULL)) DEFERRABLE INITIALLY DEFERRED`
- **Other indexes:** none
- **Check constraints:** 3 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_guard`, `platform.tg_bt_stamp`, `platform.tg_bt_supersede`, `platform.tg_load_run_open`

### `master.benchmark_version_closure`

| Attribute | Value |
| --- | --- |
| Purpose | Ends (END) or retracts (RETRACT) versions of master.benchmark_version, with who, when, why and under which request (DA-001 §11, BT-3, BT-4, D-76). Insert-only. *(source: table comment in the DDL)* |
| First created in | DDL-001 |
| Time model | IO *(BT closure rows, D-76 (rule T4))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `end_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | REFERENCE_DATA — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `benchmark_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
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
- **Other indexes:** `btree (tenant_id, benchmark_id, recorded_at)`
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_close`, `platform.tg_bt_closure_stamp`, `platform.tg_immutable`

### `master.counterparty`

| Attribute | Value |
| --- | --- |
| Purpose | Counterparty golden record (custodians, banks, clearing corporations, brokers as legal entities, debt and repo counterparties) and non-broker empanelment status (T5) *(source: DA-001 §4.4)* |
| First created in | DDL-001 |
| Time model | BT *(anchor of a bi-temporal entity; versions in `master.counterparty_version` (DA-001 §3.1))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | REFERENCE_DATA — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `counterparty_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 42000000-0000-0000-0000-000000000001 |
| 3 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:04.846903+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, counterparty_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`

### `master.counterparty_version`

| Attribute | Value |
| --- | --- |
| Purpose | Versions of `master.counterparty` (anchor and versions, DA-001 §3.1) *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-001 |
| Time model | BT *(bi-temporal triggers (rule T5))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `valid_period` (business validity); `recorded_at` / `superseded_at` (system time) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | REFERENCE_DATA — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `counterparty_id` | uuid | NOT NULL |  |  | 42000000-0000-0000-0000-000000000001 |
| 3 | `valid_period` | daterange | NOT NULL |  |  | [2026-01-01,) |
| 4 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:04.853451+05:30 |
| 5 | `superseded_at` | timestamp with time zone | null |  |  | NULL |
| 6 | `legal_name` | text | NOT NULL |  |  | Broker One Ltd |
| 7 | `lei` | character(20) | null |  |  | NULL |
| 8 | `counterparty_type` | text | NOT NULL |  |  | BROKER |
| 9 | `issuer_id` | uuid | null |  |  | NULL |
| 10 | `empanelment_status` | text | NOT NULL |  |  | EMPANELLED |
| 11 | `load_run_id` | uuid | null |  |  | NULL |
| 12 | `source_system` | text | NOT NULL | `'AMC_OS_MANUAL'::text` |  | AMC_OS_MANUAL |
| 13 | `source_record_ref` | text | null |  |  | NULL |
| 14 | `source_as_of` | timestamp with time zone | null |  |  | NULL |
| 15 | `licence_tag` | text | null |  |  | NULL |
| 16 | `data_classification` | text | NOT NULL | `'INTERNAL'::text` |  | INTERNAL |
| 17 | `approval_request_id` | uuid | null |  |  | f0000000-0000-0000-0000-000000000001 |

- **Primary key:** `PRIMARY KEY (tenant_id, counterparty_id, valid_period, recorded_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, counterparty_id) REFERENCES master.counterparty(tenant_id, counterparty_id)`; `FOREIGN KEY (tenant_id, issuer_id) REFERENCES master.issuer(tenant_id, issuer_id)`; `FOREIGN KEY (tenant_id, load_run_id) REFERENCES master.load_run(tenant_id, load_run_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING gist (tenant_id WITH =, counterparty_id WITH =, valid_period WITH &&) WHERE ((superseded_at IS NULL)) DEFERRABLE INITIALLY DEFERRED`; `EXCLUDE USING gist (tenant_id WITH =, lei WITH =, valid_period WITH &&) WHERE (((superseded_at IS NULL) AND (lei IS NOT NULL))) DEFERRABLE INITIALLY DEFERRED`
- **Other indexes:** none
- **Check constraints:** 6 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_guard`, `platform.tg_bt_stamp`, `platform.tg_bt_supersede`, `platform.tg_load_run_open`

### `master.counterparty_version_closure`

| Attribute | Value |
| --- | --- |
| Purpose | Ends (END) or retracts (RETRACT) versions of master.counterparty_version, with who, when, why and under which request (DA-001 §11, BT-3, BT-4, D-76). Insert-only. *(source: table comment in the DDL)* |
| First created in | DDL-001 |
| Time model | IO *(BT closure rows, D-76 (rule T4))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `end_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | REFERENCE_DATA — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `counterparty_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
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
- **Other indexes:** `btree (tenant_id, counterparty_id, recorded_at)`
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_close`, `platform.tg_bt_closure_stamp`, `platform.tg_immutable`

### `master.credit_rating`

| Attribute | Value |
| --- | --- |
| Purpose | Ratings per agency for security or issuer *(source: DA-001 §4.4)* |
| First created in | DDL-000 |
| Time model | BT *(anchor of a bi-temporal entity; versions in `master.credit_rating_version` (DA-001 §3.1))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | REFERENCE_DATA — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `rating_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `security_id` | uuid | null |  |  | NULL |
| 4 | `issuer_id` | uuid | null |  |  | NULL |
| 5 | `agency` | text | NOT NULL |  |  | EXAMPLE |
| 6 | `rating_scale` | text | NOT NULL |  |  | EXAMPLE |
| 7 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-11-30T10:00:00+00:00 |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, rating_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, issuer_id) REFERENCES master.issuer(tenant_id, issuer_id)`; `FOREIGN KEY (tenant_id, security_id) REFERENCES master.security(tenant_id, security_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 2 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`

### `master.credit_rating_version`

| Attribute | Value |
| --- | --- |
| Purpose | Versions of `master.credit_rating` (anchor and versions, DA-001 §3.1) *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-001 |
| Time model | BT *(bi-temporal triggers (rule T5))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `valid_period` (business validity); `recorded_at` / `superseded_at` (system time) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | REFERENCE_DATA — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `rating_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `valid_period` | daterange | NOT NULL |  |  | [2026-04-01,) |
| 4 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |
| 5 | `superseded_at` | timestamp with time zone | null |  |  | NULL |
| 6 | `rating` | text | NOT NULL |  |  | EXAMPLE |
| 7 | `outlook` | text | null |  |  | NULL |
| 8 | `load_run_id` | uuid | null |  |  | NULL |
| 9 | `source_system` | text | NOT NULL | `'AMC_OS_MANUAL'::text` |  | EXAMPLE |
| 10 | `source_record_ref` | text | null |  |  | NULL |
| 11 | `source_as_of` | timestamp with time zone | null |  |  | NULL |
| 12 | `licence_tag` | text | null |  |  | NULL |
| 13 | `data_classification` | text | NOT NULL | `'INTERNAL'::text` |  | EXAMPLE |
| 14 | `approval_request_id` | uuid | null |  |  | NULL |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, rating_id, valid_period, recorded_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, rating_id) REFERENCES master.credit_rating(tenant_id, rating_id)`; `FOREIGN KEY (tenant_id, load_run_id) REFERENCES master.load_run(tenant_id, load_run_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING gist (tenant_id WITH =, rating_id WITH =, valid_period WITH &&) WHERE ((superseded_at IS NULL)) DEFERRABLE INITIALLY DEFERRED`
- **Other indexes:** none
- **Check constraints:** 3 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_guard`, `platform.tg_bt_stamp`, `platform.tg_bt_supersede`, `platform.tg_load_run_open`

### `master.credit_rating_version_closure`

| Attribute | Value |
| --- | --- |
| Purpose | Ends (END) or retracts (RETRACT) versions of master.credit_rating_version, with who, when, why and under which request (DA-001 §11, BT-3, BT-4, D-76). Insert-only. *(source: table comment in the DDL)* |
| First created in | DDL-001 |
| Time model | IO *(BT closure rows, D-76 (rule T4))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `end_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | REFERENCE_DATA — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `rating_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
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
- **Other indexes:** `btree (tenant_id, rating_id, recorded_at)`
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_close`, `platform.tg_bt_closure_stamp`, `platform.tg_immutable`

### `master.currency`

| Attribute | Value |
| --- | --- |
| Purpose | ISO currency list, shared by all tenants (D-62) *(source: DA-001 §4.4)* |
| First created in | DDL-000 |
| Time model | MU *(DA-001 §4.4; product-level table without tenant column (M3))* |
| Tenant ownership | no tenant column — product-level list (DA-001 M3) |
| Effective date | none (system timestamps only) |
| Data classification | INTERNAL *(product-level list or record of this cell, no tenant data (rule C4))* |
| Retention class | PRODUCT_DEFINITION — period **[VAL — REG-001]** *(product-level list shipped with a release (rule R2))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `currency_code` | character(3) | NOT NULL |  |  | INR |
| 2 | `minor_units` | smallint | NOT NULL |  |  | 2 |

- **Primary key:** `PRIMARY KEY (currency_code)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 1 (see the DDL)
- **Triggers (rules enforced in the database):** none

### `master.external_identifier`

| Attribute | Value |
| --- | --- |
| Purpose | Crosswalk for master entities (§3.4) *(source: DA-001 §4.4)* |
| First created in | DDL-001 |
| Time model | BT *(bi-temporal triggers (rule T5))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `valid_period` (business validity); `recorded_at` / `superseded_at` (system time) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | REFERENCE_DATA — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `external_identifier_id` | uuid | NOT NULL | `gen_random_uuid()` |  | c7000000-0000-0000-0000-000000000001 |
| 3 | `valid_period` | daterange | NOT NULL |  |  | [2026-01-01,) |
| 4 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:04.607712+05:30 |
| 5 | `superseded_at` | timestamp with time zone | null |  |  | 2026-12-12T20:25:04.609493+05:30 |
| 6 | `entity_type` | text | NOT NULL |  |  | SECURITY |
| 7 | `entity_id` | uuid | NOT NULL |  |  | 40000000-0000-0000-0000-000000000001 |
| 8 | `scheme_code` | text | NOT NULL |  |  | NSE_SYMBOL |
| 9 | `value` | text | NOT NULL |  |  | ALPHAX |
| 10 | `load_run_id` | uuid | null |  |  | NULL |
| 11 | `source_system` | text | NOT NULL | `'AMC_OS_MANUAL'::text` |  | AMC_OS_MANUAL |
| 12 | `source_record_ref` | text | null |  |  | NULL |
| 13 | `source_as_of` | timestamp with time zone | null |  |  | NULL |
| 14 | `licence_tag` | text | null |  |  | NULL |
| 15 | `data_classification` | text | NOT NULL | `'INTERNAL'::text` |  | INTERNAL |
| 16 | `approval_request_id` | uuid | null |  |  | f0000000-0000-0000-0000-000000000016 |

- **Primary key:** `PRIMARY KEY (tenant_id, external_identifier_id, valid_period, recorded_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, scheme_code) REFERENCES master.identifier_scheme(tenant_id, scheme_code)`; `FOREIGN KEY (tenant_id, load_run_id) REFERENCES master.load_run(tenant_id, load_run_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING gist (tenant_id WITH =, external_identifier_id WITH =, valid_period WITH &&) WHERE ((superseded_at IS NULL)) DEFERRABLE INITIALLY DEFERRED`; `EXCLUDE USING gist (tenant_id WITH =, scheme_code WITH =, value WITH =, valid_period WITH &&) WHERE ((superseded_at IS NULL)) DEFERRABLE INITIALLY DEFERRED`
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** `master.tg_external_identifier_check`, `platform.tg_bt_guard`, `platform.tg_bt_stamp`, `platform.tg_bt_supersede`, `platform.tg_load_run_open`

### `master.external_identifier_closure`

| Attribute | Value |
| --- | --- |
| Purpose | Ends (END) or retracts (RETRACT) versions of master.external_identifier, with who, when, why and under which request (DA-001 §11, BT-3, BT-4, D-76). Insert-only. *(source: table comment in the DDL)* |
| First created in | DDL-001 |
| Time model | IO *(BT closure rows, D-76 (rule T4))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `end_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | REFERENCE_DATA — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `external_identifier_id` | uuid | NOT NULL |  |  | c7000000-0000-0000-0000-000000000001 |
| 3 | `closure_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 15e6f72f-9603-4104-8675-4507ac2c24e3 |
| 4 | `closure_kind` | text | NOT NULL |  |  | END |
| 5 | `end_date` | date | null |  |  | 2027-01-01 |
| 6 | `target_valid_period` | daterange | null |  |  | NULL |
| 7 | `target_recorded_at` | timestamp with time zone | null |  |  | NULL |
| 8 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:04.609493+05:30 |
| 9 | `closing_xact` | xid8 | NOT NULL | `pg_current_xact_id()` |  | 984 |
| 10 | `closed_by` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000002 |
| 11 | `request_id` | uuid | NOT NULL |  |  | f0000000-0000-0000-0000-000000000016 |
| 12 | `reason` | text | NOT NULL |  |  | symbol retired |

- **Primary key:** `PRIMARY KEY (tenant_id, closure_id)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** `btree (tenant_id, external_identifier_id, recorded_at)`
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_close`, `platform.tg_bt_closure_stamp`, `platform.tg_immutable`

### `master.identifier_scheme`

| Attribute | Value |
| --- | --- |
| Purpose | Outside code types (§3.4) *(source: DA-001 §4.4)* |
| First created in | DDL-001 |
| Time model | MU *(no insert-only, state or version trigger (rule T10))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | REFERENCE_DATA — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `scheme_code` | text | NOT NULL |  |  | ISIN |
| 3 | `description` | text | NOT NULL |  |  | International Securities Identification Number |
| 4 | `issuing_body` | text | NOT NULL |  |  | NSDL / CDSL (India) |
| 5 | `format_regex` | text | null |  |  | ^[A-Z]{2}[A-Z0-9]{9}[0-9]$ |
| 6 | `entity_types` | text[] | NOT NULL |  |  | ["SECURITY"] |
| 7 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:04.526123+05:30 |
| 8 | `row_version` | integer | NOT NULL | `1` |  | 1 |
| 9 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:04.526123+05:30 |
| 10 | `created_by` | uuid | null | `platform.current_user_id()` |  | 10000000-0000-0000-0000-000000000002 |

- **Primary key:** `PRIMARY KEY (tenant_id, scheme_code)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 2 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bump_version`

### `master.issuer`

| Attribute | Value |
| --- | --- |
| Purpose | Issuer golden record (LEI, CIN, sector, type) *(source: DA-001 §4.4)* |
| First created in | DDL-000 |
| Time model | BT *(anchor of a bi-temporal entity; versions in `master.issuer_version` (DA-001 §3.1))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | REFERENCE_DATA — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `issuer_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 41000000-0000-0000-0000-000000000001 |
| 3 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:04.846903+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, issuer_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`

### `master.issuer_group`

| Attribute | Value |
| --- | --- |
| Purpose | Issuer groups, incl. sponsor-group flag *(source: DA-001 §4.4)* |
| First created in | DDL-000 |
| Time model | BT *(anchor of a bi-temporal entity; versions in `master.issuer_group_version` (DA-001 §3.1))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | REFERENCE_DATA — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `group_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-11-30T10:00:00+00:00 |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, group_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`

### `master.issuer_group_version`

| Attribute | Value |
| --- | --- |
| Purpose | Versions of `master.issuer_group` (anchor and versions, DA-001 §3.1) *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-001 |
| Time model | BT *(bi-temporal triggers (rule T5))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `valid_period` (business validity); `recorded_at` / `superseded_at` (system time) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | REFERENCE_DATA — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `group_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `valid_period` | daterange | NOT NULL |  |  | [2026-04-01,) |
| 4 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |
| 5 | `superseded_at` | timestamp with time zone | null |  |  | NULL |
| 6 | `group_name` | text | NOT NULL |  |  | EXAMPLE |
| 7 | `is_sponsor_group` | boolean | NOT NULL | `false` |  | false |
| 8 | `load_run_id` | uuid | null |  |  | NULL |
| 9 | `source_system` | text | NOT NULL | `'AMC_OS_MANUAL'::text` |  | EXAMPLE |
| 10 | `source_record_ref` | text | null |  |  | NULL |
| 11 | `source_as_of` | timestamp with time zone | null |  |  | NULL |
| 12 | `licence_tag` | text | null |  |  | NULL |
| 13 | `data_classification` | text | NOT NULL | `'INTERNAL'::text` |  | EXAMPLE |
| 14 | `approval_request_id` | uuid | null |  |  | NULL |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, group_id, valid_period, recorded_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, group_id) REFERENCES master.issuer_group(tenant_id, group_id)`; `FOREIGN KEY (tenant_id, load_run_id) REFERENCES master.load_run(tenant_id, load_run_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING gist (tenant_id WITH =, group_id WITH =, valid_period WITH &&) WHERE ((superseded_at IS NULL)) DEFERRABLE INITIALLY DEFERRED`
- **Other indexes:** none
- **Check constraints:** 3 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_guard`, `platform.tg_bt_stamp`, `platform.tg_bt_supersede`, `platform.tg_load_run_open`

### `master.issuer_group_version_closure`

| Attribute | Value |
| --- | --- |
| Purpose | Ends (END) or retracts (RETRACT) versions of master.issuer_group_version, with who, when, why and under which request (DA-001 §11, BT-3, BT-4, D-76). Insert-only. *(source: table comment in the DDL)* |
| First created in | DDL-001 |
| Time model | IO *(BT closure rows, D-76 (rule T4))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `end_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | REFERENCE_DATA — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `group_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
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
- **Other indexes:** `btree (tenant_id, group_id, recorded_at)`
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_close`, `platform.tg_bt_closure_stamp`, `platform.tg_immutable`

### `master.issuer_version`

| Attribute | Value |
| --- | --- |
| Purpose | Versions of `master.issuer` (anchor and versions, DA-001 §3.1) *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-001 |
| Time model | BT *(bi-temporal triggers (rule T5))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `valid_period` (business validity); `recorded_at` / `superseded_at` (system time) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | REFERENCE_DATA — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `issuer_id` | uuid | NOT NULL |  |  | 41000000-0000-0000-0000-000000000001 |
| 3 | `valid_period` | daterange | NOT NULL |  |  | [2026-01-01,) |
| 4 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:04.849356+05:30 |
| 5 | `superseded_at` | timestamp with time zone | null |  |  | NULL |
| 6 | `legal_name` | text | NOT NULL |  |  | Alpha Corp Ltd |
| 7 | `lei` | character(20) | null |  |  | NULL |
| 8 | `cin` | text | null |  |  | NULL |
| 9 | `group_id` | uuid | null |  |  | NULL |
| 10 | `sector_code` | text | null |  |  | NULL |
| 11 | `issuer_type` | text | NOT NULL |  |  | CORPORATE |
| 12 | `load_run_id` | uuid | null |  |  | NULL |
| 13 | `source_system` | text | NOT NULL | `'AMC_OS_MANUAL'::text` |  | AMC_OS_MANUAL |
| 14 | `source_record_ref` | text | null |  |  | NULL |
| 15 | `source_as_of` | timestamp with time zone | null |  |  | NULL |
| 16 | `licence_tag` | text | null |  |  | NULL |
| 17 | `data_classification` | text | NOT NULL | `'INTERNAL'::text` |  | INTERNAL |
| 18 | `approval_request_id` | uuid | null |  |  | f0000000-0000-0000-0000-000000000001 |

- **Primary key:** `PRIMARY KEY (tenant_id, issuer_id, valid_period, recorded_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, group_id) REFERENCES master.issuer_group(tenant_id, group_id)`; `FOREIGN KEY (tenant_id, issuer_id) REFERENCES master.issuer(tenant_id, issuer_id)`; `FOREIGN KEY (tenant_id, load_run_id) REFERENCES master.load_run(tenant_id, load_run_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING gist (tenant_id WITH =, issuer_id WITH =, valid_period WITH &&) WHERE ((superseded_at IS NULL)) DEFERRABLE INITIALLY DEFERRED`; `EXCLUDE USING gist (tenant_id WITH =, lei WITH =, valid_period WITH &&) WHERE (((superseded_at IS NULL) AND (lei IS NOT NULL))) DEFERRABLE INITIALLY DEFERRED`
- **Other indexes:** none
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_guard`, `platform.tg_bt_stamp`, `platform.tg_bt_supersede`, `platform.tg_load_run_open`

### `master.issuer_version_closure`

| Attribute | Value |
| --- | --- |
| Purpose | Ends (END) or retracts (RETRACT) versions of master.issuer_version, with who, when, why and under which request (DA-001 §11, BT-3, BT-4, D-76). Insert-only. *(source: table comment in the DDL)* |
| First created in | DDL-001 |
| Time model | IO *(BT closure rows, D-76 (rule T4))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `end_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | REFERENCE_DATA — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `issuer_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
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
- **Other indexes:** `btree (tenant_id, issuer_id, recorded_at)`
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_close`, `platform.tg_bt_closure_stamp`, `platform.tg_immutable`

### `master.load_run`

| Attribute | Value |
| --- | --- |
| Purpose | Provenance of reference-data loads (§3.3) *(source: DA-001 §4.4)* |
| First created in | DDL-001 |
| Time model | MU *(no insert-only, state or version trigger (rule T10); DA-001 §4.4 says IO — see DBE-001 §7)* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `business_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | RAW_INBOUND — period **[VAL — REG-001]** *(provenance or raw inbound / outbound file (rule R4))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `load_run_id` | uuid | NOT NULL | `gen_random_uuid()` |  | b1000000-0000-0000-0000-000000000001 |
| 3 | `inbound_file_id` | uuid | null |  |  | b2000000-0000-0000-0000-000000000001 |
| 4 | `message_session_ref` | text | null |  |  | NULL |
| 5 | `adapter_name` | text | NOT NULL |  |  | test_adapter |
| 6 | `adapter_version` | text | NOT NULL |  |  | 1.0.0 |
| 7 | `canonical_family` | text | NOT NULL |  |  | SECURITY_MASTER |
| 8 | `business_date` | date | NOT NULL |  |  | 2026-11-20 |
| 9 | `started_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:04.526123+05:30 |
| 10 | `finished_at` | timestamp with time zone | null |  |  | 2026-12-12T20:25:04.67374+05:30 |
| 11 | `rows_loaded` | integer | null |  |  | 1 |
| 12 | `rows_quarantined` | integer | null |  |  | 0 |
| 13 | `status` | text | NOT NULL | `'RUNNING'::text` |  | COMPLETED |

- **Primary key:** `PRIMARY KEY (tenant_id, load_run_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_load_run_guard`

### `master.match_candidate`

| Attribute | Value |
| --- | --- |
| Purpose | Possible duplicates found by matching, for a steward to decide; for D13/D14/D01 records only findings are returned to the owner's queue (T9) *(source: DA-001 §4.4)* |
| First created in | DDL-001 |
| Time model | SM *(state-machine trigger (rule T7))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | REFERENCE_DATA — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `candidate_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `entity_type` | text | NOT NULL |  |  | EXAMPLE |
| 4 | `entity_id_a` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 5 | `entity_id_b` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 6 | `match_score` | numeric(9,6) | null |  |  | 1.000000 |
| 7 | `matcher_version` | text | NOT NULL |  |  | EXAMPLE |
| 8 | `owner_module` | text | NOT NULL |  |  | EXAMPLE |
| 9 | `status` | text | NOT NULL | `'OPEN'::text` |  | EXAMPLE |
| 10 | `decided_by` | uuid | null |  |  | NULL |
| 11 | `decision_reason` | text | null |  |  | NULL |
| 12 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-11-30T10:00:00+00:00 |
| 13 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-11-30T10:00:00+00:00 |
| 14 | `row_version` | integer | NOT NULL | `1` |  | 1 |
| 15 | `created_by` | uuid | null | `platform.current_user_id()` |  | NULL |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, candidate_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** `btree (tenant_id, entity_type, LEAST(entity_id_a, entity_id_b), GREATEST(entity_id_a, entity_id_b)) WHERE (status = ANY (ARRAY['OPEN'::text, 'ROUTED_TO_OWNER'::text]))`
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bump_version`, `platform.tg_state_history`, `platform.tg_state_machine`

### `master.match_candidate_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `master.match_candidate` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-001 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | REFERENCE_DATA — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `candidate_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |
| 4 | `from_state` | text | NOT NULL |  |  | EXAMPLE |
| 5 | `to_state` | text | NOT NULL |  |  | EXAMPLE |
| 6 | `cause` | text | NOT NULL |  |  | EXAMPLE |
| 7 | `changed_by` | uuid | null |  |  | NULL |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, candidate_id, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, candidate_id) REFERENCES master.match_candidate(tenant_id, candidate_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `master.match_candidate_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed state moves (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-001 |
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

### `master.security`

| Attribute | Value |
| --- | --- |
| Purpose | Security golden record (instrument type, issuer, face value, coupon, maturity, lot size, market-cap class, approval status) *(source: DA-001 §4.4)* |
| First created in | DDL-000 |
| Time model | BT *(anchor of a bi-temporal entity; versions in `master.security_version` (DA-001 §3.1))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | REFERENCE_DATA — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `security_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 40000000-0000-0000-0000-000000000001 |
| 3 | `isin` | character(12) | NOT NULL |  |  | INE000A01018 |
| 4 | `instrument_type` | text | NOT NULL |  |  | EQUITY |
| 5 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:04.221197+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, security_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** `UNIQUE (tenant_id, isin)`
- **Other indexes:** none
- **Check constraints:** 2 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`

### `master.security_schedule`

| Attribute | Value |
| --- | --- |
| Purpose | Coupon, call, put and redemption schedules of debt securities *(source: DA-001 §4.4)* |
| First created in | DDL-001 |
| Time model | BT *(bi-temporal triggers (rule T5))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `recorded_at` / `superseded_at` (system time); business date: `event_date`, `record_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | REFERENCE_DATA — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `security_id` | uuid | NOT NULL |  |  | 40000000-0000-0000-0000-000000000003 |
| 3 | `schedule_type` | text | NOT NULL |  |  | COUPON |
| 4 | `event_date` | date | NOT NULL |  |  | 2027-03-31 |
| 5 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:04.550069+05:30 |
| 6 | `superseded_at` | timestamp with time zone | null |  |  | NULL |
| 7 | `record_date` | date | null |  |  | NULL |
| 8 | `coupon_rate` | numeric(9,6) | null |  |  | 8.300000 |
| 9 | `principal_pct` | numeric(12,8) | null |  |  | NULL |
| 10 | `load_run_id` | uuid | null |  |  | NULL |
| 11 | `source_system` | text | NOT NULL | `'AMC_OS_MANUAL'::text` |  | AMC_OS_MANUAL |
| 12 | `source_record_ref` | text | null |  |  | NULL |
| 13 | `source_as_of` | timestamp with time zone | null |  |  | NULL |
| 14 | `licence_tag` | text | null |  |  | NULL |
| 15 | `data_classification` | text | NOT NULL | `'INTERNAL'::text` |  | INTERNAL |
| 16 | `approval_request_id` | uuid | null |  |  | f0000000-0000-0000-0000-000000000013 |

- **Primary key:** `PRIMARY KEY (tenant_id, security_id, schedule_type, event_date, recorded_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, load_run_id) REFERENCES master.load_run(tenant_id, load_run_id)`; `FOREIGN KEY (tenant_id, security_id) REFERENCES master.security(tenant_id, security_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING gist (tenant_id WITH =, security_id WITH =, schedule_type WITH =, event_date WITH =) WHERE ((superseded_at IS NULL)) DEFERRABLE INITIALLY DEFERRED`
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_guard`, `platform.tg_bt_stamp`, `platform.tg_bt_supersede`, `platform.tg_load_run_open`

### `master.security_schedule_closure`

| Attribute | Value |
| --- | --- |
| Purpose | Ends (END) or retracts (RETRACT) versions of master.security_schedule, with who, when, why and under which request (DA-001 §11, BT-3, BT-4, D-76). Insert-only. *(source: table comment in the DDL)* |
| First created in | DDL-001 |
| Time model | IO *(BT closure rows, D-76 (rule T4))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `event_date`, `end_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | REFERENCE_DATA — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `security_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `schedule_type` | text | NOT NULL |  |  | EXAMPLE |
| 4 | `event_date` | date | NOT NULL |  |  | 2026-11-30 |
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
- **Other indexes:** `btree (tenant_id, security_id, schedule_type, event_date, recorded_at)`
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_close`, `platform.tg_bt_closure_stamp`, `platform.tg_immutable`

### `master.security_version`

| Attribute | Value |
| --- | --- |
| Purpose | Versions of `master.security` (anchor and versions, DA-001 §3.1) *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-001 |
| Time model | BT *(bi-temporal triggers (rule T5))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `valid_period` (business validity); `recorded_at` / `superseded_at` (system time); business date: `maturity_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | REFERENCE_DATA — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `security_id` | uuid | NOT NULL |  |  | 40000000-0000-0000-0000-000000000002 |
| 3 | `valid_period` | daterange | NOT NULL |  |  | [2026-01-01,) |
| 4 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:04.530215+05:30 |
| 5 | `superseded_at` | timestamp with time zone | null |  |  | 2026-12-12T20:25:04.532527+05:30 |
| 6 | `short_name` | text | NOT NULL |  |  | BETA CORP |
| 7 | `issuer_id` | uuid | null |  |  | NULL |
| 8 | `currency_code` | character(3) | NOT NULL | `'INR'::bpchar` |  | INR |
| 9 | `face_value` | numeric(20,6) | null |  |  | NULL |
| 10 | `coupon_rate` | numeric(9,6) | null |  |  | NULL |
| 11 | `maturity_date` | date | null |  |  | NULL |
| 12 | `day_count` | text | null |  |  | NULL |
| 13 | `lot_size` | numeric(20,4) | NOT NULL | `1` |  | 1.0000 |
| 14 | `tick_size` | numeric(12,6) | null |  |  | NULL |
| 15 | `market_cap_class` | text | null |  |  | NULL |
| 16 | `status` | text | NOT NULL | `'ACTIVE'::text` |  | ACTIVE |
| 17 | `load_run_id` | uuid | null |  |  | NULL |
| 18 | `source_system` | text | NOT NULL | `'AMC_OS_MANUAL'::text` |  | AMC_OS_MANUAL |
| 19 | `source_record_ref` | text | null |  |  | NULL |
| 20 | `source_as_of` | timestamp with time zone | null |  |  | NULL |
| 21 | `licence_tag` | text | null |  |  | NULL |
| 22 | `data_classification` | text | NOT NULL | `'INTERNAL'::text` |  | INTERNAL |
| 23 | `approval_request_id` | uuid | null |  |  | f0000000-0000-0000-0000-000000000002 |

- **Primary key:** `PRIMARY KEY (tenant_id, security_id, valid_period, recorded_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, load_run_id) REFERENCES master.load_run(tenant_id, load_run_id)`; `FOREIGN KEY (currency_code) REFERENCES master.currency(currency_code)`; `FOREIGN KEY (tenant_id, issuer_id) REFERENCES master.issuer(tenant_id, issuer_id)`; `FOREIGN KEY (tenant_id, security_id) REFERENCES master.security(tenant_id, security_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING gist (tenant_id WITH =, security_id WITH =, valid_period WITH &&) WHERE ((superseded_at IS NULL)) DEFERRABLE INITIALLY DEFERRED`
- **Other indexes:** none
- **Check constraints:** 7 (see the DDL)
- **Triggers (rules enforced in the database):** `master.tg_security_version_check`, `platform.tg_bt_guard`, `platform.tg_bt_stamp`, `platform.tg_bt_supersede`, `platform.tg_load_run_open`

### `master.security_version_closure`

| Attribute | Value |
| --- | --- |
| Purpose | Ends (END) or retracts (RETRACT) versions of master.security_version, with who, when, why and under which request (DA-001 §11, BT-3, BT-4, D-76). Insert-only. *(source: table comment in the DDL)* |
| First created in | DDL-001 |
| Time model | IO *(BT closure rows, D-76 (rule T4))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `end_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | REFERENCE_DATA — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `security_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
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
- **Other indexes:** `btree (tenant_id, security_id, recorded_at)`
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_close`, `platform.tg_bt_closure_stamp`, `platform.tg_immutable`

### `master.source_precedence_rule`

| Attribute | Value |
| --- | --- |
| Purpose | Which provider wins for which field when sources disagree *(source: DA-001 §4.4)* |
| First created in | DDL-001 |
| Time model | VR *(frozen-version trigger; its status is a state machine (rule T6))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `valid_period` (business validity) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | REFERENCE_DATA — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `entity_type` | text | NOT NULL |  |  | SECURITY |
| 3 | `field_name` | text | NOT NULL |  |  | short_name |
| 4 | `version_no` | integer | NOT NULL |  |  | 1 |
| 5 | `provider_order` | text[] | NOT NULL |  |  | ["NSE","BSE"] |
| 6 | `valid_period` | daterange | NOT NULL |  |  | [2026-12-01,) |
| 7 | `status` | text | NOT NULL | `'DRAFT'::text` |  | REJECTED |
| 8 | `maker_user_id` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000001 |
| 9 | `approval_request_id` | uuid | null |  |  | NULL |
| 10 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:04.686952+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, entity_type, field_name, version_no)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING gist (tenant_id WITH =, entity_type WITH =, field_name WITH =, valid_period WITH &&) WHERE ((status = 'APPROVED'::text))`
- **Other indexes:** none
- **Check constraints:** 6 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_state_history`, `platform.tg_state_machine`, `platform.tg_vr_frozen`

### `master.source_precedence_rule_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `master.source_precedence_rule` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-001 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | REFERENCE_DATA — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `entity_type` | text | NOT NULL |  |  | SECURITY |
| 3 | `field_name` | text | NOT NULL |  |  | short_name |
| 4 | `version_no` | integer | NOT NULL |  |  | 1 |
| 5 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:04.688763+05:30 |
| 6 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 7 | `to_state` | text | NOT NULL |  |  | DRAFT |
| 8 | `cause` | text | NOT NULL |  |  | CREATE |
| 9 | `changed_by` | uuid | null |  |  | NULL |

- **Primary key:** `PRIMARY KEY (tenant_id, entity_type, field_name, version_no, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, entity_type, field_name, version_no) REFERENCES master.source_precedence_rule(tenant_id, entity_type, field_name, version_no)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `master.source_precedence_rule_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed state moves (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-001 |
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

### `master.steward_request`

| Attribute | Value |
| --- | --- |
| Purpose | Request to create or change a golden record (WF-041), with evidence *(source: DA-001 §4.4)* |
| First created in | DDL-001 |
| Time model | SM *(state-machine trigger (rule T7))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | REFERENCE_DATA — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `request_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `request_kind` | text | NOT NULL |  |  | EXAMPLE |
| 4 | `entity_type` | text | NOT NULL |  |  | EXAMPLE |
| 5 | `entity_id` | uuid | null |  |  | NULL |
| 6 | `requested_by` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 7 | `requesting_module` | text | NOT NULL |  |  | EXAMPLE |
| 8 | `proposed_change` | jsonb | NOT NULL |  |  | {} |
| 9 | `evidence_document_id` | uuid | null |  |  | NULL |
| 10 | `status` | text | NOT NULL | `'SUBMITTED'::text` |  | EXAMPLE |
| 11 | `approval_request_id` | uuid | null |  |  | NULL |
| 12 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-11-30T10:00:00+00:00 |
| 13 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-11-30T10:00:00+00:00 |
| 14 | `row_version` | integer | NOT NULL | `1` |  | 1 |
| 15 | `created_by` | uuid | null | `platform.current_user_id()` |  | NULL |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, request_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bump_version`, `platform.tg_state_history`, `platform.tg_state_machine`

### `master.steward_request_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `master.steward_request` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-001 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | REFERENCE_DATA — period **[VAL — REG-001]** *(owning schema (rule R1))* |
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
- **Foreign keys:** `FOREIGN KEY (tenant_id, request_id) REFERENCES master.steward_request(tenant_id, request_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `master.steward_request_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed state moves (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-001 |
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
| 2 | `to_state` | text | NOT NULL |  |  | SUBMITTED |
| 3 | `cause` | text | NOT NULL |  |  | CREATE |

- **Primary key:** `PRIMARY KEY (from_state, to_state, cause)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** none
