---
id: DBE-001-A5
title: Data dictionary annex A5 — Distribution, finance, analytics, AI (D14–D17)
status: Draft
version: 0.1
owner: Data Architect
approver: Project owner (interim ARB)
work_package: WP4
last_updated: 2026-12-13
---

# DBE-001-A5 — Data dictionary: Distribution, finance, analytics, AI (D14–D17)

Annex of [DBE-001](DBE-001_data_dictionary.md). **Generated** from the PostgreSQL catalogue of the reference database (every `database/ddl/*.sql` applied, every `database/tests/*.sql` run) by [`tools/dbe001_generate.py`](tools/dbe001_generate.py); do not edit by hand — change the DDL or the rules in DBE-001 §4 and generate again. Rules (C…, R…, U…, T…) are DBE-001 §4. Retention periods are **[VAL — REG-001, Step 25]**. Everything here is **[DES]** unless labelled otherwise.

Schemas: [`distribution`](#distribution), [`finance`](#finance), [`analytics`](#analytics), [`ai`](#ai).

## distribution

### `distribution.agreement`

| Attribute | Value |
| --- | --- |
| Purpose | Agreement versions with each distributor *(source: DA-001 §4.20)* |
| First created in | DDL-005 |
| Time model | VR *(frozen-version trigger; its status is a state machine (rule T6))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `valid_period` (business validity) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | DISTRIBUTION_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `distributor_id` | uuid | NOT NULL |  |  | d5000000-0000-0000-0000-000000000d01 |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `document_id` | uuid | NOT NULL |  |  | d5000000-0000-0000-0000-0000000000c1 |
| 5 | `valid_period` | daterange | NOT NULL |  |  | [2026-12-01,2029-12-01) |
| 6 | `terms_summary` | text | NOT NULL |  |  | Standard empanelment terms |
| 7 | `status` | text | NOT NULL | `'DRAFT'::text` |  | APPROVED |
| 8 | `maker_user_id` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000005 |
| 9 | `approved_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000006 |
| 10 | `approved_at` | timestamp with time zone | null |  |  | 2026-12-12T20:25:05.973676+05:30 |
| 11 | `approval_request_id` | uuid | null |  |  | d5000000-0000-0000-0000-0000000000b3 |
| 12 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.958293+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, distributor_id, version_no)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, distributor_id) REFERENCES distribution.distributor(tenant_id, distributor_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING gist (tenant_id WITH =, distributor_id WITH =, valid_period WITH &&) WHERE ((status = 'APPROVED'::text)) DEFERRABLE INITIALLY DEFERRED`
- **Other indexes:** none
- **Check constraints:** 3 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_set_actor`, `platform.tg_set_checker`, `platform.tg_set_once`, `platform.tg_state_history`, `platform.tg_state_machine`, `platform.tg_vr_frozen`

### `distribution.agreement_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `distribution.agreement` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-005 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | DISTRIBUTION_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `distributor_id` | uuid | NOT NULL |  |  | d5000000-0000-0000-0000-000000000d01 |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.970901+05:30 |
| 5 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 6 | `to_state` | text | NOT NULL |  |  | DRAFT |
| 7 | `cause` | text | NOT NULL |  |  | CREATE |
| 8 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000005 |

- **Primary key:** `PRIMARY KEY (tenant_id, distributor_id, version_no, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, distributor_id, version_no) REFERENCES distribution.agreement(tenant_id, distributor_id, version_no)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `distribution.agreement_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of distribution.agreement.status (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-005 |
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

### `distribution.brokerage_comparison`

| Attribute | Value |
| --- | --- |
| Purpose | Brokerage lines from the RTA and comparison results *(source: DA-001 §4.20)* |
| First created in | DDL-005 |
| Time model | IO *(insert-only trigger (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | DISTRIBUTION_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `comparison_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 4866f7d5-1ed4-44ff-aab4-c141fc08b2e8 |
| 3 | `run_id` | uuid | NOT NULL |  |  | d5000000-0000-0000-0000-000000002003 |
| 4 | `distributor_id` | uuid | NOT NULL |  |  | d5000000-0000-0000-0000-000000000d01 |
| 5 | `plan_id` | uuid | NOT NULL |  |  | 31000000-0000-0000-0000-000000000001 |
| 6 | `our_amount` | numeric(24,4) | NOT NULL |  |  | 1000.0000 |
| 7 | `rta_amount` | numeric(24,4) | NOT NULL |  |  | 990.0000 |
| 8 | `difference` | numeric(24,4) | NOT NULL |  |  | 10.0000 |
| 9 | `tolerance_amount` | numeric(24,4) | NOT NULL |  |  | 5.0000 |
| 10 | `exceeds_tolerance` | boolean | NOT NULL |  |  | true |
| 11 | `break_id` | uuid | null |  |  | d5000000-0000-0000-0000-0000000000c5 |
| 12 | `compared_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:06.027948+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, comparison_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, distributor_id) REFERENCES distribution.distributor(tenant_id, distributor_id)`; `FOREIGN KEY (tenant_id, plan_id) REFERENCES product.plan(tenant_id, plan_id)`; `FOREIGN KEY (tenant_id, run_id) REFERENCES distribution.commission_run(tenant_id, run_id)`
- **Unique and exclusion constraints:** `UNIQUE (tenant_id, run_id, distributor_id, plan_id)`
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`, `platform.tg_parent_state_guard`

### `distribution.carry_forward_balance`

| Attribute | Value |
| --- | --- |
| Purpose | Amounts carried to the next month *(source: DA-001 §4.20)* |
| First created in | DDL-005 |
| Time model | IO *(insert-only trigger (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `period_month` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | DISTRIBUTION_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `run_id` | uuid | NOT NULL |  |  | d5000000-0000-0000-0000-000000002004 |
| 3 | `distributor_id` | uuid | NOT NULL |  |  | d5000000-0000-0000-0000-000000000d01 |
| 4 | `period_month` | date | NOT NULL |  |  | 2026-12-01 |
| 5 | `amount` | numeric(24,4) | NOT NULL |  |  | -1200.0000 |
| 6 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:06.06265+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, run_id, distributor_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, distributor_id) REFERENCES distribution.distributor(tenant_id, distributor_id)`; `FOREIGN KEY (tenant_id, run_id) REFERENCES distribution.commission_run(tenant_id, run_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 2 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`, `platform.tg_parent_state_guard`

### `distribution.certification`

| Attribute | Value |
| --- | --- |
| Purpose | KYD and certification records with source file *(source: DA-001 §4.20)* |
| First created in | DDL-005 |
| Time model | BT *(bi-temporal triggers (rule T5))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `valid_period` (business validity); `recorded_at` / `superseded_at` (system time) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | DISTRIBUTION_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `distributor_id` | uuid | NOT NULL |  |  | d5000000-0000-0000-0000-000000000d01 |
| 3 | `cert_kind` | text | NOT NULL |  |  | ARN |
| 4 | `valid_period` | daterange | NOT NULL |  |  | [2026-01-01,2027-12-31) |
| 5 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.963788+05:30 |
| 6 | `superseded_at` | timestamp with time zone | null |  |  | 2026-12-12T20:25:05.976379+05:30 |
| 7 | `cert_number` | text | NOT NULL |  |  | ARN-50001 |
| 8 | `load_run_id` | uuid | null |  |  | NULL |
| 9 | `source_system` | text | NOT NULL | `'AMC_OS_MANUAL'::text` |  | AMC_OS_MANUAL |
| 10 | `source_record_ref` | text | null |  |  | NULL |
| 11 | `source_as_of` | timestamp with time zone | null |  |  | NULL |
| 12 | `licence_tag` | text | null |  |  | NULL |
| 13 | `data_classification` | text | NOT NULL | `'INTERNAL'::text` |  | INTERNAL |
| 14 | `approval_request_id` | uuid | null |  |  | d5000000-0000-0000-0000-0000000000b2 |

- **Primary key:** `PRIMARY KEY (tenant_id, distributor_id, cert_kind, valid_period, recorded_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, distributor_id) REFERENCES distribution.distributor(tenant_id, distributor_id)`; `FOREIGN KEY (tenant_id, load_run_id) REFERENCES distribution.load_run(tenant_id, load_run_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING gist (tenant_id WITH =, distributor_id WITH =, cert_kind WITH =, valid_period WITH &&) WHERE ((superseded_at IS NULL)) DEFERRABLE INITIALLY DEFERRED`
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** `distribution.tg_certification_arn`, `platform.tg_bt_guard`, `platform.tg_bt_stamp`, `platform.tg_bt_supersede`, `platform.tg_load_run_open`

### `distribution.certification_closure`

| Attribute | Value |
| --- | --- |
| Purpose | Ends (END) or retracts (RETRACT) versions of distribution.certification, with who, when, why and under which request (DA-001 §11, BT-3, BT-4, D-76). Insert-only. *(source: table comment in the DDL)* |
| First created in | DDL-005 |
| Time model | IO *(BT closure rows, D-76 (rule T4))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `end_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | DISTRIBUTION_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `distributor_id` | uuid | NOT NULL |  |  | d5000000-0000-0000-0000-000000000d01 |
| 3 | `cert_kind` | text | NOT NULL |  |  | ARN |
| 4 | `closure_id` | uuid | NOT NULL | `gen_random_uuid()` |  | bf8e3cab-ef58-4af7-8b22-ef77a615a3b8 |
| 5 | `closure_kind` | text | NOT NULL |  |  | END |
| 6 | `end_date` | date | null |  |  | 2026-12-10 |
| 7 | `target_valid_period` | daterange | null |  |  | NULL |
| 8 | `target_recorded_at` | timestamp with time zone | null |  |  | NULL |
| 9 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.976379+05:30 |
| 10 | `closing_xact` | xid8 | NOT NULL | `pg_current_xact_id()` |  | 1339 |
| 11 | `closed_by` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000006 |
| 12 | `request_id` | uuid | NOT NULL |  |  | d5000000-0000-0000-0000-0000000000b4 |
| 13 | `reason` | text | NOT NULL |  |  | ARN cancelled by AMFI |

- **Primary key:** `PRIMARY KEY (tenant_id, closure_id)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** `btree (tenant_id, distributor_id, cert_kind, recorded_at)`
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_close`, `platform.tg_bt_closure_stamp`, `platform.tg_immutable`

### `distribution.channel`

| Attribute | Value |
| --- | --- |
| Purpose | Channels and assignments *(source: DA-001 §4.20)* |
| First created in | DDL-005 |
| Time model | BT *(anchor of a bi-temporal entity; versions in `distribution.channel_version` (DA-001 §3.1))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | DISTRIBUTION_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `channel_code` | text | NOT NULL |  |  | IFA |
| 3 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.937891+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, channel_code)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 1 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`

### `distribution.channel_assignment`

| Attribute | Value |
| --- | --- |
| Purpose | Channels and assignments *(source: DA-001 §4.20)* |
| First created in | DDL-005 |
| Time model | BT *(bi-temporal triggers (rule T5))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `valid_period` (business validity); `recorded_at` / `superseded_at` (system time) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | DISTRIBUTION_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `distributor_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `valid_period` | daterange | NOT NULL |  |  | [2026-04-01,) |
| 4 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |
| 5 | `superseded_at` | timestamp with time zone | null |  |  | NULL |
| 6 | `channel_code` | text | NOT NULL |  |  | EXAMPLE |
| 7 | `approval_request_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, distributor_id, valid_period, recorded_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, channel_code) REFERENCES distribution.channel(tenant_id, channel_code)`; `FOREIGN KEY (tenant_id, distributor_id) REFERENCES distribution.distributor(tenant_id, distributor_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING gist (tenant_id WITH =, distributor_id WITH =, valid_period WITH &&) WHERE ((superseded_at IS NULL)) DEFERRABLE INITIALLY DEFERRED`
- **Other indexes:** none
- **Check constraints:** 1 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_guard`, `platform.tg_bt_stamp`, `platform.tg_bt_supersede`

### `distribution.channel_assignment_closure`

| Attribute | Value |
| --- | --- |
| Purpose | Ends (END) or retracts (RETRACT) versions of distribution.channel_assignment, with who, when, why and under which request (DA-001 §11, BT-3, BT-4, D-76). Insert-only. *(source: table comment in the DDL)* |
| First created in | DDL-005 |
| Time model | IO *(BT closure rows, D-76 (rule T4))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `end_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | DISTRIBUTION_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `distributor_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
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
- **Other indexes:** `btree (tenant_id, distributor_id, recorded_at)`
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_close`, `platform.tg_bt_closure_stamp`, `platform.tg_immutable`

### `distribution.channel_version`

| Attribute | Value |
| --- | --- |
| Purpose | Versions of `distribution.channel` (anchor and versions, DA-001 §3.1) *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-005 |
| Time model | BT *(bi-temporal triggers (rule T5))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `valid_period` (business validity); `recorded_at` / `superseded_at` (system time) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | DISTRIBUTION_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `channel_code` | text | NOT NULL |  |  | IFA |
| 3 | `valid_period` | daterange | NOT NULL |  |  | [2026-01-01,) |
| 4 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.944717+05:30 |
| 5 | `superseded_at` | timestamp with time zone | null |  |  | NULL |
| 6 | `name` | text | NOT NULL |  |  | Independent advisers |
| 7 | `owner_user_id` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000006 |
| 8 | `approval_request_id` | uuid | NOT NULL |  |  | d5000000-0000-0000-0000-0000000000a1 |

- **Primary key:** `PRIMARY KEY (tenant_id, channel_code, valid_period, recorded_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, channel_code) REFERENCES distribution.channel(tenant_id, channel_code)`
- **Unique and exclusion constraints:** `EXCLUDE USING gist (tenant_id WITH =, channel_code WITH =, valid_period WITH &&) WHERE ((superseded_at IS NULL)) DEFERRABLE INITIALLY DEFERRED`
- **Other indexes:** none
- **Check constraints:** 1 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_guard`, `platform.tg_bt_stamp`, `platform.tg_bt_supersede`

### `distribution.channel_version_closure`

| Attribute | Value |
| --- | --- |
| Purpose | Ends (END) or retracts (RETRACT) versions of distribution.channel_version, with who, when, why and under which request (DA-001 §11, BT-3, BT-4, D-76). Insert-only. *(source: table comment in the DDL)* |
| First created in | DDL-005 |
| Time model | IO *(BT closure rows, D-76 (rule T4))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `end_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | DISTRIBUTION_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `channel_code` | text | NOT NULL |  |  | EXAMPLE |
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
- **Other indexes:** `btree (tenant_id, channel_code, recorded_at)`
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_close`, `platform.tg_bt_closure_stamp`, `platform.tg_immutable`

### `distribution.commission_line`

| Attribute | Value |
| --- | --- |
| Purpose | Lines with own line ID, line type and `adjusts_line_id` (claw-back, incentive, adjustment) *(source: DA-001 §4.20)* |
| First created in | DDL-000 |
| Time model | IO *(insert-only trigger (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | DISTRIBUTION_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `run_id` | uuid | NOT NULL |  |  | a1000000-0000-0000-0000-000000000001 |
| 3 | `distributor_id` | uuid | NOT NULL |  |  | a0000000-0000-0000-0000-000000000001 |
| 4 | `plan_id` | uuid | NOT NULL |  |  | 31000000-0000-0000-0000-000000000001 |
| 5 | `aum_days` | numeric(30,4) | null |  |  | 30000000.0000 |
| 6 | `day_basis` | smallint | NOT NULL | `365` |  | 365 |
| 7 | `trail_pct_pa` | numeric(9,6) | null |  |  | 0.800000 |
| 8 | `gross_commission` | numeric(24,4) | NOT NULL |  |  | 657.5342 |
| 9 | `gst` | numeric(24,4) | NOT NULL | `0` |  | 0.0000 |
| 10 | `tds` | numeric(24,4) | NOT NULL | `0` |  | 0.0000 |
| 11 | `clawback` | numeric(24,4) | NOT NULL | `0` |  | 0.0000 |
| 12 | `net_payable` | numeric(24,4) | NOT NULL |  |  | 657.5342 |
| 13 | `line_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 08a8f34b-f92a-4791-807a-d1b7bea6e8d9 |
| 14 | `line_type` | text | NOT NULL |  |  | TRAIL |
| 15 | `adjusts_line_id` | uuid | null |  |  | NULL |
| 16 | `structure_code` | text | null |  |  | STD |
| 17 | `distributor_category` | text | null |  |  | * |
| 18 | `rate_valid_period` | daterange | null |  |  | [2026-01-01,) |
| 19 | `rate_recorded_at` | timestamp with time zone | null |  |  | 2026-12-12T20:25:04.297848+05:30 |
| 20 | `incentive_rule_id` | uuid | null |  |  | NULL |
| 21 | `incentive_rule_version_no` | integer | null |  |  | NULL |
| 22 | `eligible_txn_ref` | uuid | null |  |  | NULL |
| 23 | `reason` | text | null |  |  | NULL |
| 24 | `created_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:04.302172+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, line_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, adjusts_line_id) REFERENCES distribution.commission_line(tenant_id, line_id)`; `FOREIGN KEY (tenant_id, plan_id) REFERENCES product.plan(tenant_id, plan_id)`; `FOREIGN KEY (tenant_id, structure_code, plan_id, distributor_category, rate_valid_period, rate_recorded_at) REFERENCES distribution.commission_rate(tenant_id, structure_code, plan_id, distributor_category, valid_period, recorded_at)`; `FOREIGN KEY (tenant_id, incentive_rule_id, incentive_rule_version_no) REFERENCES distribution.incentive_rule(tenant_id, rule_id, version_no)`; `FOREIGN KEY (tenant_id, distributor_id) REFERENCES distribution.distributor(tenant_id, distributor_id)`; `FOREIGN KEY (tenant_id, run_id) REFERENCES distribution.commission_run(tenant_id, run_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** `btree (tenant_id, run_id, eligible_txn_ref) WHERE (line_type = 'INCENTIVE'::text)`; `btree (tenant_id, run_id, distributor_id, plan_id) WHERE (line_type = 'TRAIL'::text)`
- **Check constraints:** 9 (see the DDL)
- **Triggers (rules enforced in the database):** `distribution.tg_commission_line_rules`, `platform.tg_immutable`, `platform.tg_parent_state_guard`

### `distribution.commission_rate`

| Attribute | Value |
| --- | --- |
| Purpose | Commission rates per structure, plan and category *(source: DA-001 §4.20)* |
| First created in | DDL-000 |
| Time model | BT *(bi-temporal triggers (rule T5))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `valid_period` (business validity); `recorded_at` / `superseded_at` (system time) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | DISTRIBUTION_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `structure_code` | text | NOT NULL |  |  | STD |
| 3 | `plan_id` | uuid | NOT NULL |  |  | 31000000-0000-0000-0000-000000000001 |
| 4 | `distributor_category` | text | NOT NULL | `'*'::text` |  | * |
| 5 | `trail_pct_pa` | numeric(9,6) | NOT NULL |  |  | 0.800000 |
| 6 | `valid_period` | daterange | NOT NULL |  |  | [2026-01-01,) |
| 7 | `approval_request_id` | uuid | NOT NULL |  |  | a2000000-0000-0000-0000-000000000001 |
| 8 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:04.297848+05:30 |
| 9 | `superseded_at` | timestamp with time zone | null |  |  | NULL |
| 10 | `backdate_reason` | text | null |  |  | test fixture for a past month |

- **Primary key:** `PRIMARY KEY (tenant_id, structure_code, plan_id, distributor_category, valid_period, recorded_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, plan_id) REFERENCES product.plan(tenant_id, plan_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING gist (tenant_id WITH =, structure_code WITH =, plan_id WITH =, distributor_category WITH =, valid_period WITH &&) WHERE ((superseded_at IS NULL)) DEFERRABLE INITIALLY DEFERRED`
- **Other indexes:** none
- **Check constraints:** 3 (see the DDL)
- **Triggers (rules enforced in the database):** `distribution.tg_commission_rate_backdate`, `platform.tg_bt_guard`, `platform.tg_bt_stamp`, `platform.tg_bt_supersede`

### `distribution.commission_rate_closure`

| Attribute | Value |
| --- | --- |
| Purpose | Ends (END) or retracts (RETRACT) versions of distribution.commission_rate, with who, when, why and under which request (DA-001 §11, BT-3, BT-4, D-76). Insert-only. *(source: table comment in the DDL)* |
| First created in | DDL-005 |
| Time model | IO *(BT closure rows, D-76 (rule T4))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `end_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | DISTRIBUTION_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `structure_code` | text | NOT NULL |  |  | EXAMPLE |
| 3 | `plan_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 4 | `distributor_category` | text | NOT NULL |  |  | EXAMPLE |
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
- **Other indexes:** `btree (tenant_id, structure_code, plan_id, distributor_category, recorded_at)`
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_close`, `platform.tg_bt_closure_stamp`, `platform.tg_immutable`

### `distribution.commission_run`

| Attribute | Value |
| --- | --- |
| Purpose | Monthly run with `supersedes_run_id` *(source: DA-001 §4.20)* |
| First created in | DDL-000 |
| Time model | SM *(state-machine trigger (rule T7))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `period_month` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | DISTRIBUTION_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `run_id` | uuid | NOT NULL | `gen_random_uuid()` |  | a1000000-0000-0000-0000-000000000001 |
| 3 | `period_month` | date | NOT NULL |  |  | 2026-11-01 |
| 4 | `status` | text | NOT NULL | `'DRAFT'::text` |  | DRAFT |
| 5 | `prepared_by` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000001 |
| 6 | `approved_by` | uuid | null |  |  | NULL |
| 7 | `supersedes_run_id` | uuid | null |  |  | NULL |
| 8 | `engine_version` | text | null |  |  | NULL |
| 9 | `input_manifest` | jsonb | null |  |  | NULL |
| 10 | `approved_at` | timestamp with time zone | null |  |  | NULL |
| 11 | `approval_request_id` | uuid | null |  |  | NULL |
| 12 | `paid_reference` | text | null |  |  | NULL |
| 13 | `paid_at` | timestamp with time zone | null |  |  | NULL |
| 14 | `status_reason` | text | null |  |  | NULL |
| 15 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:04.294696+05:30 |
| 16 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:04.294696+05:30 |
| 17 | `row_version` | integer | NOT NULL | `1` |  | 1 |

- **Primary key:** `PRIMARY KEY (tenant_id, run_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, supersedes_run_id) REFERENCES distribution.commission_run(tenant_id, run_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING btree (tenant_id WITH =, period_month WITH =) WHERE ((status = ANY (ARRAY['APPROVED'::text, 'PAID'::text]))) DEFERRABLE INITIALLY DEFERRED`
- **Other indexes:** none
- **Check constraints:** 9 (see the DDL)
- **Triggers (rules enforced in the database):** `distribution.tg_commission_run_rules`, `distribution.tg_commission_run_supersede`, `platform.tg_bump_version`, `platform.tg_human_moves`, `platform.tg_set_actor`, `platform.tg_set_checker`, `platform.tg_set_once`, `platform.tg_state_history`, `platform.tg_state_machine`

### `distribution.commission_run_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `distribution.commission_run` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-005 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | DISTRIBUTION_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `run_id` | uuid | NOT NULL |  |  | a1000000-0000-0000-0000-000000000001 |
| 3 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:04.301383+05:30 |
| 4 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 5 | `to_state` | text | NOT NULL |  |  | DRAFT |
| 6 | `cause` | text | NOT NULL |  |  | CREATE |
| 7 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000001 |

- **Primary key:** `PRIMARY KEY (tenant_id, run_id, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, run_id) REFERENCES distribution.commission_run(tenant_id, run_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `distribution.commission_run_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of distribution.commission_run.status (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-005 |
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

### `distribution.dispute`

| Attribute | Value |
| --- | --- |
| Purpose | Disputes raised by distributors *(source: DA-001 §4.20)* |
| First created in | DDL-005 |
| Time model | SM *(state-machine trigger (rule T7))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | DISTRIBUTION_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `dispute_id` | uuid | NOT NULL | `gen_random_uuid()` |  | d5000000-0000-0000-0000-000000002501 |
| 3 | `distributor_id` | uuid | NOT NULL |  |  | d5000000-0000-0000-0000-000000000d01 |
| 4 | `run_id` | uuid | NOT NULL |  |  | d5000000-0000-0000-0000-000000002003 |
| 5 | `line_id` | uuid | null |  |  | d5000000-0000-0000-0000-000000002301 |
| 6 | `description` | text | NOT NULL |  |  | AUM-days look low |
| 7 | `state` | text | NOT NULL | `'OPEN'::text` |  | RESOLVED |
| 8 | `raised_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000005 |
| 9 | `raised_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:06.064116+05:30 |
| 10 | `resolution` | text | null |  |  | AUM confirmed by RTA |
| 11 | `resolution_run_id` | uuid | null |  |  | NULL |
| 12 | `resolved_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000005 |
| 13 | `resolved_at` | timestamp with time zone | null |  |  | 2026-12-12T20:25:06.068368+05:30 |
| 14 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:06.045551+05:30 |
| 15 | `row_version` | integer | NOT NULL | `1` |  | 3 |

- **Primary key:** `PRIMARY KEY (tenant_id, dispute_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, distributor_id) REFERENCES distribution.distributor(tenant_id, distributor_id)`; `FOREIGN KEY (tenant_id, line_id) REFERENCES distribution.commission_line(tenant_id, line_id)`; `FOREIGN KEY (tenant_id, resolution_run_id) REFERENCES distribution.commission_run(tenant_id, run_id)`; `FOREIGN KEY (tenant_id, run_id) REFERENCES distribution.commission_run(tenant_id, run_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 2 (see the DDL)
- **Triggers (rules enforced in the database):** `distribution.tg_dispute_line`, `platform.tg_bump_version`, `platform.tg_fixed_except`, `platform.tg_set_actor`, `platform.tg_set_checker`, `platform.tg_set_once`, `platform.tg_state_history`, `platform.tg_state_machine`

### `distribution.dispute_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `distribution.dispute` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-005 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | DISTRIBUTION_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `dispute_id` | uuid | NOT NULL |  |  | d5000000-0000-0000-0000-000000002501 |
| 3 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:06.065357+05:30 |
| 4 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 5 | `to_state` | text | NOT NULL |  |  | OPEN |
| 6 | `cause` | text | NOT NULL |  |  | CREATE |
| 7 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000005 |

- **Primary key:** `PRIMARY KEY (tenant_id, dispute_id, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, dispute_id) REFERENCES distribution.dispute(tenant_id, dispute_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `distribution.dispute_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of distribution.dispute.state (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-005 |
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

### `distribution.distributor`

| Attribute | Value |
| --- | --- |
| Purpose | Distributor (ARN, entity type, validity) and empanelment state `APPLIED … TERMINATED / REJECTED` *(source: DA-001 §4.20)* |
| First created in | DDL-000 |
| Time model | SM *(state-machine trigger (rule T7))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `state_effective_date` |
| Data classification | RESTRICTED_PII *(holds personal-data columns (rule C2))* |
| Retention class | DISTRIBUTION_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | ACCESS *(RESTRICTED_PII (rule U1))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `distributor_id` | uuid | NOT NULL | `gen_random_uuid()` |  | a0000000-0000-0000-0000-000000000001 |
| 3 | `arn` | text | NOT NULL |  | yes | (masked: personal data, DA-001 M22) |
| 4 | `name` | text | NOT NULL |  | yes | (masked: personal data, DA-001 M22) |
| 5 | `entity_type` | text | NOT NULL |  |  | INDIVIDUAL |
| 6 | `empanelment_state` | text | NOT NULL | `'APPLIED'::text` |  | APPLIED |
| 7 | `pan_ciphertext` | bytea | null |  | yes | (masked: personal data, DA-001 M22) |
| 8 | `pan_hmac` | bytea | null |  | yes | (masked: personal data, DA-001 M22) |
| 9 | `pan_last4` | text | null |  | yes | (masked: personal data, DA-001 M22) |
| 10 | `state_effective_date` | date | null |  |  | NULL |
| 11 | `state_reason` | text | null |  |  | NULL |
| 12 | `state_request_id` | uuid | null |  |  | NULL |
| 13 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:04.294696+05:30 |
| 14 | `created_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000001 |
| 15 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:04.294696+05:30 |
| 16 | `row_version` | integer | NOT NULL | `1` |  | 1 |

- **Primary key:** `PRIMARY KEY (tenant_id, distributor_id)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** `UNIQUE (tenant_id, arn)`
- **Other indexes:** `btree (tenant_id, pan_hmac) WHERE (pan_hmac IS NOT NULL)`
- **Check constraints:** 7 (see the DDL)
- **Triggers (rules enforced in the database):** `distribution.tg_distributor_state`, `platform.tg_bump_version`, `platform.tg_fixed_except`, `platform.tg_set_actor`, `platform.tg_set_once`, `platform.tg_state_history`, `platform.tg_state_machine`

### `distribution.distributor_flow`

| Attribute | Value |
| --- | --- |
| Purpose | Flows and AUM per distributor, plan and day, aggregated from investor-transaction events (event `DISTRIBUTOR_FLOW_UPDATED`; module aggregation, EA-007 E7) *(source: DA-001 §4.20)* |
| First created in | DDL-005 |
| Time model | IO *(insert-only trigger (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `flow_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | DISTRIBUTION_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `flow_date` | date | NOT NULL |  |  | 2026-12-01 |
| 3 | `distributor_id` | uuid | NOT NULL |  |  | d5000000-0000-0000-0000-000000000d01 |
| 4 | `plan_id` | uuid | NOT NULL |  |  | 31000000-0000-0000-0000-000000000001 |
| 5 | `version_no` | integer | NOT NULL |  |  | 1 |
| 6 | `gross_inflow_amount` | numeric(24,4) | NOT NULL |  |  | 5000.0000 |
| 7 | `gross_outflow_amount` | numeric(24,4) | NOT NULL |  |  | 2000.0000 |
| 8 | `net_flow_amount` | numeric(24,4) | NOT NULL |  |  | 3000.0000 |
| 9 | `aum_amount` | numeric(26,4) | null |  |  | NULL |
| 10 | `source_event_ref` | text | NOT NULL |  |  | evt-1 |
| 11 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:06.069449+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, flow_date, distributor_id, plan_id, version_no)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, distributor_id) REFERENCES distribution.distributor(tenant_id, distributor_id)`; `FOREIGN KEY (tenant_id, plan_id) REFERENCES product.plan(tenant_id, plan_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `distribution.tg_flow_version`, `platform.tg_immutable`

### `distribution.distributor_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `distribution.distributor` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-005 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | RESTRICTED_PII *(stricter class of its parent `distribution.distributor` (rule C6))* |
| Retention class | DISTRIBUTION_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | ACCESS *(RESTRICTED_PII (rule U1))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `distributor_id` | uuid | NOT NULL |  |  | a0000000-0000-0000-0000-000000000001 |
| 3 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:04.297026+05:30 |
| 4 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 5 | `to_state` | text | NOT NULL |  |  | APPLIED |
| 6 | `cause` | text | NOT NULL |  |  | CREATE |
| 7 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000001 |

- **Primary key:** `PRIMARY KEY (tenant_id, distributor_id, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, distributor_id) REFERENCES distribution.distributor(tenant_id, distributor_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `distribution.distributor_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of distribution.distributor.empanelment_state (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-005 |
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
| 2 | `to_state` | text | NOT NULL |  |  | APPLIED |
| 3 | `cause` | text | NOT NULL |  |  | CREATE |

- **Primary key:** `PRIMARY KEY (from_state, to_state, cause)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** none

### `distribution.due_diligence_review`

| Attribute | Value |
| --- | --- |
| Purpose | Due-diligence category and reviews *(source: DA-001 §4.20)* |
| First created in | DDL-005 |
| Time model | IO *(insert-only trigger (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `reviewed_on`, `next_review_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | DISTRIBUTION_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `review_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 964bf66b-a1aa-4c43-8570-4e5b506d62dd |
| 3 | `distributor_id` | uuid | NOT NULL |  |  | d5000000-0000-0000-0000-000000000d01 |
| 4 | `category` | text | NOT NULL |  |  | STANDARD |
| 5 | `outcome` | text | NOT NULL |  |  | SATISFACTORY |
| 6 | `reviewed_on` | date | NOT NULL | `platform.today_ist()` |  | 2026-12-01 |
| 7 | `next_review_date` | date | NOT NULL |  |  | 2027-12-01 |
| 8 | `evidence_document_id` | uuid | null |  |  | NULL |
| 9 | `reviewer_user_id` | uuid | null |  |  | 10000000-0000-0000-0000-000000000004 |
| 10 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.967352+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, review_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, distributor_id) REFERENCES distribution.distributor(tenant_id, distributor_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 3 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`, `platform.tg_set_person`

### `distribution.euin`

| Attribute | Value |
| --- | --- |
| Purpose | EUIN register per distributor *(source: DA-001 §4.20)* |
| First created in | DDL-005 |
| Time model | BT *(bi-temporal triggers (rule T5))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `valid_period` (business validity); `recorded_at` / `superseded_at` (system time) |
| Data classification | RESTRICTED_PII *(holds personal-data columns (rule C2))* |
| Retention class | DISTRIBUTION_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | ACCESS *(RESTRICTED_PII (rule U1))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `distributor_id` | uuid | NOT NULL |  |  | d5000000-0000-0000-0000-000000000d01 |
| 3 | `euin` | text | NOT NULL |  | yes | (masked: personal data, DA-001 M22) |
| 4 | `valid_period` | daterange | NOT NULL |  |  | [2026-01-01,) |
| 5 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.982324+05:30 |
| 6 | `superseded_at` | timestamp with time zone | null |  |  | NULL |
| 7 | `holder_name_ciphertext` | bytea | null |  | yes | (masked: personal data, DA-001 M22) |
| 8 | `load_run_id` | uuid | null |  |  | NULL |
| 9 | `source_system` | text | NOT NULL | `'AMC_OS_MANUAL'::text` |  | AMC_OS_MANUAL |
| 10 | `source_record_ref` | text | null |  |  | NULL |
| 11 | `source_as_of` | timestamp with time zone | null |  |  | NULL |
| 12 | `licence_tag` | text | null |  |  | NULL |
| 13 | `data_classification` | text | NOT NULL | `'INTERNAL'::text` |  | INTERNAL |
| 14 | `approval_request_id` | uuid | null |  |  | d5000000-0000-0000-0000-0000000000b6 |

- **Primary key:** `PRIMARY KEY (tenant_id, distributor_id, euin, valid_period, recorded_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, distributor_id) REFERENCES distribution.distributor(tenant_id, distributor_id)`; `FOREIGN KEY (tenant_id, load_run_id) REFERENCES distribution.load_run(tenant_id, load_run_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING gist (tenant_id WITH =, euin WITH =, valid_period WITH &&) WHERE ((superseded_at IS NULL)) DEFERRABLE INITIALLY DEFERRED`; `EXCLUDE USING gist (tenant_id WITH =, distributor_id WITH =, euin WITH =, valid_period WITH &&) WHERE ((superseded_at IS NULL)) DEFERRABLE INITIALLY DEFERRED`
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_guard`, `platform.tg_bt_stamp`, `platform.tg_bt_supersede`, `platform.tg_load_run_open`

### `distribution.euin_closure`

| Attribute | Value |
| --- | --- |
| Purpose | Ends (END) or retracts (RETRACT) versions of distribution.euin, with who, when, why and under which request (DA-001 §11, BT-3, BT-4, D-76). Insert-only. *(source: table comment in the DDL)* |
| First created in | DDL-005 |
| Time model | IO *(BT closure rows, D-76 (rule T4))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `end_date` |
| Data classification | RESTRICTED_PII *(holds personal-data columns (rule C2))* |
| Retention class | DISTRIBUTION_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | ACCESS *(RESTRICTED_PII (rule U1))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `distributor_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `euin` | text | NOT NULL |  | yes | (masked: personal data, DA-001 M22) |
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
- **Other indexes:** `btree (tenant_id, distributor_id, euin, recorded_at)`
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_close`, `platform.tg_bt_closure_stamp`, `platform.tg_immutable`

### `distribution.external_identifier`

| Attribute | Value |
| --- | --- |
| Purpose | RTA broker codes and ARN history (§3.4) *(source: DA-001 §4.20)* |
| First created in | DDL-005 |
| Time model | BT *(bi-temporal triggers (rule T5))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `valid_period` (business validity); `recorded_at` / `superseded_at` (system time) |
| Data classification | RESTRICTED_PII *(holds personal-data columns (rule C2))* |
| Retention class | DISTRIBUTION_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | ACCESS *(RESTRICTED_PII (rule U1))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `external_identifier_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 3f6178fe-56ab-4a46-b056-7bcb3b8e4b82 |
| 3 | `valid_period` | daterange | NOT NULL |  |  | [2026-01-01,) |
| 4 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.995221+05:30 |
| 5 | `superseded_at` | timestamp with time zone | null |  |  | NULL |
| 6 | `entity_type` | text | NOT NULL |  |  | DISTRIBUTOR |
| 7 | `entity_id` | uuid | NOT NULL |  |  | d5000000-0000-0000-0000-000000000d01 |
| 8 | `scheme_code` | text | NOT NULL |  |  | RTA_BROKER_CODE |
| 9 | `value` | text | NOT NULL |  | yes | (masked: personal data, DA-001 M22) |
| 10 | `load_run_id` | uuid | null |  |  | NULL |
| 11 | `source_system` | text | NOT NULL | `'AMC_OS_MANUAL'::text` |  | AMC_OS_MANUAL |
| 12 | `source_record_ref` | text | null |  |  | NULL |
| 13 | `source_as_of` | timestamp with time zone | null |  |  | NULL |
| 14 | `licence_tag` | text | null |  |  | NULL |
| 15 | `data_classification` | text | NOT NULL | `'INTERNAL'::text` |  | INTERNAL |
| 16 | `approval_request_id` | uuid | null |  |  | d5000000-0000-0000-0000-0000000000bc |

- **Primary key:** `PRIMARY KEY (tenant_id, external_identifier_id, valid_period, recorded_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, entity_id) REFERENCES distribution.distributor(tenant_id, distributor_id)`; `FOREIGN KEY (tenant_id, scheme_code) REFERENCES master.identifier_scheme(tenant_id, scheme_code)`; `FOREIGN KEY (tenant_id, load_run_id) REFERENCES distribution.load_run(tenant_id, load_run_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING gist (tenant_id WITH =, external_identifier_id WITH =, valid_period WITH &&) WHERE ((superseded_at IS NULL)) DEFERRABLE INITIALLY DEFERRED`; `EXCLUDE USING gist (tenant_id WITH =, scheme_code WITH =, value WITH =, valid_period WITH &&) WHERE ((superseded_at IS NULL)) DEFERRABLE INITIALLY DEFERRED`
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** `distribution.tg_external_identifier_check`, `platform.tg_bt_guard`, `platform.tg_bt_stamp`, `platform.tg_bt_supersede`, `platform.tg_load_run_open`

### `distribution.external_identifier_closure`

| Attribute | Value |
| --- | --- |
| Purpose | Ends (END) or retracts (RETRACT) versions of distribution.external_identifier, with who, when, why and under which request (DA-001 §11, BT-3, BT-4, D-76). Insert-only. *(source: table comment in the DDL)* |
| First created in | DDL-005 |
| Time model | IO *(BT closure rows, D-76 (rule T4))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `end_date` |
| Data classification | RESTRICTED_PII *(stricter class of its parent `distribution.external_identifier` (rule C6))* |
| Retention class | DISTRIBUTION_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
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

### `distribution.hierarchy_link`

| Attribute | Value |
| --- | --- |
| Purpose | Parent-child links between distributors (sub-broker) *(source: DA-001 §4.20)* |
| First created in | DDL-005 |
| Time model | BT *(bi-temporal triggers (rule T5))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `valid_period` (business validity); `recorded_at` / `superseded_at` (system time) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | DISTRIBUTION_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `parent_id` | uuid | NOT NULL |  |  | d5000000-0000-0000-0000-000000000d01 |
| 3 | `child_id` | uuid | NOT NULL |  |  | d5000000-0000-0000-0000-000000000d02 |
| 4 | `valid_period` | daterange | NOT NULL |  |  | [2026-01-01,) |
| 5 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.985529+05:30 |
| 6 | `superseded_at` | timestamp with time zone | null |  |  | NULL |
| 7 | `approval_request_id` | uuid | NOT NULL |  |  | d5000000-0000-0000-0000-0000000000b7 |

- **Primary key:** `PRIMARY KEY (tenant_id, parent_id, child_id, valid_period, recorded_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, child_id) REFERENCES distribution.distributor(tenant_id, distributor_id)`; `FOREIGN KEY (tenant_id, parent_id) REFERENCES distribution.distributor(tenant_id, distributor_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING gist (tenant_id WITH =, child_id WITH =, valid_period WITH &&) WHERE ((superseded_at IS NULL)) DEFERRABLE INITIALLY DEFERRED`; `EXCLUDE USING gist (tenant_id WITH =, parent_id WITH =, child_id WITH =, valid_period WITH &&) WHERE ((superseded_at IS NULL)) DEFERRABLE INITIALLY DEFERRED`
- **Other indexes:** none
- **Check constraints:** 2 (see the DDL)
- **Triggers (rules enforced in the database):** `distribution.tg_hierarchy_no_cycle`, `platform.tg_bt_guard`, `platform.tg_bt_stamp`, `platform.tg_bt_supersede`

### `distribution.hierarchy_link_closure`

| Attribute | Value |
| --- | --- |
| Purpose | Ends (END) or retracts (RETRACT) versions of distribution.hierarchy_link, with who, when, why and under which request (DA-001 §11, BT-3, BT-4, D-76). Insert-only. *(source: table comment in the DDL)* |
| First created in | DDL-005 |
| Time model | IO *(BT closure rows, D-76 (rule T4))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `end_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | DISTRIBUTION_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `parent_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `child_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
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
- **Other indexes:** `btree (tenant_id, parent_id, child_id, recorded_at)`
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_close`, `platform.tg_bt_closure_stamp`, `platform.tg_immutable`

### `distribution.incentive_rule`

| Attribute | Value |
| --- | --- |
| Purpose | Incentive rules (FE-09 rule set) *(source: DA-001 §4.20)* |
| First created in | DDL-005 |
| Time model | VR *(frozen-version trigger; its status is a state machine (rule T6))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `valid_period` (business validity) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | DISTRIBUTION_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `rule_id` | uuid | NOT NULL |  |  | d5000000-0000-0000-0000-000000000e02 |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `rule_code` | text | NOT NULL |  |  | DRAFT_RULE |
| 5 | `definition` | jsonb | NOT NULL |  |  | {} |
| 6 | `funding_source` | text | NOT NULL |  |  | AMC |
| 7 | `is_regulatory` | boolean | NOT NULL |  |  | false |
| 8 | `valid_period` | daterange | NOT NULL |  |  | [2026-03-01,) |
| 9 | `status` | text | NOT NULL | `'DRAFT'::text` |  | DRAFT |
| 10 | `maker_user_id` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000005 |
| 11 | `approved_by` | uuid | null |  |  | NULL |
| 12 | `approved_at` | timestamp with time zone | null |  |  | NULL |
| 13 | `approval_request_id` | uuid | null |  |  | NULL |
| 14 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.937891+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, rule_id, version_no)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING gist (tenant_id WITH =, rule_id WITH =, valid_period WITH &&) WHERE ((status = 'APPROVED'::text)) DEFERRABLE INITIALLY DEFERRED`
- **Other indexes:** none
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_set_actor`, `platform.tg_set_checker`, `platform.tg_set_once`, `platform.tg_state_history`, `platform.tg_state_machine`, `platform.tg_vr_frozen`

### `distribution.incentive_rule_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `distribution.incentive_rule` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-005 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | DISTRIBUTION_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `rule_id` | uuid | NOT NULL |  |  | d5000000-0000-0000-0000-000000000e01 |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.954004+05:30 |
| 5 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 6 | `to_state` | text | NOT NULL |  |  | DRAFT |
| 7 | `cause` | text | NOT NULL |  |  | CREATE |
| 8 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000005 |

- **Primary key:** `PRIMARY KEY (tenant_id, rule_id, version_no, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, rule_id, version_no) REFERENCES distribution.incentive_rule(tenant_id, rule_id, version_no)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `distribution.incentive_rule_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of distribution.incentive_rule.status (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-005 |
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

### `distribution.kyd_record`

| Attribute | Value |
| --- | --- |
| Purpose | KYD and certification records with source file *(source: DA-001 §4.20)* |
| First created in | DDL-005 |
| Time model | BT *(bi-temporal triggers (rule T5))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `valid_period` (business validity); `recorded_at` / `superseded_at` (system time) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | DISTRIBUTION_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `distributor_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `valid_period` | daterange | NOT NULL |  |  | [2026-04-01,) |
| 4 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |
| 5 | `superseded_at` | timestamp with time zone | null |  |  | NULL |
| 6 | `kyd_status` | text | NOT NULL |  |  | EXAMPLE |
| 7 | `load_run_id` | uuid | null |  |  | NULL |
| 8 | `source_system` | text | NOT NULL | `'AMC_OS_MANUAL'::text` |  | EXAMPLE |
| 9 | `source_record_ref` | text | null |  |  | NULL |
| 10 | `source_as_of` | timestamp with time zone | null |  |  | NULL |
| 11 | `licence_tag` | text | null |  |  | NULL |
| 12 | `data_classification` | text | NOT NULL | `'INTERNAL'::text` |  | EXAMPLE |
| 13 | `approval_request_id` | uuid | null |  |  | NULL |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, distributor_id, valid_period, recorded_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, distributor_id) REFERENCES distribution.distributor(tenant_id, distributor_id)`; `FOREIGN KEY (tenant_id, load_run_id) REFERENCES distribution.load_run(tenant_id, load_run_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING gist (tenant_id WITH =, distributor_id WITH =, valid_period WITH &&) WHERE ((superseded_at IS NULL)) DEFERRABLE INITIALLY DEFERRED`
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_guard`, `platform.tg_bt_stamp`, `platform.tg_bt_supersede`, `platform.tg_load_run_open`

### `distribution.kyd_record_closure`

| Attribute | Value |
| --- | --- |
| Purpose | Ends (END) or retracts (RETRACT) versions of distribution.kyd_record, with who, when, why and under which request (DA-001 §11, BT-3, BT-4, D-76). Insert-only. *(source: table comment in the DDL)* |
| First created in | DDL-005 |
| Time model | IO *(BT closure rows, D-76 (rule T4))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `end_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | DISTRIBUTION_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `distributor_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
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
- **Other indexes:** `btree (tenant_id, distributor_id, recorded_at)`
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_close`, `platform.tg_bt_closure_stamp`, `platform.tg_immutable`

### `distribution.load_run`

| Attribute | Value |
| --- | --- |
| Purpose | Provenance of AMFI and RTA loads *(source: DA-001 §4.20)* |
| First created in | DDL-005 |
| Time model | MU *(no insert-only, state or version trigger (rule T10); DA-001 §4.20 says IO — see DBE-001 §7)* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `business_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | RAW_INBOUND — period **[VAL — REG-001]** *(provenance or raw inbound / outbound file (rule R4))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `load_run_id` | uuid | NOT NULL | `gen_random_uuid()` |  | d5000000-0000-0000-0000-000000000101 |
| 3 | `inbound_file_id` | uuid | null |  |  | d5000000-0000-0000-0000-000000000f01 |
| 4 | `message_session_ref` | text | null |  |  | NULL |
| 5 | `adapter_name` | text | NOT NULL |  |  | rta_brokerage |
| 6 | `adapter_version` | text | NOT NULL |  |  | 1.0.0 |
| 7 | `canonical_family` | text | NOT NULL |  |  | DISTRIBUTION |
| 8 | `business_date` | date | NOT NULL |  |  | 2026-12-01 |
| 9 | `started_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.937891+05:30 |
| 10 | `finished_at` | timestamp with time zone | null |  |  | NULL |
| 11 | `rows_loaded` | integer | null |  |  | NULL |
| 12 | `rows_quarantined` | integer | null |  |  | NULL |
| 13 | `status` | text | NOT NULL | `'RUNNING'::text` |  | RUNNING |

- **Primary key:** `PRIMARY KEY (tenant_id, load_run_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_load_run_guard`

### `distribution.opportunity`

| Attribute | Value |
| --- | --- |
| Purpose | Sales forecasts and opportunities *(source: DA-001 §4.20)* |
| First created in | DDL-005 |
| Time model | SM *(state-machine trigger (rule T7))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | RESTRICTED_PII *(holds personal-data columns (rule C2))* |
| Retention class | DISTRIBUTION_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | ACCESS *(RESTRICTED_PII (rule U1))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `opportunity_id` | uuid | NOT NULL | `gen_random_uuid()` |  | d5000000-0000-0000-0000-000000002801 |
| 3 | `distributor_id` | uuid | null |  |  | d5000000-0000-0000-0000-000000000d02 |
| 4 | `prospect_name` | text | null |  | yes | (masked: personal data, DA-001 M22) |
| 5 | `owner_user_id` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000006 |
| 6 | `target_scheme_id` | uuid | null |  |  | NULL |
| 7 | `description` | text | NOT NULL |  |  | Activate for SIP push |
| 8 | `state` | text | NOT NULL | `'OPEN'::text` |  | OPEN |
| 9 | `outcome_note` | text | null |  |  | NULL |
| 10 | `created_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000005 |
| 11 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:06.078732+05:30 |
| 12 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:06.078732+05:30 |
| 13 | `row_version` | integer | NOT NULL | `1` |  | 1 |

- **Primary key:** `PRIMARY KEY (tenant_id, opportunity_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, distributor_id) REFERENCES distribution.distributor(tenant_id, distributor_id)`; `FOREIGN KEY (tenant_id, target_scheme_id) REFERENCES product.scheme(tenant_id, scheme_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 2 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bump_version`, `platform.tg_human_moves`, `platform.tg_set_actor`, `platform.tg_state_history`, `platform.tg_state_machine`

### `distribution.opportunity_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `distribution.opportunity` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-005 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | RESTRICTED_PII *(stricter class of its parent `distribution.opportunity` (rule C6))* |
| Retention class | DISTRIBUTION_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | ACCESS *(RESTRICTED_PII (rule U1))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `opportunity_id` | uuid | NOT NULL |  |  | d5000000-0000-0000-0000-000000002801 |
| 3 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:06.093598+05:30 |
| 4 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 5 | `to_state` | text | NOT NULL |  |  | OPEN |
| 6 | `cause` | text | NOT NULL |  |  | CREATE |
| 7 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000005 |

- **Primary key:** `PRIMARY KEY (tenant_id, opportunity_id, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, opportunity_id) REFERENCES distribution.opportunity(tenant_id, opportunity_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `distribution.opportunity_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of distribution.opportunity.state (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-005 |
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

### `distribution.payment_file`

| Attribute | Value |
| --- | --- |
| Purpose | Commission payment files, where the AMC chooses to send them, with A2 states (§3.5) *(source: DA-001 §4.20)* |
| First created in | DDL-005 |
| Time model | SM *(state-machine trigger (rule T7))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | DISTRIBUTION_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `payment_file_id` | uuid | NOT NULL | `gen_random_uuid()` |  | d5000000-0000-0000-0000-000000002401 |
| 3 | `run_id` | uuid | NOT NULL |  |  | d5000000-0000-0000-0000-000000002003 |
| 4 | `connection_id` | uuid | NOT NULL |  |  | d5000000-0000-0000-0000-0000000000c7 |
| 5 | `idempotency_key` | text | NOT NULL |  |  | wf-comm\|pay\|1 |
| 6 | `client_reference` | text | NOT NULL |  |  | COMM-2026-11 |
| 7 | `ack_deadline` | timestamp with time zone | null |  |  | NULL |
| 8 | `total_amount` | numeric(24,4) | NOT NULL |  |  | 1160.0000 |
| 9 | `line_count` | integer | NOT NULL |  |  | 1 |
| 10 | `approval_request_id` | uuid | NOT NULL |  |  | d5000000-0000-0000-0000-0000000000c8 |
| 11 | `delivery_state` | text | NOT NULL | `'READY'::text` |  | ACKNOWLEDGED |
| 12 | `business_status` | text | NOT NULL | `'PENDING'::text` |  | PAID |
| 13 | `status_reason` | text | null |  |  | NULL |
| 14 | `sent_at` | timestamp with time zone | null |  |  | 2026-12-12T20:25:06.023595+05:30 |
| 15 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:06.023595+05:30 |
| 16 | `created_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000007 |
| 17 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:06.023595+05:30 |
| 18 | `row_version` | integer | NOT NULL | `1` |  | 4 |

- **Primary key:** `PRIMARY KEY (tenant_id, payment_file_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, run_id) REFERENCES distribution.commission_run(tenant_id, run_id)`
- **Unique and exclusion constraints:** `UNIQUE (tenant_id, idempotency_key)`
- **Other indexes:** `btree (tenant_id, run_id) WHERE (business_status <> ALL (ARRAY['CANCELLED'::text, 'REJECTED'::text]))`
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bump_version`, `platform.tg_human_moves`, `platform.tg_instruction_keys_fixed`, `platform.tg_parent_state_guard`, `platform.tg_set_person`, `platform.tg_state_history`, `platform.tg_state_machine`

### `distribution.payment_file_attempt`

| Attribute | Value |
| --- | --- |
| Purpose | Attempt log (§3.5) *(source: DA-001 §4.20)* |
| First created in | DDL-005 |
| Time model | LOG *(insert-only, log-shaped (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | DISTRIBUTION_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `attempt_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `payment_file_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 4 | `action` | text | NOT NULL |  |  | EXAMPLE |
| 5 | `outcome` | text | NOT NULL |  |  | EXAMPLE |
| 6 | `idempotency_key` | text | NOT NULL |  |  | EXAMPLE |
| 7 | `client_reference` | text | NOT NULL |  |  | EXAMPLE |
| 8 | `detail` | text | null |  |  | NULL |
| 9 | `actor_user_id` | uuid | null | `platform.current_user_id()` |  | NULL |
| 10 | `attempted_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, attempt_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, payment_file_id) REFERENCES distribution.payment_file(tenant_id, payment_file_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** `btree (tenant_id, payment_file_id, attempted_at)`
- **Check constraints:** 2 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`

### `distribution.payment_file_business_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted move of the business state of `distribution.payment_file` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-005 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | DISTRIBUTION_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `payment_file_id` | uuid | NOT NULL |  |  | d5000000-0000-0000-0000-000000002401 |
| 3 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:06.034665+05:30 |
| 4 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 5 | `to_state` | text | NOT NULL |  |  | PENDING |
| 6 | `cause` | text | NOT NULL |  |  | CREATE |
| 7 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000007 |

- **Primary key:** `PRIMARY KEY (tenant_id, payment_file_id, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, payment_file_id) REFERENCES distribution.payment_file(tenant_id, payment_file_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `distribution.payment_file_business_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of distribution.payment_file.business_status (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-005 |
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

### `distribution.payment_file_delivery_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted move of the delivery state of `distribution.payment_file` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-005 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | DISTRIBUTION_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `payment_file_id` | uuid | NOT NULL |  |  | d5000000-0000-0000-0000-000000002401 |
| 3 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:06.035442+05:30 |
| 4 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 5 | `to_state` | text | NOT NULL |  |  | READY |
| 6 | `cause` | text | NOT NULL |  |  | CREATE |
| 7 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000007 |

- **Primary key:** `PRIMARY KEY (tenant_id, payment_file_id, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, payment_file_id) REFERENCES distribution.payment_file(tenant_id, payment_file_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `distribution.payment_file_delivery_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of distribution.payment_file.delivery_state (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-005 |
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

### `distribution.rm_mapping`

| Attribute | Value |
| --- | --- |
| Purpose | RM, branch, region, zone per distributor *(source: DA-001 §4.20)* |
| First created in | DDL-000 |
| Time model | BT *(bi-temporal triggers (rule T5))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `valid_period` (business validity); `recorded_at` / `superseded_at` (system time) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | DISTRIBUTION_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `distributor_id` | uuid | NOT NULL |  |  | d5000000-0000-0000-0000-000000000d01 |
| 3 | `rm_user_id` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000005 |
| 4 | `branch_code` | text | NOT NULL |  |  | PUN1 |
| 5 | `region_code` | text | NOT NULL |  |  | WEST |
| 6 | `zone_code` | text | NOT NULL |  |  | W |
| 7 | `valid_period` | daterange | NOT NULL |  |  | [2026-06-01,) |
| 8 | `approval_request_id` | uuid | NOT NULL |  |  | d5000000-0000-0000-0000-0000000000b9 |
| 9 | `org_unit_id` | uuid | null |  |  | NULL |
| 10 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.990367+05:30 |
| 11 | `superseded_at` | timestamp with time zone | null |  |  | NULL |

- **Primary key:** `PRIMARY KEY (tenant_id, distributor_id, valid_period, recorded_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, distributor_id) REFERENCES distribution.distributor(tenant_id, distributor_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING gist (tenant_id WITH =, distributor_id WITH =, valid_period WITH &&) WHERE ((superseded_at IS NULL)) DEFERRABLE INITIALLY DEFERRED`
- **Other indexes:** none
- **Check constraints:** 1 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_guard`, `platform.tg_bt_stamp`, `platform.tg_bt_supersede`

### `distribution.rm_mapping_closure`

| Attribute | Value |
| --- | --- |
| Purpose | Ends (END) or retracts (RETRACT) versions of distribution.rm_mapping, with who, when, why and under which request (DA-001 §11, BT-3, BT-4, D-76). Insert-only. *(source: table comment in the DDL)* |
| First created in | DDL-005 |
| Time model | IO *(BT closure rows, D-76 (rule T4))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `end_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | DISTRIBUTION_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `distributor_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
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
- **Other indexes:** `btree (tenant_id, distributor_id, recorded_at)`
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_close`, `platform.tg_bt_closure_stamp`, `platform.tg_immutable`

### `distribution.rta_brokerage_line`

| Attribute | Value |
| --- | --- |
| Purpose | Brokerage lines from the RTA and comparison results *(source: DA-001 §4.20)* |
| First created in | DDL-005 |
| Time model | IO *(insert-only trigger (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `period_month` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | DISTRIBUTION_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `period_month` | date | NOT NULL |  |  | 2026-11-01 |
| 3 | `line_id` | uuid | NOT NULL | `gen_random_uuid()` |  | a63e50e9-4a90-45f2-b9e1-b794bb1deda0 |
| 4 | `distributor_id` | uuid | NOT NULL |  |  | d5000000-0000-0000-0000-000000000d01 |
| 5 | `plan_id` | uuid | NOT NULL |  |  | 31000000-0000-0000-0000-000000000001 |
| 6 | `brokerage_type` | text | NOT NULL |  |  | TRAIL |
| 7 | `amount` | numeric(24,4) | NOT NULL |  |  | 990.0000 |
| 8 | `load_run_id` | uuid | null |  |  | d5000000-0000-0000-0000-000000000101 |
| 9 | `source_system` | text | NOT NULL | `'AMC_OS_MANUAL'::text` |  | CAMS |
| 10 | `source_record_ref` | text | null |  |  | BRK-1 |
| 11 | `source_as_of` | timestamp with time zone | null |  |  | NULL |
| 12 | `licence_tag` | text | null |  |  | NULL |
| 13 | `data_classification` | text | NOT NULL | `'INTERNAL'::text` |  | INTERNAL |
| 14 | `approval_request_id` | uuid | null |  |  | NULL |

- **Primary key:** `PRIMARY KEY (tenant_id, period_month, line_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, load_run_id) REFERENCES distribution.load_run(tenant_id, load_run_id)`; `FOREIGN KEY (tenant_id, distributor_id) REFERENCES distribution.distributor(tenant_id, distributor_id)`; `FOREIGN KEY (tenant_id, plan_id) REFERENCES product.plan(tenant_id, plan_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`, `platform.tg_load_run_open`

### `distribution.sales_forecast`

| Attribute | Value |
| --- | --- |
| Purpose | Sales forecasts and opportunities *(source: DA-001 §4.20)* |
| First created in | DDL-005 |
| Time model | VR *(frozen-version trigger; its status is a state machine (rule T6))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `horizon_start`, `horizon_end` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | DISTRIBUTION_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `forecast_id` | uuid | NOT NULL |  |  | d5000000-0000-0000-0000-000000002701 |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `name` | text | NOT NULL |  |  | FY27 Q4 |
| 5 | `method` | text | NOT NULL |  |  | DRIVER_BASED |
| 6 | `model_ref` | text | null |  |  | NULL |
| 7 | `assumptions` | text | NOT NULL |  |  | flat flows |
| 8 | `horizon_start` | date | NOT NULL |  |  | 2027-01-01 |
| 9 | `horizon_end` | date | NOT NULL |  |  | 2027-03-01 |
| 10 | `status` | text | NOT NULL | `'DRAFT'::text` |  | PENDING_APPROVAL |
| 11 | `maker_user_id` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000005 |
| 12 | `approved_by` | uuid | null |  |  | NULL |
| 13 | `approved_at` | timestamp with time zone | null |  |  | NULL |
| 14 | `approval_request_id` | uuid | null |  |  | NULL |
| 15 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:06.078732+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, forecast_id, version_no)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 7 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_set_actor`, `platform.tg_set_checker`, `platform.tg_set_once`, `platform.tg_state_history`, `platform.tg_state_machine`, `platform.tg_vr_frozen`

### `distribution.sales_forecast_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `distribution.sales_forecast` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-005 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | DISTRIBUTION_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `forecast_id` | uuid | NOT NULL |  |  | d5000000-0000-0000-0000-000000002701 |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:06.088953+05:30 |
| 5 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 6 | `to_state` | text | NOT NULL |  |  | DRAFT |
| 7 | `cause` | text | NOT NULL |  |  | CREATE |
| 8 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000005 |

- **Primary key:** `PRIMARY KEY (tenant_id, forecast_id, version_no, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, forecast_id, version_no) REFERENCES distribution.sales_forecast(tenant_id, forecast_id, version_no)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `distribution.sales_forecast_line`

| Attribute | Value |
| --- | --- |
| Purpose | Forecast amount per month, channel, scheme and measure (gross sales, redemptions, net flows, SIP book) in one sales-forecast version; rows change only while the version is `DRAFT` *(source: written for DBE-001 from the DDL)* |
| First created in | DDL-005 |
| Time model | MU *(rows of a parent record, changeable only while the parent is in its open state (rule T9))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `period_month` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | DISTRIBUTION_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `forecast_id` | uuid | NOT NULL |  |  | d5000000-0000-0000-0000-000000002701 |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `period_month` | date | NOT NULL |  |  | 2027-01-01 |
| 5 | `channel_code` | text | NOT NULL |  |  | IFA |
| 6 | `scheme_id` | uuid | NOT NULL |  |  | 30000000-0000-0000-0000-000000000001 |
| 7 | `measure_code` | text | NOT NULL |  |  | GROSS_SALES |
| 8 | `amount` | numeric(24,4) | NOT NULL |  |  | 1000000.0000 |

- **Primary key:** `PRIMARY KEY (tenant_id, forecast_id, version_no, period_month, channel_code, scheme_id, measure_code)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, channel_code) REFERENCES distribution.channel(tenant_id, channel_code)`; `FOREIGN KEY (tenant_id, forecast_id, version_no) REFERENCES distribution.sales_forecast(tenant_id, forecast_id, version_no)`; `FOREIGN KEY (tenant_id, scheme_id) REFERENCES product.scheme(tenant_id, scheme_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 2 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_parent_state_guard`

### `distribution.sales_forecast_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of distribution.sales_forecast.status (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-005 |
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

### `distribution.segment_member`

| Attribute | Value |
| --- | --- |
| Purpose | Segment rules and membership *(source: DA-001 §4.20)* |
| First created in | DDL-005 |
| Time model | IO *(insert-only trigger (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `as_of_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | DISTRIBUTION_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `rule_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `member_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 4 | `as_of_date` | date | NOT NULL |  |  | 2026-11-30 |
| 5 | `rule_version_no` | integer | NOT NULL |  |  | 1 |
| 6 | `segment_code` | text | NOT NULL |  |  | EXAMPLE |
| 7 | `computed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, rule_id, member_id, as_of_date)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, member_id) REFERENCES distribution.distributor(tenant_id, distributor_id)`; `FOREIGN KEY (tenant_id, rule_id, rule_version_no) REFERENCES distribution.segment_rule(tenant_id, rule_id, version_no)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 1 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_cites_version`, `platform.tg_immutable`

### `distribution.segment_rule`

| Attribute | Value |
| --- | --- |
| Purpose | Segment rules and membership *(source: DA-001 §4.20)* |
| First created in | DDL-005 |
| Time model | VR *(frozen-version trigger; its status is a state machine (rule T6))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | DISTRIBUTION_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `rule_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `name` | text | NOT NULL |  |  | EXAMPLE |
| 5 | `definition` | jsonb | NOT NULL |  |  | {} |
| 6 | `metric_codes` | text[] | NOT NULL |  |  | {} |
| 7 | `status` | text | NOT NULL | `'DRAFT'::text` |  | EXAMPLE |
| 8 | `maker_user_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 9 | `approved_by` | uuid | null |  |  | NULL |
| 10 | `approved_at` | timestamp with time zone | null |  |  | NULL |
| 11 | `approval_request_id` | uuid | null |  |  | NULL |
| 12 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-11-30T10:00:00+00:00 |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, rule_id, version_no)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_set_actor`, `platform.tg_set_checker`, `platform.tg_set_once`, `platform.tg_state_history`, `platform.tg_state_machine`, `platform.tg_vr_frozen`

### `distribution.segment_rule_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `distribution.segment_rule` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-005 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | DISTRIBUTION_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `rule_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |
| 5 | `from_state` | text | NOT NULL |  |  | EXAMPLE |
| 6 | `to_state` | text | NOT NULL |  |  | EXAMPLE |
| 7 | `cause` | text | NOT NULL |  |  | EXAMPLE |
| 8 | `changed_by` | uuid | null |  |  | NULL |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, rule_id, version_no, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, rule_id, version_no) REFERENCES distribution.segment_rule(tenant_id, rule_id, version_no)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `distribution.segment_rule_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of distribution.segment_rule.status (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-005 |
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

### `distribution.staff_incentive_result`

| Attribute | Value |
| --- | --- |
| Purpose | Staff incentive schemes and results (FE-09, T13) *(source: DA-001 §4.20)* |
| First created in | DDL-005 |
| Time model | VR *(state-machine trigger (rule T7); a version with a state-machine status)* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `period_start`, `period_end` |
| Data classification | RESTRICTED_PII *(fixed by a DDL check (rule C1))* |
| Retention class | DISTRIBUTION_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | ACCESS *(RESTRICTED_PII (rule U1))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `result_id` | uuid | NOT NULL | `gen_random_uuid()` |  | d5000000-0000-0000-0000-000000002611 |
| 3 | `scheme_id` | uuid | NOT NULL |  |  | d5000000-0000-0000-0000-000000002601 |
| 4 | `scheme_version_no` | integer | NOT NULL |  |  | 1 |
| 5 | `period_start` | date | NOT NULL |  |  | 2026-10-01 |
| 6 | `period_end` | date | NOT NULL |  |  | 2026-12-31 |
| 7 | `employee_user_id` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000005 |
| 8 | `amount` | numeric(24,4) | NOT NULL |  |  | 25000.0000 |
| 9 | `engine_version` | text | NOT NULL |  |  | FE-09@0.1.0 |
| 10 | `input_manifest` | jsonb | NOT NULL |  |  | {} |
| 11 | `data_classification` | text | NOT NULL | `'RESTRICTED_PII'::text` |  | RESTRICTED_PII |
| 12 | `state` | text | NOT NULL | `'CALCULATED'::text` |  | CALCULATED |
| 13 | `calculated_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000007 |
| 14 | `calculated_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:06.084811+05:30 |
| 15 | `approved_by` | uuid | null |  |  | NULL |
| 16 | `approved_at` | timestamp with time zone | null |  |  | NULL |
| 17 | `approval_request_id` | uuid | null |  |  | NULL |
| 18 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:06.078732+05:30 |
| 19 | `row_version` | integer | NOT NULL | `1` |  | 1 |

- **Primary key:** `PRIMARY KEY (tenant_id, result_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, scheme_id, scheme_version_no) REFERENCES distribution.staff_incentive_scheme(tenant_id, scheme_id, version_no)`
- **Unique and exclusion constraints:** none
- **Other indexes:** `btree (tenant_id, scheme_id, period_start, employee_user_id) WHERE (state <> 'REJECTED'::text)`
- **Check constraints:** 6 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bump_version`, `platform.tg_cites_version`, `platform.tg_fixed_except`, `platform.tg_set_actor`, `platform.tg_set_checker`, `platform.tg_set_once`, `platform.tg_state_history`, `platform.tg_state_machine`

### `distribution.staff_incentive_result_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `distribution.staff_incentive_result` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-005 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | RESTRICTED_PII *(stricter class of its parent `distribution.staff_incentive_result` (rule C6))* |
| Retention class | DISTRIBUTION_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | ACCESS *(RESTRICTED_PII (rule U1))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `result_id` | uuid | NOT NULL |  |  | d5000000-0000-0000-0000-000000002611 |
| 3 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:06.085995+05:30 |
| 4 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 5 | `to_state` | text | NOT NULL |  |  | CALCULATED |
| 6 | `cause` | text | NOT NULL |  |  | CREATE |
| 7 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000007 |

- **Primary key:** `PRIMARY KEY (tenant_id, result_id, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, result_id) REFERENCES distribution.staff_incentive_result(tenant_id, result_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `distribution.staff_incentive_result_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of distribution.staff_incentive_result.state (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-005 |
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
| 2 | `to_state` | text | NOT NULL |  |  | CALCULATED |
| 3 | `cause` | text | NOT NULL |  |  | CREATE |

- **Primary key:** `PRIMARY KEY (from_state, to_state, cause)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** none

### `distribution.staff_incentive_scheme`

| Attribute | Value |
| --- | --- |
| Purpose | Staff incentive schemes and results (FE-09, T13) *(source: DA-001 §4.20)* |
| First created in | DDL-005 |
| Time model | VR *(frozen-version trigger; its status is a state machine (rule T6))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `valid_period` (business validity) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | DISTRIBUTION_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `scheme_id` | uuid | NOT NULL |  |  | d5000000-0000-0000-0000-000000002601 |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `name` | text | NOT NULL |  |  | RM incentive FY27 |
| 5 | `definition` | jsonb | NOT NULL |  |  | {"slabs":[]} |
| 6 | `measure_codes` | text[] | NOT NULL |  |  | ["net_sales"] |
| 7 | `valid_period` | daterange | NOT NULL |  |  | [2026-04-01,2027-04-01) |
| 8 | `status` | text | NOT NULL | `'DRAFT'::text` |  | APPROVED |
| 9 | `maker_user_id` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000006 |
| 10 | `approved_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000007 |
| 11 | `approved_at` | timestamp with time zone | null |  |  | 2026-12-12T20:25:06.084274+05:30 |
| 12 | `approval_request_id` | uuid | null |  |  | d5000000-0000-0000-0000-0000000000cb |
| 13 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:06.078732+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, scheme_id, version_no)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING gist (tenant_id WITH =, scheme_id WITH =, valid_period WITH &&) WHERE ((status = 'APPROVED'::text)) DEFERRABLE INITIALLY DEFERRED`
- **Other indexes:** none
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_set_actor`, `platform.tg_set_checker`, `platform.tg_set_once`, `platform.tg_state_history`, `platform.tg_state_machine`, `platform.tg_vr_frozen`

### `distribution.staff_incentive_scheme_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `distribution.staff_incentive_scheme` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-005 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | DISTRIBUTION_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `scheme_id` | uuid | NOT NULL |  |  | d5000000-0000-0000-0000-000000002601 |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:06.080562+05:30 |
| 5 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 6 | `to_state` | text | NOT NULL |  |  | DRAFT |
| 7 | `cause` | text | NOT NULL |  |  | CREATE |
| 8 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000006 |

- **Primary key:** `PRIMARY KEY (tenant_id, scheme_id, version_no, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, scheme_id, version_no) REFERENCES distribution.staff_incentive_scheme(tenant_id, scheme_id, version_no)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `distribution.staff_incentive_scheme_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of distribution.staff_incentive_scheme.status (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-005 |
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

### `distribution.statement`

| Attribute | Value |
| --- | --- |
| Purpose | Statements sent to distributors *(source: DA-001 §4.20)* |
| First created in | DDL-005 |
| Time model | IO *(insert-only trigger (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | DISTRIBUTION_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `statement_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 288792a9-973d-4bfe-ba9a-2b445bf8bab7 |
| 3 | `run_id` | uuid | NOT NULL |  |  | d5000000-0000-0000-0000-000000002003 |
| 4 | `distributor_id` | uuid | NOT NULL |  |  | d5000000-0000-0000-0000-000000000d01 |
| 5 | `gross_amount` | numeric(24,4) | NOT NULL |  |  | 1000.0000 |
| 6 | `gst_amount` | numeric(24,4) | NOT NULL |  |  | 180.0000 |
| 7 | `tds_amount` | numeric(24,4) | NOT NULL |  |  | 20.0000 |
| 8 | `clawback_amount` | numeric(24,4) | NOT NULL |  |  | 0.0000 |
| 9 | `net_amount` | numeric(24,4) | NOT NULL |  |  | 1160.0000 |
| 10 | `document_id` | uuid | NOT NULL |  |  | d5000000-0000-0000-0000-0000000000c4 |
| 11 | `published_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:06.031557+05:30 |
| 12 | `published_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000007 |

- **Primary key:** `PRIMARY KEY (tenant_id, statement_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, distributor_id) REFERENCES distribution.distributor(tenant_id, distributor_id)`; `FOREIGN KEY (tenant_id, run_id) REFERENCES distribution.commission_run(tenant_id, run_id)`
- **Unique and exclusion constraints:** `UNIQUE (tenant_id, run_id, distributor_id)`
- **Other indexes:** none
- **Check constraints:** 1 (see the DDL)
- **Triggers (rules enforced in the database):** `distribution.tg_statement_totals`, `platform.tg_immutable`, `platform.tg_parent_state_guard`, `platform.tg_set_actor`

## finance

### `finance.allocation_key`

| Attribute | Value |
| --- | --- |
| Purpose | Allocation key versions *(source: DA-001 §4.21)* |
| First created in | DDL-005 |
| Time model | VR *(frozen-version trigger; its status is a state machine (rule T6))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `valid_period` (business validity) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | FINANCE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `key_code` | text | NOT NULL |  |  | OPS_SPLIT |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `basis` | text | NOT NULL |  |  | FIXED_WEIGHTS |
| 5 | `driver_code` | text | null |  |  | NULL |
| 6 | `description` | text | NOT NULL |  |  | Ops cost split |
| 7 | `valid_period` | daterange | NOT NULL |  |  | [2026-01-01,) |
| 8 | `status` | text | NOT NULL | `'DRAFT'::text` |  | APPROVED |
| 9 | `maker_user_id` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000001 |
| 10 | `approved_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000007 |
| 11 | `approved_at` | timestamp with time zone | null |  |  | 2026-12-12T20:25:06.129556+05:30 |
| 12 | `approval_request_id` | uuid | null |  |  | d5000000-0000-0000-0000-0000000000d4 |
| 13 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:06.122795+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, key_code, version_no)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING gist (tenant_id WITH =, key_code WITH =, valid_period WITH &&) WHERE ((status = 'APPROVED'::text)) DEFERRABLE INITIALLY DEFERRED`
- **Other indexes:** none
- **Check constraints:** 6 (see the DDL)
- **Triggers (rules enforced in the database):** `finance.tg_allocation_key_weights`, `platform.tg_set_actor`, `platform.tg_set_checker`, `platform.tg_set_once`, `platform.tg_state_history`, `platform.tg_state_machine`, `platform.tg_vr_frozen`

### `finance.allocation_key_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `finance.allocation_key` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-005 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | FINANCE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `key_code` | text | NOT NULL |  |  | OPS_SPLIT |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:06.124603+05:30 |
| 5 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 6 | `to_state` | text | NOT NULL |  |  | DRAFT |
| 7 | `cause` | text | NOT NULL |  |  | CREATE |
| 8 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000001 |

- **Primary key:** `PRIMARY KEY (tenant_id, key_code, version_no, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, key_code, version_no) REFERENCES finance.allocation_key(tenant_id, key_code, version_no)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `finance.allocation_key_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of finance.allocation_key.status (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-005 |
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

### `finance.allocation_key_weight`

| Attribute | Value |
| --- | --- |
| Purpose | Weight per target (cost centre or scheme) in one cost-allocation key version; fixed weights must add up to 1 when the version is submitted *(source: written for DBE-001 from the DDL)* |
| First created in | DDL-005 |
| Time model | MU *(rows of a parent record, changeable only while the parent is in its open state (rule T9))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | FINANCE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `key_code` | text | NOT NULL |  |  | OPS_SPLIT |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `target_code` | text | NOT NULL |  |  | ALPHA_LC |
| 5 | `weight` | numeric(12,8) | NOT NULL |  |  | 0.60000000 |

- **Primary key:** `PRIMARY KEY (tenant_id, key_code, version_no, target_code)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, key_code, version_no) REFERENCES finance.allocation_key(tenant_id, key_code, version_no)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 1 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_parent_state_guard`

### `finance.allocation_result`

| Attribute | Value |
| --- | --- |
| Purpose | Allocation runs and results *(source: DA-001 §4.21)* |
| First created in | DDL-005 |
| Time model | IO *(insert-only trigger (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | FINANCE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `calc_run_id` | uuid | NOT NULL |  |  | d5000000-0000-0000-0000-000000003301 |
| 3 | `result_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 0e2ab628-80cb-41ac-8023-5f3d8f422740 |
| 4 | `source_cost_centre_code` | text | NOT NULL |  |  | CC-OPS |
| 5 | `target_kind` | text | NOT NULL |  |  | SCHEME |
| 6 | `target_code` | text | NOT NULL |  |  | ALPHA_LC |
| 7 | `scheme_id` | uuid | null |  |  | 30000000-0000-0000-0000-000000000001 |
| 8 | `amount` | numeric(24,4) | NOT NULL |  |  | 60000.0000 |
| 9 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:06.137009+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, calc_run_id, result_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, calc_run_id) REFERENCES finance.calc_run(tenant_id, calc_run_id)`; `FOREIGN KEY (tenant_id, scheme_id) REFERENCES product.scheme(tenant_id, scheme_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 2 (see the DDL)
- **Triggers (rules enforced in the database):** `finance.tg_result_run`, `platform.tg_immutable`

### `finance.aum_bridge_result`

| Attribute | Value |
| --- | --- |
| Purpose | AUM bridge results *(source: DA-001 §4.21)* |
| First created in | DDL-005 |
| Time model | IO *(insert-only trigger (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `period_month` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | FINANCE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `period_month` | date | NOT NULL |  |  | 2026-11-01 |
| 3 | `scheme_id` | uuid | NOT NULL |  |  | 30000000-0000-0000-0000-000000000001 |
| 4 | `plan_id` | uuid | NOT NULL |  |  | 31000000-0000-0000-0000-000000000001 |
| 5 | `channel_code` | text | NOT NULL | `'*'::text` |  | * |
| 6 | `calc_run_id` | uuid | NOT NULL |  |  | d5000000-0000-0000-0000-000000003302 |
| 7 | `opening_aum` | numeric(26,4) | NOT NULL |  |  | 1000000000.0000 |
| 8 | `net_flows` | numeric(26,4) | NOT NULL |  |  | 25000000.0000 |
| 9 | `other_movements` | numeric(26,4) | NOT NULL | `0` |  | -1000000.0000 |
| 10 | `market_movement` | numeric(26,4) | NOT NULL |  |  | 11500000.0000 |
| 11 | `closing_aum` | numeric(26,4) | NOT NULL |  |  | 1035500000.0000 |
| 12 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:06.138243+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, period_month, scheme_id, plan_id, channel_code, calc_run_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, calc_run_id) REFERENCES finance.calc_run(tenant_id, calc_run_id)`; `FOREIGN KEY (tenant_id, plan_id) REFERENCES product.plan(tenant_id, plan_id)`; `FOREIGN KEY (tenant_id, scheme_id) REFERENCES product.scheme(tenant_id, scheme_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 1 (see the DDL)
- **Triggers (rules enforced in the database):** `finance.tg_result_run`, `platform.tg_immutable`

### `finance.board_pack`

| Attribute | Value |
| --- | --- |
| Purpose | Board packs and commentary versions *(source: DA-001 §4.21)* |
| First created in | DDL-005 |
| Time model | VR *(frozen-version trigger; its status is a state machine (rule T6))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `period_month` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | FINANCE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `pack_id` | uuid | NOT NULL |  |  | d5000000-0000-0000-0000-000000003401 |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `period_month` | date | NOT NULL |  |  | 2026-11-01 |
| 5 | `period_version_no` | integer | NOT NULL |  |  | 1 |
| 6 | `document_id` | uuid | NOT NULL |  |  | d5000000-0000-0000-0000-0000000000d6 |
| 7 | `status` | text | NOT NULL | `'DRAFT'::text` |  | DRAFT |
| 8 | `maker_user_id` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000007 |
| 9 | `approved_by` | uuid | null |  |  | NULL |
| 10 | `approved_at` | timestamp with time zone | null |  |  | NULL |
| 11 | `approval_request_id` | uuid | null |  |  | NULL |
| 12 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:06.144861+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, pack_id, version_no)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`; `FOREIGN KEY (tenant_id, period_month, period_version_no) REFERENCES finance.management_period(tenant_id, period_month, version_no)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 2 (see the DDL)
- **Triggers (rules enforced in the database):** `finance.tg_board_pack_closed`, `platform.tg_set_actor`, `platform.tg_set_checker`, `platform.tg_set_once`, `platform.tg_state_history`, `platform.tg_state_machine`, `platform.tg_vr_frozen`

### `finance.board_pack_commentary`

| Attribute | Value |
| --- | --- |
| Purpose | Commentary per section of one board-pack version, with its author and whether an AI assistant drafted it; rows change only while the version is `DRAFT` *(source: written for DBE-001 from the DDL)* |
| First created in | DDL-005 |
| Time model | MU *(rows of a parent record, changeable only while the parent is in its open state (rule T9))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | FINANCE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `pack_id` | uuid | NOT NULL |  |  | d5000000-0000-0000-0000-000000003401 |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `section_code` | text | NOT NULL |  |  | PNL |
| 5 | `commentary` | text | NOT NULL |  |  | Revenue up on higher AUM |
| 6 | `ai_drafted` | boolean | NOT NULL | `false` |  | true |
| 7 | `author_user_id` | uuid | null |  |  | 10000000-0000-0000-0000-000000000007 |
| 8 | `written_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:06.158432+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, pack_id, version_no, section_code)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, pack_id, version_no) REFERENCES finance.board_pack(tenant_id, pack_id, version_no)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 2 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_parent_state_guard`, `platform.tg_set_person`

### `finance.board_pack_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `finance.board_pack` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-005 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | FINANCE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `pack_id` | uuid | NOT NULL |  |  | d5000000-0000-0000-0000-000000003401 |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:06.157317+05:30 |
| 5 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 6 | `to_state` | text | NOT NULL |  |  | DRAFT |
| 7 | `cause` | text | NOT NULL |  |  | CREATE |
| 8 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000007 |

- **Primary key:** `PRIMARY KEY (tenant_id, pack_id, version_no, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, pack_id, version_no) REFERENCES finance.board_pack(tenant_id, pack_id, version_no)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `finance.board_pack_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of finance.board_pack.status (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-005 |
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

### `finance.budget_line`

| Attribute | Value |
| --- | --- |
| Purpose | Budget versions and lines *(source: DA-001 §4.21)* |
| First created in | DDL-005 |
| Time model | VR *(rows of a parent record, changeable only while the parent is in its open state (rule T9))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `period_month` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | FINANCE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `budget_id` | uuid | NOT NULL |  |  | d5000000-0000-0000-0000-000000003501 |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `line_no` | integer | NOT NULL |  |  | 1 |
| 5 | `cost_centre_code` | text | NOT NULL |  |  | CC-OPS |
| 6 | `account_code` | text | NOT NULL |  |  | 6100 |
| 7 | `period_month` | date | NOT NULL |  |  | 2027-04-01 |
| 8 | `amount` | numeric(24,4) | NOT NULL |  |  | 120000.0000 |

- **Primary key:** `PRIMARY KEY (tenant_id, budget_id, version_no, line_no)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, budget_id, version_no) REFERENCES finance.budget_version(tenant_id, budget_id, version_no)`
- **Unique and exclusion constraints:** `UNIQUE (tenant_id, budget_id, version_no, cost_centre_code, account_code, period_month)`
- **Other indexes:** none
- **Check constraints:** 2 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_parent_state_guard`

### `finance.budget_version`

| Attribute | Value |
| --- | --- |
| Purpose | Budget versions and lines *(source: DA-001 §4.21)* |
| First created in | DDL-005 |
| Time model | VR *(frozen-version trigger; its status is a state machine (rule T6))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | FINANCE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `budget_id` | uuid | NOT NULL |  |  | d5000000-0000-0000-0000-000000003501 |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `fiscal_year` | smallint | NOT NULL |  |  | 2027 |
| 5 | `name` | text | NOT NULL |  |  | FY27 budget |
| 6 | `status` | text | NOT NULL | `'DRAFT'::text` |  | PENDING_APPROVAL |
| 7 | `maker_user_id` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000001 |
| 8 | `approved_by` | uuid | null |  |  | NULL |
| 9 | `approved_at` | timestamp with time zone | null |  |  | NULL |
| 10 | `approval_request_id` | uuid | null |  |  | NULL |
| 11 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:06.166126+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, budget_id, version_no)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING btree (tenant_id WITH =, budget_id WITH =) WHERE ((status = 'APPROVED'::text)) DEFERRABLE INITIALLY DEFERRED`
- **Other indexes:** none
- **Check constraints:** 3 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_set_actor`, `platform.tg_set_checker`, `platform.tg_set_once`, `platform.tg_state_history`, `platform.tg_state_machine`, `platform.tg_vr_frozen`

### `finance.budget_version_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `finance.budget_version` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-005 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | FINANCE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `budget_id` | uuid | NOT NULL |  |  | d5000000-0000-0000-0000-000000003501 |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:06.168074+05:30 |
| 5 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 6 | `to_state` | text | NOT NULL |  |  | DRAFT |
| 7 | `cause` | text | NOT NULL |  |  | CREATE |
| 8 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000001 |

- **Primary key:** `PRIMARY KEY (tenant_id, budget_id, version_no, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, budget_id, version_no) REFERENCES finance.budget_version(tenant_id, budget_id, version_no)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `finance.budget_version_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of finance.budget_version.status (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-005 |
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

### `finance.calc_run`

| Attribute | Value |
| --- | --- |
| Purpose | FE-08 calculation runs (engine run, M13): allocation, revenue and AUM bridge.  DA-001 names only finance.allocation_run; revenue_result and aum_bridge_result also carry a run, so one run table with a run kind serves all three (§11).  An ALLOCATION run names an allocation key version that is APPROVED and in force for the month when the run is requested (a missing key blocks the run, FR-D15-016); inputs never change once the run started (platform.tg_run_fixed). (NEW) -> REQUESTED -> RUNNING -> COMPLETED \| FAILED;  COMPLETED -> SUPERSEDED One COMPLETED run per kind and month.  A re-run (run_no > 1) supersedes a COMPLETED run of the same kind and month; when it completes, the old run becomes SUPERSEDED in the same transaction, and SUPERSEDED is reached only that way (review STEP-16e round 1, finding 5). *(source: comment above the table in DDL-005)* |
| First created in | DDL-005 |
| Time model | SM *(state-machine trigger (rule T7))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `period_month` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | FINANCE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `calc_run_id` | uuid | NOT NULL | `gen_random_uuid()` |  | d5000000-0000-0000-0000-000000003302 |
| 3 | `run_kind` | text | NOT NULL |  |  | AUM_BRIDGE |
| 4 | `period_month` | date | NOT NULL |  |  | 2026-11-01 |
| 5 | `run_no` | integer | NOT NULL | `1` |  | 1 |
| 6 | `supersedes_run_id` | uuid | null |  |  | NULL |
| 7 | `key_code` | text | null |  |  | NULL |
| 8 | `key_version_no` | integer | null |  |  | NULL |
| 9 | `input_manifest` | jsonb | NOT NULL |  |  | {"nav":"n-11"} |
| 10 | `engine_version` | text | NOT NULL |  |  | FE-08@0.1.0 |
| 11 | `state` | text | NOT NULL | `'REQUESTED'::text` |  | RUNNING |
| 12 | `status_reason` | text | null |  |  | NULL |
| 13 | `requested_by` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000001 |
| 14 | `started_at` | timestamp with time zone | null |  |  | 2026-12-12T20:25:06.122795+05:30 |
| 15 | `finished_at` | timestamp with time zone | null |  |  | NULL |
| 16 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:06.122795+05:30 |
| 17 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:06.122795+05:30 |
| 18 | `row_version` | integer | NOT NULL | `1` |  | 2 |

- **Primary key:** `PRIMARY KEY (tenant_id, calc_run_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, key_code, key_version_no) REFERENCES finance.allocation_key(tenant_id, key_code, version_no)`; `FOREIGN KEY (tenant_id, supersedes_run_id) REFERENCES finance.calc_run(tenant_id, calc_run_id)`
- **Unique and exclusion constraints:** `UNIQUE (tenant_id, run_kind, period_month, run_no)`; `EXCLUDE USING btree (tenant_id WITH =, run_kind WITH =, period_month WITH =) WHERE ((state = 'COMPLETED'::text)) DEFERRABLE INITIALLY DEFERRED`
- **Other indexes:** none
- **Check constraints:** 10 (see the DDL)
- **Triggers (rules enforced in the database):** `finance.tg_calc_run_key`, `finance.tg_calc_run_supersede`, `platform.tg_bump_version`, `platform.tg_run_fixed`, `platform.tg_set_actor`, `platform.tg_state_history`, `platform.tg_state_machine`

### `finance.calc_run_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `finance.calc_run` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-005 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | FINANCE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `calc_run_id` | uuid | NOT NULL |  |  | d5000000-0000-0000-0000-000000003301 |
| 3 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:06.132389+05:30 |
| 4 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 5 | `to_state` | text | NOT NULL |  |  | REQUESTED |
| 6 | `cause` | text | NOT NULL |  |  | CREATE |
| 7 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000001 |

- **Primary key:** `PRIMARY KEY (tenant_id, calc_run_id, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, calc_run_id) REFERENCES finance.calc_run(tenant_id, calc_run_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `finance.calc_run_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of finance.calc_run.state (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-005 |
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

### `finance.erp_export`

| Attribute | Value |
| --- | --- |
| Purpose | Exports to the corporate ERP with control totals *(source: DA-001 §4.21)* |
| First created in | DDL-005 |
| Time model | IO *(insert-only trigger (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `period_month` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | FINANCE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `export_id` | uuid | NOT NULL | `gen_random_uuid()` |  | d5000000-0000-0000-0000-000000003201 |
| 3 | `period_month` | date | NOT NULL |  |  | 2026-11-01 |
| 4 | `export_seq` | integer | NOT NULL |  |  | 1 |
| 5 | `is_final` | boolean | NOT NULL |  |  | false |
| 6 | `control_amount` | numeric(26,4) | NOT NULL |  |  | 150000.0000 |
| 7 | `control_record_count` | integer | NOT NULL |  |  | 2 |
| 8 | `load_run_id` | uuid | null |  |  | d5000000-0000-0000-0000-000000003101 |
| 9 | `source_system` | text | NOT NULL | `'AMC_OS_MANUAL'::text` |  | ERP |
| 10 | `source_record_ref` | text | null |  |  | EXP-1 |
| 11 | `source_as_of` | timestamp with time zone | null |  |  | NULL |
| 12 | `licence_tag` | text | null |  |  | NULL |
| 13 | `data_classification` | text | NOT NULL | `'INTERNAL'::text` |  | INTERNAL |
| 14 | `approval_request_id` | uuid | null |  |  | NULL |

- **Primary key:** `PRIMARY KEY (tenant_id, export_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, load_run_id) REFERENCES finance.load_run(tenant_id, load_run_id)`
- **Unique and exclusion constraints:** `UNIQUE (tenant_id, export_id, period_month)`; `UNIQUE (tenant_id, period_month, export_seq)`
- **Other indexes:** none
- **Check constraints:** 6 (see the DDL)
- **Triggers (rules enforced in the database):** `finance.tg_erp_export_seq`, `platform.tg_immutable`, `platform.tg_load_run_open`

### `finance.erp_export_check`

| Attribute | Value |
| --- | --- |
| Purpose | Control-total check of each export (FR-D15-012): empty difference and count gap when the loaded rows match the ERP's totals.  security_invoker: the reader's row-level security applies. *(source: comment above the table in DDL-005)* |
| First created in | DDL-005 |
| Time model | DER *(view (rule T1))* |
| Tenant ownership | view over tenant tables (row-level security of the base tables applies) |
| Effective date | business date: `period_month` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | FINANCE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | — *(view: rows are audited in their base tables (rule U4))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | null |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `export_id` | uuid | null |  |  | d5000000-0000-0000-0000-000000003201 |
| 3 | `period_month` | date | null |  |  | 2026-11-01 |
| 4 | `export_seq` | integer | null |  |  | 1 |
| 5 | `control_amount` | numeric(26,4) | null |  |  | 150000.0000 |
| 6 | `control_record_count` | integer | null |  |  | 2 |
| 7 | `loaded_amount` | numeric | null |  |  | 0 |
| 8 | `loaded_record_count` | bigint | null |  |  | 0 |
| 9 | `difference` | numeric | null |  |  | 150000.0000 |

### `finance.expense_actual`

| Attribute | Value |
| --- | --- |
| Purpose | Operating-expense actuals by account and cost centre (from ERP, with provenance) *(source: DA-001 §4.21)* |
| First created in | DDL-005 |
| Time model | IO *(insert-only trigger (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `period_month` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | FINANCE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `period_month` | date | NOT NULL |  |  | 2026-11-01 |
| 3 | `expense_id` | uuid | NOT NULL | `gen_random_uuid()` |  | a2bf37f0-ee20-4010-8eee-aa77e4094776 |
| 4 | `export_id` | uuid | NOT NULL |  |  | d5000000-0000-0000-0000-000000003202 |
| 5 | `account_code` | text | NOT NULL |  |  | 6100 |
| 6 | `cost_centre_code` | text | NOT NULL |  |  | CC-OPS |
| 7 | `amount` | numeric(24,4) | NOT NULL |  |  | 100000.0000 |
| 8 | `load_run_id` | uuid | null |  |  | d5000000-0000-0000-0000-000000003101 |
| 9 | `source_system` | text | NOT NULL | `'AMC_OS_MANUAL'::text` |  | ERP |
| 10 | `source_record_ref` | text | null |  |  | L1 |
| 11 | `source_as_of` | timestamp with time zone | null |  |  | NULL |
| 12 | `licence_tag` | text | null |  |  | NULL |
| 13 | `data_classification` | text | NOT NULL | `'INTERNAL'::text` |  | INTERNAL |
| 14 | `approval_request_id` | uuid | null |  |  | NULL |

- **Primary key:** `PRIMARY KEY (tenant_id, period_month, expense_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, export_id, period_month) REFERENCES finance.erp_export(tenant_id, export_id, period_month)`; `FOREIGN KEY (tenant_id, load_run_id) REFERENCES finance.load_run(tenant_id, load_run_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 3 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`, `platform.tg_load_run_open`

### `finance.forecast_accuracy`

| Attribute | Value |
| --- | --- |
| Purpose | Forecast against actual per month and driver for one finance-forecast version; error = actual − forecast (insert-only) *(source: written for DBE-001 from the DDL)* |
| First created in | DDL-005 |
| Time model | IO *(insert-only trigger (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `period_month` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | FINANCE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `forecast_id` | uuid | NOT NULL |  |  | d5000000-0000-0000-0000-000000003601 |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `period_month` | date | NOT NULL |  |  | 2026-11-01 |
| 5 | `driver_code` | text | NOT NULL |  |  | AUM |
| 6 | `forecast_value` | numeric(30,10) | NOT NULL |  |  | 100.0000000000 |
| 7 | `actual_value` | numeric(30,10) | NOT NULL |  |  | 98.0000000000 |
| 8 | `error_value` | numeric(30,10) | NOT NULL |  |  | -2.0000000000 |
| 9 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:06.178206+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, forecast_id, version_no, period_month, driver_code)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, forecast_id, version_no) REFERENCES finance.forecast_version(tenant_id, forecast_id, version_no)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 2 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_cites_version`, `platform.tg_immutable`

### `finance.forecast_version`

| Attribute | Value |
| --- | --- |
| Purpose | Forecast versions and accuracy records *(source: DA-001 §4.21)* |
| First created in | DDL-005 |
| Time model | VR *(frozen-version trigger; its status is a state machine (rule T6))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | FINANCE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `forecast_id` | uuid | NOT NULL |  |  | d5000000-0000-0000-0000-000000003601 |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `name` | text | NOT NULL |  |  | AUM forecast |
| 5 | `forecast_kind` | text | NOT NULL |  |  | AUM |
| 6 | `method` | text | NOT NULL |  |  | DRIVER_BASED |
| 7 | `model_ref` | text | null |  |  | NULL |
| 8 | `status` | text | NOT NULL | `'DRAFT'::text` |  | APPROVED |
| 9 | `maker_user_id` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000001 |
| 10 | `approved_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000007 |
| 11 | `approved_at` | timestamp with time zone | null |  |  | 2026-12-12T20:25:06.177308+05:30 |
| 12 | `approval_request_id` | uuid | null |  |  | d5000000-0000-0000-0000-0000000000d9 |
| 13 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:06.166126+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, forecast_id, version_no)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_set_actor`, `platform.tg_set_checker`, `platform.tg_set_once`, `platform.tg_state_history`, `platform.tg_state_machine`, `platform.tg_vr_frozen`

### `finance.forecast_version_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `finance.forecast_version` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-005 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | FINANCE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `forecast_id` | uuid | NOT NULL |  |  | d5000000-0000-0000-0000-000000003601 |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:06.173518+05:30 |
| 5 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 6 | `to_state` | text | NOT NULL |  |  | DRAFT |
| 7 | `cause` | text | NOT NULL |  |  | CREATE |
| 8 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000001 |

- **Primary key:** `PRIMARY KEY (tenant_id, forecast_id, version_no, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, forecast_id, version_no) REFERENCES finance.forecast_version(tenant_id, forecast_id, version_no)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `finance.forecast_version_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of finance.forecast_version.status (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-005 |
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

### `finance.load_run`

| Attribute | Value |
| --- | --- |
| Purpose | Provenance of ERP loads *(source: DA-001 §4.21)* |
| First created in | DDL-005 |
| Time model | MU *(no insert-only, state or version trigger (rule T10); DA-001 §4.21 says IO — see DBE-001 §7)* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `business_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | RAW_INBOUND — period **[VAL — REG-001]** *(provenance or raw inbound / outbound file (rule R4))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `load_run_id` | uuid | NOT NULL | `gen_random_uuid()` |  | d5000000-0000-0000-0000-000000003101 |
| 3 | `inbound_file_id` | uuid | null |  |  | d5000000-0000-0000-0000-000000003f01 |
| 4 | `message_session_ref` | text | null |  |  | NULL |
| 5 | `adapter_name` | text | NOT NULL |  |  | erp_opex |
| 6 | `adapter_version` | text | NOT NULL |  |  | 1.0.0 |
| 7 | `canonical_family` | text | NOT NULL |  |  | CORPORATE_ERP |
| 8 | `business_date` | date | NOT NULL |  |  | 2026-12-01 |
| 9 | `started_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:06.115631+05:30 |
| 10 | `finished_at` | timestamp with time zone | null |  |  | NULL |
| 11 | `rows_loaded` | integer | null |  |  | NULL |
| 12 | `rows_quarantined` | integer | null |  |  | NULL |
| 13 | `status` | text | NOT NULL | `'RUNNING'::text` |  | RUNNING |

- **Primary key:** `PRIMARY KEY (tenant_id, load_run_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_load_run_guard`

### `finance.management_period`

| Attribute | Value |
| --- | --- |
| Purpose | Management period close and restatement versions (WF-040) *(source: DA-001 §4.21)* |
| First created in | DDL-005 |
| Time model | SM *(state-machine trigger (rule T7))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `period_month` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | FINANCE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `period_month` | date | NOT NULL |  |  | 2026-11-01 |
| 3 | `version_no` | integer | NOT NULL |  |  | 2 |
| 4 | `state` | text | NOT NULL | `'OPEN'::text` |  | CLOSED |
| 5 | `restatement_reason` | text | null |  |  | D10 reopened November for a late accrual |
| 6 | `is_provisional` | boolean | NOT NULL | `false` |  | false |
| 7 | `provisional_reason` | text | null |  |  | NULL |
| 8 | `input_manifest` | jsonb | null |  |  | {"d10":"acc-run-11b"} |
| 9 | `created_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000001 |
| 10 | `created_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:06.159225+05:30 |
| 11 | `submitted_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000001 |
| 12 | `submitted_at` | timestamp with time zone | null |  |  | 2026-12-12T20:25:06.161534+05:30 |
| 13 | `closed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000007 |
| 14 | `closed_at` | timestamp with time zone | null |  |  | 2026-12-12T20:25:06.162663+05:30 |
| 15 | `approval_request_id` | uuid | null |  |  | d5000000-0000-0000-0000-0000000000d7 |
| 16 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:06.144861+05:30 |
| 17 | `row_version` | integer | NOT NULL | `1` |  | 3 |

- **Primary key:** `PRIMARY KEY (tenant_id, period_month, version_no)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** `btree (tenant_id, period_month) WHERE (state = ANY (ARRAY['OPEN'::text, 'IN_REVIEW'::text]))`
- **Check constraints:** 7 (see the DDL)
- **Triggers (rules enforced in the database):** `finance.tg_management_period_restate`, `finance.tg_management_period_rules`, `platform.tg_bump_version`, `platform.tg_set_actor`, `platform.tg_set_checker`, `platform.tg_set_once`, `platform.tg_state_history`, `platform.tg_state_machine`

### `finance.management_period_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `finance.management_period` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-005 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `period_month` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | FINANCE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `period_month` | date | NOT NULL |  |  | 2026-11-01 |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:06.147257+05:30 |
| 5 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 6 | `to_state` | text | NOT NULL |  |  | OPEN |
| 7 | `cause` | text | NOT NULL |  |  | CREATE |
| 8 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000001 |

- **Primary key:** `PRIMARY KEY (tenant_id, period_month, version_no, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, period_month, version_no) REFERENCES finance.management_period(tenant_id, period_month, version_no)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `finance.management_period_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of finance.management_period.state (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-005 |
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

### `finance.period_check`

| Attribute | Value |
| --- | --- |
| Purpose | The three reconciliations of FR-D15-020, recorded for a period version while it is OPEN or IN_REVIEW (IO): totals, difference (checked) and, for a difference, the explanation. *(source: comment above the table in DDL-005)* |
| First created in | DDL-005 |
| Time model | IO *(insert-only trigger (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `period_month` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | FINANCE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `period_month` | date | NOT NULL |  |  | 2026-11-01 |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `check_code` | text | NOT NULL |  |  | OPEX_VS_ERP |
| 5 | `our_total` | numeric(26,4) | NOT NULL |  |  | 140000.0000 |
| 6 | `source_total` | numeric(26,4) | NOT NULL |  |  | 150000.0000 |
| 7 | `difference` | numeric(26,4) | NOT NULL |  |  | -10000.0000 |
| 8 | `source_ref` | text | NOT NULL |  |  | EXP-2 |
| 9 | `explanation` | text | null |  |  | 10,000 accrual posted in the ERP after export |
| 10 | `recorded_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000001 |
| 11 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:06.150295+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, period_month, version_no, check_code)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, period_month, version_no) REFERENCES finance.management_period(tenant_id, period_month, version_no)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 3 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`, `platform.tg_parent_state_guard`, `platform.tg_set_actor`

### `finance.plan_driver`

| Attribute | Value |
| --- | --- |
| Purpose | Multi-year plans, scenarios and drivers *(source: DA-001 §4.21)* |
| First created in | DDL-005 |
| Time model | VR *(rows of a parent record, changeable only while the parent is in its open state (rule T9))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | FINANCE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `plan_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `driver_code` | text | NOT NULL |  |  | EXAMPLE |
| 5 | `plan_year` | smallint | NOT NULL |  |  | 1 |
| 6 | `driver_value` | numeric(30,10) | NOT NULL |  |  | 1.0000000000 |
| 7 | `unit` | text | NOT NULL |  |  | EXAMPLE |
| 8 | `assumption` | text | NOT NULL |  |  | EXAMPLE |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, plan_id, version_no, driver_code, plan_year)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, plan_id, version_no) REFERENCES finance.plan_version(tenant_id, plan_id, version_no)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 3 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_parent_state_guard`

### `finance.plan_version`

| Attribute | Value |
| --- | --- |
| Purpose | Multi-year plans, scenarios and drivers *(source: DA-001 §4.21)* |
| First created in | DDL-005 |
| Time model | VR *(frozen-version trigger; its status is a state machine (rule T6))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | FINANCE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `plan_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `name` | text | NOT NULL |  |  | EXAMPLE |
| 5 | `scenario_code` | text | NOT NULL |  |  | EXAMPLE |
| 6 | `first_year` | smallint | NOT NULL |  |  | 1 |
| 7 | `horizon_years` | smallint | NOT NULL |  |  | 1 |
| 8 | `status` | text | NOT NULL | `'DRAFT'::text` |  | EXAMPLE |
| 9 | `maker_user_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 10 | `approved_by` | uuid | null |  |  | NULL |
| 11 | `approved_at` | timestamp with time zone | null |  |  | NULL |
| 12 | `approval_request_id` | uuid | null |  |  | NULL |
| 13 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-11-30T10:00:00+00:00 |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, plan_id, version_no)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_set_actor`, `platform.tg_set_checker`, `platform.tg_set_once`, `platform.tg_state_history`, `platform.tg_state_machine`, `platform.tg_vr_frozen`

### `finance.plan_version_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `finance.plan_version` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-005 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | FINANCE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `plan_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |
| 5 | `from_state` | text | NOT NULL |  |  | EXAMPLE |
| 6 | `to_state` | text | NOT NULL |  |  | EXAMPLE |
| 7 | `cause` | text | NOT NULL |  |  | EXAMPLE |
| 8 | `changed_by` | uuid | null |  |  | NULL |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, plan_id, version_no, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, plan_id, version_no) REFERENCES finance.plan_version(tenant_id, plan_id, version_no)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `finance.plan_version_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of finance.plan_version.status (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-005 |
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

### `finance.revenue_result`

| Attribute | Value |
| --- | --- |
| Purpose | Management fee and revenue per scheme and period (FE-08) *(source: DA-001 §4.21)* |
| First created in | DDL-005 |
| Time model | IO *(insert-only trigger (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `period_month` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | FINANCE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `period_month` | date | NOT NULL |  |  | 2026-11-30 |
| 3 | `scheme_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 4 | `plan_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 5 | `calc_run_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 6 | `management_fee_amount` | numeric(24,4) | NOT NULL |  |  | 1.0000 |
| 7 | `other_revenue_amount` | numeric(24,4) | NOT NULL | `0` |  | 1.0000 |
| 8 | `total_revenue_amount` | numeric(24,4) | NOT NULL |  |  | 1.0000 |
| 9 | `source_accrual_ref` | text | NOT NULL |  |  | EXAMPLE |
| 10 | `source_version` | text | NOT NULL |  |  | EXAMPLE |
| 11 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, period_month, scheme_id, plan_id, calc_run_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, calc_run_id) REFERENCES finance.calc_run(tenant_id, calc_run_id)`; `FOREIGN KEY (tenant_id, plan_id) REFERENCES product.plan(tenant_id, plan_id)`; `FOREIGN KEY (tenant_id, scheme_id) REFERENCES product.scheme(tenant_id, scheme_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 1 (see the DDL)
- **Triggers (rules enforced in the database):** `finance.tg_result_run`, `platform.tg_immutable`

### `finance.scheme_expense_borne`

| Attribute | Value |
| --- | --- |
| Purpose | Scheme expenses borne by the AMC *(source: DA-001 §4.21)* |
| First created in | DDL-005 |
| Time model | IO *(insert-only trigger (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `period_month` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | FINANCE_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `period_month` | date | NOT NULL |  |  | 2026-11-01 |
| 3 | `scheme_id` | uuid | NOT NULL |  |  | 30000000-0000-0000-0000-000000000001 |
| 4 | `expense_code` | text | NOT NULL |  |  | TER_EXCESS |
| 5 | `version_no` | integer | NOT NULL |  |  | 1 |
| 6 | `amount` | numeric(24,4) | NOT NULL |  |  | 5000.0000 |
| 7 | `reason` | text | NOT NULL |  |  | above TER cap |
| 8 | `source_module` | text | NOT NULL |  |  | D10 |
| 9 | `source_ref` | text | NOT NULL |  |  | acc-1 |
| 10 | `approval_request_id` | uuid | NOT NULL |  |  | d5000000-0000-0000-0000-0000000000d2 |
| 11 | `recorded_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000007 |
| 12 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:06.120753+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, period_month, scheme_id, expense_code, version_no)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, scheme_id) REFERENCES product.scheme(tenant_id, scheme_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `finance.tg_scheme_expense_version`, `platform.tg_immutable`, `platform.tg_set_actor`

## analytics

### `analytics.access_request`

| Attribute | Value |
| --- | --- |
| Purpose | Access requests and grants to datasets *(source: DA-001 §4.22)* |
| First created in | DDL-005 |
| Time model | SM *(state-machine trigger (rule T7))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `expires_on` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | ANALYTICS_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `request_id` | uuid | NOT NULL | `gen_random_uuid()` |  | d5000000-0000-0000-0000-000000004201 |
| 3 | `dataset_code` | text | NOT NULL |  |  | curated.daily_flows |
| 4 | `requester_user_id` | uuid | null |  |  | 10000000-0000-0000-0000-000000000001 |
| 5 | `purpose` | text | NOT NULL |  |  | month-end analysis |
| 6 | `expires_on` | date | NOT NULL |  |  | 2027-03-31 |
| 7 | `state` | text | NOT NULL | `'REQUESTED'::text` |  | APPROVED |
| 8 | `decided_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000006 |
| 9 | `decided_at` | timestamp with time zone | null |  |  | 2026-12-12T20:25:06.221126+05:30 |
| 10 | `approval_request_id` | uuid | null |  |  | d5000000-0000-0000-0000-0000000000e5 |
| 11 | `state_reason` | text | null |  |  | NULL |
| 12 | `created_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:06.216798+05:30 |
| 13 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:06.207827+05:30 |
| 14 | `row_version` | integer | NOT NULL | `1` |  | 2 |

- **Primary key:** `PRIMARY KEY (tenant_id, request_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 3 (see the DDL)
- **Triggers (rules enforced in the database):** `analytics.tg_access_request_rules`, `platform.tg_bump_version`, `platform.tg_fixed_except`, `platform.tg_human_moves`, `platform.tg_set_actor`, `platform.tg_set_checker`, `platform.tg_set_once`, `platform.tg_state_history`, `platform.tg_state_machine`

### `analytics.access_request_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `analytics.access_request` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-005 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | ANALYTICS_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `request_id` | uuid | NOT NULL |  |  | d5000000-0000-0000-0000-000000004201 |
| 3 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:06.218462+05:30 |
| 4 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 5 | `to_state` | text | NOT NULL |  |  | REQUESTED |
| 6 | `cause` | text | NOT NULL |  |  | CREATE |
| 7 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000001 |

- **Primary key:** `PRIMARY KEY (tenant_id, request_id, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, request_id) REFERENCES analytics.access_request(tenant_id, request_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `analytics.access_request_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of analytics.access_request.state (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-005 |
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

### `analytics.catalogue_entry`

| Attribute | Value |
| --- | --- |
| Purpose | Catalogue entries (description, columns, links) *(source: DA-001 §4.22)* |
| First created in | DDL-005 |
| Time model | VR *(frozen-version trigger; its status is a state machine (rule T6))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | ANALYTICS_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `entry_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `dataset_code` | text | NOT NULL |  |  | EXAMPLE |
| 5 | `title` | text | NOT NULL |  |  | EXAMPLE |
| 6 | `description` | text | NOT NULL |  |  | EXAMPLE |
| 7 | `links` | text[] | NOT NULL | `'{}'::text[]` |  | {} |
| 8 | `status` | text | NOT NULL | `'DRAFT'::text` |  | EXAMPLE |
| 9 | `maker_user_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 10 | `approved_by` | uuid | null |  |  | NULL |
| 11 | `approved_at` | timestamp with time zone | null |  |  | NULL |
| 12 | `approval_request_id` | uuid | null |  |  | NULL |
| 13 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-11-30T10:00:00+00:00 |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, entry_id, version_no)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING btree (tenant_id WITH =, entry_id WITH =) WHERE ((status = 'APPROVED'::text)) DEFERRABLE INITIALLY DEFERRED`
- **Other indexes:** none
- **Check constraints:** 2 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_set_actor`, `platform.tg_set_checker`, `platform.tg_set_once`, `platform.tg_state_history`, `platform.tg_state_machine`, `platform.tg_vr_frozen`

### `analytics.catalogue_entry_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `analytics.catalogue_entry` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-005 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | ANALYTICS_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `entry_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |
| 5 | `from_state` | text | NOT NULL |  |  | EXAMPLE |
| 6 | `to_state` | text | NOT NULL |  |  | EXAMPLE |
| 7 | `cause` | text | NOT NULL |  |  | EXAMPLE |
| 8 | `changed_by` | uuid | null |  |  | NULL |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, entry_id, version_no, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, entry_id, version_no) REFERENCES analytics.catalogue_entry(tenant_id, entry_id, version_no)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `analytics.catalogue_entry_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of analytics.catalogue_entry.status (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-005 |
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

### `analytics.commission_break_open`

| Attribute | Value |
| --- | --- |
| Purpose | Approved or paid commission runs with a commission break above tolerance still open in Operations (DA-001 §11, FR-D14-022, EA-003 B2). Empty when none. *(source: table comment in the DDL)* |
| First created in | DDL-005 |
| Time model | DER *(view (rule T1))* |
| Tenant ownership | view over tenant tables (row-level security of the base tables applies) |
| Effective date | business date: `period_month` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | ANALYTICS_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | — *(view: rows are audited in their base tables (rule U4))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | null |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `run_id` | uuid | null |  |  | d5000000-0000-0000-0000-000000002003 |
| 3 | `period_month` | date | null |  |  | 2026-11-01 |
| 4 | `run_status` | text | null |  |  | PAID |
| 5 | `comparison_id` | uuid | null |  |  | 4866f7d5-1ed4-44ff-aab4-c141fc08b2e8 |
| 6 | `distributor_id` | uuid | null |  |  | d5000000-0000-0000-0000-000000000d01 |
| 7 | `plan_id` | uuid | null |  |  | 31000000-0000-0000-0000-000000000001 |
| 8 | `difference` | numeric(24,4) | null |  |  | 10.0000 |
| 9 | `break_id` | uuid | null |  |  | d5000000-0000-0000-0000-0000000000c5 |
| 10 | `break_status` | text | null |  |  | NULL |
| 11 | `issue` | text | null |  |  | BREAK_NOT_FOUND |

### `analytics.commission_payment_mismatch`

| Attribute | Value |
| --- | --- |
| Purpose | Commission payment files whose approval request is missing, not approved, for another object or has fewer than two approvers (DA-001 §11, SOD-07, EA-003 B2). Empty when all match. *(source: table comment in the DDL)* |
| First created in | DDL-005 |
| Time model | DER *(view (rule T1))* |
| Tenant ownership | view over tenant tables (row-level security of the base tables applies) |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | ANALYTICS_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | — *(view: rows are audited in their base tables (rule U4))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | null |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `payment_file_id` | uuid | null |  |  | d5000000-0000-0000-0000-000000002401 |
| 3 | `run_id` | uuid | null |  |  | d5000000-0000-0000-0000-000000002003 |
| 4 | `approval_request_id` | uuid | null |  |  | d5000000-0000-0000-0000-0000000000c8 |
| 5 | `business_status` | text | null |  |  | PAID |
| 6 | `issue` | text | null |  |  | REQUEST_NOT_FOUND |
| 7 | `workflow_status` | text | null |  |  | NULL |

### `analytics.dataset`

| Attribute | Value |
| --- | --- |
| Purpose | Dataset register: owner, classification, retention class, purpose tags, licence tag *(source: DA-001 §4.22)* |
| First created in | DDL-005 |
| Time model | VR *(frozen-version trigger; its status is a state machine (rule T6))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | ANALYTICS_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `dataset_code` | text | NOT NULL |  |  | curated.other |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `description` | text | NOT NULL |  |  | Other |
| 5 | `owner_user_id` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000006 |
| 6 | `classification` | text | NOT NULL |  |  | INTERNAL |
| 7 | `retention_class_code` | text | NOT NULL |  |  | LONG |
| 8 | `purpose_tags` | text[] | NOT NULL | `'{}'::text[]` |  | [] |
| 9 | `licence_tag` | text | null |  |  | NULL |
| 10 | `status` | text | NOT NULL | `'DRAFT'::text` |  | DRAFT |
| 11 | `maker_user_id` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000001 |
| 12 | `approved_by` | uuid | null |  |  | NULL |
| 13 | `approved_at` | timestamp with time zone | null |  |  | NULL |
| 14 | `approval_request_id` | uuid | null |  |  | NULL |
| 15 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:06.179356+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, dataset_code, version_no)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING btree (tenant_id WITH =, dataset_code WITH =) WHERE ((status = 'APPROVED'::text)) DEFERRABLE INITIALLY DEFERRED`
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_set_actor`, `platform.tg_set_checker`, `platform.tg_set_once`, `platform.tg_state_history`, `platform.tg_state_machine`, `platform.tg_vr_frozen`

### `analytics.dataset_certification`

| Attribute | Value |
| --- | --- |
| Purpose | Certification state per dataset and date *(source: DA-001 §4.22)* |
| First created in | DDL-005 |
| Time model | SM *(state-machine trigger (rule T7))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `business_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | ANALYTICS_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `dataset_code` | text | NOT NULL |  |  | curated.daily_flows |
| 3 | `business_date` | date | NOT NULL |  |  | 2026-12-01 |
| 4 | `state` | text | NOT NULL | `'PENDING'::text` |  | UNCERTIFIED |
| 5 | `state_reason` | text | null |  |  | blocking rule FLOWS_COMPLETE failed |
| 6 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000006 |
| 7 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:06.207827+05:30 |
| 8 | `row_version` | integer | NOT NULL | `1` |  | 3 |

- **Primary key:** `PRIMARY KEY (tenant_id, dataset_code, business_date)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `analytics.tg_dataset_certification_gate`, `platform.tg_bump_version`, `platform.tg_fixed_except`, `platform.tg_state_history`, `platform.tg_state_machine`

### `analytics.dataset_certification_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `analytics.dataset_certification` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-005 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `business_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | ANALYTICS_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `dataset_code` | text | NOT NULL |  |  | curated.daily_flows |
| 3 | `business_date` | date | NOT NULL |  |  | 2026-12-01 |
| 4 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:06.202709+05:30 |
| 5 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 6 | `to_state` | text | NOT NULL |  |  | PENDING |
| 7 | `cause` | text | NOT NULL |  |  | CREATE |
| 8 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000006 |

- **Primary key:** `PRIMARY KEY (tenant_id, dataset_code, business_date, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, dataset_code, business_date) REFERENCES analytics.dataset_certification(tenant_id, dataset_code, business_date)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `analytics.dataset_certification_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of analytics.dataset_certification.state (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-005 |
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

### `analytics.dataset_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `analytics.dataset` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-005 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | ANALYTICS_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `dataset_code` | text | NOT NULL |  |  | curated.daily_flows |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:06.190848+05:30 |
| 5 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 6 | `to_state` | text | NOT NULL |  |  | DRAFT |
| 7 | `cause` | text | NOT NULL |  |  | CREATE |
| 8 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000001 |

- **Primary key:** `PRIMARY KEY (tenant_id, dataset_code, version_no, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, dataset_code, version_no) REFERENCES analytics.dataset(tenant_id, dataset_code, version_no)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `analytics.dataset_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of analytics.dataset.status (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-005 |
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

### `analytics.dq_exception`

| Attribute | Value |
| --- | --- |
| Purpose | Exceptions raised by failed rules, routed to the owner *(source: DA-001 §4.22)* |
| First created in | DDL-005 |
| Time model | SM *(state-machine trigger (rule T7))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `business_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | ANALYTICS_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `exception_id` | uuid | NOT NULL | `gen_random_uuid()` |  | d5000000-0000-0000-0000-000000004101 |
| 3 | `business_date` | date | NOT NULL |  |  | 2026-12-01 |
| 4 | `result_id` | uuid | NOT NULL |  |  | d5000000-0000-0000-0000-000000004001 |
| 5 | `owner_user_id` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000006 |
| 6 | `state` | text | NOT NULL | `'OPEN'::text` |  | ACCEPTED |
| 7 | `decision_note` | text | null |  |  | market holiday: no flows expected |
| 8 | `decided_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000006 |
| 9 | `decided_at` | timestamp with time zone | null |  |  | 2026-12-12T20:25:06.212194+05:30 |
| 10 | `created_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:06.209442+05:30 |
| 11 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:06.207827+05:30 |
| 12 | `row_version` | integer | NOT NULL | `1` |  | 2 |

- **Primary key:** `PRIMARY KEY (tenant_id, exception_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, business_date, result_id) REFERENCES analytics.dq_result(tenant_id, business_date, result_id)`; `FOREIGN KEY (tenant_id, business_date, result_id) REFERENCES analytics.dq_result_2026(tenant_id, business_date, result_id)`; `FOREIGN KEY (tenant_id, business_date, result_id) REFERENCES analytics.dq_result_2027(tenant_id, business_date, result_id)`; `FOREIGN KEY (tenant_id, business_date, result_id) REFERENCES analytics.dq_result_default(tenant_id, business_date, result_id)`
- **Unique and exclusion constraints:** `UNIQUE (tenant_id, business_date, result_id)`
- **Other indexes:** none
- **Check constraints:** 1 (see the DDL)
- **Triggers (rules enforced in the database):** `analytics.tg_dq_exception_failed`, `platform.tg_bump_version`, `platform.tg_fixed_except`, `platform.tg_set_checker`, `platform.tg_set_once`, `platform.tg_state_history`, `platform.tg_state_machine`

### `analytics.dq_exception_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `analytics.dq_exception` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-005 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | ANALYTICS_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `exception_id` | uuid | NOT NULL |  |  | d5000000-0000-0000-0000-000000004101 |
| 3 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:06.210949+05:30 |
| 4 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 5 | `to_state` | text | NOT NULL |  |  | OPEN |
| 6 | `cause` | text | NOT NULL |  |  | CREATE |
| 7 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000009 |

- **Primary key:** `PRIMARY KEY (tenant_id, exception_id, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, exception_id) REFERENCES analytics.dq_exception(tenant_id, exception_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `analytics.dq_exception_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of analytics.dq_exception.state (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-005 |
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

### `analytics.dq_result`

| Attribute | Value |
| --- | --- |
| Purpose | Result per rule, dataset and business date *(source: DA-001 §4.22)* |
| First created in | DDL-005 |
| Time model | IO *(insert-only, log-shaped (rule T8); IO / LOG split as DA-001)* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `business_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | ANALYTICS_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | RANGE (business_date); 3 partitions in the reference database after the DBT run (partition plan: DBE-002, Step 19) |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `business_date` | date | NOT NULL |  |  | 2026-12-01 |
| 3 | `result_id` | uuid | NOT NULL | `gen_random_uuid()` |  | d5000000-0000-0000-0000-000000004001 |
| 4 | `rule_code` | text | NOT NULL |  |  | FLOWS_COMPLETE |
| 5 | `rule_version_no` | integer | NOT NULL |  |  | 1 |
| 6 | `dataset_code` | text | NOT NULL |  |  | curated.daily_flows |
| 7 | `outcome` | text | NOT NULL |  |  | FAIL |
| 8 | `checked_count` | bigint | NOT NULL |  |  | 0 |
| 9 | `failed_count` | bigint | NOT NULL |  |  | 0 |
| 10 | `pipeline_run_id` | uuid | null |  |  | NULL |
| 11 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:06.200401+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, business_date, result_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, rule_code, rule_version_no, dataset_code) REFERENCES analytics.dq_rule(tenant_id, rule_code, version_no, dataset_code)`
- **Unique and exclusion constraints:** none
- **Other indexes:** `btree (tenant_id, dataset_code, business_date, rule_code, recorded_at)`
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `analytics.tg_dq_result_uncertify`, `platform.tg_cites_version`, `platform.tg_immutable`

### `analytics.dq_rule`

| Attribute | Value |
| --- | --- |
| Purpose | Data-quality rules with severity *(source: DA-001 §4.22)* |
| First created in | DDL-005 |
| Time model | VR *(frozen-version trigger; its status is a state machine (rule T6))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | ANALYTICS_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `rule_code` | text | NOT NULL |  |  | FLOWS_COMPLETE |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `dataset_code` | text | NOT NULL |  |  | curated.daily_flows |
| 5 | `severity` | text | NOT NULL |  |  | BLOCKING |
| 6 | `rule_definition` | jsonb | NOT NULL |  |  | {"check":"row_count>0"} |
| 7 | `description` | text | NOT NULL |  |  | rows present |
| 8 | `status` | text | NOT NULL | `'DRAFT'::text` |  | APPROVED |
| 9 | `maker_user_id` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000001 |
| 10 | `approved_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000006 |
| 11 | `approved_at` | timestamp with time zone | null |  |  | 2026-12-12T20:25:06.19867+05:30 |
| 12 | `approval_request_id` | uuid | null |  |  | d5000000-0000-0000-0000-0000000000e3 |
| 13 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:06.179356+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, rule_code, version_no)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** `UNIQUE (tenant_id, rule_code, version_no, dataset_code)`; `EXCLUDE USING btree (tenant_id WITH =, rule_code WITH =) WHERE ((status = 'APPROVED'::text)) DEFERRABLE INITIALLY DEFERRED`
- **Other indexes:** none
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_set_actor`, `platform.tg_set_checker`, `platform.tg_set_once`, `platform.tg_state_history`, `platform.tg_state_machine`, `platform.tg_vr_frozen`

### `analytics.dq_rule_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `analytics.dq_rule` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-005 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | ANALYTICS_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `rule_code` | text | NOT NULL |  |  | FLOWS_COMPLETE |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:06.193427+05:30 |
| 5 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 6 | `to_state` | text | NOT NULL |  |  | DRAFT |
| 7 | `cause` | text | NOT NULL |  |  | CREATE |
| 8 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000001 |

- **Primary key:** `PRIMARY KEY (tenant_id, rule_code, version_no, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, rule_code, version_no) REFERENCES analytics.dq_rule(tenant_id, rule_code, version_no)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `analytics.dq_rule_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of analytics.dq_rule.status (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-005 |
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

### `analytics.lineage_pointer`

| Attribute | Value |
| --- | --- |
| Purpose | Pointers to lineage records in the lineage store (OpenLineage) *(source: DA-001 §4.22)* |
| First created in | DDL-005 |
| Time model | IO *(insert-only trigger (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | ANALYTICS_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `pointer_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `object_type` | text | NOT NULL |  |  | EXAMPLE |
| 4 | `object_ref` | text | NOT NULL |  |  | EXAMPLE |
| 5 | `lineage_namespace` | text | NOT NULL |  |  | EXAMPLE |
| 6 | `lineage_run_ref` | text | NOT NULL |  |  | EXAMPLE |
| 7 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, pointer_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 1 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`

### `analytics.metric_definition`

| Attribute | Value |
| --- | --- |
| Purpose | Governed metric definitions with certified flag *(source: DA-001 §4.22)* |
| First created in | DDL-000 |
| Time model | VR *(frozen-version trigger; its status is a state machine (rule T6))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `valid_period` (business validity) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | ANALYTICS_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `metric_code` | text | NOT NULL |  |  | net_sales |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `plain_definition` | text | NOT NULL |  |  | Gross sales minus redemptions |
| 5 | `formula_sql` | text | NOT NULL |  |  | select ... |
| 6 | `grain` | text | NOT NULL |  |  | day,scheme |
| 7 | `owner_user_id` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000006 |
| 8 | `valid_period` | daterange | NOT NULL |  |  | [2026-01-01,) |
| 9 | `is_regulatory` | boolean | NOT NULL | `false` |  | false |
| 10 | `status` | text | NOT NULL | `'DRAFT'::text` |  | APPROVED |
| 11 | `maker_user_id` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000001 |
| 12 | `approved_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000006 |
| 13 | `approved_at` | timestamp with time zone | null |  |  | 2026-12-12T20:25:06.185582+05:30 |
| 14 | `approval_request_id` | uuid | null |  |  | d5000000-0000-0000-0000-0000000000e1 |
| 15 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:06.179356+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, metric_code, version_no)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** `EXCLUDE USING gist (tenant_id WITH =, metric_code WITH =, valid_period WITH &&) WHERE ((status = 'APPROVED'::text)) DEFERRABLE INITIALLY DEFERRED`
- **Other indexes:** none
- **Check constraints:** 3 (see the DDL)
- **Triggers (rules enforced in the database):** `analytics.tg_metric_owner_certifies`, `platform.tg_set_actor`, `platform.tg_set_checker`, `platform.tg_set_once`, `platform.tg_state_history`, `platform.tg_state_machine`, `platform.tg_vr_frozen`

### `analytics.metric_definition_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `analytics.metric_definition` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-005 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | ANALYTICS_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `metric_code` | text | NOT NULL |  |  | net_sales |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:06.181463+05:30 |
| 5 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 6 | `to_state` | text | NOT NULL |  |  | DRAFT |
| 7 | `cause` | text | NOT NULL |  |  | CREATE |
| 8 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000001 |

- **Primary key:** `PRIMARY KEY (tenant_id, metric_code, version_no, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, metric_code, version_no) REFERENCES analytics.metric_definition(tenant_id, metric_code, version_no)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `analytics.metric_definition_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of analytics.metric_definition.status (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-005 |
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

### `analytics.mv_daily_aum`

| Attribute | Value |
| --- | --- |
| Purpose | Daily AUM materialised view behind a security-barrier view *(source: DA-001 §4.22)* |
| First created in | DDL-000 |
| Time model | DER *(view (rule T1))* |
| Tenant ownership | materialized view: no row-level security; application roles may not read it |
| Effective date | business date: `nav_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | ANALYTICS_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | — *(view: rows are audited in their base tables (rule U4))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | null |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `scheme_id` | uuid | null |  |  | NULL |
| 3 | `plan_id` | uuid | null |  |  | NULL |
| 4 | `nav_date` | date | null |  |  | NULL |
| 5 | `aum` | numeric(26,4) | null |  |  | 1.0000 |
| 6 | `units_outstanding` | numeric(26,6) | null |  |  | 1.000000 |
| 7 | `nav_per_unit` | numeric(20,6) | null |  |  | 1.000000 |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** none
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** `btree (tenant_id, plan_id, nav_date)`
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** none

### `analytics.order_approval_mismatch`

| Attribute | Value |
| --- | --- |
| Purpose | OMS copies of order approvals that do not match the Workflow module's requests or an approved configuration version (DA-001 §11, EA-003 B2). Empty when all match. *(source: table comment in the DDL)* |
| First created in | DDL-004 |
| Time model | DER *(view (rule T1))* |
| Tenant ownership | view over tenant tables (row-level security of the base tables applies) |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | ANALYTICS_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | — *(view: rows are audited in their base tables (rule U4))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | null |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `order_id` | uuid | null |  |  | d4000000-0000-0000-0000-000000002002 |
| 3 | `order_version` | integer | null |  |  | 1 |
| 4 | `approval_ref_id` | uuid | null |  |  | c3d032ae-918e-4313-a94e-19ba7d06191f |
| 5 | `issue` | text | null |  |  | REQUEST_NOT_FOUND |
| 6 | `oms_decision` | text | null |  |  | APPROVED |
| 7 | `workflow_status` | text | null |  |  | NULL |

### `analytics.order_compliance_mismatch`

| Attribute | Value |
| --- | --- |
| Purpose | OMS copies of compliance outcomes and override decisions that do not match Compliance's own records (DA-001 §11, EA-003 B2). Empty when all match. *(source: table comment in the DDL)* |
| First created in | DDL-003 |
| Time model | DER *(view (rule T1))* |
| Tenant ownership | view over tenant tables (row-level security of the base tables applies) |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | ANALYTICS_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | — *(view: rows are audited in their base tables (rule U4))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | null |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `order_id` | uuid | null |  |  | 70000000-0000-0000-0000-000000000002 |
| 3 | `order_version` | integer | null |  |  | 2 |
| 4 | `check_kind` | text | null |  |  | PRE_TRADE |
| 5 | `issue` | text | null |  |  | RESULT_NOT_FOUND |
| 6 | `reference_id` | uuid | null |  |  | 3779883a-4ff5-48a5-8e69-3e86c7025a94 |
| 7 | `oms_outcome` | text | null |  |  | PASS |
| 8 | `compliance_outcome` | text | null |  |  | NULL |

### `analytics.pipeline_run`

| Attribute | Value |
| --- | --- |
| Purpose | Pipeline run log *(source: DA-001 §4.22)* |
| First created in | DDL-005 |
| Time model | LOG *(insert-only trigger (rule T8); IO / LOG split as DA-001)* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `business_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | ANALYTICS_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `run_id` | uuid | NOT NULL | `gen_random_uuid()` |  | d5000000-0000-0000-0000-000000004301 |
| 3 | `pipeline_code` | text | NOT NULL |  |  | flows_daily |
| 4 | `business_date` | date | NOT NULL |  |  | 2026-12-01 |
| 5 | `started_at` | timestamp with time zone | NOT NULL |  |  | 2026-12-12T20:20:06.207827+05:30 |
| 6 | `finished_at` | timestamp with time zone | NOT NULL |  |  | 2026-12-12T20:25:06.207827+05:30 |
| 7 | `outcome` | text | NOT NULL |  |  | SUCCEEDED |
| 8 | `rows_read` | bigint | null |  |  | NULL |
| 9 | `rows_written` | bigint | null |  |  | NULL |
| 10 | `lineage_run_ref` | text | null |  |  | NULL |
| 11 | `error_summary` | text | null |  |  | NULL |
| 12 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:06.222799+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, run_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`

### `analytics.v_daily_aum`

| Attribute | Value |
| --- | --- |
| Purpose | Security-barrier view over `analytics.mv_daily_aum` that shows only the current tenant's rows (a materialized view has no row-level security) *(source: written for DBE-001 from the DDL)* |
| First created in | DDL-000 |
| Time model | DER *(view (rule T1))* |
| Tenant ownership | view over tenant tables (row-level security of the base tables applies) |
| Effective date | business date: `nav_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | ANALYTICS_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | — *(view: rows are audited in their base tables (rule U4))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | null |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `scheme_id` | uuid | null |  |  | NULL |
| 3 | `plan_id` | uuid | null |  |  | NULL |
| 4 | `nav_date` | date | null |  |  | NULL |
| 5 | `aum` | numeric(26,4) | null |  |  | 1.0000 |
| 6 | `units_outstanding` | numeric(26,6) | null |  |  | 1.000000 |
| 7 | `nav_per_unit` | numeric(20,6) | null |  |  | 1.000000 |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

## ai

### `ai.agent`

| Attribute | Value |
| --- | --- |
| Purpose | The tenant's switch-on of an assistant: which released `assistant_version`, status, service identity *(source: DA-001 §4.23)* |
| First created in | DDL-000 |
| Time model | SM *(state-machine trigger (rule T7))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | AI_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `agent_code` | text | NOT NULL |  |  | RECON_AGENT |
| 3 | `service_user_id` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000009 |
| 4 | `status` | text | NOT NULL | `'DRAFT'::text` |  | SUSPENDED |
| 5 | `assistant_code` | text | NOT NULL |  |  | RECON_ASSISTANT |
| 6 | `assistant_version_no` | integer | NOT NULL |  |  | 1 |
| 7 | `approval_request_id` | uuid | null |  |  | d5000000-0000-0000-0000-0000000000f7 |
| 8 | `status_reason` | text | null |  |  | drift on golden set |
| 9 | `created_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000005 |
| 10 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:06.26973+05:30 |
| 11 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:06.291377+05:30 |
| 12 | `row_version` | integer | NOT NULL | `1` |  | 4 |

- **Primary key:** `PRIMARY KEY (tenant_id, agent_code)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, assistant_code, assistant_version_no) REFERENCES ai.assistant_version(tenant_id, assistant_code, version_no)`; `FOREIGN KEY (tenant_id, service_user_id) REFERENCES identity.app_user(tenant_id, user_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** `btree (tenant_id, service_user_id)`
- **Check constraints:** 3 (see the DDL)
- **Triggers (rules enforced in the database):** `ai.tg_agent_rules`, `platform.tg_bump_version`, `platform.tg_fixed_except`, `platform.tg_human_moves`, `platform.tg_set_person`, `platform.tg_state_history`, `platform.tg_state_machine`

### `ai.agent_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `ai.agent` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-005 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | AI_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `agent_code` | text | NOT NULL |  |  | RECON_AGENT |
| 3 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:06.272419+05:30 |
| 4 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 5 | `to_state` | text | NOT NULL |  |  | DRAFT |
| 6 | `cause` | text | NOT NULL |  |  | CREATE |
| 7 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000005 |

- **Primary key:** `PRIMARY KEY (tenant_id, agent_code, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, agent_code) REFERENCES ai.agent(tenant_id, agent_code)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `ai.agent_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of ai.agent.status (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-005 |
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

### `ai.anomaly`

| Attribute | Value |
| --- | --- |
| Purpose | Anomalies flagged by the anomaly-detection models for a person to review (event `AI_ANOMALY_FLAGGED`); never changes a financial record *(source: DA-001 §4.23)* |
| First created in | DDL-005 |
| Time model | SM *(state-machine trigger (rule T7))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | AI_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `anomaly_id` | uuid | NOT NULL | `gen_random_uuid()` |  | d5000000-0000-0000-0000-000000005601 |
| 3 | `model_ref` | text | NOT NULL |  |  | llm-main |
| 4 | `model_version_no` | integer | NOT NULL |  |  | 2 |
| 5 | `domain_code` | text | NOT NULL |  |  | D13 |
| 6 | `object_type` | text | NOT NULL |  |  | investor.flow_batch |
| 7 | `object_ref` | text | NOT NULL |  |  | fb-1 |
| 8 | `score` | numeric(12,8) | NOT NULL |  |  | 0.97000000 |
| 9 | `reason` | text | NOT NULL |  |  | unusual flow |
| 10 | `routed_to_queue` | text | null |  |  | D13_EXCEPTIONS |
| 11 | `state` | text | NOT NULL | `'FLAGGED'::text` |  | ROUTED |
| 12 | `review_note` | text | null |  |  | NULL |
| 13 | `reviewed_by` | uuid | null |  |  | NULL |
| 14 | `reviewed_at` | timestamp with time zone | null |  |  | NULL |
| 15 | `flagged_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:06.31719+05:30 |
| 16 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:06.314205+05:30 |
| 17 | `row_version` | integer | NOT NULL | `1` |  | 2 |

- **Primary key:** `PRIMARY KEY (tenant_id, anomaly_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, model_ref, model_version_no) REFERENCES ai.model_registry(tenant_id, model_ref, version_no)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bump_version`, `platform.tg_cites_version`, `platform.tg_fixed_except`, `platform.tg_set_checker`, `platform.tg_set_once`, `platform.tg_state_history`, `platform.tg_state_machine`

### `ai.anomaly_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `ai.anomaly` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-005 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | AI_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `anomaly_id` | uuid | NOT NULL |  |  | d5000000-0000-0000-0000-000000005601 |
| 3 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:06.318799+05:30 |
| 4 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 5 | `to_state` | text | NOT NULL |  |  | FLAGGED |
| 6 | `cause` | text | NOT NULL |  |  | CREATE |
| 7 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000009 |

- **Primary key:** `PRIMARY KEY (tenant_id, anomaly_id, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, anomaly_id) REFERENCES ai.anomaly(tenant_id, anomaly_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `ai.anomaly_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of ai.anomaly.state (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-005 |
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
| 2 | `to_state` | text | NOT NULL |  |  | FLAGGED |
| 3 | `cause` | text | NOT NULL |  |  | CREATE |

- **Primary key:** `PRIMARY KEY (from_state, to_state, cause)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** none

### `ai.assistant_version`

| Attribute | Value |
| --- | --- |
| Purpose | Assistant definition version (model reference, prompt version, allowed tools, risk tier, content hash). Delivered with a release and copied identically into each tenant (state `DELIVERED`); usable once approved under WF-043 (D-60), which raises `ASSISTANT_VERSION_RELEASED` (DM-15) *(source: DA-001 §4.23)* |
| First created in | DDL-005 |
| Time model | VR *(state-machine trigger (rule T7); a version with a state-machine status)* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | AI_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `assistant_code` | text | NOT NULL |  |  | OTHER_ASSISTANT |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `purpose` | text | NOT NULL |  |  | Uses an unapproved tool |
| 5 | `business_owner_department` | text | NOT NULL |  |  | DEP-06 |
| 6 | `model_ref` | text | NOT NULL |  |  | llm-main |
| 7 | `model_version_no` | integer | NOT NULL |  |  | 2 |
| 8 | `prompt_code` | text | NOT NULL |  |  | RECON_PROMPT |
| 9 | `prompt_version_no` | integer | NOT NULL |  |  | 1 |
| 10 | `allowed_tools` | text[] | NOT NULL |  |  | ["get_secret_stuff"] |
| 11 | `risk_tier` | text | NOT NULL |  |  | LOW |
| 12 | `output_schema_ref` | text | NOT NULL |  |  | out-1 |
| 13 | `data_access_policy` | text | NOT NULL |  |  | own scope |
| 14 | `failure_strategy` | text | NOT NULL |  |  | refuse |
| 15 | `human_approval_policy` | text | NOT NULL |  |  | none |
| 16 | `suite_id` | uuid | NOT NULL |  |  | d5000000-0000-0000-0000-000000005001 |
| 17 | `suite_version_no` | integer | NOT NULL |  |  | 1 |
| 18 | `release_ref` | text | NOT NULL |  |  | R-2026.12 |
| 19 | `content_hash` | bytea | NOT NULL |  |  | (bytea, 32 bytes) |
| 20 | `status` | text | NOT NULL | `'DELIVERED'::text` |  | PENDING_APPROVAL |
| 21 | `delivered_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000009 |
| 22 | `delivered_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:06.24745+05:30 |
| 23 | `approved_by` | uuid | null |  |  | NULL |
| 24 | `approved_at` | timestamp with time zone | null |  |  | NULL |
| 25 | `approval_request_id` | uuid | null |  |  | NULL |

- **Primary key:** `PRIMARY KEY (tenant_id, assistant_code, version_no)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`; `FOREIGN KEY (tenant_id, model_ref, model_version_no) REFERENCES ai.model_registry(tenant_id, model_ref, version_no)`; `FOREIGN KEY (tenant_id, prompt_code, prompt_version_no) REFERENCES ai.prompt_version(tenant_id, prompt_code, version_no)`; `FOREIGN KEY (tenant_id, suite_id, suite_version_no) REFERENCES ai.evaluation_suite(tenant_id, suite_id, version_no)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 6 (see the DDL)
- **Triggers (rules enforced in the database):** `ai.tg_assistant_version_gate`, `ai.tg_gate_on_unapprove`, `platform.tg_fixed_except`, `platform.tg_set_actor`, `platform.tg_set_checker`, `platform.tg_set_once`, `platform.tg_state_history`, `platform.tg_state_machine`

### `ai.assistant_version_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `ai.assistant_version` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-005 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | AI_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `assistant_code` | text | NOT NULL |  |  | RECON_ASSISTANT |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:06.248543+05:30 |
| 5 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 6 | `to_state` | text | NOT NULL |  |  | DELIVERED |
| 7 | `cause` | text | NOT NULL |  |  | CREATE |
| 8 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000009 |

- **Primary key:** `PRIMARY KEY (tenant_id, assistant_code, version_no, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, assistant_code, version_no) REFERENCES ai.assistant_version(tenant_id, assistant_code, version_no)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `ai.assistant_version_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of ai.assistant_version.status (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-005 |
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
| 2 | `to_state` | text | NOT NULL |  |  | DELIVERED |
| 3 | `cause` | text | NOT NULL |  |  | CREATE |

- **Primary key:** `PRIMARY KEY (from_state, to_state, cause)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** none

### `ai.corpus_document`

| Attribute | Value |
| --- | --- |
| Purpose | Documents in the retrieval corpus with source metadata (embeddings in the separate pgvector cluster, ADR-0007) *(source: DA-001 §4.23)* |
| First created in | DDL-005 |
| Time model | VR *(frozen-version trigger; its status is a state machine (rule T6))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `effective_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | AI_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `corpus_document_id` | uuid | NOT NULL |  |  | d5000000-0000-0000-0000-000000005501 |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `title` | text | NOT NULL |  |  | Master circular |
| 5 | `source` | text | NOT NULL |  |  | SEBI |
| 6 | `source_url` | text | null |  |  | https://www.sebi.gov.in/x |
| 7 | `document_id` | uuid | null |  |  | NULL |
| 8 | `effective_date` | date | null |  |  | NULL |
| 9 | `extracted_at` | timestamp with time zone | NOT NULL |  |  | 2026-12-12T20:25:06.291377+05:30 |
| 10 | `is_public_regulatory` | boolean | NOT NULL | `false` |  | true |
| 11 | `content_hash` | bytea | NOT NULL |  |  | (bytea, 32 bytes) |
| 12 | `status` | text | NOT NULL | `'DRAFT'::text` |  | DRAFT |
| 13 | `maker_user_id` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000005 |
| 14 | `approved_by` | uuid | null |  |  | NULL |
| 15 | `approved_at` | timestamp with time zone | null |  |  | NULL |
| 16 | `approval_request_id` | uuid | null |  |  | NULL |
| 17 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:06.291377+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, corpus_document_id, version_no)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_set_actor`, `platform.tg_set_checker`, `platform.tg_set_once`, `platform.tg_state_history`, `platform.tg_state_machine`, `platform.tg_vr_frozen`

### `ai.corpus_document_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `ai.corpus_document` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-005 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | AI_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `corpus_document_id` | uuid | NOT NULL |  |  | d5000000-0000-0000-0000-000000005501 |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:06.305679+05:30 |
| 5 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 6 | `to_state` | text | NOT NULL |  |  | DRAFT |
| 7 | `cause` | text | NOT NULL |  |  | CREATE |
| 8 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000005 |

- **Primary key:** `PRIMARY KEY (tenant_id, corpus_document_id, version_no, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, corpus_document_id, version_no) REFERENCES ai.corpus_document(tenant_id, corpus_document_id, version_no)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `ai.corpus_document_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of ai.corpus_document.status (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-005 |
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

### `ai.evaluation_result`

| Attribute | Value |
| --- | --- |
| Purpose | Evaluation suites and results (synthetic data only) *(source: DA-001 §4.23)* |
| First created in | DDL-005 |
| Time model | IO *(insert-only trigger (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | AI_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `result_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 85396e1d-c12e-4ad4-b764-9884e5a36822 |
| 3 | `eval_run_id` | uuid | NOT NULL |  |  | d5000000-0000-0000-0000-000000005101 |
| 4 | `suite_id` | uuid | NOT NULL |  |  | d5000000-0000-0000-0000-000000005001 |
| 5 | `suite_version_no` | integer | NOT NULL |  |  | 1 |
| 6 | `subject_kind` | text | NOT NULL |  |  | ASSISTANT |
| 7 | `assistant_code` | text | null |  |  | RECON_ASSISTANT |
| 8 | `assistant_version_no` | integer | null |  |  | 1 |
| 9 | `model_ref` | text | null |  |  | NULL |
| 10 | `model_version_no` | integer | null |  |  | NULL |
| 11 | `gate_code` | text | NOT NULL |  |  | GOLDEN_SET |
| 12 | `passed` | boolean | NOT NULL |  |  | true |
| 13 | `measured_value` | numeric(30,10) | null |  |  | NULL |
| 14 | `evidence_ref` | text | NOT NULL |  |  | ev-1 |
| 15 | `recorded_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000009 |
| 16 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:06.261611+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, result_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, assistant_code, assistant_version_no) REFERENCES ai.assistant_version(tenant_id, assistant_code, version_no)`; `FOREIGN KEY (tenant_id, model_ref, model_version_no) REFERENCES ai.model_registry(tenant_id, model_ref, version_no)`; `FOREIGN KEY (tenant_id, suite_id, suite_version_no) REFERENCES ai.evaluation_suite(tenant_id, suite_id, version_no)`
- **Unique and exclusion constraints:** `UNIQUE (tenant_id, eval_run_id, gate_code)`
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_cites_version`, `platform.tg_immutable`, `platform.tg_set_actor`

### `ai.evaluation_suite`

| Attribute | Value |
| --- | --- |
| Purpose | Evaluation suites and results (synthetic data only) *(source: DA-001 §4.23)* |
| First created in | DDL-005 |
| Time model | VR *(frozen-version trigger; its status is a state machine (rule T6))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | AI_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `suite_id` | uuid | NOT NULL |  |  | d5000000-0000-0000-0000-000000005001 |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `name` | text | NOT NULL |  |  | Recon assistant gates |
| 5 | `golden_set_ref` | text | NOT NULL |  |  | gs-recon-1 |
| 6 | `gate_definition` | jsonb | NOT NULL |  |  | {"gates":["GOLDEN_SET","LEAKAGE"]} |
| 7 | `gate_codes` | text[] | NOT NULL |  |  | ["GOLDEN_SET","LEAKAGE"] |
| 8 | `synthetic_only` | boolean | NOT NULL | `true` |  | true |
| 9 | `status` | text | NOT NULL | `'DRAFT'::text` |  | APPROVED |
| 10 | `maker_user_id` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000005 |
| 11 | `approved_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000004 |
| 12 | `approved_at` | timestamp with time zone | null |  |  | 2026-12-12T20:25:06.239324+05:30 |
| 13 | `approval_request_id` | uuid | null |  |  | d5000000-0000-0000-0000-0000000000f2 |
| 14 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:06.223755+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, suite_id, version_no)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_set_actor`, `platform.tg_set_checker`, `platform.tg_set_once`, `platform.tg_state_history`, `platform.tg_state_machine`, `platform.tg_vr_frozen`

### `ai.evaluation_suite_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `ai.evaluation_suite` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-005 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | AI_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `suite_id` | uuid | NOT NULL |  |  | d5000000-0000-0000-0000-000000005001 |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:06.226657+05:30 |
| 5 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 6 | `to_state` | text | NOT NULL |  |  | DRAFT |
| 7 | `cause` | text | NOT NULL |  |  | CREATE |
| 8 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000005 |

- **Primary key:** `PRIMARY KEY (tenant_id, suite_id, version_no, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, suite_id, version_no) REFERENCES ai.evaluation_suite(tenant_id, suite_id, version_no)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `ai.evaluation_suite_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of ai.evaluation_suite.status (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-005 |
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

### `ai.feedback`

| Attribute | Value |
| --- | --- |
| Purpose | User feedback on answers *(source: DA-001 §4.23)* |
| First created in | DDL-005 |
| Time model | IO *(insert-only trigger (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | AI_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `feedback_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 093f8dda-9143-4f49-b108-92283d2e4a42 |
| 3 | `session_id` | uuid | NOT NULL |  |  | d5000000-0000-0000-0000-000000005201 |
| 4 | `message_seq` | integer | NOT NULL |  |  | 2 |
| 5 | `user_id` | uuid | null |  |  | 10000000-0000-0000-0000-000000000005 |
| 6 | `rating` | smallint | null |  |  | NULL |
| 7 | `flags_error` | boolean | NOT NULL | `false` |  | true |
| 8 | `correct_source` | text | null |  |  | custodian statement 1 Dec |
| 9 | `comment` | text | null |  |  | NULL |
| 10 | `created_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:06.315697+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, feedback_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, session_id, message_seq) REFERENCES ai.message(tenant_id, session_id, message_seq)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 2 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`, `platform.tg_set_person`

### `ai.inventory_snapshot`

| Attribute | Value |
| --- | --- |
| Purpose | AI inventory snapshots *(source: DA-001 §4.23)* |
| First created in | DDL-005 |
| Time model | IO *(insert-only trigger (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `as_of_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | AI_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `snapshot_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `as_of_date` | date | NOT NULL |  |  | 2026-11-30 |
| 4 | `system_count` | integer | NOT NULL |  |  | 1 |
| 5 | `document_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 6 | `content_hash` | bytea | NOT NULL |  |  | (bytea) |
| 7 | `prepared_by` | uuid | null |  |  | NULL |
| 8 | `prepared_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, snapshot_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 2 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`, `platform.tg_set_actor`

### `ai.kill_switch`

| Attribute | Value |
| --- | --- |
| Purpose | Kill-switch state per scope (all assistants, one assistant, one tool) with its change history (event `AI_KILL_SWITCH_CHANGED`) *(source: DA-001 §4.23)* |
| First created in | DDL-005 |
| Time model | SM *(state-machine trigger (rule T7))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | AI_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `kill_switch_id` | uuid | NOT NULL | `gen_random_uuid()` |  | d5000000-0000-0000-0000-000000005401 |
| 3 | `scope` | text | NOT NULL |  |  | ALL |
| 4 | `agent_code` | text | null |  |  | NULL |
| 5 | `tool_name` | text | null |  |  | NULL |
| 6 | `state` | text | NOT NULL | `'ENGAGED'::text` |  | RELEASED |
| 7 | `reason` | text | NOT NULL |  |  | suspected prompt injection |
| 8 | `engaged_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000004 |
| 9 | `engaged_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:06.296581+05:30 |
| 10 | `released_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000005 |
| 11 | `released_at` | timestamp with time zone | null |  |  | 2026-12-12T20:25:06.301891+05:30 |
| 12 | `release_request_id` | uuid | null |  |  | d5000000-0000-0000-0000-0000000000f8 |
| 13 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:06.291377+05:30 |
| 14 | `row_version` | integer | NOT NULL | `1` |  | 2 |

- **Primary key:** `PRIMARY KEY (tenant_id, kill_switch_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, agent_code) REFERENCES ai.agent(tenant_id, agent_code)`; `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** `btree (tenant_id, scope, COALESCE(agent_code, ''::text), COALESCE(tool_name, ''::text)) WHERE (state = 'ENGAGED'::text)`
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `ai.tg_kill_switch_lock`, `platform.tg_bump_version`, `platform.tg_fixed_except`, `platform.tg_set_checker`, `platform.tg_set_person`, `platform.tg_state_history`, `platform.tg_state_machine`

### `ai.kill_switch_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `ai.kill_switch` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-005 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | AI_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `kill_switch_id` | uuid | NOT NULL |  |  | d5000000-0000-0000-0000-000000005401 |
| 3 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:06.298408+05:30 |
| 4 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 5 | `to_state` | text | NOT NULL |  |  | ENGAGED |
| 6 | `cause` | text | NOT NULL |  |  | CREATE |
| 7 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000004 |

- **Primary key:** `PRIMARY KEY (tenant_id, kill_switch_id, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, kill_switch_id) REFERENCES ai.kill_switch(tenant_id, kill_switch_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `ai.kill_switch_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of ai.kill_switch.state (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-005 |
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
| 2 | `to_state` | text | NOT NULL |  |  | ENGAGED |
| 3 | `cause` | text | NOT NULL |  |  | CREATE |

- **Primary key:** `PRIMARY KEY (from_state, to_state, cause)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** none

### `ai.message`

| Attribute | Value |
| --- | --- |
| Purpose | Sessions and messages (insert-only, PII masked) *(source: DA-001 §4.23)* |
| First created in | DDL-005 |
| Time model | LOG *(insert-only trigger (rule T8); IO / LOG split as DA-001)* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | AI_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `session_id` | uuid | NOT NULL |  |  | d5000000-0000-0000-0000-000000005201 |
| 3 | `message_seq` | integer | NOT NULL |  |  | 1 |
| 4 | `role` | text | NOT NULL |  |  | USER |
| 5 | `content` | text | NOT NULL |  |  | Why is break 12 open? |
| 6 | `content_hash` | bytea | NOT NULL |  |  | (bytea, 32 bytes) |
| 7 | `pii_masked` | boolean | NOT NULL |  |  | true |
| 8 | `created_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:06.281207+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, session_id, message_seq)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, session_id) REFERENCES ai.session(tenant_id, session_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 3 (see the DDL)
- **Triggers (rules enforced in the database):** `ai.tg_message_seq`, `platform.tg_immutable`

### `ai.model_registry`

| Attribute | Value |
| --- | --- |
| Purpose | Models, validation and monitoring records *(source: DA-001 §4.23)* |
| First created in | DDL-005 |
| Time model | VR *(frozen-version trigger; its status is a state machine (rule T6))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | AI_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `model_ref` | text | NOT NULL |  |  | llm-main |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `model_kind` | text | NOT NULL |  |  | LLM |
| 5 | `provider_ref` | text | NOT NULL |  |  | Confirm with provider |
| 6 | `purpose` | text | NOT NULL |  |  | Assistant answers |
| 7 | `training_data_doc_ref` | text | null |  |  | NULL |
| 8 | `feature_doc_ref` | text | null |  |  | NULL |
| 9 | `validation_report_ref` | text | null |  |  | NULL |
| 10 | `monitoring_ref` | text | null |  |  | NULL |
| 11 | `status` | text | NOT NULL | `'DRAFT'::text` |  | PENDING_APPROVAL |
| 12 | `maker_user_id` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000005 |
| 13 | `approved_by` | uuid | null |  |  | NULL |
| 14 | `approved_at` | timestamp with time zone | null |  |  | NULL |
| 15 | `approval_request_id` | uuid | null |  |  | NULL |
| 16 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:06.223755+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, model_ref, version_no)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 6 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_set_actor`, `platform.tg_set_checker`, `platform.tg_set_once`, `platform.tg_state_history`, `platform.tg_state_machine`, `platform.tg_vr_frozen`

### `ai.model_registry_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `ai.model_registry` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-005 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | AI_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `model_ref` | text | NOT NULL |  |  | llm-main |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:06.228853+05:30 |
| 5 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 6 | `to_state` | text | NOT NULL |  |  | DRAFT |
| 7 | `cause` | text | NOT NULL |  |  | CREATE |
| 8 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000005 |

- **Primary key:** `PRIMARY KEY (tenant_id, model_ref, version_no, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, model_ref, version_no) REFERENCES ai.model_registry(tenant_id, model_ref, version_no)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `ai.model_registry_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of ai.model_registry.status (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-005 |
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

### `ai.prompt_version`

| Attribute | Value |
| --- | --- |
| Purpose | Prompt versions *(source: DA-001 §4.23)* |
| First created in | DDL-005 |
| Time model | VR *(state-machine trigger (rule T7); a version with a state-machine status)* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | AI_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `prompt_code` | text | NOT NULL |  |  | RECON_PROMPT |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `template` | text | NOT NULL |  |  | You explain breaks... |
| 5 | `release_ref` | text | NOT NULL |  |  | R-2026.12 |
| 6 | `content_hash` | bytea | NOT NULL |  |  | (bytea, 32 bytes) |
| 7 | `status` | text | NOT NULL | `'DELIVERED'::text` |  | APPROVED |
| 8 | `delivered_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000009 |
| 9 | `delivered_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:06.239968+05:30 |
| 10 | `approved_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000004 |
| 11 | `approved_at` | timestamp with time zone | null |  |  | 2026-12-12T20:25:06.257358+05:30 |
| 12 | `approval_request_id` | uuid | null |  |  | d5000000-0000-0000-0000-0000000000f3 |

- **Primary key:** `PRIMARY KEY (tenant_id, prompt_code, version_no)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_fixed_except`, `platform.tg_set_actor`, `platform.tg_set_checker`, `platform.tg_set_once`, `platform.tg_state_history`, `platform.tg_state_machine`

### `ai.prompt_version_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `ai.prompt_version` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-005 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | AI_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `prompt_code` | text | NOT NULL |  |  | RECON_PROMPT |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:06.242015+05:30 |
| 5 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 6 | `to_state` | text | NOT NULL |  |  | DELIVERED |
| 7 | `cause` | text | NOT NULL |  |  | CREATE |
| 8 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000009 |

- **Primary key:** `PRIMARY KEY (tenant_id, prompt_code, version_no, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, prompt_code, version_no) REFERENCES ai.prompt_version(tenant_id, prompt_code, version_no)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `ai.prompt_version_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of ai.prompt_version.status (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-005 |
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
| 2 | `to_state` | text | NOT NULL |  |  | DELIVERED |
| 3 | `cause` | text | NOT NULL |  |  | CREATE |

- **Primary key:** `PRIMARY KEY (from_state, to_state, cause)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** none

### `ai.proposal`

| Attribute | Value |
| --- | --- |
| Purpose | Draft proposals entering normal approval, with target workflow, evidence links, expiry *(source: DA-001 §4.23)* |
| First created in | DDL-000 |
| Time model | SM *(state-machine trigger (rule T7))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | AI_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `proposal_id` | uuid | NOT NULL | `gen_random_uuid()` |  | d5000000-0000-0000-0000-000000005302 |
| 3 | `agent_code` | text | NOT NULL |  |  | RECON_AGENT |
| 4 | `proposal_type` | text | NOT NULL |  |  | MATCH |
| 5 | `target_module` | text | NOT NULL |  |  | D12 |
| 6 | `payload` | jsonb | NOT NULL |  |  | {"break":"13"} |
| 7 | `status` | text | NOT NULL | `'PROPOSED'::text` |  | PROPOSED |
| 8 | `decided_by` | uuid | null |  |  | NULL |
| 9 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:06.288361+05:30 |
| 10 | `session_id` | uuid | NOT NULL |  |  | d5000000-0000-0000-0000-000000005201 |
| 11 | `target_workflow` | text | NOT NULL |  |  | WF-015 |
| 12 | `evidence_refs` | text[] | NOT NULL |  |  | ["tool_call:get_breaks"] |
| 13 | `expires_at` | timestamp with time zone | NOT NULL |  |  | 2026-12-13T20:25:06.26973+05:30 |
| 14 | `created_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000009 |
| 15 | `decided_at` | timestamp with time zone | null |  |  | NULL |
| 16 | `decision_note` | text | null |  |  | NULL |
| 17 | `edited` | boolean | NOT NULL | `false` |  | false |
| 18 | `changed_fields` | text[] | NOT NULL | `'{}'::text[]` |  | [] |
| 19 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:06.26973+05:30 |
| 20 | `row_version` | integer | NOT NULL | `1` |  | 1 |

- **Primary key:** `PRIMARY KEY (tenant_id, proposal_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, session_id) REFERENCES ai.session(tenant_id, session_id)`; `FOREIGN KEY (tenant_id, agent_code) REFERENCES ai.agent(tenant_id, agent_code)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 7 (see the DDL)
- **Triggers (rules enforced in the database):** `ai.tg_proposal_rules`, `platform.tg_bump_version`, `platform.tg_fixed_except`, `platform.tg_set_checker`, `platform.tg_state_history`, `platform.tg_state_machine`

### `ai.proposal_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `ai.proposal` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-005 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | AI_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `proposal_id` | uuid | NOT NULL |  |  | d5000000-0000-0000-0000-000000005301 |
| 3 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:06.289439+05:30 |
| 4 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 5 | `to_state` | text | NOT NULL |  |  | PROPOSED |
| 6 | `cause` | text | NOT NULL |  |  | CREATE |
| 7 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000009 |

- **Primary key:** `PRIMARY KEY (tenant_id, proposal_id, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, proposal_id) REFERENCES ai.proposal(tenant_id, proposal_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `ai.proposal_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of ai.proposal.status (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-005 |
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
| 2 | `to_state` | text | NOT NULL |  |  | PROPOSED |
| 3 | `cause` | text | NOT NULL |  |  | CREATE |

- **Primary key:** `PRIMARY KEY (from_state, to_state, cause)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** none

### `ai.retrieval_log`

| Attribute | Value |
| --- | --- |
| Purpose | Chunks retrieved for each answer *(source: DA-001 §4.23)* |
| First created in | DDL-005 |
| Time model | LOG *(insert-only, log-shaped (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | AI_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | RANGE (retrieved_at); 14 partitions in the reference database after the DBT run (partition plan: DBE-002, Step 19) |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `retrieved_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |
| 3 | `retrieval_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 00000000-0000-4000-8000-000000000001 |
| 4 | `session_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 5 | `message_seq` | integer | NOT NULL |  |  | 1 |
| 6 | `corpus_document_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 7 | `corpus_version_no` | integer | NOT NULL |  |  | 1 |
| 8 | `chunk_ref` | text | NOT NULL |  |  | EXAMPLE |
| 9 | `page_ref` | text | null |  |  | NULL |
| 10 | `score` | numeric(12,8) | null |  |  | 1.00000000 |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, retrieved_at, retrieval_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, corpus_document_id, corpus_version_no) REFERENCES ai.corpus_document(tenant_id, corpus_document_id, version_no)`; `FOREIGN KEY (tenant_id, session_id, message_seq) REFERENCES ai.message(tenant_id, session_id, message_seq)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `ai.tg_retrieval_corpus`, `platform.tg_immutable`

### `ai.session`

| Attribute | Value |
| --- | --- |
| Purpose | Sessions and messages (insert-only, PII masked) *(source: DA-001 §4.23)* |
| First created in | DDL-005 |
| Time model | LOG *(insert-only trigger (rule T8); IO / LOG split as DA-001)* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | AI_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `session_id` | uuid | NOT NULL | `gen_random_uuid()` |  | d5000000-0000-0000-0000-000000005201 |
| 3 | `agent_code` | text | NOT NULL |  |  | RECON_AGENT |
| 4 | `assistant_version_no` | integer | NOT NULL |  |  | 1 |
| 5 | `user_id` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000005 |
| 6 | `channel` | text | NOT NULL |  |  | WORKSPACE |
| 7 | `started_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:06.280287+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, session_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, agent_code) REFERENCES ai.agent(tenant_id, agent_code)`; `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 1 (see the DDL)
- **Triggers (rules enforced in the database):** `ai.tg_session_agent`, `platform.tg_immutable`

### `ai.tool`

| Attribute | Value |
| --- | --- |
| Purpose | Tool registry: read and draft tools registered by owning modules (EA-003 B10) *(source: DA-001 §4.23)* |
| First created in | DDL-005 |
| Time model | VR *(state-machine trigger (rule T7); a version with a state-machine status)* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | AI_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `tool_name` | text | NOT NULL |  |  | get_secret_stuff |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `owning_module` | text | NOT NULL |  |  | D12 |
| 5 | `access_kind` | text | NOT NULL |  |  | READ |
| 6 | `description` | text | NOT NULL |  |  | Not approved |
| 7 | `input_schema_ref` | text | NOT NULL |  |  | in |
| 8 | `output_schema_ref` | text | NOT NULL |  |  | out |
| 9 | `release_ref` | text | NOT NULL |  |  | R-2026.12 |
| 10 | `content_hash` | bytea | NOT NULL |  |  | (bytea, 32 bytes) |
| 11 | `status` | text | NOT NULL | `'DELIVERED'::text` |  | DELIVERED |
| 12 | `delivered_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000009 |
| 13 | `delivered_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:06.244474+05:30 |
| 14 | `approved_by` | uuid | null |  |  | NULL |
| 15 | `approved_at` | timestamp with time zone | null |  |  | NULL |
| 16 | `approval_request_id` | uuid | null |  |  | NULL |

- **Primary key:** `PRIMARY KEY (tenant_id, tool_name, version_no)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 6 (see the DDL)
- **Triggers (rules enforced in the database):** `ai.tg_gate_on_unapprove`, `platform.tg_fixed_except`, `platform.tg_set_actor`, `platform.tg_set_checker`, `platform.tg_set_once`, `platform.tg_state_history`, `platform.tg_state_machine`

### `ai.tool_call_log`

| Attribute | Value |
| --- | --- |
| Purpose | Every tool call *(source: DA-001 §4.23)* |
| First created in | DDL-000 |
| Time model | LOG *(insert-only, log-shaped (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | AI_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | RANGE (called_at); 14 partitions in the reference database after the DBT run (partition plan: DBE-002, Step 19) |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `called_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:06.26973+05:30 |
| 3 | `call_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 5ce76719-e099-4a3a-bbfd-d20f58070d15 |
| 4 | `session_id` | uuid | NOT NULL |  |  | d5000000-0000-0000-0000-000000005201 |
| 5 | `agent_code` | text | NOT NULL |  |  | RECON_AGENT |
| 6 | `on_behalf_of_user_id` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000005 |
| 7 | `tool_name` | text | NOT NULL |  |  | get_breaks |
| 8 | `input_payload` | jsonb | NOT NULL |  |  | {"recon_run":"r1"} |
| 9 | `output_hash` | bytea | null |  |  | NULL |
| 10 | `outcome` | text | NOT NULL |  |  | OK |
| 11 | `tool_version_no` | integer | null |  |  | 1 |

- **Primary key:** `PRIMARY KEY (tenant_id, called_at, call_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, session_id) REFERENCES ai.session(tenant_id, session_id)`; `FOREIGN KEY (tenant_id, tool_name, tool_version_no) REFERENCES ai.tool(tenant_id, tool_name, version_no)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 2 (see the DDL)
- **Triggers (rules enforced in the database):** `ai.tg_tool_call_gate`, `platform.tg_immutable`

### `ai.tool_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `ai.tool` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-005 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | AI_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `tool_name` | text | NOT NULL |  |  | get_breaks |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:06.245213+05:30 |
| 5 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 6 | `to_state` | text | NOT NULL |  |  | DELIVERED |
| 7 | `cause` | text | NOT NULL |  |  | CREATE |
| 8 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000009 |

- **Primary key:** `PRIMARY KEY (tenant_id, tool_name, version_no, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, tool_name, version_no) REFERENCES ai.tool(tenant_id, tool_name, version_no)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `ai.tool_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of ai.tool.status (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-005 |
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
| 2 | `to_state` | text | NOT NULL |  |  | DELIVERED |
| 3 | `cause` | text | NOT NULL |  |  | CREATE |

- **Primary key:** `PRIMARY KEY (from_state, to_state, cause)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** none

### `ai.usage_counter`

| Attribute | Value |
| --- | --- |
| Purpose | Usage and cost counters per day *(source: DA-001 §4.23)* |
| First created in | DDL-005 |
| Time model | IO *(insert-only trigger (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `usage_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | AI_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `usage_date` | date | NOT NULL |  |  | 2026-12-03 |
| 3 | `agent_code` | text | NOT NULL |  |  | RECON_AGENT |
| 4 | `version_no` | integer | NOT NULL |  |  | 1 |
| 5 | `request_count` | bigint | NOT NULL |  |  | 10 |
| 6 | `tokens_in` | bigint | NOT NULL |  |  | 1000 |
| 7 | `tokens_out` | bigint | NOT NULL |  |  | 500 |
| 8 | `cost_amount` | numeric(24,4) | NOT NULL |  |  | 12.5000 |
| 9 | `currency_code` | character(3) | NOT NULL |  |  | INR |
| 10 | `counted_through` | timestamp with time zone | NOT NULL |  |  | 2026-12-12T20:25:06.314205+05:30 |
| 11 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:06.321771+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, usage_date, agent_code, version_no)`
- **Foreign keys:** `FOREIGN KEY (currency_code) REFERENCES master.currency(currency_code)`; `FOREIGN KEY (tenant_id, agent_code) REFERENCES ai.agent(tenant_id, agent_code)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `ai.tg_usage_version`, `platform.tg_immutable`
