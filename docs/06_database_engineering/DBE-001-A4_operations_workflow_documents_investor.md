---
id: DBE-001-A4
title: Data dictionary annex A4 — Operations, workflow, documents, investor (D12, D13)
status: Draft
version: 0.1
owner: Data Architect
approver: Project owner (interim ARB)
work_package: WP4
last_updated: 2026-12-12
---

# DBE-001-A4 — Data dictionary: Operations, workflow, documents, investor (D12, D13)

Annex of [DBE-001](DBE-001_data_dictionary.md). **Generated** from the PostgreSQL catalogue of the reference database (every `database/ddl/*.sql` applied, every `database/tests/*.sql` run) by [`tools/dbe001_generate.py`](tools/dbe001_generate.py); do not edit by hand — change the DDL or the rules in DBE-001 §4 and generate again. Rules (C…, R…, U…, T…) are DBE-001 §4. Retention periods are **[VAL — REG-001, Step 25]**. Everything here is **[DES]** unless labelled otherwise.

Schemas: [`operations`](#operations), [`workflow`](#workflow), [`documents`](#documents), [`investor`](#investor).

## operations

### `operations.break_action`

| Attribute | Value |
| --- | --- |
| Purpose | Actions taken on a break and links between breaks *(source: DA-001 §4.16)* |
| First created in | DDL-004 |
| Time model | IO *(insert-only trigger (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | OPERATIONS_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `action_id` | uuid | NOT NULL | `gen_random_uuid()` |  | b4fca5a5-d0d2-4df8-b47b-4040eba9cfb1 |
| 3 | `break_id` | uuid | NOT NULL |  |  | d4000000-0000-0000-0000-000000003602 |
| 4 | `action_type` | text | NOT NULL |  |  | LINK |
| 5 | `linked_break_id` | uuid | null |  |  | d4000000-0000-0000-0000-000000003601 |
| 6 | `evidence_document_id` | uuid | null |  |  | NULL |
| 7 | `comment` | text | null |  |  | same root |
| 8 | `actor_user_id` | uuid | null |  |  | 10000000-0000-0000-0000-000000000009 |
| 9 | `acted_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.699741+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, action_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, break_id) REFERENCES operations.recon_break(tenant_id, break_id)`; `FOREIGN KEY (tenant_id, linked_break_id) REFERENCES operations.recon_break(tenant_id, break_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`, `platform.tg_set_actor`

### `operations.checklist_definition`

| Attribute | Value |
| --- | --- |
| Purpose | Checklist definitions and each day-close record *(source: DA-001 §4.16)* |
| First created in | DDL-004 |
| Time model | VR *(frozen-version trigger; its status is a state machine (rule T6))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | OPERATIONS_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `checklist_id` | uuid | NOT NULL |  |  | d4000000-0000-0000-0000-000000003801 |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `name` | text | NOT NULL |  |  | Daily close |
| 5 | `status` | text | NOT NULL | `'DRAFT'::text` |  | APPROVED |
| 6 | `maker_user_id` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000002 |
| 7 | `approved_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000001 |
| 8 | `approved_at` | timestamp with time zone | null |  |  | 2026-12-12T20:25:05.709524+05:30 |
| 9 | `approval_request_id` | uuid | null |  |  | d4000000-0000-0000-0000-0000000000a8 |
| 10 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.700957+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, checklist_id, version_no)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING btree (tenant_id WITH =, checklist_id WITH =) WHERE ((status = 'APPROVED'::text)) DEFERRABLE INITIALLY DEFERRED`
- **Other indexes:** none
- **Check constraints:** 2 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_set_actor`, `platform.tg_set_checker`, `platform.tg_state_history`, `platform.tg_state_machine`, `platform.tg_vr_frozen`

### `operations.checklist_definition_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `operations.checklist_definition` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-004 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | OPERATIONS_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `checklist_id` | uuid | NOT NULL |  |  | d4000000-0000-0000-0000-000000003801 |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.706852+05:30 |
| 5 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 6 | `to_state` | text | NOT NULL |  |  | DRAFT |
| 7 | `cause` | text | NOT NULL |  |  | CREATE |
| 8 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000002 |

- **Primary key:** `PRIMARY KEY (tenant_id, checklist_id, version_no, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, checklist_id, version_no) REFERENCES operations.checklist_definition(tenant_id, checklist_id, version_no)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `operations.checklist_definition_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of operations.checklist_definition.status (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-004 |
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

### `operations.checklist_item`

| Attribute | Value |
| --- | --- |
| Purpose | Items of one checklist-definition version: code, description, owning department, whether critical; rows change only while the version is `DRAFT` *(source: written for DBE-001 from the DDL)* |
| First created in | DDL-004 |
| Time model | MU *(rows of a parent record, changeable only while the parent is in its open state (rule T9))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | OPERATIONS_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `checklist_id` | uuid | NOT NULL |  |  | d4000000-0000-0000-0000-000000003801 |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `item_code` | text | NOT NULL |  |  | NAV_PUBLISHED |
| 5 | `description` | text | NOT NULL |  |  | NAV published |
| 6 | `owner_department` | text | NOT NULL |  |  | DEP-07 |
| 7 | `is_critical` | boolean | NOT NULL |  |  | true |

- **Primary key:** `PRIMARY KEY (tenant_id, checklist_id, version_no, item_code)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, checklist_id, version_no) REFERENCES operations.checklist_definition(tenant_id, checklist_id, version_no)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 2 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_parent_state_guard`

### `operations.connection`

| Attribute | Value |
| --- | --- |
| Purpose | Connection register: provider, channel, owning module, credentials reference (never the secret), ack time limit, status (INT-001 §2, OUT3) *(source: DA-001 §4.16)* |
| First created in | DDL-004 |
| Time model | BT *(anchor of a bi-temporal entity; versions in `operations.connection_version` (DA-001 §3.1))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | OPERATIONS_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `connection_id` | uuid | NOT NULL | `gen_random_uuid()` |  | d4000000-0000-0000-0000-000000000c01 |
| 3 | `provider_code` | text | NOT NULL |  |  | CUSTODIAN_X |
| 4 | `channel` | text | NOT NULL |  |  | SFTP |
| 5 | `owning_module` | text | NOT NULL |  |  | D12 |
| 6 | `direction` | text | NOT NULL |  |  | INBOUND |
| 7 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.577373+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, connection_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** `UNIQUE (tenant_id, provider_code, channel, owning_module, direction)`
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`

### `operations.connection_version`

| Attribute | Value |
| --- | --- |
| Purpose | Versions of `operations.connection` (anchor and versions, DA-001 §3.1) *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-004 |
| Time model | BT *(bi-temporal triggers (rule T5))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `valid_period` (business validity); `recorded_at` / `superseded_at` (system time) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | OPERATIONS_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `connection_id` | uuid | NOT NULL |  |  | d4000000-0000-0000-0000-000000000c01 |
| 3 | `valid_period` | daterange | NOT NULL |  |  | [2026-01-01,) |
| 4 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.5895+05:30 |
| 5 | `superseded_at` | timestamp with time zone | null |  |  | NULL |
| 6 | `endpoint_ref` | text | NOT NULL |  |  | sftp-endpoint-1 |
| 7 | `credentials_ref` | text | null |  |  | secret://custodian-x/sftp |
| 8 | `ack_time_limit` | interval | null |  |  | 00:30:00 |
| 9 | `status` | text | NOT NULL |  |  | ACTIVE |
| 10 | `approval_request_id` | uuid | NOT NULL |  |  | d4000000-0000-0000-0000-0000000000a2 |

- **Primary key:** `PRIMARY KEY (tenant_id, connection_id, valid_period, recorded_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, connection_id) REFERENCES operations.connection(tenant_id, connection_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING gist (tenant_id WITH =, connection_id WITH =, valid_period WITH &&) WHERE ((superseded_at IS NULL)) DEFERRABLE INITIALLY DEFERRED`
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_guard`, `platform.tg_bt_stamp`, `platform.tg_bt_supersede`

### `operations.connection_version_closure`

| Attribute | Value |
| --- | --- |
| Purpose | Ends (END) or retracts (RETRACT) versions of operations.connection_version, with who, when, why and under which request (DA-001 §11, BT-3, BT-4, D-76). Insert-only. *(source: table comment in the DDL)* |
| First created in | DDL-004 |
| Time model | IO *(BT closure rows, D-76 (rule T4))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `end_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | OPERATIONS_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `connection_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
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
- **Other indexes:** `btree (tenant_id, connection_id, recorded_at)`
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_close`, `platform.tg_bt_closure_stamp`, `platform.tg_immutable`

### `operations.cutoff`

| Attribute | Value |
| --- | --- |
| Purpose | Cut-off register on top of the holiday calendar (T17) *(source: DA-001 §4.16)* |
| First created in | DDL-004 |
| Time model | BT *(bi-temporal triggers (rule T5))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `valid_period` (business validity); `recorded_at` / `superseded_at` (system time) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | OPERATIONS_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `cutoff_code` | text | NOT NULL |  |  | EXAMPLE |
| 3 | `valid_period` | daterange | NOT NULL |  |  | [2026-04-01,) |
| 4 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |
| 5 | `superseded_at` | timestamp with time zone | null |  |  | NULL |
| 6 | `calendar_code` | text | NOT NULL |  |  | EXAMPLE |
| 7 | `cutoff_time` | time without time zone | NOT NULL |  |  | … |
| 8 | `applies_to` | text | NOT NULL |  |  | EXAMPLE |
| 9 | `regulatory` | boolean | NOT NULL |  |  | false |
| 10 | `approval_request_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, cutoff_code, valid_period, recorded_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING gist (tenant_id WITH =, cutoff_code WITH =, valid_period WITH &&) WHERE ((superseded_at IS NULL)) DEFERRABLE INITIALLY DEFERRED`
- **Other indexes:** none
- **Check constraints:** 2 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_guard`, `platform.tg_bt_stamp`, `platform.tg_bt_supersede`

### `operations.cutoff_closure`

| Attribute | Value |
| --- | --- |
| Purpose | Ends (END) or retracts (RETRACT) versions of operations.cutoff, with who, when, why and under which request (DA-001 §11, BT-3, BT-4, D-76). Insert-only. *(source: table comment in the DDL)* |
| First created in | DDL-004 |
| Time model | IO *(BT closure rows, D-76 (rule T4))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `end_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | OPERATIONS_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `cutoff_code` | text | NOT NULL |  |  | EXAMPLE |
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
- **Other indexes:** `btree (tenant_id, cutoff_code, recorded_at)`
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_close`, `platform.tg_bt_closure_stamp`, `platform.tg_immutable`

### `operations.day_close`

| Attribute | Value |
| --- | --- |
| Purpose | Checklist definitions and each day-close record *(source: DA-001 §4.16)* |
| First created in | DDL-004 |
| Time model | SM *(state-machine trigger (rule T7))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `business_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | OPERATIONS_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `business_date` | date | NOT NULL |  |  | 2026-12-01 |
| 3 | `state` | text | NOT NULL | `'IN_PROGRESS'::text` |  | CLOSED |
| 4 | `signed_off_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000002 |
| 5 | `signed_off_at` | timestamp with time zone | null |  |  | 2026-12-12T20:25:05.721394+05:30 |
| 6 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.700957+05:30 |
| 7 | `row_version` | integer | NOT NULL | `1` |  | 2 |

- **Primary key:** `PRIMARY KEY (tenant_id, business_date)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, business_date) REFERENCES operations.day_plan(tenant_id, business_date)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 1 (see the DDL)
- **Triggers (rules enforced in the database):** `operations.tg_day_close_gate`, `platform.tg_bump_version`, `platform.tg_set_checker`, `platform.tg_state_history`, `platform.tg_state_machine`

### `operations.day_close_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `operations.day_close` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-004 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `business_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | OPERATIONS_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `business_date` | date | NOT NULL |  |  | 2026-12-01 |
| 3 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.71382+05:30 |
| 4 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 5 | `to_state` | text | NOT NULL |  |  | IN_PROGRESS |
| 6 | `cause` | text | NOT NULL |  |  | CREATE |
| 7 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000001 |

- **Primary key:** `PRIMARY KEY (tenant_id, business_date, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, business_date) REFERENCES operations.day_close(tenant_id, business_date)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `operations.day_close_item`

| Attribute | Value |
| --- | --- |
| Purpose | Status of each checklist item in one business day's close (`OPEN`, `DONE`, or `CARRIED` with an exception); rows change only while the day close is `IN_PROGRESS` *(source: written for DBE-001 from the DDL)* |
| First created in | DDL-004 |
| Time model | MU *(rows of a parent record, changeable only while the parent is in its open state (rule T9))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `business_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | OPERATIONS_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `business_date` | date | NOT NULL |  |  | 2026-12-01 |
| 3 | `item_code` | text | NOT NULL |  |  | NAV_PUBLISHED |
| 4 | `status` | text | NOT NULL | `'OPEN'::text` |  | DONE |
| 5 | `exception_id` | uuid | null |  |  | NULL |
| 6 | `done_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000001 |
| 7 | `done_at` | timestamp with time zone | null |  |  | 2026-12-12T20:25:05.715046+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, business_date, item_code)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, business_date) REFERENCES operations.day_close(tenant_id, business_date)`; `FOREIGN KEY (tenant_id, exception_id) REFERENCES operations.exception(tenant_id, exception_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 2 (see the DDL)
- **Triggers (rules enforced in the database):** `operations.tg_day_close_item_rules`, `platform.tg_parent_state_guard`

### `operations.day_close_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of operations.day_close.state (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-004 |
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
| 2 | `to_state` | text | NOT NULL |  |  | IN_PROGRESS |
| 3 | `cause` | text | NOT NULL |  |  | CREATE |

- **Primary key:** `PRIMARY KEY (from_state, to_state, cause)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** none

### `operations.day_plan`

| Attribute | Value |
| --- | --- |
| Purpose | Operational day plan per business date *(source: DA-001 §4.16)* |
| First created in | DDL-004 |
| Time model | SM *(state-machine trigger (rule T7))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `business_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | OPERATIONS_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `business_date` | date | NOT NULL |  |  | 2026-12-01 |
| 3 | `calendar_code` | text | NOT NULL |  |  | NSE_EQ |
| 4 | `checklist_id` | uuid | NOT NULL |  |  | d4000000-0000-0000-0000-000000003801 |
| 5 | `checklist_version_no` | integer | NOT NULL |  |  | 1 |
| 6 | `plan_revision` | integer | NOT NULL | `1` |  | 1 |
| 7 | `state` | text | NOT NULL | `'PREPARED'::text` |  | CLOSED |
| 8 | `prepared_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.710492+05:30 |
| 9 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.700957+05:30 |
| 10 | `row_version` | integer | NOT NULL | `1` |  | 3 |

- **Primary key:** `PRIMARY KEY (tenant_id, business_date)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, checklist_id, checklist_version_no) REFERENCES operations.checklist_definition(tenant_id, checklist_id, version_no)`; `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 1 (see the DDL)
- **Triggers (rules enforced in the database):** `operations.tg_day_plan_checklist`, `operations.tg_day_plan_closed`, `platform.tg_bump_version`, `platform.tg_state_history`, `platform.tg_state_machine`

### `operations.day_plan_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `operations.day_plan` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-004 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `business_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | OPERATIONS_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `business_date` | date | NOT NULL |  |  | 2026-12-01 |
| 3 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.71145+05:30 |
| 4 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 5 | `to_state` | text | NOT NULL |  |  | PREPARED |
| 6 | `cause` | text | NOT NULL |  |  | CREATE |
| 7 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000001 |

- **Primary key:** `PRIMARY KEY (tenant_id, business_date, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, business_date) REFERENCES operations.day_plan(tenant_id, business_date)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `operations.day_plan_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of operations.day_plan.state (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-004 |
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
| 2 | `to_state` | text | NOT NULL |  |  | PREPARED |
| 3 | `cause` | text | NOT NULL |  |  | CREATE |

- **Primary key:** `PRIMARY KEY (from_state, to_state, cause)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** none

### `operations.exception`

| Attribute | Value |
| --- | --- |
| Purpose | Operations exception queue item (incl. dead letters raised by any module, EA-007 D6) *(source: DA-001 §4.16)* |
| First created in | DDL-004 |
| Time model | SM *(state-machine trigger (rule T7))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `business_date`, `carried_to_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | OPERATIONS_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `exception_id` | uuid | NOT NULL | `gen_random_uuid()` |  | d4000000-0000-0000-0000-000000003702 |
| 3 | `business_date` | date | NOT NULL |  |  | 2026-12-01 |
| 4 | `source_module` | text | NOT NULL |  |  | D12 |
| 5 | `category` | text | NOT NULL |  |  | MINOR |
| 6 | `is_critical` | boolean | NOT NULL |  |  | false |
| 7 | `object_type` | text | null |  |  | NULL |
| 8 | `object_id` | uuid | null |  |  | NULL |
| 9 | `dead_letter_ref` | uuid | null |  |  | NULL |
| 10 | `description` | text | NOT NULL |  |  | minor item |
| 11 | `owner_user_id` | uuid | null |  |  | NULL |
| 12 | `carried_to_date` | date | null |  |  | NULL |
| 13 | `state` | text | NOT NULL | `'OPEN'::text` |  | OPEN |
| 14 | `resolution_note` | text | null |  |  | NULL |
| 15 | `resolved_by` | uuid | null |  |  | NULL |
| 16 | `resolved_at` | timestamp with time zone | null |  |  | NULL |
| 17 | `raised_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000009 |
| 18 | `raised_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.702582+05:30 |
| 19 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.700957+05:30 |
| 20 | `row_version` | integer | NOT NULL | `1` |  | 1 |

- **Primary key:** `PRIMARY KEY (tenant_id, exception_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** `btree (tenant_id, business_date, is_critical) WHERE (state = ANY (ARRAY['OPEN'::text, 'ASSIGNED'::text]))`
- **Check constraints:** 9 (see the DDL)
- **Triggers (rules enforced in the database):** `operations.tg_exception_closed`, `operations.tg_exception_day_open`, `platform.tg_bump_version`, `platform.tg_fixed_except`, `platform.tg_set_actor`, `platform.tg_set_checker`, `platform.tg_state_history`, `platform.tg_state_machine`

### `operations.exception_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `operations.exception` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-004 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | OPERATIONS_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `exception_id` | uuid | NOT NULL |  |  | d4000000-0000-0000-0000-000000003701 |
| 3 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.70321+05:30 |
| 4 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 5 | `to_state` | text | NOT NULL |  |  | OPEN |
| 6 | `cause` | text | NOT NULL |  |  | CREATE |
| 7 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000009 |

- **Primary key:** `PRIMARY KEY (tenant_id, exception_id, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, exception_id) REFERENCES operations.exception(tenant_id, exception_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `operations.exception_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of operations.exception.state (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-004 |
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

### `operations.expected_file`

| Attribute | Value |
| --- | --- |
| Purpose | Expected-file schedule: which file from whom by what time *(source: DA-001 §4.16)* |
| First created in | DDL-004 |
| Time model | BT *(anchor of a bi-temporal entity; versions in `operations.expected_file_version` (DA-001 §3.1))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | OPERATIONS_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `expected_file_id` | uuid | NOT NULL | `gen_random_uuid()` |  | d4000000-0000-0000-0000-000000003301 |
| 3 | `connection_id` | uuid | NOT NULL |  |  | d4000000-0000-0000-0000-000000000c01 |
| 4 | `file_type` | text | NOT NULL |  |  | CUSTODY_HOLDINGS |
| 5 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.663216+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, expected_file_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, connection_id) REFERENCES operations.connection(tenant_id, connection_id)`; `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** `UNIQUE (tenant_id, connection_id, file_type)`
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`

### `operations.expected_file_status`

| Attribute | Value |
| --- | --- |
| Purpose | For each business date, whether each expected file arrived, late or missing *(source: DA-001 §4.16)* |
| First created in | DDL-004 |
| Time model | IO *(insert-only trigger (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `business_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | OPERATIONS_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `business_date` | date | NOT NULL |  |  | 2026-12-01 |
| 3 | `expected_file_id` | uuid | NOT NULL |  |  | d4000000-0000-0000-0000-000000003301 |
| 4 | `observation_no` | integer | NOT NULL |  |  | 1 |
| 5 | `status` | text | NOT NULL |  |  | MISSING |
| 6 | `inbound_file_id` | uuid | null |  |  | NULL |
| 7 | `observed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.677747+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, business_date, expected_file_id, observation_no)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, expected_file_id) REFERENCES operations.expected_file(tenant_id, expected_file_id)`; `FOREIGN KEY (tenant_id, inbound_file_id) REFERENCES operations.inbound_file(tenant_id, file_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 3 (see the DDL)
- **Triggers (rules enforced in the database):** `operations.tg_expected_file_status`, `platform.tg_immutable`

### `operations.expected_file_version`

| Attribute | Value |
| --- | --- |
| Purpose | Versions of `operations.expected_file` (anchor and versions, DA-001 §3.1) *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-004 |
| Time model | BT *(bi-temporal triggers (rule T5))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `valid_period` (business validity); `recorded_at` / `superseded_at` (system time) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | OPERATIONS_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `expected_file_id` | uuid | NOT NULL |  |  | d4000000-0000-0000-0000-000000003301 |
| 3 | `valid_period` | daterange | NOT NULL |  |  | [2026-01-01,) |
| 4 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.675807+05:30 |
| 5 | `superseded_at` | timestamp with time zone | null |  |  | NULL |
| 6 | `calendar_code` | text | NOT NULL |  |  | NSE_EQ |
| 7 | `window_start` | time without time zone | NOT NULL |  |  | 07:00:00 |
| 8 | `window_end` | time without time zone | NOT NULL |  |  | 09:00:00 |
| 9 | `is_critical` | boolean | NOT NULL |  |  | true |
| 10 | `owner_department` | text | NOT NULL |  |  | DEP-06 |
| 11 | `approval_request_id` | uuid | NOT NULL |  |  | d4000000-0000-0000-0000-0000000000a5 |

- **Primary key:** `PRIMARY KEY (tenant_id, expected_file_id, valid_period, recorded_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, expected_file_id) REFERENCES operations.expected_file(tenant_id, expected_file_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING gist (tenant_id WITH =, expected_file_id WITH =, valid_period WITH &&) WHERE ((superseded_at IS NULL)) DEFERRABLE INITIALLY DEFERRED`
- **Other indexes:** none
- **Check constraints:** 3 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_guard`, `platform.tg_bt_stamp`, `platform.tg_bt_supersede`

### `operations.expected_file_version_closure`

| Attribute | Value |
| --- | --- |
| Purpose | Ends (END) or retracts (RETRACT) versions of operations.expected_file_version, with who, when, why and under which request (DA-001 §11, BT-3, BT-4, D-76). Insert-only. *(source: table comment in the DDL)* |
| First created in | DDL-004 |
| Time model | IO *(BT closure rows, D-76 (rule T4))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `end_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | OPERATIONS_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `expected_file_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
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
- **Other indexes:** `btree (tenant_id, expected_file_id, recorded_at)`
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_close`, `platform.tg_bt_closure_stamp`, `platform.tg_immutable`

### `operations.file_load`

| Attribute | Value |
| --- | --- |
| Purpose | Which modules are loading a file (review STEP-16d round 1, finding 2).  Every module that loads rows from an inbound file (DA-001 §3.3: master, product, execution, settlement, compliance, accounting, valuation, nav, operations, investor, ...) registers its load here through the Operations module's interface when it starts and records the end when its own load run finishes, so the file register never reads another module's load_run table (EA-003 B2).  A load is registered only while the file is PARSED (the file row is read FOR SHARE, so the move to LOADED waits for it); module and load run never change; STARTED -> FINISHED \| FAILED.  Whether the module's own load run really finished is the module's record; a difference is found by reconciliation, not by this table [DES]. *(source: comment above the table in DDL-004)* |
| First created in | DDL-004 |
| Time model | SM *(state-machine trigger (rule T7))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | RAW_INBOUND — period **[VAL — REG-001]** *(provenance or raw inbound / outbound file (rule R4))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `file_id` | uuid | NOT NULL |  |  | d4000000-0000-0000-0000-000000003001 |
| 3 | `module_code` | text | NOT NULL |  |  | D12 |
| 4 | `load_run_ref` | uuid | NOT NULL |  |  | d4000000-0000-0000-0000-000000003102 |
| 5 | `state` | text | NOT NULL | `'STARTED'::text` |  | FINISHED |
| 6 | `registered_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000009 |
| 7 | `registered_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.668833+05:30 |
| 8 | `finished_at` | timestamp with time zone | null |  |  | 2026-12-12T20:25:05.6706+05:30 |
| 9 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.663216+05:30 |
| 10 | `row_version` | integer | NOT NULL | `1` |  | 2 |

- **Primary key:** `PRIMARY KEY (tenant_id, file_id, module_code, load_run_ref)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, file_id) REFERENCES operations.inbound_file(tenant_id, file_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 2 (see the DDL)
- **Triggers (rules enforced in the database):** `operations.tg_file_load_finished`, `platform.tg_bump_version`, `platform.tg_fixed_except`, `platform.tg_parent_state_guard`, `platform.tg_set_actor`, `platform.tg_state_history`, `platform.tg_state_machine`

### `operations.file_load_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `operations.file_load` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-004 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | RAW_INBOUND — period **[VAL — REG-001]** *(retention class of its parent `operations.file_load` (rule R5))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `file_id` | uuid | NOT NULL |  |  | d4000000-0000-0000-0000-000000003001 |
| 3 | `module_code` | text | NOT NULL |  |  | D07 |
| 4 | `load_run_ref` | uuid | NOT NULL |  |  | d4000000-0000-0000-0000-000000003101 |
| 5 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.669642+05:30 |
| 6 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 7 | `to_state` | text | NOT NULL |  |  | STARTED |
| 8 | `cause` | text | NOT NULL |  |  | CREATE |
| 9 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000009 |

- **Primary key:** `PRIMARY KEY (tenant_id, file_id, module_code, load_run_ref, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, file_id, module_code, load_run_ref) REFERENCES operations.file_load(tenant_id, file_id, module_code, load_run_ref)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `operations.file_load_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of operations.file_load.state (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-004 |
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
| 2 | `to_state` | text | NOT NULL |  |  | STARTED |
| 3 | `cause` | text | NOT NULL |  |  | CREATE |

- **Primary key:** `PRIMARY KEY (from_state, to_state, cause)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** none

### `operations.inbound_file`

| Attribute | Value |
| --- | --- |
| Purpose | Inbound file register with hash and duplicate key (§3.3) *(source: DA-001 §4.16)* |
| First created in | DDL-000 |
| Time model | SM *(state-machine trigger (rule T7))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `business_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | RAW_INBOUND — period **[VAL — REG-001]** *(provenance or raw inbound / outbound file (rule R4))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `file_id` | uuid | NOT NULL | `gen_random_uuid()` |  | d4000000-0000-0000-0000-000000003002 |
| 3 | `sender` | text | NOT NULL |  |  | CUSTODIAN_X |
| 4 | `file_type` | text | NOT NULL |  |  | CUSTODY_HOLDINGS |
| 5 | `business_date` | date | NOT NULL |  |  | 2026-12-01 |
| 6 | `object_key` | text | NOT NULL |  |  | s3://raw/hold-2.csv |
| 7 | `sha256` | bytea | NOT NULL |  |  | (bytea, 32 bytes) |
| 8 | `received_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.663216+05:30 |
| 9 | `parse_status` | text | NOT NULL | `'RECEIVED'::text` |  | RECEIVED |
| 10 | `connection_id` | uuid | null |  |  | d4000000-0000-0000-0000-000000000c01 |
| 11 | `record_count` | integer | null |  |  | NULL |
| 12 | `control_amount` | numeric(24,4) | null |  |  | NULL |
| 13 | `control_units` | numeric(24,6) | null |  |  | NULL |
| 14 | `status_reason` | text | null |  |  | NULL |
| 15 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.663216+05:30 |
| 16 | `row_version` | integer | NOT NULL | `1` |  | 1 |

- **Primary key:** `PRIMARY KEY (tenant_id, file_id)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** `UNIQUE (tenant_id, sender, business_date, sha256)`
- **Other indexes:** none
- **Check constraints:** 3 (see the DDL)
- **Triggers (rules enforced in the database):** `operations.tg_inbound_file_loaded`, `platform.tg_bump_version`, `platform.tg_fixed_except`, `platform.tg_state_history`, `platform.tg_state_machine`

### `operations.inbound_file_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `operations.inbound_file` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-004 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | RAW_INBOUND — period **[VAL — REG-001]** *(retention class of its parent `operations.inbound_file` (rule R5))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `file_id` | uuid | NOT NULL |  |  | d4000000-0000-0000-0000-000000003001 |
| 3 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.664763+05:30 |
| 4 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 5 | `to_state` | text | NOT NULL |  |  | RECEIVED |
| 6 | `cause` | text | NOT NULL |  |  | CREATE |
| 7 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000009 |

- **Primary key:** `PRIMARY KEY (tenant_id, file_id, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, file_id) REFERENCES operations.inbound_file(tenant_id, file_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `operations.inbound_file_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of operations.inbound_file.parse_status (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-004 |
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
| 2 | `to_state` | text | NOT NULL |  |  | RECEIVED |
| 3 | `cause` | text | NOT NULL |  |  | CREATE |

- **Primary key:** `PRIMARY KEY (from_state, to_state, cause)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** none

### `operations.load_run`

| Attribute | Value |
| --- | --- |
| Purpose | Provenance of corporate-action and statement loads *(source: DA-001 §4.16)* |
| First created in | DDL-004 |
| Time model | MU *(no insert-only, state or version trigger (rule T10); DA-001 §4.16 says IO — see DBE-001 §7)* |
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

### `operations.outbound_file`

| Attribute | Value |
| --- | --- |
| Purpose | Outbound file register: what was sent, to whom, checksum, link to the owning instruction *(source: DA-001 §4.16)* |
| First created in | DDL-004 |
| Time model | IO *(insert-only trigger (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `business_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | RAW_INBOUND — period **[VAL — REG-001]** *(provenance or raw inbound / outbound file (rule R4))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `outbound_file_id` | uuid | NOT NULL | `gen_random_uuid()` |  | d4000000-0000-0000-0000-000000003201 |
| 3 | `connection_id` | uuid | NOT NULL |  |  | d4000000-0000-0000-0000-000000000c01 |
| 4 | `recipient` | text | NOT NULL |  |  | CUSTODIAN_X |
| 5 | `file_type` | text | NOT NULL |  |  | SETTLEMENT_INSTR |
| 6 | `business_date` | date | NOT NULL |  |  | 2026-12-01 |
| 7 | `object_key` | text | NOT NULL |  |  | s3://out/si-1.csv |
| 8 | `sha256` | bytea | NOT NULL |  |  | (bytea, 32 bytes) |
| 9 | `instruction_type` | text | NOT NULL |  |  | settlement.instruction |
| 10 | `instruction_id` | uuid | NOT NULL |  |  | d4000000-0000-0000-0000-00000000bb01 |
| 11 | `created_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.67426+05:30 |
| 12 | `created_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000009 |

- **Primary key:** `PRIMARY KEY (tenant_id, outbound_file_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, connection_id) REFERENCES operations.connection(tenant_id, connection_id)`; `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** `UNIQUE (tenant_id, recipient, business_date, sha256)`
- **Other indexes:** none
- **Check constraints:** 2 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`, `platform.tg_set_actor`

### `operations.recon_break`

| Attribute | Value |
| --- | --- |
| Purpose | Breaks with states; write-off needs approval *(source: DA-001 §4.16)* |
| First created in | DDL-000 |
| Time model | SM *(state-machine trigger (rule T7))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | OPERATIONS_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `break_id` | uuid | NOT NULL | `gen_random_uuid()` |  | d4000000-0000-0000-0000-000000003601 |
| 3 | `recon_run_id` | uuid | NOT NULL |  |  | d4000000-0000-0000-0000-000000003501 |
| 4 | `break_type` | text | NOT NULL |  |  | QTY_MISMATCH |
| 5 | `business_key` | text | NOT NULL |  |  | INE000B01011 |
| 6 | `our_value` | numeric(26,6) | null |  |  | 100.000000 |
| 7 | `their_value` | numeric(26,6) | null |  |  | 90.000000 |
| 8 | `difference` | numeric(26,6) | null | `(our_value - their_value)` |  | 10.000000 |
| 9 | `status` | text | NOT NULL | `'OPEN'::text` |  | WRITTEN_OFF |
| 10 | `owner_user_id` | uuid | null |  |  | 10000000-0000-0000-0000-000000000001 |
| 11 | `resolution_approval_id` | uuid | null |  |  | d4000000-0000-0000-0000-0000000000a7 |
| 12 | `opened_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.688555+05:30 |
| 13 | `resolved_at` | timestamp with time zone | null |  |  | 2026-12-12T20:25:05.696326+05:30 |
| 14 | `proposed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000001 |
| 15 | `proposed_at` | timestamp with time zone | null |  |  | 2026-12-12T20:25:05.694783+05:30 |
| 16 | `decided_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000002 |
| 17 | `decided_at` | timestamp with time zone | null |  |  | 2026-12-12T20:25:05.696326+05:30 |
| 18 | `resolution_reason` | text | null |  |  | immaterial |
| 19 | `cleared_by_run_id` | uuid | null |  |  | NULL |
| 20 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.692472+05:30 |
| 21 | `row_version` | integer | NOT NULL | `1` |  | 5 |

- **Primary key:** `PRIMARY KEY (tenant_id, break_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, cleared_by_run_id) REFERENCES operations.recon_run(tenant_id, recon_run_id)`; `FOREIGN KEY (tenant_id, recon_run_id) REFERENCES operations.recon_run(tenant_id, recon_run_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** `btree (tenant_id, status, opened_at) WHERE (status <> ALL (ARRAY['RESOLVED'::text, 'WRITTEN_OFF'::text, 'AUTO_CLEARED'::text]))`
- **Check constraints:** 3 (see the DDL)
- **Triggers (rules enforced in the database):** `operations.tg_recon_break_rules`, `platform.tg_bump_version`, `platform.tg_set_checker`, `platform.tg_state_history`, `platform.tg_state_machine`

### `operations.recon_break_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `operations.recon_break` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-004 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | OPERATIONS_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `break_id` | uuid | NOT NULL |  |  | d4000000-0000-0000-0000-000000003601 |
| 3 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.689638+05:30 |
| 4 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 5 | `to_state` | text | NOT NULL |  |  | OPEN |
| 6 | `cause` | text | NOT NULL |  |  | CREATE |
| 7 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000009 |

- **Primary key:** `PRIMARY KEY (tenant_id, break_id, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, break_id) REFERENCES operations.recon_break(tenant_id, break_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `operations.recon_break_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of operations.recon_break.status (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-004 |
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

### `operations.recon_definition`

| Attribute | Value |
| --- | --- |
| Purpose | Reconciliation definitions and match rule sets, versioned; types incl. `ENTITLEMENT` and `BROKER_STATEMENT` (DM-23) *(source: DA-001 §4.16)* |
| First created in | DDL-004 |
| Time model | VR *(frozen-version trigger; its status is a state machine (rule T6))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | OPERATIONS_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `definition_id` | uuid | NOT NULL |  |  | d4000000-0000-0000-0000-000000003402 |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `name` | text | NOT NULL |  |  | Bank |
| 5 | `recon_type` | text | NOT NULL |  |  | BANK |
| 6 | `owner_department` | text | NOT NULL |  |  | DEP-07 |
| 7 | `match_rules` | jsonb | NOT NULL |  |  | {"keys":["ref"]} |
| 8 | `status` | text | NOT NULL | `'DRAFT'::text` |  | DRAFT |
| 9 | `maker_user_id` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000002 |
| 10 | `approved_by` | uuid | null |  |  | NULL |
| 11 | `approved_at` | timestamp with time zone | null |  |  | NULL |
| 12 | `approval_request_id` | uuid | null |  |  | NULL |
| 13 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.679942+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, definition_id, version_no)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING btree (tenant_id WITH =, definition_id WITH =) WHERE ((status = 'APPROVED'::text)) DEFERRABLE INITIALLY DEFERRED`
- **Other indexes:** none
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_set_actor`, `platform.tg_set_checker`, `platform.tg_state_history`, `platform.tg_state_machine`, `platform.tg_vr_frozen`

### `operations.recon_definition_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `operations.recon_definition` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-004 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | OPERATIONS_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `definition_id` | uuid | NOT NULL |  |  | d4000000-0000-0000-0000-000000003401 |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.68176+05:30 |
| 5 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 6 | `to_state` | text | NOT NULL |  |  | DRAFT |
| 7 | `cause` | text | NOT NULL |  |  | CREATE |
| 8 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000002 |

- **Primary key:** `PRIMARY KEY (tenant_id, definition_id, version_no, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, definition_id, version_no) REFERENCES operations.recon_definition(tenant_id, definition_id, version_no)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `operations.recon_definition_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of operations.recon_definition.status (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-004 |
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

### `operations.recon_match`

| Attribute | Value |
| --- | --- |
| Purpose | Match results (which items matched which) *(source: DA-001 §4.16)* |
| First created in | DDL-004 |
| Time model | IO *(insert-only trigger (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | OPERATIONS_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `recon_run_id` | uuid | NOT NULL |  |  | d4000000-0000-0000-0000-000000003501 |
| 3 | `match_id` | uuid | NOT NULL | `gen_random_uuid()` |  | bc81da10-aacd-4378-a17a-34f0609ad454 |
| 4 | `business_key` | text | NOT NULL |  |  | INE000A01011 |
| 5 | `our_item_ref` | text | NOT NULL |  |  | pos-1 |
| 6 | `their_item_ref` | text | NOT NULL |  |  | cust-1 |
| 7 | `our_value` | numeric(26,6) | null |  |  | 100.000000 |
| 8 | `their_value` | numeric(26,6) | null |  |  | 100.000000 |
| 9 | `matched_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.687172+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, recon_run_id, match_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, recon_run_id) REFERENCES operations.recon_run(tenant_id, recon_run_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`, `platform.tg_parent_state_guard`

### `operations.recon_run`

| Attribute | Value |
| --- | --- |
| Purpose | One run of a definition version *(source: DA-001 §4.16)* |
| First created in | DDL-000 |
| Time model | SM *(state-machine trigger (rule T7))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `business_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | OPERATIONS_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `recon_run_id` | uuid | NOT NULL | `gen_random_uuid()` |  | d4000000-0000-0000-0000-000000003501 |
| 3 | `recon_type` | text | NOT NULL |  |  | HOLDINGS |
| 4 | `scheme_id` | uuid | null |  |  | NULL |
| 5 | `business_date` | date | NOT NULL |  |  | 2026-12-01 |
| 6 | `definition_version` | integer | NOT NULL |  |  | 1 |
| 7 | `matched_count` | integer | NOT NULL | `0` |  | 1 |
| 8 | `break_count` | integer | NOT NULL | `0` |  | 2 |
| 9 | `status` | text | NOT NULL | `'RUNNING'::text` |  | COMPLETE |
| 10 | `started_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.685941+05:30 |
| 11 | `definition_id` | uuid | NOT NULL |  |  | d4000000-0000-0000-0000-000000003401 |
| 12 | `started_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000009 |
| 13 | `finished_at` | timestamp with time zone | null |  |  | 2026-12-12T20:25:05.690774+05:30 |
| 14 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.679942+05:30 |
| 15 | `row_version` | integer | NOT NULL | `1` |  | 2 |

- **Primary key:** `PRIMARY KEY (tenant_id, recon_run_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, definition_id, definition_version) REFERENCES operations.recon_definition(tenant_id, definition_id, version_no)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 2 (see the DDL)
- **Triggers (rules enforced in the database):** `operations.tg_recon_run_rules`, `platform.tg_bump_version`, `platform.tg_fixed_except`, `platform.tg_set_actor`, `platform.tg_state_history`, `platform.tg_state_machine`

### `operations.recon_run_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `operations.recon_run` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-004 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | OPERATIONS_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `recon_run_id` | uuid | NOT NULL |  |  | d4000000-0000-0000-0000-000000003501 |
| 3 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.686768+05:30 |
| 4 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 5 | `to_state` | text | NOT NULL |  |  | RUNNING |
| 6 | `cause` | text | NOT NULL |  |  | CREATE |
| 7 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000009 |

- **Primary key:** `PRIMARY KEY (tenant_id, recon_run_id, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, recon_run_id) REFERENCES operations.recon_run(tenant_id, recon_run_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `operations.recon_run_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of operations.recon_run.status (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-004 |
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
| 2 | `to_state` | text | NOT NULL |  |  | RUNNING |
| 3 | `cause` | text | NOT NULL |  |  | CREATE |

- **Primary key:** `PRIMARY KEY (from_state, to_state, cause)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** none

## workflow

### `workflow.approval_chain`

| Attribute | Value |
| --- | --- |
| Purpose | Approval-chain definitions (how many approvers, which authority) — process workflow definitions are **not** here (EA-003 §3.3) *(source: DA-001 §4.17)* |
| First created in | DDL-004 |
| Time model | VR *(frozen-version trigger; its status is a state machine (rule T6))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | OPERATIONS_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `chain_code` | text | NOT NULL |  |  | NAV_RUN |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `object_type` | text | NOT NULL |  |  | nav.run |
| 5 | `action` | text | NOT NULL |  |  | nav.run.approve |
| 6 | `required_approvals` | smallint | NOT NULL |  |  | 2 |
| 7 | `authority_code` | text | null |  |  | NULL |
| 8 | `description` | text | NOT NULL |  |  | Daily NAV approval |
| 9 | `status` | text | NOT NULL | `'DRAFT'::text` |  | APPROVED |
| 10 | `maker_user_id` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000002 |
| 11 | `approved_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000001 |
| 12 | `approved_at` | timestamp with time zone | null |  |  | 2026-12-12T20:25:05.623312+05:30 |
| 13 | `approval_request_id` | uuid | null |  |  | d4000000-0000-0000-0000-0000000000b1 |
| 14 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.577373+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, chain_code, version_no)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING btree (tenant_id WITH =, chain_code WITH =) WHERE ((status = 'APPROVED'::text)) DEFERRABLE INITIALLY DEFERRED`
- **Other indexes:** none
- **Check constraints:** 6 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_set_actor`, `platform.tg_set_checker`, `platform.tg_state_history`, `platform.tg_state_machine`, `platform.tg_vr_frozen`

### `workflow.approval_chain_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `workflow.approval_chain` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-004 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | OPERATIONS_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `chain_code` | text | NOT NULL |  |  | NAV_RUN |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.580296+05:30 |
| 5 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 6 | `to_state` | text | NOT NULL |  |  | DRAFT |
| 7 | `cause` | text | NOT NULL |  |  | CREATE |
| 8 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000002 |

- **Primary key:** `PRIMARY KEY (tenant_id, chain_code, version_no, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, chain_code, version_no) REFERENCES workflow.approval_chain(tenant_id, chain_code, version_no)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `workflow.approval_chain_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of workflow.approval_chain.status (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-004 |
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

### `workflow.approval_decision`

| Attribute | Value |
| --- | --- |
| Purpose | Each approver's decision; maker ≠ checker, no service identity *(source: DA-001 §4.17)* |
| First created in | DDL-000 |
| Time model | IO *(insert-only trigger (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | OPERATIONS_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `request_id` | uuid | NOT NULL |  |  | 80000000-0000-0000-0000-000000000001 |
| 3 | `approver_user_id` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000002 |
| 4 | `decision` | text | NOT NULL |  |  | APPROVE |
| 5 | `comment` | text | null |  |  | NULL |
| 6 | `decided_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:04.271055+05:30 |
| 7 | `on_behalf_of_user_id` | uuid | null |  |  | NULL |
| 8 | `delegation_id` | uuid | null |  |  | NULL |

- **Primary key:** `PRIMARY KEY (tenant_id, request_id, approver_user_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, request_id) REFERENCES workflow.approval_request(tenant_id, request_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** `btree (tenant_id, request_id, COALESCE(on_behalf_of_user_id, approver_user_id))`
- **Check constraints:** 3 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`, `platform.tg_parent_state_guard`, `platform.tg_set_actor`, `workflow.tg_check_sod`

### `workflow.approval_request`

| Attribute | Value |
| --- | --- |
| Purpose | One approval request for an object and version *(source: DA-001 §4.17)* |
| First created in | DDL-000 |
| Time model | SM *(state-machine trigger (rule T7))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | OPERATIONS_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `request_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 80000000-0000-0000-0000-000000000001 |
| 3 | `object_type` | text | NOT NULL |  |  | nav.run |
| 4 | `object_id` | uuid | NOT NULL |  |  | 90000000-0000-0000-0000-000000000001 |
| 5 | `object_version` | integer | NOT NULL | `1` |  | 1 |
| 6 | `action` | text | NOT NULL |  |  | nav.run.approve |
| 7 | `required_approvals` | smallint | NOT NULL | `1` |  | 1 |
| 8 | `status` | text | NOT NULL | `'PENDING'::text` |  | PENDING |
| 9 | `maker_user_id` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000001 |
| 10 | `reason` | text | NOT NULL |  |  | Daily NAV 19-Nov |
| 11 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:04.267043+05:30 |
| 12 | `decided_at` | timestamp with time zone | null |  |  | NULL |
| 13 | `chain_code` | text | null |  |  | NULL |
| 14 | `chain_version_no` | integer | null |  |  | NULL |
| 15 | `expires_at` | timestamp with time zone | null |  |  | NULL |
| 16 | `process_workflow_id` | text | null |  |  | NULL |

- **Primary key:** `PRIMARY KEY (tenant_id, request_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, chain_code, chain_version_no) REFERENCES workflow.approval_chain(tenant_id, chain_code, version_no)`; `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** `btree (tenant_id, object_type, object_id, object_version, action) WHERE (status = 'APPROVED'::text)`; `btree (tenant_id, object_type, object_id, object_version, action) WHERE (status = 'PENDING'::text)`
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_set_actor`, `platform.tg_state_history`, `platform.tg_state_machine`, `workflow.tg_approval_request_rules`

### `workflow.approval_request_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `workflow.approval_request` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-004 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | OPERATIONS_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `request_id` | uuid | NOT NULL |  |  | 80000000-0000-0000-0000-000000000001 |
| 3 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:04.268071+05:30 |
| 4 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 5 | `to_state` | text | NOT NULL |  |  | PENDING |
| 6 | `cause` | text | NOT NULL |  |  | CREATE |
| 7 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000001 |

- **Primary key:** `PRIMARY KEY (tenant_id, request_id, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, request_id) REFERENCES workflow.approval_request(tenant_id, request_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `workflow.approval_request_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of workflow.approval_request.status (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-004 |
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

### `workflow.delegation`

| Attribute | Value |
| --- | --- |
| Purpose | Time-limited delegation of approval rights *(source: DA-001 §4.17)* |
| First created in | DDL-004 |
| Time model | BT *(anchor of a bi-temporal entity; versions in `workflow.delegation_version` (DA-001 §3.1))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | OPERATIONS_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `delegation_id` | uuid | NOT NULL | `gen_random_uuid()` |  | d4000000-0000-0000-0000-000000001101 |
| 3 | `delegator_user_id` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000004 |
| 4 | `delegate_user_id` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000005 |
| 5 | `action` | text | NOT NULL |  |  | nav.run.approve |
| 6 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.626426+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, delegation_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 2 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`, `platform.tg_set_actor`, `workflow.tg_delegation_people`

### `workflow.delegation_version`

| Attribute | Value |
| --- | --- |
| Purpose | Versions of `workflow.delegation` (anchor and versions, DA-001 §3.1) *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-004 |
| Time model | BT *(bi-temporal triggers (rule T5))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `valid_period` (business validity); `recorded_at` / `superseded_at` (system time) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | OPERATIONS_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `delegation_id` | uuid | NOT NULL |  |  | d4000000-0000-0000-0000-000000001101 |
| 3 | `valid_period` | daterange | NOT NULL |  |  | [2026-01-01,2027-12-31) |
| 4 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.628049+05:30 |
| 5 | `superseded_at` | timestamp with time zone | null |  |  | NULL |
| 6 | `reason` | text | NOT NULL |  |  | leave |
| 7 | `approval_request_id` | uuid | NOT NULL |  |  | d4000000-0000-0000-0000-0000000000b2 |

- **Primary key:** `PRIMARY KEY (tenant_id, delegation_id, valid_period, recorded_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, delegation_id) REFERENCES workflow.delegation(tenant_id, delegation_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING gist (tenant_id WITH =, delegation_id WITH =, valid_period WITH &&) WHERE ((superseded_at IS NULL)) DEFERRABLE INITIALLY DEFERRED`
- **Other indexes:** none
- **Check constraints:** 2 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_guard`, `platform.tg_bt_stamp`, `platform.tg_bt_supersede`

### `workflow.delegation_version_closure`

| Attribute | Value |
| --- | --- |
| Purpose | Ends (END) or retracts (RETRACT) versions of workflow.delegation_version, with who, when, why and under which request (DA-001 §11, BT-3, BT-4, D-76). Insert-only. *(source: table comment in the DDL)* |
| First created in | DDL-004 |
| Time model | IO *(BT closure rows, D-76 (rule T4))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `end_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | OPERATIONS_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `delegation_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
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
- **Other indexes:** `btree (tenant_id, delegation_id, recorded_at)`
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_close`, `platform.tg_bt_closure_stamp`, `platform.tg_immutable`

### `workflow.task`

| Attribute | Value |
| --- | --- |
| Purpose | Human tasks and inbox items (incl. human-task channels, §3.5) *(source: DA-001 §4.17)* |
| First created in | DDL-004 |
| Time model | SM *(state-machine trigger (rule T7))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | OPERATIONS_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `task_id` | uuid | NOT NULL | `gen_random_uuid()` |  | d4000000-0000-0000-0000-000000001201 |
| 3 | `task_type` | text | NOT NULL |  |  | ISIN_REQUEST |
| 4 | `title` | text | NOT NULL |  |  | Ask NSDL for an ISIN |
| 5 | `object_type` | text | null |  |  | NULL |
| 6 | `object_id` | uuid | null |  |  | NULL |
| 7 | `channel_code` | text | null |  |  | NULL |
| 8 | `assigned_role` | text | null |  |  | OPS_ANALYST |
| 9 | `assignee_user_id` | uuid | null |  |  | 10000000-0000-0000-0000-000000000001 |
| 10 | `due_at` | timestamp with time zone | null |  |  | NULL |
| 11 | `escalation_level` | smallint | NOT NULL | `0` |  | 0 |
| 12 | `state` | text | NOT NULL | `'OPEN'::text` |  | DONE |
| 13 | `outcome` | text | null |  |  | ISIN INE000X01010 received |
| 14 | `completed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000001 |
| 15 | `completed_at` | timestamp with time zone | null |  |  | 2026-12-12T20:25:05.637223+05:30 |
| 16 | `process_workflow_id` | text | null |  |  | NULL |
| 17 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.632327+05:30 |
| 18 | `created_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000009 |
| 19 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.632327+05:30 |
| 20 | `row_version` | integer | NOT NULL | `1` |  | 3 |

- **Primary key:** `PRIMARY KEY (tenant_id, task_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 7 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bump_version`, `platform.tg_set_actor`, `platform.tg_set_checker`, `platform.tg_state_history`, `platform.tg_state_machine`, `workflow.tg_task_rules`

### `workflow.task_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `workflow.task` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-004 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | OPERATIONS_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `task_id` | uuid | NOT NULL |  |  | d4000000-0000-0000-0000-000000001201 |
| 3 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.634199+05:30 |
| 4 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 5 | `to_state` | text | NOT NULL |  |  | OPEN |
| 6 | `cause` | text | NOT NULL |  |  | CREATE |
| 7 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000009 |

- **Primary key:** `PRIMARY KEY (tenant_id, task_id, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, task_id) REFERENCES workflow.task(tenant_id, task_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `workflow.task_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of workflow.task.state (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-004 |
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

## documents

### `documents.disposal_record`

| Attribute | Value |
| --- | --- |
| Purpose | Proof that a document was disposed of at the end of retention *(source: DA-001 §4.18)* |
| First created in | DDL-004 |
| Time model | IO *(insert-only trigger (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | DOCUMENT_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `disposal_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 2081fe62-f7b7-4b8e-b191-e9f19ab687cc |
| 3 | `document_id` | uuid | NOT NULL |  |  | d4000000-0000-0000-0000-000000004001 |
| 4 | `last_version_no` | integer | NOT NULL |  |  | 2 |
| 5 | `class_code` | text | NOT NULL |  |  | TEST_SHORT |
| 6 | `class_version_no` | integer | NOT NULL |  |  | 1 |
| 7 | `retention_end` | timestamp with time zone | NOT NULL |  |  | 2026-12-12T20:25:05.726666+05:30 |
| 8 | `approval_request_id` | uuid | NOT NULL |  |  | d4000000-0000-0000-0000-0000000000a9 |
| 9 | `disposed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000004 |
| 10 | `disposed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.735826+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, disposal_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, class_code, class_version_no) REFERENCES documents.retention_class(tenant_id, class_code, version_no)`; `FOREIGN KEY (tenant_id, document_id, last_version_no) REFERENCES documents.document(tenant_id, document_id, version_no)`; `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** `UNIQUE (tenant_id, document_id)`
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `documents.tg_disposal_rules`, `platform.tg_immutable`, `platform.tg_set_actor`

### `documents.document`

| Attribute | Value |
| --- | --- |
| Purpose | Document metadata and version: object-store key, hash, classification, retention class *(source: DA-001 §4.18)* |
| First created in | DDL-000 |
| Time model | IO *(insert-only trigger (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | DOCUMENT_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `document_id` | uuid | NOT NULL | `gen_random_uuid()` |  | d4000000-0000-0000-0000-000000004001 |
| 3 | `doc_type` | text | NOT NULL |  |  | EVIDENCE_PACK |
| 4 | `version_no` | integer | NOT NULL |  |  | 1 |
| 5 | `object_key` | text | NOT NULL |  |  | s3://doc/1a |
| 6 | `sha256` | bytea | NOT NULL |  |  | (bytea, 32 bytes) |
| 7 | `classification` | text | NOT NULL |  |  | INTERNAL |
| 8 | `retention_class` | text | NOT NULL |  |  | TEST_SHORT |
| 9 | `linked_object_type` | text | null |  |  | NULL |
| 10 | `linked_object_id` | uuid | null |  |  | NULL |
| 11 | `uploaded_by` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000002 |
| 12 | `uploaded_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.726021+05:30 |
| 13 | `retention_class_version_no` | integer | NOT NULL |  |  | 1 |
| 14 | `content_type` | text | null |  |  | NULL |

- **Primary key:** `PRIMARY KEY (tenant_id, document_id, version_no)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, retention_class, retention_class_version_no) REFERENCES documents.retention_class(tenant_id, class_code, version_no)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 3 (see the DDL)
- **Triggers (rules enforced in the database):** `documents.tg_document_version`, `platform.tg_immutable`, `platform.tg_set_actor`

### `documents.legal_hold`

| Attribute | Value |
| --- | --- |
| Purpose | Legal holds that stop disposal *(source: DA-001 §4.18)* |
| First created in | DDL-004 |
| Time model | SM *(state-machine trigger (rule T7))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | DOCUMENT_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `hold_id` | uuid | NOT NULL | `gen_random_uuid()` |  | d4000000-0000-0000-0000-000000004101 |
| 3 | `document_id` | uuid | null |  |  | d4000000-0000-0000-0000-000000004001 |
| 4 | `linked_object_type` | text | null |  |  | NULL |
| 5 | `linked_object_id` | uuid | null |  |  | NULL |
| 6 | `matter_ref` | text | NOT NULL |  |  | SEBI-INQ-1 |
| 7 | `reason` | text | NOT NULL |  |  | inquiry |
| 8 | `state` | text | NOT NULL | `'ACTIVE'::text` |  | RELEASED |
| 9 | `placed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000002 |
| 10 | `placed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.731182+05:30 |
| 11 | `released_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000004 |
| 12 | `released_at` | timestamp with time zone | null |  |  | 2026-12-12T20:25:05.734801+05:30 |
| 13 | `release_reason` | text | null |  |  | inquiry closed |
| 14 | `release_request_id` | uuid | null |  |  | d4000000-0000-0000-0000-0000000000aa |
| 15 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.724974+05:30 |
| 16 | `row_version` | integer | NOT NULL | `1` |  | 2 |

- **Primary key:** `PRIMARY KEY (tenant_id, hold_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 6 (see the DDL)
- **Triggers (rules enforced in the database):** `documents.tg_legal_hold_lock`, `platform.tg_bump_version`, `platform.tg_fixed_except`, `platform.tg_set_actor`, `platform.tg_set_checker`, `platform.tg_state_history`, `platform.tg_state_machine`

### `documents.legal_hold_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `documents.legal_hold` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-004 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | DOCUMENT_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `hold_id` | uuid | NOT NULL |  |  | d4000000-0000-0000-0000-000000004101 |
| 3 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.732805+05:30 |
| 4 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 5 | `to_state` | text | NOT NULL |  |  | ACTIVE |
| 6 | `cause` | text | NOT NULL |  |  | CREATE |
| 7 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000002 |

- **Primary key:** `PRIMARY KEY (tenant_id, hold_id, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, hold_id) REFERENCES documents.legal_hold(tenant_id, hold_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `documents.legal_hold_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of documents.legal_hold.state (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-004 |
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
| 2 | `to_state` | text | NOT NULL |  |  | ACTIVE |
| 3 | `cause` | text | NOT NULL |  |  | CREATE |

- **Primary key:** `PRIMARY KEY (from_state, to_state, cause)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** none

### `documents.retention_class`

| Attribute | Value |
| --- | --- |
| Purpose | Retention classes with period reference to REG-001 **[VAL]** *(source: DA-001 §4.18)* |
| First created in | DDL-004 |
| Time model | VR *(frozen-version trigger; its status is a state machine (rule T6))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | DOCUMENT_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `class_code` | text | NOT NULL |  |  | DRAFT_CLASS |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `description` | text | NOT NULL |  |  | never approved |
| 5 | `period_reference` | text | NOT NULL |  |  | TEST |
| 6 | `retention_period` | interval | null |  |  | 1 year |
| 7 | `status` | text | NOT NULL | `'DRAFT'::text` |  | DRAFT |
| 8 | `maker_user_id` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000002 |
| 9 | `approved_by` | uuid | null |  |  | NULL |
| 10 | `approved_at` | timestamp with time zone | null |  |  | NULL |
| 11 | `approval_request_id` | uuid | null |  |  | NULL |
| 12 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.577373+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, class_code, version_no)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING btree (tenant_id WITH =, class_code WITH =) WHERE ((status = 'APPROVED'::text)) DEFERRABLE INITIALLY DEFERRED`
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_set_actor`, `platform.tg_set_checker`, `platform.tg_state_history`, `platform.tg_state_machine`, `platform.tg_vr_frozen`

### `documents.retention_class_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `documents.retention_class` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-004 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | DOCUMENT_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `class_code` | text | NOT NULL |  |  | TEST_SHORT |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.584059+05:30 |
| 5 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 6 | `to_state` | text | NOT NULL |  |  | DRAFT |
| 7 | `cause` | text | NOT NULL |  |  | CREATE |
| 8 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000002 |

- **Primary key:** `PRIMARY KEY (tenant_id, class_code, version_no, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, class_code, version_no) REFERENCES documents.retention_class(tenant_id, class_code, version_no)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `documents.retention_class_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of documents.retention_class.status (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-004 |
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

## investor

### `investor.bank_account`

| Attribute | Value |
| --- | --- |
| Purpose | Bank accounts per folio (encrypted) *(source: DA-001 §4.19)* |
| First created in | DDL-004 |
| Time model | BT *(anchor of a bi-temporal entity; versions in `investor.bank_account_version` (DA-001 §3.1))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | RESTRICTED_PII *(fixed by a DDL check (rule C1))* |
| Retention class | INVESTOR_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | ACCESS *(RESTRICTED_PII (rule U1))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `bank_account_id` | uuid | NOT NULL | `gen_random_uuid()` |  | d4000000-0000-0000-0000-000000000401 |
| 3 | `folio_id` | uuid | NOT NULL |  |  | d4000000-0000-0000-0000-000000000301 |
| 4 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.577373+05:30 |
| 5 | `load_run_id` | uuid | null |  |  | d4000000-0000-0000-0000-000000000101 |
| 6 | `source_system` | text | NOT NULL | `'AMC_OS_MANUAL'::text` |  | CAMS |
| 7 | `source_record_ref` | text | null |  |  | BA-1 |
| 8 | `source_as_of` | timestamp with time zone | null |  |  | NULL |
| 9 | `licence_tag` | text | null |  |  | NULL |
| 10 | `data_classification` | text | NOT NULL | `'RESTRICTED_PII'::text` |  | RESTRICTED_PII |
| 11 | `approval_request_id` | uuid | null |  |  | NULL |

- **Primary key:** `PRIMARY KEY (tenant_id, bank_account_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, folio_id) REFERENCES investor.folio(tenant_id, folio_id)`; `FOREIGN KEY (tenant_id, load_run_id) REFERENCES investor.load_run(tenant_id, load_run_id)`
- **Unique and exclusion constraints:** `UNIQUE (tenant_id, bank_account_id, folio_id)`
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** `investor.tg_mirror_loader`, `platform.tg_immutable`, `platform.tg_load_run_open`

### `investor.bank_account_version`

| Attribute | Value |
| --- | --- |
| Purpose | Versions of `investor.bank_account` (anchor and versions, DA-001 §3.1) *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-004 |
| Time model | BT *(bi-temporal triggers (rule T5))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `valid_period` (business validity); `recorded_at` / `superseded_at` (system time) |
| Data classification | RESTRICTED_PII *(fixed by a DDL check (rule C1))* |
| Retention class | INVESTOR_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | ACCESS *(RESTRICTED_PII (rule U1))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `bank_account_id` | uuid | NOT NULL |  |  | d4000000-0000-0000-0000-000000000401 |
| 3 | `folio_id` | uuid | NOT NULL |  |  | d4000000-0000-0000-0000-000000000301 |
| 4 | `valid_period` | daterange | NOT NULL |  |  | [2026-01-01,) |
| 5 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.609412+05:30 |
| 6 | `superseded_at` | timestamp with time zone | null |  |  | NULL |
| 7 | `account_number_ciphertext` | bytea | NOT NULL |  | yes | (masked: personal data, DA-001 M22) |
| 8 | `account_hmac` | bytea | NOT NULL |  | yes | (masked: personal data, DA-001 M22) |
| 9 | `account_last4` | character(4) | NOT NULL |  | yes | (masked: personal data, DA-001 M22) |
| 10 | `ifsc` | text | NOT NULL |  | yes | (masked: personal data, DA-001 M22) |
| 11 | `account_type` | text | NOT NULL |  |  | SAVINGS |
| 12 | `is_default_payout` | boolean | NOT NULL |  |  | true |
| 13 | `verification_status` | text | NOT NULL |  |  | VERIFIED |
| 14 | `load_run_id` | uuid | null |  |  | d4000000-0000-0000-0000-000000000101 |
| 15 | `source_system` | text | NOT NULL | `'AMC_OS_MANUAL'::text` |  | CAMS |
| 16 | `source_record_ref` | text | null |  |  | BA-1 |
| 17 | `source_as_of` | timestamp with time zone | null |  |  | NULL |
| 18 | `licence_tag` | text | null |  |  | NULL |
| 19 | `data_classification` | text | NOT NULL | `'RESTRICTED_PII'::text` |  | RESTRICTED_PII |
| 20 | `approval_request_id` | uuid | null |  |  | NULL |

- **Primary key:** `PRIMARY KEY (tenant_id, bank_account_id, valid_period, recorded_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, bank_account_id, folio_id) REFERENCES investor.bank_account(tenant_id, bank_account_id, folio_id)`; `FOREIGN KEY (tenant_id, load_run_id) REFERENCES investor.load_run(tenant_id, load_run_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING gist (tenant_id WITH =, folio_id WITH =, valid_period WITH &&) WHERE (((superseded_at IS NULL) AND is_default_payout)) DEFERRABLE INITIALLY DEFERRED`; `EXCLUDE USING gist (tenant_id WITH =, bank_account_id WITH =, valid_period WITH &&) WHERE ((superseded_at IS NULL)) DEFERRABLE INITIALLY DEFERRED`
- **Other indexes:** none
- **Check constraints:** 8 (see the DDL)
- **Triggers (rules enforced in the database):** `investor.tg_mirror_loader`, `platform.tg_bt_guard`, `platform.tg_bt_stamp`, `platform.tg_bt_supersede`, `platform.tg_load_run_open`

### `investor.bank_account_version_closure`

| Attribute | Value |
| --- | --- |
| Purpose | Ends (END) or retracts (RETRACT) versions of investor.bank_account_version, with who, when, why and under which request (DA-001 §11, BT-3, BT-4, D-76). Insert-only. *(source: table comment in the DDL)* |
| First created in | DDL-004 |
| Time model | IO *(BT closure rows, D-76 (rule T4))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `end_date` |
| Data classification | RESTRICTED_PII *(investor record linked to a person (rule C3))* |
| Retention class | INVESTOR_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | ACCESS *(RESTRICTED_PII (rule U1))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `bank_account_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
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
- **Other indexes:** `btree (tenant_id, bank_account_id, recorded_at)`
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_close`, `platform.tg_bt_closure_stamp`, `platform.tg_immutable`

### `investor.code_map`

| Attribute | Value |
| --- | --- |
| Purpose | Versioned map from each RTA's transaction type and status codes to the canonical values (DA-000 §8.1) *(source: DA-001 §4.19)* |
| First created in | DDL-004 |
| Time model | VR *(frozen-version trigger; its status is a state machine (rule T6))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | INVESTOR_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `rta_code` | text | NOT NULL |  |  | CAMS |
| 3 | `code_kind` | text | NOT NULL |  |  | TXN_TYPE |
| 4 | `source_code` | text | NOT NULL |  |  | P |
| 5 | `version_no` | integer | NOT NULL |  |  | 1 |
| 6 | `canonical_value` | text | NOT NULL |  |  | PURCHASE |
| 7 | `status` | text | NOT NULL | `'DRAFT'::text` |  | APPROVED |
| 8 | `maker_user_id` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000002 |
| 9 | `approved_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000004 |
| 10 | `approved_at` | timestamp with time zone | null |  |  | 2026-12-12T20:25:05.596872+05:30 |
| 11 | `approval_request_id` | uuid | null |  |  | d4000000-0000-0000-0000-0000000000a3 |
| 12 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.577373+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, rta_code, code_kind, source_code, version_no)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING btree (tenant_id WITH =, rta_code WITH =, code_kind WITH =, source_code WITH =) WHERE ((status = 'APPROVED'::text)) DEFERRABLE INITIALLY DEFERRED`
- **Other indexes:** none
- **Check constraints:** 6 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_set_actor`, `platform.tg_set_checker`, `platform.tg_state_history`, `platform.tg_state_machine`, `platform.tg_vr_frozen`

### `investor.code_map_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `investor.code_map` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-004 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | INVESTOR_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `rta_code` | text | NOT NULL |  |  | CAMS |
| 3 | `code_kind` | text | NOT NULL |  |  | TXN_TYPE |
| 4 | `source_code` | text | NOT NULL |  |  | P |
| 5 | `version_no` | integer | NOT NULL |  |  | 1 |
| 6 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.593442+05:30 |
| 7 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 8 | `to_state` | text | NOT NULL |  |  | DRAFT |
| 9 | `cause` | text | NOT NULL |  |  | CREATE |
| 10 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000002 |

- **Primary key:** `PRIMARY KEY (tenant_id, rta_code, code_kind, source_code, version_no, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, rta_code, code_kind, source_code, version_no) REFERENCES investor.code_map(tenant_id, rta_code, code_kind, source_code, version_no)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `investor.code_map_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of investor.code_map.status (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-004 |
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

### `investor.communication`

| Attribute | Value |
| --- | --- |
| Purpose | Messages sent to investors and delivery status (INT-018) *(source: DA-001 §4.19)* |
| First created in | DDL-004 |
| Time model | SM *(state-machine trigger (rule T7))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | RESTRICTED_PII *(investor record linked to a person (rule C3))* |
| Retention class | INVESTOR_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | ACCESS *(RESTRICTED_PII (rule U1))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `communication_id` | uuid | NOT NULL | `gen_random_uuid()` |  | d4000000-0000-0000-0000-000000005501 |
| 3 | `investor_id` | uuid | NOT NULL |  |  | d4000000-0000-0000-0000-000000000201 |
| 4 | `folio_id` | uuid | null |  |  | NULL |
| 5 | `purpose_code` | text | NOT NULL |  |  | MARKETING |
| 6 | `purpose_version_no` | integer | NOT NULL |  |  | 1 |
| 7 | `channel` | text | NOT NULL |  |  | EMAIL |
| 8 | `template_document_id` | uuid | null |  |  | NULL |
| 9 | `content_document_id` | uuid | null |  |  | NULL |
| 10 | `sender` | text | NOT NULL |  |  | RTA |
| 11 | `provider_message_ref` | text | null |  |  | NULL |
| 12 | `state` | text | NOT NULL | `'PREPARED'::text` |  | HANDED_OVER |
| 13 | `status_reason` | text | null |  |  | NULL |
| 14 | `prepared_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000009 |
| 15 | `handed_over_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000004 |
| 16 | `handed_over_at` | timestamp with time zone | null |  |  | 2026-12-12T20:25:05.790672+05:30 |
| 17 | `created_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.782225+05:30 |
| 18 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.789097+05:30 |
| 19 | `row_version` | integer | NOT NULL | `1` |  | 2 |

- **Primary key:** `PRIMARY KEY (tenant_id, communication_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, folio_id) REFERENCES investor.folio(tenant_id, folio_id)`; `FOREIGN KEY (tenant_id, investor_id) REFERENCES investor.investor(tenant_id, investor_id)`; `FOREIGN KEY (tenant_id, purpose_code, purpose_version_no) REFERENCES investor.purpose(tenant_id, purpose_code, version_no)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** `investor.tg_communication_consent`, `platform.tg_bump_version`, `platform.tg_fixed_except`, `platform.tg_set_actor`, `platform.tg_set_checker`, `platform.tg_state_history`, `platform.tg_state_machine`

### `investor.communication_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `investor.communication` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-004 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | RESTRICTED_PII *(investor record linked to a person (rule C3))* |
| Retention class | INVESTOR_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | ACCESS *(RESTRICTED_PII (rule U1))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `communication_id` | uuid | NOT NULL |  |  | d4000000-0000-0000-0000-000000005501 |
| 3 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.783638+05:30 |
| 4 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 5 | `to_state` | text | NOT NULL |  |  | PREPARED |
| 6 | `cause` | text | NOT NULL |  |  | CREATE |
| 7 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000009 |

- **Primary key:** `PRIMARY KEY (tenant_id, communication_id, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, communication_id) REFERENCES investor.communication(tenant_id, communication_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `investor.communication_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of investor.communication.state (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-004 |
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
| 2 | `to_state` | text | NOT NULL |  |  | PREPARED |
| 3 | `cause` | text | NOT NULL |  |  | CREATE |

- **Primary key:** `PRIMARY KEY (from_state, to_state, cause)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** none

### `investor.complaint`

| Attribute | Value |
| --- | --- |
| Purpose | Complaints with SCORES or ODR references *(source: DA-001 §4.19)* |
| First created in | DDL-004 |
| Time model | SM *(state-machine trigger (rule T7))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `scores_atr_uploaded_on`, `scores_closed_on` |
| Data classification | RESTRICTED_PII *(investor record linked to a person (rule C3))* |
| Retention class | INVESTOR_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | ACCESS *(RESTRICTED_PII (rule U1))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `complaint_id` | uuid | NOT NULL | `gen_random_uuid()` |  | d4000000-0000-0000-0000-000000005401 |
| 3 | `investor_id` | uuid | null |  |  | NULL |
| 4 | `folio_id` | uuid | null |  |  | d4000000-0000-0000-0000-000000000301 |
| 5 | `source` | text | NOT NULL |  |  | SCORES |
| 6 | `category_code` | text | NOT NULL |  |  | PAYOUT_DELAY |
| 7 | `description` | text | NOT NULL |  |  | redemption not received |
| 8 | `received_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.773586+05:30 |
| 9 | `due_at` | timestamp with time zone | NOT NULL |  |  | 2027-01-02T20:25:05.772709+05:30 |
| 10 | `state` | text | NOT NULL | `'RECEIVED'::text` |  | REOPENED |
| 11 | `scores_ref` | text | null |  |  | SEBIE/2026/0001 |
| 12 | `scores_atr_uploaded_on` | date | null |  |  | NULL |
| 13 | `scores_closed_on` | date | null |  |  | 2026-12-03 |
| 14 | `odr_ref` | text | null |  |  | NULL |
| 15 | `odr_outcome` | text | null |  |  | NULL |
| 16 | `escalation_level` | smallint | NOT NULL | `0` |  | 0 |
| 17 | `resolution_note` | text | null |  |  | NULL |
| 18 | `root_cause_code` | text | null |  |  | NULL |
| 19 | `reply_approval_request_id` | uuid | null |  |  | NULL |
| 20 | `closed_by` | uuid | null |  |  | NULL |
| 21 | `closed_at` | timestamp with time zone | null |  |  | NULL |
| 22 | `recorded_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000004 |
| 23 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.772709+05:30 |
| 24 | `row_version` | integer | NOT NULL | `1` |  | 6 |

- **Primary key:** `PRIMARY KEY (tenant_id, complaint_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, folio_id) REFERENCES investor.folio(tenant_id, folio_id)`; `FOREIGN KEY (tenant_id, investor_id) REFERENCES investor.investor(tenant_id, investor_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 9 (see the DDL)
- **Triggers (rules enforced in the database):** `investor.tg_complaint_rules`, `platform.tg_bump_version`, `platform.tg_human_moves`, `platform.tg_set_actor`, `platform.tg_set_checker`, `platform.tg_state_history`, `platform.tg_state_machine`

### `investor.complaint_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `investor.complaint` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-004 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | RESTRICTED_PII *(investor record linked to a person (rule C3))* |
| Retention class | INVESTOR_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | ACCESS *(RESTRICTED_PII (rule U1))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `complaint_id` | uuid | NOT NULL |  |  | d4000000-0000-0000-0000-000000005401 |
| 3 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.774447+05:30 |
| 4 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 5 | `to_state` | text | NOT NULL |  |  | RECEIVED |
| 6 | `cause` | text | NOT NULL |  |  | CREATE |
| 7 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000004 |

- **Primary key:** `PRIMARY KEY (tenant_id, complaint_id, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, complaint_id) REFERENCES investor.complaint(tenant_id, complaint_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `investor.complaint_link`

| Attribute | Value |
| --- | --- |
| Purpose | The transactions and service requests a complaint concerns (insert-only links). *(source: comment above the table in DDL-004)* |
| First created in | DDL-004 |
| Time model | IO *(insert-only trigger (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `txn_date` |
| Data classification | RESTRICTED_PII *(investor record linked to a person (rule C3))* |
| Retention class | INVESTOR_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | ACCESS *(RESTRICTED_PII (rule U1))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `link_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `complaint_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 4 | `txn_date` | date | null |  |  | NULL |
| 5 | `txn_id` | uuid | null |  |  | NULL |
| 6 | `request_id` | uuid | null |  |  | NULL |
| 7 | `linked_by` | uuid | null |  |  | NULL |
| 8 | `linked_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, link_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, complaint_id) REFERENCES investor.complaint(tenant_id, complaint_id)`; `FOREIGN KEY (tenant_id, request_id) REFERENCES investor.service_request(tenant_id, request_id)`; `FOREIGN KEY (tenant_id, txn_date, txn_id) REFERENCES investor.investor_txn(tenant_id, txn_date, txn_id)`; `FOREIGN KEY (tenant_id, txn_date, txn_id) REFERENCES investor.investor_txn_2026_11(tenant_id, txn_date, txn_id)`; `FOREIGN KEY (tenant_id, txn_date, txn_id) REFERENCES investor.investor_txn_2026_12(tenant_id, txn_date, txn_id)`; `FOREIGN KEY (tenant_id, txn_date, txn_id) REFERENCES investor.investor_txn_default(tenant_id, txn_date, txn_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 2 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`, `platform.tg_set_actor`

### `investor.complaint_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of investor.complaint.state (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-004 |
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
| 2 | `to_state` | text | NOT NULL |  |  | RECEIVED |
| 3 | `cause` | text | NOT NULL |  |  | CREATE |

- **Primary key:** `PRIMARY KEY (from_state, to_state, cause)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** none

### `investor.consent`

| Attribute | Value |
| --- | --- |
| Purpose | Consents per purpose *(source: DA-001 §4.19)* |
| First created in | DDL-004 |
| Time model | BT *(anchor of a bi-temporal entity; versions in `investor.consent_version` (DA-001 §3.1))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | RESTRICTED_PII *(investor record linked to a person (rule C3))* |
| Retention class | INVESTOR_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | ACCESS *(RESTRICTED_PII (rule U1))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `consent_id` | uuid | NOT NULL | `gen_random_uuid()` |  | d4000000-0000-0000-0000-000000005601 |
| 3 | `investor_id` | uuid | NOT NULL |  |  | d4000000-0000-0000-0000-000000000201 |
| 4 | `purpose_code` | text | NOT NULL |  |  | MARKETING |
| 5 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.781833+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, consent_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, investor_id) REFERENCES investor.investor(tenant_id, investor_id)`
- **Unique and exclusion constraints:** `UNIQUE (tenant_id, investor_id, purpose_code)`
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`

### `investor.consent_version`

| Attribute | Value |
| --- | --- |
| Purpose | Versions of `investor.consent` (anchor and versions, DA-001 §3.1) *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-004 |
| Time model | BT *(bi-temporal triggers (rule T5))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `valid_period` (business validity); `recorded_at` / `superseded_at` (system time) |
| Data classification | RESTRICTED_PII *(investor record linked to a person (rule C3))* |
| Retention class | INVESTOR_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | ACCESS *(RESTRICTED_PII (rule U1))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `consent_id` | uuid | NOT NULL |  |  | d4000000-0000-0000-0000-000000005601 |
| 3 | `valid_period` | daterange | NOT NULL |  |  | [2026-01-01,) |
| 4 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.789352+05:30 |
| 5 | `superseded_at` | timestamp with time zone | null |  |  | NULL |
| 6 | `status` | text | NOT NULL |  |  | GRANTED |
| 7 | `captured_via` | text | NOT NULL |  |  | WEB |
| 8 | `notice_version` | text | NOT NULL |  |  | N-2 |
| 9 | `evidence_ref` | text | NOT NULL |  |  | web-log-2 |
| 10 | `source_system` | text | NOT NULL |  |  | AMC_OS_WEB |
| 11 | `load_run_id` | uuid | null |  |  | NULL |
| 12 | `recorded_by` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000004 |

- **Primary key:** `PRIMARY KEY (tenant_id, consent_id, valid_period, recorded_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, consent_id) REFERENCES investor.consent(tenant_id, consent_id)`; `FOREIGN KEY (tenant_id, load_run_id) REFERENCES investor.load_run(tenant_id, load_run_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING gist (tenant_id WITH =, consent_id WITH =, valid_period WITH &&) WHERE ((superseded_at IS NULL)) DEFERRABLE INITIALLY DEFERRED`
- **Other indexes:** none
- **Check constraints:** 2 (see the DDL)
- **Triggers (rules enforced in the database):** `investor.tg_consent_recorder`, `platform.tg_bt_guard`, `platform.tg_bt_stamp`, `platform.tg_bt_supersede`

### `investor.consent_version_closure`

| Attribute | Value |
| --- | --- |
| Purpose | Ends (END) or retracts (RETRACT) versions of investor.consent_version, with who, when, why and under which request (DA-001 §11, BT-3, BT-4, D-76). Insert-only. *(source: table comment in the DDL)* |
| First created in | DDL-004 |
| Time model | IO *(BT closure rows, D-76 (rule T4))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `end_date` |
| Data classification | RESTRICTED_PII *(investor record linked to a person (rule C3))* |
| Retention class | INVESTOR_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | ACCESS *(RESTRICTED_PII (rule U1))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `consent_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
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
- **Other indexes:** `btree (tenant_id, consent_id, recorded_at)`
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_close`, `platform.tg_bt_closure_stamp`, `platform.tg_immutable`

### `investor.data_flag`

| Attribute | Value |
| --- | --- |
| Purpose | A flag on an investor, folio or transaction record that a check or a person raised, until the RTA corrects the record (D-53; event `INVESTOR_DATA_FLAGGED`) *(source: DA-001 §4.19)* |
| First created in | DDL-004 |
| Time model | SM *(state-machine trigger (rule T7))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `txn_date` |
| Data classification | RESTRICTED_PII *(investor record linked to a person (rule C3))* |
| Retention class | INVESTOR_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | ACCESS *(RESTRICTED_PII (rule U1))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `flag_id` | uuid | NOT NULL | `gen_random_uuid()` |  | d4000000-0000-0000-0000-000000005301 |
| 3 | `subject_type` | text | NOT NULL |  |  | FOLIO |
| 4 | `investor_id` | uuid | null |  |  | NULL |
| 5 | `folio_id` | uuid | null |  |  | d4000000-0000-0000-0000-000000000301 |
| 6 | `txn_date` | date | null |  |  | NULL |
| 7 | `txn_id` | uuid | null |  |  | NULL |
| 8 | `field_name` | text | NOT NULL |  |  | bank_account |
| 9 | `reason` | text | NOT NULL |  |  | investor says the account is closed |
| 10 | `state` | text | NOT NULL | `'OPEN'::text` |  | CLEARED |
| 11 | `correction_request_id` | uuid | null |  |  | d4000000-0000-0000-0000-000000005201 |
| 12 | `cleared_by_load_run_id` | uuid | null |  |  | d4000000-0000-0000-0000-000000000101 |
| 13 | `withdraw_reason` | text | null |  |  | NULL |
| 14 | `raised_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000004 |
| 15 | `raised_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.767728+05:30 |
| 16 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.763249+05:30 |
| 17 | `row_version` | integer | NOT NULL | `1` |  | 3 |

- **Primary key:** `PRIMARY KEY (tenant_id, flag_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, cleared_by_load_run_id) REFERENCES investor.load_run(tenant_id, load_run_id)`; `FOREIGN KEY (tenant_id, correction_request_id) REFERENCES investor.service_request(tenant_id, request_id)`; `FOREIGN KEY (tenant_id, folio_id) REFERENCES investor.folio(tenant_id, folio_id)`; `FOREIGN KEY (tenant_id, investor_id) REFERENCES investor.investor(tenant_id, investor_id)`; `FOREIGN KEY (tenant_id, txn_date, txn_id) REFERENCES investor.investor_txn(tenant_id, txn_date, txn_id)`; `FOREIGN KEY (tenant_id, txn_date, txn_id) REFERENCES investor.investor_txn_2026_11(tenant_id, txn_date, txn_id)`; `FOREIGN KEY (tenant_id, txn_date, txn_id) REFERENCES investor.investor_txn_2026_12(tenant_id, txn_date, txn_id)`; `FOREIGN KEY (tenant_id, txn_date, txn_id) REFERENCES investor.investor_txn_default(tenant_id, txn_date, txn_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 9 (see the DDL)
- **Triggers (rules enforced in the database):** `investor.tg_data_flag_rules`, `platform.tg_bump_version`, `platform.tg_fixed_except`, `platform.tg_human_moves`, `platform.tg_set_actor`, `platform.tg_state_history`, `platform.tg_state_machine`

### `investor.data_flag_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `investor.data_flag` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-004 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | RESTRICTED_PII *(investor record linked to a person (rule C3))* |
| Retention class | INVESTOR_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | ACCESS *(RESTRICTED_PII (rule U1))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `flag_id` | uuid | NOT NULL |  |  | d4000000-0000-0000-0000-000000005301 |
| 3 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.768915+05:30 |
| 4 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 5 | `to_state` | text | NOT NULL |  |  | OPEN |
| 6 | `cause` | text | NOT NULL |  |  | CREATE |
| 7 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000004 |

- **Primary key:** `PRIMARY KEY (tenant_id, flag_id, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, flag_id) REFERENCES investor.data_flag(tenant_id, flag_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `investor.data_flag_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of investor.data_flag.state (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-004 |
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

### `investor.external_identifier`

| Attribute | Value |
| --- | --- |
| Purpose | RTA folio references where they differ (§3.4) *(source: DA-001 §4.19)* |
| First created in | DDL-004 |
| Time model | BT *(bi-temporal triggers (rule T5))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `valid_period` (business validity); `recorded_at` / `superseded_at` (system time) |
| Data classification | RESTRICTED_PII *(investor record linked to a person (rule C3))* |
| Retention class | INVESTOR_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | ACCESS *(RESTRICTED_PII (rule U1))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `external_identifier_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `valid_period` | daterange | NOT NULL |  |  | [2026-04-01,) |
| 4 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |
| 5 | `superseded_at` | timestamp with time zone | null |  |  | NULL |
| 6 | `entity_type` | text | NOT NULL |  |  | EXAMPLE |
| 7 | `entity_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 8 | `scheme_code` | text | NOT NULL |  |  | EXAMPLE |
| 9 | `value` | text | NOT NULL |  |  | EXAMPLE |
| 10 | `load_run_id` | uuid | null |  |  | NULL |
| 11 | `source_system` | text | NOT NULL | `'AMC_OS_MANUAL'::text` |  | EXAMPLE |
| 12 | `source_record_ref` | text | null |  |  | NULL |
| 13 | `source_as_of` | timestamp with time zone | null |  |  | NULL |
| 14 | `licence_tag` | text | null |  |  | NULL |
| 15 | `data_classification` | text | NOT NULL | `'INTERNAL'::text` |  | EXAMPLE |
| 16 | `approval_request_id` | uuid | null |  |  | NULL |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, external_identifier_id, valid_period, recorded_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, scheme_code) REFERENCES master.identifier_scheme(tenant_id, scheme_code)`; `FOREIGN KEY (tenant_id, load_run_id) REFERENCES investor.load_run(tenant_id, load_run_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING gist (tenant_id WITH =, external_identifier_id WITH =, valid_period WITH &&) WHERE ((superseded_at IS NULL)) DEFERRABLE INITIALLY DEFERRED`; `EXCLUDE USING gist (tenant_id WITH =, scheme_code WITH =, value WITH =, valid_period WITH &&) WHERE ((superseded_at IS NULL)) DEFERRABLE INITIALLY DEFERRED`
- **Other indexes:** none
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `investor.tg_external_identifier_check`, `investor.tg_mirror_loader`, `platform.tg_bt_guard`, `platform.tg_bt_stamp`, `platform.tg_bt_supersede`, `platform.tg_load_run_open`

### `investor.external_identifier_closure`

| Attribute | Value |
| --- | --- |
| Purpose | Ends (END) or retracts (RETRACT) versions of investor.external_identifier, with who, when, why and under which request (DA-001 §11, BT-3, BT-4, D-76). Insert-only. *(source: table comment in the DDL)* |
| First created in | DDL-004 |
| Time model | IO *(BT closure rows, D-76 (rule T4))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `end_date` |
| Data classification | RESTRICTED_PII *(investor record linked to a person (rule C3))* |
| Retention class | INVESTOR_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | ACCESS *(RESTRICTED_PII (rule U1))* |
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

### `investor.flow_batch`

| Attribute | Value |
| --- | --- |
| Purpose | Daily flows per scheme and plan from the RTA feeds, provisional then final (events `INVESTOR_FLOWS_PROVISIONAL`, `INVESTOR_FLOWS_FINAL`) *(source: DA-001 §4.19)* |
| First created in | DDL-004 |
| Time model | SM *(state-machine trigger (rule T7))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `business_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | INVESTOR_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `flow_batch_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `scheme_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 4 | `plan_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 5 | `business_date` | date | NOT NULL |  |  | 2026-11-30 |
| 6 | `flow_kind` | text | NOT NULL |  |  | EXAMPLE |
| 7 | `load_run_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 8 | `gross_inflow_amount` | numeric(24,4) | NOT NULL |  |  | 1.0000 |
| 9 | `gross_outflow_amount` | numeric(24,4) | NOT NULL |  |  | 1.0000 |
| 10 | `net_flow_amount` | numeric(24,4) | NOT NULL |  |  | 1.0000 |
| 11 | `units_in` | numeric(24,6) | NOT NULL |  |  | 1.000000 |
| 12 | `units_out` | numeric(24,6) | NOT NULL |  |  | 1.000000 |
| 13 | `state` | text | NOT NULL | `'RECEIVED'::text` |  | EXAMPLE |
| 14 | `created_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |
| 15 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-11-30T10:00:00+00:00 |
| 16 | `row_version` | integer | NOT NULL | `1` |  | 1 |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, flow_batch_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, load_run_id) REFERENCES investor.load_run(tenant_id, load_run_id)`; `FOREIGN KEY (tenant_id, plan_id) REFERENCES product.plan(tenant_id, plan_id)`; `FOREIGN KEY (tenant_id, scheme_id) REFERENCES product.scheme(tenant_id, scheme_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING btree (tenant_id WITH =, plan_id WITH =, business_date WITH =, flow_kind WITH =) WHERE ((state = 'PUBLISHED'::text)) DEFERRABLE INITIALLY DEFERRED`
- **Other indexes:** none
- **Check constraints:** 6 (see the DDL)
- **Triggers (rules enforced in the database):** `investor.tg_flow_batch_plan`, `investor.tg_mirror_loader`, `platform.tg_bump_version`, `platform.tg_fixed_except`, `platform.tg_state_history`, `platform.tg_state_machine`

### `investor.flow_batch_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `investor.flow_batch` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-004 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | INVESTOR_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `flow_batch_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |
| 4 | `from_state` | text | NOT NULL |  |  | EXAMPLE |
| 5 | `to_state` | text | NOT NULL |  |  | EXAMPLE |
| 6 | `cause` | text | NOT NULL |  |  | EXAMPLE |
| 7 | `changed_by` | uuid | null |  |  | NULL |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, flow_batch_id, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, flow_batch_id) REFERENCES investor.flow_batch(tenant_id, flow_batch_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `investor.flow_batch_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of investor.flow_batch.state (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-004 |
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
| 2 | `to_state` | text | NOT NULL |  |  | RECEIVED |
| 3 | `cause` | text | NOT NULL |  |  | CREATE |

- **Primary key:** `PRIMARY KEY (from_state, to_state, cause)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** none

### `investor.folio`

| Attribute | Value |
| --- | --- |
| Purpose | Folio, primary investor, holding mode, status *(source: DA-001 §4.19)* |
| First created in | DDL-000 |
| Time model | MU *(no insert-only, state or version trigger (rule T10))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | RESTRICTED_PII *(fixed by a DDL check (rule C1))* |
| Retention class | INVESTOR_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | ACCESS *(RESTRICTED_PII (rule U1))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `folio_id` | uuid | NOT NULL | `gen_random_uuid()` |  | d4000000-0000-0000-0000-000000000301 |
| 3 | `folio_number` | text | NOT NULL |  | yes | (masked: personal data, DA-001 M22) |
| 4 | `primary_investor_id` | uuid | NOT NULL |  |  | d4000000-0000-0000-0000-000000000201 |
| 5 | `holding_mode` | text | NOT NULL |  |  | SINGLE |
| 6 | `status` | text | NOT NULL | `'ACTIVE'::text` |  | ACTIVE |
| 7 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.577373+05:30 |
| 8 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.737407+05:30 |
| 9 | `row_version` | integer | NOT NULL | `1` |  | 3 |
| 10 | `load_run_id` | uuid | null |  |  | d4000000-0000-0000-0000-000000000101 |
| 11 | `source_system` | text | NOT NULL | `'AMC_OS_MANUAL'::text` |  | CAMS |
| 12 | `source_record_ref` | text | null |  |  | FOL-1-v3 |
| 13 | `source_as_of` | timestamp with time zone | null |  |  | NULL |
| 14 | `licence_tag` | text | null |  |  | NULL |
| 15 | `data_classification` | text | NOT NULL | `'RESTRICTED_PII'::text` |  | RESTRICTED_PII |
| 16 | `approval_request_id` | uuid | null |  |  | NULL |

- **Primary key:** `PRIMARY KEY (tenant_id, folio_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, primary_investor_id) REFERENCES investor.investor(tenant_id, investor_id)`; `FOREIGN KEY (tenant_id, load_run_id) REFERENCES investor.load_run(tenant_id, load_run_id)`
- **Unique and exclusion constraints:** `UNIQUE (tenant_id, folio_number)`
- **Other indexes:** none
- **Check constraints:** 6 (see the DDL)
- **Triggers (rules enforced in the database):** `investor.tg_mirror_loader`, `investor.tg_mirror_update`, `platform.tg_bump_version`, `platform.tg_load_run_open`

### `investor.folio_holder`

| Attribute | Value |
| --- | --- |
| Purpose | Joint holders and their order *(source: DA-001 §4.19)* |
| First created in | DDL-004 |
| Time model | BT *(bi-temporal triggers (rule T5))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `valid_period` (business validity); `recorded_at` / `superseded_at` (system time) |
| Data classification | RESTRICTED_PII *(fixed by a DDL check (rule C1))* |
| Retention class | INVESTOR_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | ACCESS *(RESTRICTED_PII (rule U1))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `folio_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `holder_seq` | smallint | NOT NULL |  |  | 1 |
| 4 | `valid_period` | daterange | NOT NULL |  |  | [2026-04-01,) |
| 5 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |
| 6 | `superseded_at` | timestamp with time zone | null |  |  | NULL |
| 7 | `investor_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 8 | `load_run_id` | uuid | null |  |  | NULL |
| 9 | `source_system` | text | NOT NULL | `'AMC_OS_MANUAL'::text` |  | EXAMPLE |
| 10 | `source_record_ref` | text | null |  |  | NULL |
| 11 | `source_as_of` | timestamp with time zone | null |  |  | NULL |
| 12 | `licence_tag` | text | null |  |  | NULL |
| 13 | `data_classification` | text | NOT NULL | `'RESTRICTED_PII'::text` |  | EXAMPLE |
| 14 | `approval_request_id` | uuid | null |  |  | NULL |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, folio_id, holder_seq, valid_period, recorded_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, folio_id) REFERENCES investor.folio(tenant_id, folio_id)`; `FOREIGN KEY (tenant_id, investor_id) REFERENCES investor.investor(tenant_id, investor_id)`; `FOREIGN KEY (tenant_id, load_run_id) REFERENCES investor.load_run(tenant_id, load_run_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING gist (tenant_id WITH =, folio_id WITH =, holder_seq WITH =, valid_period WITH &&) WHERE ((superseded_at IS NULL)) DEFERRABLE INITIALLY DEFERRED`
- **Other indexes:** none
- **Check constraints:** 6 (see the DDL)
- **Triggers (rules enforced in the database):** `investor.tg_mirror_loader`, `platform.tg_bt_guard`, `platform.tg_bt_stamp`, `platform.tg_bt_supersede`, `platform.tg_load_run_open`

### `investor.folio_holder_closure`

| Attribute | Value |
| --- | --- |
| Purpose | Ends (END) or retracts (RETRACT) versions of investor.folio_holder, with who, when, why and under which request (DA-001 §11, BT-3, BT-4, D-76). Insert-only. *(source: table comment in the DDL)* |
| First created in | DDL-004 |
| Time model | IO *(BT closure rows, D-76 (rule T4))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `end_date` |
| Data classification | RESTRICTED_PII *(investor record linked to a person (rule C3))* |
| Retention class | INVESTOR_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | ACCESS *(RESTRICTED_PII (rule U1))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `folio_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `holder_seq` | smallint | NOT NULL |  |  | 1 |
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
- **Other indexes:** `btree (tenant_id, folio_id, holder_seq, recorded_at)`
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_close`, `platform.tg_bt_closure_stamp`, `platform.tg_immutable`

### `investor.idcw_expected`

| Attribute | Value |
| --- | --- |
| Purpose | Expected IDCW amounts per folio from the declaration (the declaration's owning module is not yet decided — §10 G10) *(source: DA-001 §4.19)* |
| First created in | DDL-004 |
| Time model | IO *(insert-only trigger (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `record_date` |
| Data classification | RESTRICTED_PII *(investor record linked to a person (rule C3))* |
| Retention class | INVESTOR_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | ACCESS *(RESTRICTED_PII (rule U1))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `declaration_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `folio_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 4 | `plan_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 5 | `record_date` | date | NOT NULL |  |  | 2026-11-30 |
| 6 | `units_held` | numeric(24,6) | NOT NULL |  |  | 1.000000 |
| 7 | `rate_per_unit` | numeric(24,8) | NOT NULL |  |  | 1.00000000 |
| 8 | `gross_amount` | numeric(24,4) | NOT NULL |  |  | 1.0000 |
| 9 | `tds_amount` | numeric(24,4) | NOT NULL |  |  | 1.0000 |
| 10 | `net_amount` | numeric(24,4) | NOT NULL |  |  | 1.0000 |
| 11 | `payout_mode` | text | NOT NULL |  |  | EXAMPLE |
| 12 | `engine_version` | text | NOT NULL |  |  | EXAMPLE |
| 13 | `input_manifest` | jsonb | NOT NULL |  |  | {} |
| 14 | `created_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, declaration_id, folio_id, plan_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, folio_id) REFERENCES investor.folio(tenant_id, folio_id)`; `FOREIGN KEY (tenant_id, plan_id) REFERENCES product.plan(tenant_id, plan_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 7 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`

### `investor.investor`

| Attribute | Value |
| --- | --- |
| Purpose | Investor with encrypted PAN, keyed hash, last four, residency, KYC status *(source: DA-001 §4.19)* |
| First created in | DDL-000 |
| Time model | BT *(anchor of a bi-temporal entity; versions in `investor.investor_version` (DA-001 §3.1))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | RESTRICTED_PII *(fixed by a DDL check (rule C1))* |
| Retention class | INVESTOR_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | ACCESS *(RESTRICTED_PII (rule U1))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `investor_id` | uuid | NOT NULL | `gen_random_uuid()` |  | d4000000-0000-0000-0000-000000000201 |
| 3 | `pan_ciphertext` | bytea | NOT NULL |  | yes | (masked: personal data, DA-001 M22) |
| 4 | `pan_hmac` | bytea | NOT NULL |  | yes | (masked: personal data, DA-001 M22) |
| 5 | `pan_last4` | character(4) | NOT NULL |  | yes | (masked: personal data, DA-001 M22) |
| 6 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.577373+05:30 |
| 7 | `load_run_id` | uuid | null |  |  | d4000000-0000-0000-0000-000000000101 |
| 8 | `source_system` | text | NOT NULL | `'AMC_OS_MANUAL'::text` |  | CAMS |
| 9 | `source_record_ref` | text | null |  |  | INV-1 |
| 10 | `source_as_of` | timestamp with time zone | null |  |  | NULL |
| 11 | `licence_tag` | text | null |  |  | NULL |
| 12 | `data_classification` | text | NOT NULL | `'RESTRICTED_PII'::text` |  | RESTRICTED_PII |
| 13 | `approval_request_id` | uuid | null |  |  | NULL |

- **Primary key:** `PRIMARY KEY (tenant_id, investor_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, load_run_id) REFERENCES investor.load_run(tenant_id, load_run_id)`
- **Unique and exclusion constraints:** `UNIQUE (tenant_id, pan_hmac)`
- **Other indexes:** none
- **Check constraints:** 6 (see the DDL)
- **Triggers (rules enforced in the database):** `investor.tg_mirror_loader`, `platform.tg_immutable`, `platform.tg_load_run_open`

### `investor.investor_txn`

| Attribute | Value |
| --- | --- |
| Purpose | Investor transactions as reported by the RTA: one row per RTA record version (provisional, final, later status changes), each newer one linked by `supersedes_txn_id`; separate RTA status, check status and payout link (DM-13) *(source: DA-001 §4.19)* |
| First created in | DDL-000 |
| Time model | IO *(insert-only, log-shaped (rule T8); IO / LOG split as DA-001)* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `txn_date`, `supersedes_txn_date` |
| Data classification | RESTRICTED_PII *(fixed by a DDL check (rule C1))* |
| Retention class | INVESTOR_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | ACCESS *(RESTRICTED_PII (rule U1))* |
| Partitioning | RANGE (txn_date); 3 partitions in the reference database after the DBT run (partition plan: DBE-002, Step 19) |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `txn_date` | date | NOT NULL |  |  | 2026-12-01 |
| 3 | `txn_id` | uuid | NOT NULL | `gen_random_uuid()` |  | d4000000-0000-0000-0000-000000005001 |
| 4 | `rta_txn_ref` | text | NOT NULL |  |  | T-1 |
| 5 | `folio_id` | uuid | NOT NULL |  |  | d4000000-0000-0000-0000-000000000301 |
| 6 | `plan_id` | uuid | NOT NULL |  |  | 31000000-0000-0000-0000-000000000001 |
| 7 | `txn_type` | text | NOT NULL |  |  | PURCHASE |
| 8 | `channel` | text | null |  |  | NULL |
| 9 | `arn` | text | null |  | yes | (masked: personal data, DA-001 M22) |
| 10 | `euin` | text | null |  | yes | (masked: personal data, DA-001 M22) |
| 11 | `received_at` | timestamp with time zone | NOT NULL |  |  | 2026-12-12T20:25:05.737407+05:30 |
| 12 | `gross_amount` | numeric(24,4) | null |  |  | 10000.0000 |
| 13 | `stamp_duty` | numeric(24,4) | NOT NULL | `0` |  | 0.0000 |
| 14 | `exit_load` | numeric(24,4) | NOT NULL | `0` |  | 0.0000 |
| 15 | `tds` | numeric(24,4) | NOT NULL | `0` |  | 0.0000 |
| 16 | `net_amount` | numeric(24,4) | null |  |  | 9999.5000 |
| 17 | `applicable_nav` | numeric(20,6) | null |  |  | 100.250000 |
| 18 | `units` | numeric(24,6) | null |  |  | 99.745600 |
| 19 | `reverses_txn_id` | uuid | null |  |  | NULL |
| 20 | `linked_txn_id` | uuid | null |  |  | NULL |
| 21 | `loaded_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.740767+05:30 |
| 22 | `rta_code` | text | NOT NULL |  |  | CAMS |
| 23 | `feed_kind` | text | NOT NULL |  |  | PROVISIONAL |
| 24 | `rta_record_ref` | text | NOT NULL |  |  | 2026-12-01 |
| 25 | `content_hash` | bytea | NOT NULL |  |  | (bytea, 32 bytes) |
| 26 | `txn_type_raw` | text | NOT NULL |  |  | P |
| 27 | `rta_status_raw` | text | NOT NULL |  |  | OK |
| 28 | `rta_status` | text | null |  |  | PROCESSED |
| 29 | `txn_type_map_version` | integer | null |  |  | 1 |
| 30 | `status_map_version` | integer | null |  |  | 1 |
| 31 | `check_status` | text | NOT NULL | `'NOT_CHECKED'::text` |  | NOT_CHECKED |
| 32 | `supersedes_txn_date` | date | null |  |  | NULL |
| 33 | `supersedes_txn_id` | uuid | null |  |  | NULL |
| 34 | `correction_request_id` | uuid | null |  |  | NULL |
| 35 | `load_run_id` | uuid | null |  |  | d4000000-0000-0000-0000-000000000101 |
| 36 | `source_system` | text | NOT NULL | `'AMC_OS_MANUAL'::text` |  | CAMS |
| 37 | `source_record_ref` | text | null |  |  | r1 |
| 38 | `source_as_of` | timestamp with time zone | null |  |  | NULL |
| 39 | `licence_tag` | text | null |  |  | NULL |
| 40 | `data_classification` | text | NOT NULL | `'RESTRICTED_PII'::text` |  | RESTRICTED_PII |
| 41 | `approval_request_id` | uuid | null |  |  | NULL |

- **Primary key:** `PRIMARY KEY (tenant_id, txn_date, txn_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, folio_id) REFERENCES investor.folio(tenant_id, folio_id)`; `FOREIGN KEY (tenant_id, plan_id) REFERENCES product.plan(tenant_id, plan_id)`; `FOREIGN KEY (tenant_id, supersedes_txn_date, supersedes_txn_id) REFERENCES investor.investor_txn(tenant_id, txn_date, txn_id)`; `FOREIGN KEY (tenant_id, supersedes_txn_date, supersedes_txn_id) REFERENCES investor.investor_txn_2026_11(tenant_id, txn_date, txn_id)`; `FOREIGN KEY (tenant_id, supersedes_txn_date, supersedes_txn_id) REFERENCES investor.investor_txn_2026_12(tenant_id, txn_date, txn_id)`; `FOREIGN KEY (tenant_id, supersedes_txn_date, supersedes_txn_id) REFERENCES investor.investor_txn_default(tenant_id, txn_date, txn_id)`; `FOREIGN KEY (tenant_id, load_run_id) REFERENCES investor.load_run(tenant_id, load_run_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** `btree (tenant_id, arn, txn_date) WHERE (arn IS NOT NULL)`; `btree (tenant_id, folio_id, txn_date)`; `btree (tenant_id, rta_code, rta_txn_ref)`
- **Check constraints:** 10 (see the DDL)
- **Triggers (rules enforced in the database):** `investor.tg_mirror_loader`, `investor.tg_txn_after_insert`, `investor.tg_txn_fixed`, `investor.tg_txn_insert`, `platform.tg_load_run_open`

### `investor.investor_version`

| Attribute | Value |
| --- | --- |
| Purpose | Versions of `investor.investor` (anchor and versions, DA-001 §3.1) *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-004 |
| Time model | BT *(bi-temporal triggers (rule T5))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `valid_period` (business validity); `recorded_at` / `superseded_at` (system time) |
| Data classification | RESTRICTED_PII *(fixed by a DDL check (rule C1))* |
| Retention class | INVESTOR_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | ACCESS *(RESTRICTED_PII (rule U1))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `investor_id` | uuid | NOT NULL |  |  | d4000000-0000-0000-0000-000000000201 |
| 3 | `valid_period` | daterange | NOT NULL |  |  | [2026-01-01,) |
| 4 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.605229+05:30 |
| 5 | `superseded_at` | timestamp with time zone | null |  |  | NULL |
| 6 | `investor_type` | text | NOT NULL |  |  | INDIVIDUAL |
| 7 | `name_ciphertext` | bytea | NOT NULL |  | yes | (masked: personal data, DA-001 M22) |
| 8 | `birth_or_incorporation_ciphertext` | bytea | null |  | yes | (masked: personal data, DA-001 M22) |
| 9 | `contact_ciphertext` | bytea | null |  | yes | (masked: personal data, DA-001 M22) |
| 10 | `tax_status` | text | NOT NULL |  | yes | (masked: personal data, DA-001 M22) |
| 11 | `residency` | text | NOT NULL |  | yes | (masked: personal data, DA-001 M22) |
| 12 | `kyc_status` | text | NOT NULL |  |  | VALIDATED |
| 13 | `kyc_source` | text | null |  |  | NULL |
| 14 | `ckyc_number_ciphertext` | bytea | null |  | yes | (masked: personal data, DA-001 M22) |
| 15 | `fatca_reportable` | boolean | null |  | yes | (masked: personal data, DA-001 M22) |
| 16 | `load_run_id` | uuid | null |  |  | d4000000-0000-0000-0000-000000000101 |
| 17 | `source_system` | text | NOT NULL | `'AMC_OS_MANUAL'::text` |  | CAMS |
| 18 | `source_record_ref` | text | null |  |  | INV-1 |
| 19 | `source_as_of` | timestamp with time zone | null |  |  | NULL |
| 20 | `licence_tag` | text | null |  |  | NULL |
| 21 | `data_classification` | text | NOT NULL | `'RESTRICTED_PII'::text` |  | RESTRICTED_PII |
| 22 | `approval_request_id` | uuid | null |  |  | NULL |

- **Primary key:** `PRIMARY KEY (tenant_id, investor_id, valid_period, recorded_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, investor_id) REFERENCES investor.investor(tenant_id, investor_id)`; `FOREIGN KEY (tenant_id, load_run_id) REFERENCES investor.load_run(tenant_id, load_run_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING gist (tenant_id WITH =, investor_id WITH =, valid_period WITH &&) WHERE ((superseded_at IS NULL)) DEFERRABLE INITIALLY DEFERRED`
- **Other indexes:** none
- **Check constraints:** 8 (see the DDL)
- **Triggers (rules enforced in the database):** `investor.tg_mirror_loader`, `platform.tg_bt_guard`, `platform.tg_bt_stamp`, `platform.tg_bt_supersede`, `platform.tg_load_run_open`

### `investor.investor_version_closure`

| Attribute | Value |
| --- | --- |
| Purpose | Ends (END) or retracts (RETRACT) versions of investor.investor_version, with who, when, why and under which request (DA-001 §11, BT-3, BT-4, D-76). Insert-only. *(source: table comment in the DDL)* |
| First created in | DDL-004 |
| Time model | IO *(BT closure rows, D-76 (rule T4))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `end_date` |
| Data classification | RESTRICTED_PII *(investor record linked to a person (rule C3))* |
| Retention class | INVESTOR_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | ACCESS *(RESTRICTED_PII (rule U1))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `investor_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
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
- **Other indexes:** `btree (tenant_id, investor_id, recorded_at)`
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_close`, `platform.tg_bt_closure_stamp`, `platform.tg_immutable`

### `investor.load_run`

| Attribute | Value |
| --- | --- |
| Purpose | Provenance of RTA feed loads with control totals (§3.3) *(source: DA-001 §4.19)* |
| First created in | DDL-004 |
| Time model | MU *(no insert-only, state or version trigger (rule T10); DA-001 §4.19 says IO — see DBE-001 §7)* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `business_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | RAW_INBOUND — period **[VAL — REG-001]** *(provenance or raw inbound / outbound file (rule R4))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `load_run_id` | uuid | NOT NULL | `gen_random_uuid()` |  | d4000000-0000-0000-0000-000000000101 |
| 3 | `inbound_file_id` | uuid | null |  |  | d4000000-0000-0000-0000-000000000f01 |
| 4 | `message_session_ref` | text | null |  |  | NULL |
| 5 | `adapter_name` | text | NOT NULL |  |  | cams_feed |
| 6 | `adapter_version` | text | NOT NULL |  |  | 1.0.0 |
| 7 | `canonical_family` | text | NOT NULL |  |  | INVESTOR_TRANSACTIONS |
| 8 | `business_date` | date | NOT NULL |  |  | 2026-12-01 |
| 9 | `started_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.577373+05:30 |
| 10 | `finished_at` | timestamp with time zone | null |  |  | NULL |
| 11 | `rows_loaded` | integer | null |  |  | NULL |
| 12 | `rows_quarantined` | integer | null |  |  | NULL |
| 13 | `status` | text | NOT NULL | `'RUNNING'::text` |  | RUNNING |
| 14 | `loaded_by` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000009 |

- **Primary key:** `PRIMARY KEY (tenant_id, load_run_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `investor.tg_load_run_loader`, `platform.tg_load_run_guard`, `platform.tg_set_actor`

### `investor.mandate`

| Attribute | Value |
| --- | --- |
| Purpose | Payment mandates (for example for SIPs) *(source: DA-001 §4.19)* |
| First created in | DDL-004 |
| Time model | SM *(state-machine trigger (rule T7))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `valid_from`, `valid_to` |
| Data classification | RESTRICTED_PII *(fixed by a DDL check (rule C1))* |
| Retention class | INVESTOR_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | ACCESS *(RESTRICTED_PII (rule U1))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `mandate_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `folio_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 4 | `bank_account_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 5 | `mandate_type` | text | NOT NULL |  |  | EXAMPLE |
| 6 | `rta_mandate_ref` | text | NOT NULL |  |  | EXAMPLE |
| 7 | `max_amount` | numeric(24,4) | null |  |  | 1.0000 |
| 8 | `valid_from` | date | NOT NULL |  |  | 2026-11-30 |
| 9 | `valid_to` | date | null |  |  | NULL |
| 10 | `state` | text | NOT NULL |  |  | EXAMPLE |
| 11 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-11-30T10:00:00+00:00 |
| 12 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-11-30T10:00:00+00:00 |
| 13 | `row_version` | integer | NOT NULL | `1` |  | 1 |
| 14 | `load_run_id` | uuid | null |  |  | NULL |
| 15 | `source_system` | text | NOT NULL | `'AMC_OS_MANUAL'::text` |  | EXAMPLE |
| 16 | `source_record_ref` | text | null |  |  | NULL |
| 17 | `source_as_of` | timestamp with time zone | null |  |  | NULL |
| 18 | `licence_tag` | text | null |  |  | NULL |
| 19 | `data_classification` | text | NOT NULL | `'RESTRICTED_PII'::text` |  | EXAMPLE |
| 20 | `approval_request_id` | uuid | null |  |  | NULL |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, mandate_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, bank_account_id, folio_id) REFERENCES investor.bank_account(tenant_id, bank_account_id, folio_id)`; `FOREIGN KEY (tenant_id, load_run_id) REFERENCES investor.load_run(tenant_id, load_run_id)`
- **Unique and exclusion constraints:** `UNIQUE (tenant_id, rta_mandate_ref)`
- **Other indexes:** none
- **Check constraints:** 7 (see the DDL)
- **Triggers (rules enforced in the database):** `investor.tg_mirror_loader`, `investor.tg_mirror_update`, `platform.tg_bump_version`, `platform.tg_load_run_open`, `platform.tg_state_history`, `platform.tg_state_machine`

### `investor.mandate_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `investor.mandate` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-004 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | RESTRICTED_PII *(investor record linked to a person (rule C3))* |
| Retention class | INVESTOR_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | ACCESS *(RESTRICTED_PII (rule U1))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `mandate_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |
| 4 | `from_state` | text | NOT NULL |  |  | EXAMPLE |
| 5 | `to_state` | text | NOT NULL |  |  | EXAMPLE |
| 6 | `cause` | text | NOT NULL |  |  | EXAMPLE |
| 7 | `changed_by` | uuid | null |  |  | NULL |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, mandate_id, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, mandate_id) REFERENCES investor.mandate(tenant_id, mandate_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `investor.mandate_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of investor.mandate.state (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-004 |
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
| 2 | `to_state` | text | NOT NULL |  |  | PENDING_REGISTRATION |
| 3 | `cause` | text | NOT NULL |  |  | CREATE |

- **Primary key:** `PRIMARY KEY (from_state, to_state, cause)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** none

### `investor.nominee`

| Attribute | Value |
| --- | --- |
| Purpose | Nominees and shares *(source: DA-001 §4.19)* |
| First created in | DDL-004 |
| Time model | BT *(bi-temporal triggers (rule T5))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `valid_period` (business validity); `recorded_at` / `superseded_at` (system time) |
| Data classification | RESTRICTED_PII *(fixed by a DDL check (rule C1))* |
| Retention class | INVESTOR_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | ACCESS *(RESTRICTED_PII (rule U1))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `folio_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `nominee_seq` | smallint | NOT NULL |  |  | 1 |
| 4 | `valid_period` | daterange | NOT NULL |  |  | [2026-04-01,) |
| 5 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |
| 6 | `superseded_at` | timestamp with time zone | null |  |  | NULL |
| 7 | `name_ciphertext` | bytea | NOT NULL |  | yes | (masked: personal data, DA-001 M22) |
| 8 | `relationship` | text | null |  |  | NULL |
| 9 | `share_pct` | numeric(7,4) | NOT NULL |  |  | 1.0000 |
| 10 | `guardian_name_ciphertext` | bytea | null |  | yes | (masked: personal data, DA-001 M22) |
| 11 | `load_run_id` | uuid | null |  |  | NULL |
| 12 | `source_system` | text | NOT NULL | `'AMC_OS_MANUAL'::text` |  | EXAMPLE |
| 13 | `source_record_ref` | text | null |  |  | NULL |
| 14 | `source_as_of` | timestamp with time zone | null |  |  | NULL |
| 15 | `licence_tag` | text | null |  |  | NULL |
| 16 | `data_classification` | text | NOT NULL | `'RESTRICTED_PII'::text` |  | EXAMPLE |
| 17 | `approval_request_id` | uuid | null |  |  | NULL |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, folio_id, nominee_seq, valid_period, recorded_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, folio_id) REFERENCES investor.folio(tenant_id, folio_id)`; `FOREIGN KEY (tenant_id, load_run_id) REFERENCES investor.load_run(tenant_id, load_run_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING gist (tenant_id WITH =, folio_id WITH =, nominee_seq WITH =, valid_period WITH &&) WHERE ((superseded_at IS NULL)) DEFERRABLE INITIALLY DEFERRED`
- **Other indexes:** none
- **Check constraints:** 7 (see the DDL)
- **Triggers (rules enforced in the database):** `investor.tg_mirror_loader`, `investor.tg_nominee_shares`, `platform.tg_bt_guard`, `platform.tg_bt_stamp`, `platform.tg_bt_supersede`, `platform.tg_load_run_open`

### `investor.nominee_closure`

| Attribute | Value |
| --- | --- |
| Purpose | Ends (END) or retracts (RETRACT) versions of investor.nominee, with who, when, why and under which request (DA-001 §11, BT-3, BT-4, D-76). Insert-only. *(source: table comment in the DDL)* |
| First created in | DDL-004 |
| Time model | IO *(BT closure rows, D-76 (rule T4))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `end_date` |
| Data classification | RESTRICTED_PII *(investor record linked to a person (rule C3))* |
| Retention class | INVESTOR_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | ACCESS *(RESTRICTED_PII (rule U1))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `folio_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `nominee_seq` | smallint | NOT NULL |  |  | 1 |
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
- **Other indexes:** `btree (tenant_id, folio_id, nominee_seq, recorded_at)`
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_close`, `platform.tg_bt_closure_stamp`, `platform.tg_immutable`

### `investor.payout`

| Attribute | Value |
| --- | --- |
| Purpose | Payout due date, status history and bank confirmation, separate from the transaction (DM-13) *(source: DA-001 §4.19)* |
| First created in | DDL-004 |
| Time model | SM *(state-machine trigger (rule T7))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `txn_date`, `due_date`, `paid_on` |
| Data classification | RESTRICTED_PII *(investor record linked to a person (rule C3))* |
| Retention class | INVESTOR_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | ACCESS *(RESTRICTED_PII (rule U1))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `payout_id` | uuid | NOT NULL | `gen_random_uuid()` |  | d4000000-0000-0000-0000-000000005101 |
| 3 | `payout_kind` | text | NOT NULL |  |  | REDEMPTION |
| 4 | `txn_date` | date | NOT NULL |  |  | 2026-12-01 |
| 5 | `txn_id` | uuid | NOT NULL |  |  | d4000000-0000-0000-0000-000000005003 |
| 6 | `folio_id` | uuid | NOT NULL |  |  | d4000000-0000-0000-0000-000000000301 |
| 7 | `amount` | numeric(24,4) | NOT NULL |  |  | 5000.0000 |
| 8 | `due_date` | date | NOT NULL |  |  | 2026-12-04 |
| 9 | `state` | text | NOT NULL | `'DUE'::text` |  | PAYOUT_INITIATED |
| 10 | `status_load_run_id` | uuid | null |  |  | d4000000-0000-0000-0000-000000000101 |
| 11 | `paid_on` | date | null |  |  | NULL |
| 12 | `bank_reference` | text | null |  |  | NULL |
| 13 | `created_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.759509+05:30 |
| 14 | `created_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000009 |
| 15 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.758102+05:30 |
| 16 | `row_version` | integer | NOT NULL | `1` |  | 2 |

- **Primary key:** `PRIMARY KEY (tenant_id, payout_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, folio_id) REFERENCES investor.folio(tenant_id, folio_id)`; `FOREIGN KEY (tenant_id, status_load_run_id) REFERENCES investor.load_run(tenant_id, load_run_id)`; `FOREIGN KEY (tenant_id, txn_date, txn_id) REFERENCES investor.investor_txn(tenant_id, txn_date, txn_id)`; `FOREIGN KEY (tenant_id, txn_date, txn_id) REFERENCES investor.investor_txn_2026_11(tenant_id, txn_date, txn_id)`; `FOREIGN KEY (tenant_id, txn_date, txn_id) REFERENCES investor.investor_txn_2026_12(tenant_id, txn_date, txn_id)`; `FOREIGN KEY (tenant_id, txn_date, txn_id) REFERENCES investor.investor_txn_default(tenant_id, txn_date, txn_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 3 (see the DDL)
- **Triggers (rules enforced in the database):** `investor.tg_payout_rules`, `platform.tg_bump_version`, `platform.tg_fixed_except`, `platform.tg_set_actor`, `platform.tg_state_history`, `platform.tg_state_machine`

### `investor.payout_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `investor.payout` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-004 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | RESTRICTED_PII *(investor record linked to a person (rule C3))* |
| Retention class | INVESTOR_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | ACCESS *(RESTRICTED_PII (rule U1))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `payout_id` | uuid | NOT NULL |  |  | d4000000-0000-0000-0000-000000005101 |
| 3 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.760826+05:30 |
| 4 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 5 | `to_state` | text | NOT NULL |  |  | DUE |
| 6 | `cause` | text | NOT NULL |  |  | CREATE |
| 7 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000009 |

- **Primary key:** `PRIMARY KEY (tenant_id, payout_id, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, payout_id) REFERENCES investor.payout(tenant_id, payout_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `investor.payout_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of investor.payout.state (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-004 |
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
| 2 | `to_state` | text | NOT NULL |  |  | DUE |
| 3 | `cause` | text | NOT NULL |  |  | CREATE |

- **Primary key:** `PRIMARY KEY (from_state, to_state, cause)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** none

### `investor.platform_file`

| Attribute | Value |
| --- | --- |
| Purpose | Files to MF platforms only where the AMC sends them (§3.5; default: the RTA sends) *(source: DA-001 §4.19)* |
| First created in | DDL-004 |
| Time model | SM *(state-machine trigger (rule T7))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `business_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | INVESTOR_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `platform_file_id` | uuid | NOT NULL | `gen_random_uuid()` |  | d4000000-0000-0000-0000-000000005901 |
| 3 | `platform_code` | text | NOT NULL |  |  | MF_PLATFORM_X |
| 4 | `file_type` | text | NOT NULL |  |  | TXN_FEED |
| 5 | `business_date` | date | NOT NULL |  |  | 2026-12-01 |
| 6 | `connection_id` | uuid | NOT NULL |  |  | d4000000-0000-0000-0000-000000000c01 |
| 7 | `outbound_file_id` | uuid | null |  |  | NULL |
| 8 | `idempotency_key` | text | NOT NULL |  |  | wf-1\|send\|1 |
| 9 | `client_reference` | text | NOT NULL |  |  | PF-1 |
| 10 | `ack_deadline` | timestamp with time zone | null |  |  | NULL |
| 11 | `delivery_state` | text | NOT NULL | `'READY'::text` |  | READY |
| 12 | `business_status` | text | NOT NULL | `'PENDING'::text` |  | PENDING |
| 13 | `status_reason` | text | null |  |  | NULL |
| 14 | `approval_request_id` | uuid | NOT NULL |  |  | d4000000-0000-0000-0000-0000000000ad |
| 15 | `sent_at` | timestamp with time zone | null |  |  | NULL |
| 16 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.797051+05:30 |
| 17 | `created_by` | uuid | null | `platform.current_user_id()` |  | 10000000-0000-0000-0000-000000000009 |
| 18 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.797051+05:30 |
| 19 | `row_version` | integer | NOT NULL | `1` |  | 1 |

- **Primary key:** `PRIMARY KEY (tenant_id, platform_file_id)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** `UNIQUE (tenant_id, idempotency_key)`; `UNIQUE (tenant_id, platform_code, client_reference)`
- **Other indexes:** none
- **Check constraints:** 3 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bump_version`, `platform.tg_instruction_keys_fixed`, `platform.tg_state_history`, `platform.tg_state_machine`

### `investor.platform_file_attempt`

| Attribute | Value |
| --- | --- |
| Purpose | Attempt log (§3.5) *(source: DA-001 §4.19)* |
| First created in | DDL-004 |
| Time model | LOG *(insert-only, log-shaped (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | INVESTOR_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `attempt_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `platform_file_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 4 | `action` | text | NOT NULL |  |  | EXAMPLE |
| 5 | `outcome` | text | NOT NULL |  |  | EXAMPLE |
| 6 | `idempotency_key` | text | NOT NULL |  |  | EXAMPLE |
| 7 | `client_reference` | text | NOT NULL |  |  | EXAMPLE |
| 8 | `detail` | text | null |  |  | NULL |
| 9 | `actor_user_id` | uuid | null | `platform.current_user_id()` |  | NULL |
| 10 | `attempted_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, attempt_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, platform_file_id) REFERENCES investor.platform_file(tenant_id, platform_file_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** `btree (tenant_id, platform_file_id, attempted_at)`
- **Check constraints:** 2 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`

### `investor.platform_file_business_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted move of the business state of `investor.platform_file` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-004 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | INVESTOR_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `platform_file_id` | uuid | NOT NULL |  |  | d4000000-0000-0000-0000-000000005901 |
| 3 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.80425+05:30 |
| 4 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 5 | `to_state` | text | NOT NULL |  |  | PENDING |
| 6 | `cause` | text | NOT NULL |  |  | CREATE |
| 7 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000009 |

- **Primary key:** `PRIMARY KEY (tenant_id, platform_file_id, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, platform_file_id) REFERENCES investor.platform_file(tenant_id, platform_file_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `investor.platform_file_business_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of investor.platform_file.business_status (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-004 |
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

### `investor.platform_file_delivery_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted move of the delivery state of `investor.platform_file` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-004 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | INVESTOR_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `platform_file_id` | uuid | NOT NULL |  |  | d4000000-0000-0000-0000-000000005901 |
| 3 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.804931+05:30 |
| 4 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 5 | `to_state` | text | NOT NULL |  |  | READY |
| 6 | `cause` | text | NOT NULL |  |  | CREATE |
| 7 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000009 |

- **Primary key:** `PRIMARY KEY (tenant_id, platform_file_id, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, platform_file_id) REFERENCES investor.platform_file(tenant_id, platform_file_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `investor.platform_file_delivery_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of investor.platform_file.delivery_state (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-004 |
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

### `investor.purpose`

| Attribute | Value |
| --- | --- |
| Purpose | Purpose register for personal data *(source: DA-001 §4.19)* |
| First created in | DDL-004 |
| Time model | VR *(frozen-version trigger; its status is a state machine (rule T6))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | INVESTOR_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `purpose_code` | text | NOT NULL |  |  | MARKETING |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `description` | text | NOT NULL |  |  | Product news |
| 5 | `legal_basis` | text | NOT NULL |  |  | CONSENT |
| 6 | `retention_class_code` | text | NOT NULL |  |  | INVESTOR_RECORDS |
| 7 | `status` | text | NOT NULL | `'DRAFT'::text` |  | APPROVED |
| 8 | `maker_user_id` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000004 |
| 9 | `approved_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000002 |
| 10 | `approved_at` | timestamp with time zone | null |  |  | 2026-12-12T20:25:05.602386+05:30 |
| 11 | `approval_request_id` | uuid | null |  |  | d4000000-0000-0000-0000-0000000000a4 |
| 12 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.577373+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, purpose_code, version_no)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING btree (tenant_id WITH =, purpose_code WITH =) WHERE ((status = 'APPROVED'::text)) DEFERRABLE INITIALLY DEFERRED`
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_set_actor`, `platform.tg_set_checker`, `platform.tg_state_history`, `platform.tg_state_machine`, `platform.tg_vr_frozen`

### `investor.purpose_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `investor.purpose` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-004 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | INVESTOR_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `purpose_code` | text | NOT NULL |  |  | MARKETING |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.599898+05:30 |
| 5 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 6 | `to_state` | text | NOT NULL |  |  | DRAFT |
| 7 | `cause` | text | NOT NULL |  |  | CREATE |
| 8 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000004 |

- **Primary key:** `PRIMARY KEY (tenant_id, purpose_code, version_no, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, purpose_code, version_no) REFERENCES investor.purpose(tenant_id, purpose_code, version_no)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `investor.purpose_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of investor.purpose.status (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-004 |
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

### `investor.rights_request`

| Attribute | Value |
| --- | --- |
| Purpose | Data-principal rights requests and their deadlines *(source: DA-001 §4.19)* |
| First created in | DDL-004 |
| Time model | SM *(state-machine trigger (rule T7))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | RESTRICTED_PII *(investor record linked to a person (rule C3))* |
| Retention class | INVESTOR_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | ACCESS *(RESTRICTED_PII (rule U1))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `rights_request_id` | uuid | NOT NULL | `gen_random_uuid()` |  | d4000000-0000-0000-0000-000000005701 |
| 3 | `investor_id` | uuid | NOT NULL |  |  | d4000000-0000-0000-0000-000000000201 |
| 4 | `request_type` | text | NOT NULL |  |  | ERASURE |
| 5 | `received_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.792388+05:30 |
| 6 | `due_at` | timestamp with time zone | NOT NULL |  |  | 2027-01-11T20:25:05.789097+05:30 |
| 7 | `state` | text | NOT NULL | `'RECEIVED'::text` |  | REFUSED |
| 8 | `refusal_reason` | text | null |  |  | investor records must be kept [VAL REG-001] |
| 9 | `correction_request_id` | uuid | null |  |  | NULL |
| 10 | `closed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000004 |
| 11 | `closed_at` | timestamp with time zone | null |  |  | 2026-12-12T20:25:05.795904+05:30 |
| 12 | `recorded_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000004 |
| 13 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.789097+05:30 |
| 14 | `row_version` | integer | NOT NULL | `1` |  | 3 |

- **Primary key:** `PRIMARY KEY (tenant_id, rights_request_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, correction_request_id) REFERENCES investor.service_request(tenant_id, request_id)`; `FOREIGN KEY (tenant_id, investor_id) REFERENCES investor.investor(tenant_id, investor_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `investor.tg_rights_request_closed`, `platform.tg_bump_version`, `platform.tg_fixed_except`, `platform.tg_human_moves`, `platform.tg_set_actor`, `platform.tg_set_checker`, `platform.tg_state_history`, `platform.tg_state_machine`

### `investor.rights_request_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `investor.rights_request` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-004 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | RESTRICTED_PII *(investor record linked to a person (rule C3))* |
| Retention class | INVESTOR_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | ACCESS *(RESTRICTED_PII (rule U1))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `rights_request_id` | uuid | NOT NULL |  |  | d4000000-0000-0000-0000-000000005701 |
| 3 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.793291+05:30 |
| 4 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 5 | `to_state` | text | NOT NULL |  |  | RECEIVED |
| 6 | `cause` | text | NOT NULL |  |  | CREATE |
| 7 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000004 |

- **Primary key:** `PRIMARY KEY (tenant_id, rights_request_id, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, rights_request_id) REFERENCES investor.rights_request(tenant_id, rights_request_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `investor.rights_request_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of investor.rights_request.state (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-004 |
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
| 2 | `to_state` | text | NOT NULL |  |  | RECEIVED |
| 3 | `cause` | text | NOT NULL |  |  | CREATE |

- **Primary key:** `PRIMARY KEY (from_state, to_state, cause)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** none

### `investor.service_request`

| Attribute | Value |
| --- | --- |
| Purpose | Service requests with status *(source: DA-001 §4.19)* |
| First created in | DDL-004 |
| Time model | SM *(state-machine trigger (rule T7))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | RESTRICTED_PII *(investor record linked to a person (rule C3))* |
| Retention class | INVESTOR_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | ACCESS *(RESTRICTED_PII (rule U1))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `request_id` | uuid | NOT NULL | `gen_random_uuid()` |  | d4000000-0000-0000-0000-000000005201 |
| 3 | `investor_id` | uuid | null |  |  | NULL |
| 4 | `folio_id` | uuid | null |  |  | d4000000-0000-0000-0000-000000000301 |
| 5 | `request_type` | text | NOT NULL |  |  | BANK_CHANGE |
| 6 | `channel` | text | NOT NULL |  |  | EMAIL |
| 7 | `description` | text | NOT NULL |  |  | change bank account |
| 8 | `received_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.763849+05:30 |
| 9 | `due_at` | timestamp with time zone | NOT NULL |  |  | 2026-12-17T20:25:05.763249+05:30 |
| 10 | `state` | text | NOT NULL | `'RECEIVED'::text` |  | COMPLETED |
| 11 | `rta_request_ref` | text | null |  |  | CAMS-SR-77 |
| 12 | `status_reason` | text | null |  |  | NULL |
| 13 | `completion_load_run_id` | uuid | null |  |  | d4000000-0000-0000-0000-000000000101 |
| 14 | `recorded_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000004 |
| 15 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.763249+05:30 |
| 16 | `row_version` | integer | NOT NULL | `1` |  | 4 |

- **Primary key:** `PRIMARY KEY (tenant_id, request_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, completion_load_run_id) REFERENCES investor.load_run(tenant_id, load_run_id)`; `FOREIGN KEY (tenant_id, folio_id) REFERENCES investor.folio(tenant_id, folio_id)`; `FOREIGN KEY (tenant_id, investor_id) REFERENCES investor.investor(tenant_id, investor_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 7 (see the DDL)
- **Triggers (rules enforced in the database):** `investor.tg_service_request_rules`, `platform.tg_bump_version`, `platform.tg_fixed_except`, `platform.tg_human_moves`, `platform.tg_set_actor`, `platform.tg_state_history`, `platform.tg_state_machine`

### `investor.service_request_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `investor.service_request` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-004 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | RESTRICTED_PII *(investor record linked to a person (rule C3))* |
| Retention class | INVESTOR_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | ACCESS *(RESTRICTED_PII (rule U1))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `request_id` | uuid | NOT NULL |  |  | d4000000-0000-0000-0000-000000005201 |
| 3 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.764725+05:30 |
| 4 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 5 | `to_state` | text | NOT NULL |  |  | RECEIVED |
| 6 | `cause` | text | NOT NULL |  |  | CREATE |
| 7 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000004 |

- **Primary key:** `PRIMARY KEY (tenant_id, request_id, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, request_id) REFERENCES investor.service_request(tenant_id, request_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `investor.service_request_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of investor.service_request.state (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-004 |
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
| 2 | `to_state` | text | NOT NULL |  |  | RECEIVED |
| 3 | `cause` | text | NOT NULL |  |  | CREATE |

- **Primary key:** `PRIMARY KEY (from_state, to_state, cause)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** none

### `investor.sip_registration`

| Attribute | Value |
| --- | --- |
| Purpose | SIP registrations *(source: DA-001 §4.19)* |
| First created in | DDL-000 |
| Time model | SM *(state-machine trigger (rule T7))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `start_date`, `end_date` |
| Data classification | RESTRICTED_PII *(fixed by a DDL check (rule C1))* |
| Retention class | INVESTOR_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | ACCESS *(RESTRICTED_PII (rule U1))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `sip_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `folio_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 4 | `plan_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 5 | `amount` | numeric(24,4) | NOT NULL |  |  | 1.0000 |
| 6 | `frequency` | text | NOT NULL |  |  | EXAMPLE |
| 7 | `start_date` | date | NOT NULL |  |  | 2026-11-30 |
| 8 | `end_date` | date | null |  |  | NULL |
| 9 | `mandate_ref` | text | NOT NULL |  |  | EXAMPLE |
| 10 | `consecutive_failures` | smallint | NOT NULL | `0` |  | 1 |
| 11 | `status` | text | NOT NULL | `'ACTIVE'::text` |  | EXAMPLE |
| 12 | `arn` | text | null |  | yes | (masked: personal data, DA-001 M22) |
| 13 | `mandate_id` | uuid | null |  |  | NULL |
| 14 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-11-30T10:00:00+00:00 |
| 15 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-11-30T10:00:00+00:00 |
| 16 | `row_version` | integer | NOT NULL | `1` |  | 1 |
| 17 | `load_run_id` | uuid | null |  |  | NULL |
| 18 | `source_system` | text | NOT NULL | `'AMC_OS_MANUAL'::text` |  | EXAMPLE |
| 19 | `source_record_ref` | text | null |  |  | NULL |
| 20 | `source_as_of` | timestamp with time zone | null |  |  | NULL |
| 21 | `licence_tag` | text | null |  |  | NULL |
| 22 | `data_classification` | text | NOT NULL | `'RESTRICTED_PII'::text` |  | EXAMPLE |
| 23 | `approval_request_id` | uuid | null |  |  | NULL |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, sip_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, load_run_id) REFERENCES investor.load_run(tenant_id, load_run_id)`; `FOREIGN KEY (tenant_id, mandate_id) REFERENCES investor.mandate(tenant_id, mandate_id)`; `FOREIGN KEY (tenant_id, folio_id) REFERENCES investor.folio(tenant_id, folio_id)`; `FOREIGN KEY (tenant_id, plan_id) REFERENCES product.plan(tenant_id, plan_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 7 (see the DDL)
- **Triggers (rules enforced in the database):** `investor.tg_mirror_loader`, `investor.tg_mirror_update`, `platform.tg_bump_version`, `platform.tg_load_run_open`, `platform.tg_state_history`, `platform.tg_state_machine`

### `investor.sip_registration_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `investor.sip_registration` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-004 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | RESTRICTED_PII *(investor record linked to a person (rule C3))* |
| Retention class | INVESTOR_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | ACCESS *(RESTRICTED_PII (rule U1))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `sip_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |
| 4 | `from_state` | text | NOT NULL |  |  | EXAMPLE |
| 5 | `to_state` | text | NOT NULL |  |  | EXAMPLE |
| 6 | `cause` | text | NOT NULL |  |  | EXAMPLE |
| 7 | `changed_by` | uuid | null |  |  | NULL |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, sip_id, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, sip_id) REFERENCES investor.sip_registration(tenant_id, sip_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `investor.sip_registration_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of investor.sip_registration.status (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-004 |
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
| 2 | `to_state` | text | NOT NULL |  |  | ACTIVE |
| 3 | `cause` | text | NOT NULL |  |  | CREATE |

- **Primary key:** `PRIMARY KEY (from_state, to_state, cause)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** none

### `investor.stp_registration`

| Attribute | Value |
| --- | --- |
| Purpose | STP and SWP registrations *(source: DA-001 §4.19)* |
| First created in | DDL-004 |
| Time model | SM *(state-machine trigger (rule T7))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `start_date`, `end_date` |
| Data classification | RESTRICTED_PII *(fixed by a DDL check (rule C1))* |
| Retention class | INVESTOR_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | ACCESS *(RESTRICTED_PII (rule U1))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `stp_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `folio_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 4 | `source_plan_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 5 | `target_plan_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 6 | `amount` | numeric(24,4) | null |  |  | 1.0000 |
| 7 | `units` | numeric(24,6) | null |  |  | 1.000000 |
| 8 | `frequency` | text | NOT NULL |  |  | EXAMPLE |
| 9 | `start_date` | date | NOT NULL |  |  | 2026-11-30 |
| 10 | `end_date` | date | null |  |  | NULL |
| 11 | `status` | text | NOT NULL |  |  | EXAMPLE |
| 12 | `rta_registration_ref` | text | NOT NULL |  |  | EXAMPLE |
| 13 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-11-30T10:00:00+00:00 |
| 14 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-11-30T10:00:00+00:00 |
| 15 | `row_version` | integer | NOT NULL | `1` |  | 1 |
| 16 | `load_run_id` | uuid | null |  |  | NULL |
| 17 | `source_system` | text | NOT NULL | `'AMC_OS_MANUAL'::text` |  | EXAMPLE |
| 18 | `source_record_ref` | text | null |  |  | NULL |
| 19 | `source_as_of` | timestamp with time zone | null |  |  | NULL |
| 20 | `licence_tag` | text | null |  |  | NULL |
| 21 | `data_classification` | text | NOT NULL | `'RESTRICTED_PII'::text` |  | EXAMPLE |
| 22 | `approval_request_id` | uuid | null |  |  | NULL |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, stp_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, load_run_id) REFERENCES investor.load_run(tenant_id, load_run_id)`; `FOREIGN KEY (tenant_id, folio_id) REFERENCES investor.folio(tenant_id, folio_id)`; `FOREIGN KEY (tenant_id, source_plan_id) REFERENCES product.plan(tenant_id, plan_id)`; `FOREIGN KEY (tenant_id, target_plan_id) REFERENCES product.plan(tenant_id, plan_id)`
- **Unique and exclusion constraints:** `UNIQUE (tenant_id, rta_registration_ref)`
- **Other indexes:** none
- **Check constraints:** 10 (see the DDL)
- **Triggers (rules enforced in the database):** `investor.tg_mirror_loader`, `investor.tg_mirror_update`, `platform.tg_bump_version`, `platform.tg_load_run_open`, `platform.tg_state_history`, `platform.tg_state_machine`

### `investor.stp_registration_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `investor.stp_registration` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-004 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | RESTRICTED_PII *(investor record linked to a person (rule C3))* |
| Retention class | INVESTOR_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | ACCESS *(RESTRICTED_PII (rule U1))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `stp_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |
| 4 | `from_state` | text | NOT NULL |  |  | EXAMPLE |
| 5 | `to_state` | text | NOT NULL |  |  | EXAMPLE |
| 6 | `cause` | text | NOT NULL |  |  | EXAMPLE |
| 7 | `changed_by` | uuid | null |  |  | NULL |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, stp_id, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, stp_id) REFERENCES investor.stp_registration(tenant_id, stp_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `investor.stp_registration_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of investor.stp_registration.status (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-004 |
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
| 2 | `to_state` | text | NOT NULL |  |  | ACTIVE |
| 3 | `cause` | text | NOT NULL |  |  | CREATE |

- **Primary key:** `PRIMARY KEY (from_state, to_state, cause)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** none

### `investor.swp_registration`

| Attribute | Value |
| --- | --- |
| Purpose | STP and SWP registrations *(source: DA-001 §4.19)* |
| First created in | DDL-004 |
| Time model | SM *(state-machine trigger (rule T7))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `start_date`, `end_date` |
| Data classification | RESTRICTED_PII *(fixed by a DDL check (rule C1))* |
| Retention class | INVESTOR_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | ACCESS *(RESTRICTED_PII (rule U1))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `swp_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `folio_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 4 | `plan_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 5 | `bank_account_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 6 | `amount` | numeric(24,4) | null |  |  | 1.0000 |
| 7 | `units` | numeric(24,6) | null |  |  | 1.000000 |
| 8 | `frequency` | text | NOT NULL |  |  | EXAMPLE |
| 9 | `start_date` | date | NOT NULL |  |  | 2026-11-30 |
| 10 | `end_date` | date | null |  |  | NULL |
| 11 | `status` | text | NOT NULL |  |  | EXAMPLE |
| 12 | `rta_registration_ref` | text | NOT NULL |  |  | EXAMPLE |
| 13 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-11-30T10:00:00+00:00 |
| 14 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-11-30T10:00:00+00:00 |
| 15 | `row_version` | integer | NOT NULL | `1` |  | 1 |
| 16 | `load_run_id` | uuid | null |  |  | NULL |
| 17 | `source_system` | text | NOT NULL | `'AMC_OS_MANUAL'::text` |  | EXAMPLE |
| 18 | `source_record_ref` | text | null |  |  | NULL |
| 19 | `source_as_of` | timestamp with time zone | null |  |  | NULL |
| 20 | `licence_tag` | text | null |  |  | NULL |
| 21 | `data_classification` | text | NOT NULL | `'RESTRICTED_PII'::text` |  | EXAMPLE |
| 22 | `approval_request_id` | uuid | null |  |  | NULL |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, swp_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, load_run_id) REFERENCES investor.load_run(tenant_id, load_run_id)`; `FOREIGN KEY (tenant_id, bank_account_id, folio_id) REFERENCES investor.bank_account(tenant_id, bank_account_id, folio_id)`; `FOREIGN KEY (tenant_id, plan_id) REFERENCES product.plan(tenant_id, plan_id)`
- **Unique and exclusion constraints:** `UNIQUE (tenant_id, rta_registration_ref)`
- **Other indexes:** none
- **Check constraints:** 9 (see the DDL)
- **Triggers (rules enforced in the database):** `investor.tg_mirror_loader`, `investor.tg_mirror_update`, `platform.tg_bump_version`, `platform.tg_load_run_open`, `platform.tg_state_history`, `platform.tg_state_machine`

### `investor.swp_registration_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `investor.swp_registration` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-004 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | RESTRICTED_PII *(investor record linked to a person (rule C3))* |
| Retention class | INVESTOR_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | ACCESS *(RESTRICTED_PII (rule U1))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `swp_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |
| 4 | `from_state` | text | NOT NULL |  |  | EXAMPLE |
| 5 | `to_state` | text | NOT NULL |  |  | EXAMPLE |
| 6 | `cause` | text | NOT NULL |  |  | EXAMPLE |
| 7 | `changed_by` | uuid | null |  |  | NULL |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, swp_id, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, swp_id) REFERENCES investor.swp_registration(tenant_id, swp_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `investor.swp_registration_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of investor.swp_registration.status (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-004 |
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
| 2 | `to_state` | text | NOT NULL |  |  | ACTIVE |
| 3 | `cause` | text | NOT NULL |  |  | CREATE |

- **Primary key:** `PRIMARY KEY (from_state, to_state, cause)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** none

### `investor.txn_check_result`

| Attribute | Value |
| --- | --- |
| Purpose | Result of each unit, amount and IDCW check. Operations runs the checks with FE-07 on the rule sets it stores (T12) and publishes the outcome; Investor records the result it receives and flags the record (D-53) *(source: DA-001 §4.19)* |
| First created in | DDL-004 |
| Time model | IO *(insert-only trigger (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `txn_date` |
| Data classification | RESTRICTED_PII *(investor record linked to a person (rule C3))* |
| Retention class | INVESTOR_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | ACCESS *(RESTRICTED_PII (rule U1))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `txn_date` | date | NOT NULL |  |  | 2026-12-01 |
| 3 | `txn_id` | uuid | NOT NULL |  |  | d4000000-0000-0000-0000-000000005002 |
| 4 | `check_code` | text | NOT NULL |  |  | UNITS |
| 5 | `outcome` | text | NOT NULL |  |  | MATCHED |
| 6 | `expected_value` | numeric(26,6) | null |  |  | 99.745600 |
| 7 | `actual_value` | numeric(26,6) | null |  |  | 99.745600 |
| 8 | `engine_version` | text | NOT NULL |  |  | FE-07@0.1.0 |
| 9 | `rule_set_ref` | text | NOT NULL |  |  | RS-1 |
| 10 | `operations_ref` | uuid | null |  |  | NULL |
| 11 | `recorded_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000009 |
| 12 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.748833+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, txn_date, txn_id, check_code)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, txn_date, txn_id) REFERENCES investor.investor_txn(tenant_id, txn_date, txn_id)`; `FOREIGN KEY (tenant_id, txn_date, txn_id) REFERENCES investor.investor_txn_2026_11(tenant_id, txn_date, txn_id)`; `FOREIGN KEY (tenant_id, txn_date, txn_id) REFERENCES investor.investor_txn_2026_12(tenant_id, txn_date, txn_id)`; `FOREIGN KEY (tenant_id, txn_date, txn_id) REFERENCES investor.investor_txn_default(tenant_id, txn_date, txn_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 3 (see the DDL)
- **Triggers (rules enforced in the database):** `investor.tg_txn_check_status`, `platform.tg_immutable`, `platform.tg_set_actor`

### `investor.txn_current`

| Attribute | Value |
| --- | --- |
| Purpose | Pointer from each RTA transaction to its latest version, changed only by inserting a newer version *(source: DA-001 §4.19)* |
| First created in | DDL-004 |
| Time model | IO *(insert-only trigger (rule T8); DA-001 §4.19 says MU (by the load only) — see DBE-001 §7)* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `txn_date` |
| Data classification | RESTRICTED_PII *(investor record linked to a person (rule C3))* |
| Retention class | INVESTOR_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | ACCESS *(RESTRICTED_PII (rule U1))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `rta_code` | text | NOT NULL |  |  | CAMS |
| 3 | `rta_txn_ref` | text | NOT NULL |  |  | T-1 |
| 4 | `txn_date` | date | NOT NULL |  |  | 2026-12-01 |
| 5 | `txn_id` | uuid | NOT NULL |  |  | d4000000-0000-0000-0000-000000005002 |
| 6 | `content_hash` | bytea | NOT NULL |  |  | (bytea, 32 bytes) |
| 7 | `updated_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.746772+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, rta_code, rta_txn_ref)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, txn_date, txn_id) REFERENCES investor.investor_txn(tenant_id, txn_date, txn_id)`; `FOREIGN KEY (tenant_id, txn_date, txn_id) REFERENCES investor.investor_txn_2026_11(tenant_id, txn_date, txn_id)`; `FOREIGN KEY (tenant_id, txn_date, txn_id) REFERENCES investor.investor_txn_2026_12(tenant_id, txn_date, txn_id)`; `FOREIGN KEY (tenant_id, txn_date, txn_id) REFERENCES investor.investor_txn_default(tenant_id, txn_date, txn_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`, `platform.tg_written_by_trigger_only`

### `investor.txn_dedup_key`

| Attribute | Value |
| --- | --- |
| Purpose | One row per RTA record version: `(rta_code, rta_txn_ref, feed_kind, rta_record_ref)` plus the record's content hash, so an exact replay is refused across monthly partitions while a newer version is accepted (DM-9) *(source: DA-001 §4.19)* |
| First created in | DDL-004 |
| Time model | IO *(insert-only trigger (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `txn_date` |
| Data classification | RESTRICTED_PII *(investor record linked to a person (rule C3))* |
| Retention class | INVESTOR_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | ACCESS *(RESTRICTED_PII (rule U1))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `rta_code` | text | NOT NULL |  |  | CAMS |
| 3 | `rta_txn_ref` | text | NOT NULL |  |  | T-1 |
| 4 | `feed_kind` | text | NOT NULL |  |  | PROVISIONAL |
| 5 | `rta_record_ref` | text | NOT NULL |  |  | 2026-12-01 |
| 6 | `content_hash` | bytea | NOT NULL |  |  | (bytea, 32 bytes) |
| 7 | `txn_date` | date | NOT NULL |  |  | 2026-12-01 |
| 8 | `txn_id` | uuid | NOT NULL |  |  | d4000000-0000-0000-0000-000000005001 |
| 9 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.742484+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, rta_code, rta_txn_ref, feed_kind, rta_record_ref, content_hash)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, txn_date, txn_id) REFERENCES investor.investor_txn(tenant_id, txn_date, txn_id)`; `FOREIGN KEY (tenant_id, txn_date, txn_id) REFERENCES investor.investor_txn_2026_11(tenant_id, txn_date, txn_id)`; `FOREIGN KEY (tenant_id, txn_date, txn_id) REFERENCES investor.investor_txn_2026_12(tenant_id, txn_date, txn_id)`; `FOREIGN KEY (tenant_id, txn_date, txn_id) REFERENCES investor.investor_txn_default(tenant_id, txn_date, txn_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`, `platform.tg_written_by_trigger_only`

### `investor.unit_balance`

| Attribute | Value |
| --- | --- |
| Purpose | Units per folio and plan (derived from lots; checked against the RTA) *(source: DA-001 §4.19)* |
| First created in | DDL-004 |
| Time model | DER *(view (rule T1))* |
| Tenant ownership | view over tenant tables (row-level security of the base tables applies) |
| Effective date | none (system timestamps only) |
| Data classification | RESTRICTED_PII *(investor record linked to a person (rule C3))* |
| Retention class | INVESTOR_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | ACCESS *(RESTRICTED_PII (rule U1))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | null |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `folio_id` | uuid | null |  |  | d4000000-0000-0000-0000-000000000301 |
| 3 | `plan_id` | uuid | null |  |  | 31000000-0000-0000-0000-000000000001 |
| 4 | `units` | numeric | null |  |  | 99.745600 |

### `investor.unit_lot`

| Attribute | Value |
| --- | --- |
| Purpose | Unit lots created by inflows and used by outflows, as mirrored *(source: DA-001 §4.19)* |
| First created in | DDL-004 |
| Time model | IO *(insert-only trigger (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `txn_date`, `lot_date` |
| Data classification | RESTRICTED_PII *(investor record linked to a person (rule C3))* |
| Retention class | INVESTOR_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | ACCESS *(RESTRICTED_PII (rule U1))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `lot_id` | uuid | NOT NULL | `gen_random_uuid()` |  | d4000000-0000-0000-0000-000000005801 |
| 3 | `folio_id` | uuid | NOT NULL |  |  | d4000000-0000-0000-0000-000000000301 |
| 4 | `plan_id` | uuid | NOT NULL |  |  | 31000000-0000-0000-0000-000000000001 |
| 5 | `txn_date` | date | NOT NULL |  |  | 2026-12-01 |
| 6 | `txn_id` | uuid | NOT NULL |  |  | d4000000-0000-0000-0000-000000005002 |
| 7 | `lot_date` | date | NOT NULL |  |  | 2026-12-01 |
| 8 | `units` | numeric(24,6) | NOT NULL |  |  | 99.745600 |
| 9 | `cost_amount` | numeric(24,4) | NOT NULL |  |  | 9999.5000 |
| 10 | `engine_version` | text | NOT NULL |  |  | FE-07@0.1.0 |
| 11 | `created_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.797401+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, lot_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, folio_id) REFERENCES investor.folio(tenant_id, folio_id)`; `FOREIGN KEY (tenant_id, plan_id) REFERENCES product.plan(tenant_id, plan_id)`; `FOREIGN KEY (tenant_id, txn_date, txn_id) REFERENCES investor.investor_txn(tenant_id, txn_date, txn_id)`; `FOREIGN KEY (tenant_id, txn_date, txn_id) REFERENCES investor.investor_txn_2026_11(tenant_id, txn_date, txn_id)`; `FOREIGN KEY (tenant_id, txn_date, txn_id) REFERENCES investor.investor_txn_2026_12(tenant_id, txn_date, txn_id)`; `FOREIGN KEY (tenant_id, txn_date, txn_id) REFERENCES investor.investor_txn_default(tenant_id, txn_date, txn_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 3 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`

### `investor.unit_lot_use`

| Attribute | Value |
| --- | --- |
| Purpose | Units of a purchase lot used by a later transaction of the same folio and plan, with the engine version that allocated them (insert-only) *(source: written for DBE-001 from the DDL)* |
| First created in | DDL-004 |
| Time model | IO *(insert-only trigger (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `txn_date` |
| Data classification | RESTRICTED_PII *(investor record linked to a person (rule C3))* |
| Retention class | INVESTOR_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | ACCESS *(RESTRICTED_PII (rule U1))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `use_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `lot_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 4 | `txn_date` | date | NOT NULL |  |  | 2026-11-30 |
| 5 | `txn_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 6 | `units_used` | numeric(24,6) | NOT NULL |  |  | 1.000000 |
| 7 | `engine_version` | text | NOT NULL |  |  | EXAMPLE |
| 8 | `created_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, use_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, lot_id) REFERENCES investor.unit_lot(tenant_id, lot_id)`; `FOREIGN KEY (tenant_id, txn_date, txn_id) REFERENCES investor.investor_txn(tenant_id, txn_date, txn_id)`; `FOREIGN KEY (tenant_id, txn_date, txn_id) REFERENCES investor.investor_txn_2026_11(tenant_id, txn_date, txn_id)`; `FOREIGN KEY (tenant_id, txn_date, txn_id) REFERENCES investor.investor_txn_2026_12(tenant_id, txn_date, txn_id)`; `FOREIGN KEY (tenant_id, txn_date, txn_id) REFERENCES investor.investor_txn_default(tenant_id, txn_date, txn_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 2 (see the DDL)
- **Triggers (rules enforced in the database):** `investor.tg_unit_lot_use`, `investor.tg_unit_lot_use_owner`, `platform.tg_immutable`
