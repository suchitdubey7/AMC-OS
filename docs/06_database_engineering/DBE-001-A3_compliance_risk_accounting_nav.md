---
id: DBE-001-A3
title: Data dictionary annex A3 — Compliance, risk, accounting, valuation, NAV (D08–D11)
status: Draft
version: 0.1
owner: Data Architect
approver: Project owner (interim ARB)
work_package: WP4
last_updated: 2026-12-12
---

# DBE-001-A3 — Data dictionary: Compliance, risk, accounting, valuation, NAV (D08–D11)

Annex of [DBE-001](DBE-001_data_dictionary.md). **Generated** from the PostgreSQL catalogue of the reference database (every `database/ddl/*.sql` applied, every `database/tests/*.sql` run) by [`tools/dbe001_generate.py`](tools/dbe001_generate.py); do not edit by hand — change the DDL or the rules in DBE-001 §4 and generate again. Rules (C…, R…, U…, T…) are DBE-001 §4. Retention periods are **[VAL — REG-001, Step 25]**. Everything here is **[DES]** unless labelled otherwise.

Schemas: [`compliance`](#compliance), [`risk`](#risk), [`accounting`](#accounting), [`valuation`](#valuation), [`nav`](#nav).

## compliance

### `compliance.backtest_result`

| Attribute | Value |
| --- | --- |
| Purpose | Back-test of a new rule version on past data *(source: DA-001 §4.11)* |
| First created in | DDL-003 |
| Time model | IO *(insert-only trigger (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | COMPLIANCE_RISK_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `backtest_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `rule_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 4 | `version_no` | integer | NOT NULL |  |  | 1 |
| 5 | `period` | daterange | NOT NULL |  |  | [2026-04-01,) |
| 6 | `engine_version` | text | NOT NULL |  |  | EXAMPLE |
| 7 | `input_manifest` | jsonb | NOT NULL |  |  | {} |
| 8 | `results_pass` | integer | NOT NULL |  |  | 1 |
| 9 | `results_warn` | integer | NOT NULL |  |  | 1 |
| 10 | `results_block` | integer | NOT NULL |  |  | 1 |
| 11 | `results_indeterminate` | integer | NOT NULL |  |  | 1 |
| 12 | `run_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |
| 13 | `run_by` | uuid | null | `platform.current_user_id()` |  | NULL |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, backtest_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, rule_id, version_no) REFERENCES compliance.rule_version(tenant_id, rule_id, version_no)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 6 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`

### `compliance.breach`

| Attribute | Value |
| --- | --- |
| Purpose | Breach lifecycle *(source: DA-001 §4.11)* |
| First created in | DDL-000 |
| Time model | SM *(state-machine trigger (rule T7))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `detected_on`, `cure_deadline` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | COMPLIANCE_RISK_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `breach_id` | uuid | NOT NULL | `gen_random_uuid()` |  | c7000000-0000-0000-0000-000000000001 |
| 3 | `scheme_id` | uuid | NOT NULL |  |  | 30000000-0000-0000-0000-000000000001 |
| 4 | `rule_id` | uuid | NOT NULL |  |  | c2000000-0000-0000-0000-000000000001 |
| 5 | `rule_version` | integer | NOT NULL |  |  | 1 |
| 6 | `breach_type` | text | NOT NULL |  |  | PASSIVE |
| 7 | `detected_on` | date | NOT NULL |  |  | 2026-11-24 |
| 8 | `cure_deadline` | date | null |  |  | NULL |
| 9 | `status` | text | NOT NULL | `'OPEN'::text` |  | ESCALATED |
| 10 | `owner_user_id` | uuid | null |  |  | 10000000-0000-0000-0000-000000000002 |
| 11 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.24848+05:30 |
| 12 | `row_version` | integer | NOT NULL | `1` |  | 5 |
| 13 | `regularisation_request_id` | uuid | null |  |  | NULL |
| 14 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.246527+05:30 |
| 15 | `created_by` | uuid | null | `platform.current_user_id()` |  | 10000000-0000-0000-0000-000000000004 |

- **Primary key:** `PRIMARY KEY (tenant_id, breach_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, rule_id, rule_version) REFERENCES compliance.rule_version(tenant_id, rule_id, version_no)`; `FOREIGN KEY (tenant_id, scheme_id) REFERENCES product.scheme(tenant_id, scheme_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 3 (see the DDL)
- **Triggers (rules enforced in the database):** `compliance.tg_breach_plan_gate`, `platform.tg_bump_version`, `platform.tg_state_history`, `platform.tg_state_machine`

### `compliance.breach_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `compliance.breach` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-003 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | COMPLIANCE_RISK_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `breach_id` | uuid | NOT NULL |  |  | c7000000-0000-0000-0000-000000000001 |
| 3 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.247764+05:30 |
| 4 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 5 | `to_state` | text | NOT NULL |  |  | OPEN |
| 6 | `cause` | text | NOT NULL |  |  | CREATE |
| 7 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000004 |

- **Primary key:** `PRIMARY KEY (tenant_id, breach_id, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, breach_id) REFERENCES compliance.breach(tenant_id, breach_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `compliance.breach_investigation`

| Attribute | Value |
| --- | --- |
| Purpose | Investigation notes and cure-plan versions *(source: DA-001 §4.11)* |
| First created in | DDL-003 |
| Time model | VR *(frozen-version trigger; its status is a state machine (rule T6))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | COMPLIANCE_RISK_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `breach_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `findings` | text | NOT NULL |  |  | EXAMPLE |
| 5 | `root_cause` | text | null |  |  | NULL |
| 6 | `status` | text | NOT NULL | `'DRAFT'::text` |  | EXAMPLE |
| 7 | `maker_user_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 8 | `approval_request_id` | uuid | null |  |  | NULL |
| 9 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-11-30T10:00:00+00:00 |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, breach_id, version_no)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, breach_id) REFERENCES compliance.breach(tenant_id, breach_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 2 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_set_actor`, `platform.tg_state_history`, `platform.tg_state_machine`, `platform.tg_vr_frozen`

### `compliance.breach_investigation_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `compliance.breach_investigation` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-003 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | COMPLIANCE_RISK_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `breach_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |
| 5 | `from_state` | text | NOT NULL |  |  | EXAMPLE |
| 6 | `to_state` | text | NOT NULL |  |  | EXAMPLE |
| 7 | `cause` | text | NOT NULL |  |  | EXAMPLE |
| 8 | `changed_by` | uuid | null |  |  | NULL |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, breach_id, version_no, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, breach_id, version_no) REFERENCES compliance.breach_investigation(tenant_id, breach_id, version_no)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `compliance.breach_investigation_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of compliance.breach_investigation.status (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-003 |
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

### `compliance.breach_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of compliance.breach.status (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-003 |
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

### `compliance.check_result`

| Attribute | Value |
| --- | --- |
| Purpose | Result of every check (PRE_TRADE, POST_TRADE, WHAT_IF) with input hash *(source: DA-001 §4.11)* |
| First created in | DDL-000 |
| Time model | IO *(insert-only, log-shaped (rule T8); IO / LOG split as DA-001)* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `checked_on` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | COMPLIANCE_RISK_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | RANGE (checked_on); 2 partitions in the reference database after the DBT run (partition plan: DBE-002, Step 19) |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `checked_on` | date | NOT NULL |  |  | 2026-11-24 |
| 3 | `result_id` | uuid | NOT NULL | `gen_random_uuid()` |  | c4000000-0000-0000-0000-000000000001 |
| 4 | `check_kind` | text | NOT NULL |  |  | PRE_TRADE |
| 5 | `scheme_id` | uuid | NOT NULL |  |  | 30000000-0000-0000-0000-000000000001 |
| 6 | `order_id` | uuid | null |  |  | 70000000-0000-0000-0000-000000000010 |
| 7 | `order_version` | integer | null |  |  | 1 |
| 8 | `rule_id` | uuid | NOT NULL |  |  | c2000000-0000-0000-0000-000000000001 |
| 9 | `rule_version` | integer | NOT NULL |  |  | 1 |
| 10 | `outcome` | text | NOT NULL |  |  | BLOCK |
| 11 | `measured_value` | numeric(24,8) | null |  |  | 10.50000000 |
| 12 | `threshold_value` | numeric(24,8) | null |  |  | 10.00000000 |
| 13 | `input_hash` | bytea | NOT NULL |  |  | (bytea, 1 bytes) |
| 14 | `evaluated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.194701+05:30 |
| 15 | `check_run_id` | uuid | NOT NULL |  |  | c3000000-0000-0000-0000-000000000001 |
| 16 | `exemption_id` | uuid | null |  |  | NULL |

- **Primary key:** `PRIMARY KEY (tenant_id, checked_on, result_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, exemption_id) REFERENCES compliance.exemption(tenant_id, exemption_id)`; `FOREIGN KEY (tenant_id, rule_id, rule_version) REFERENCES compliance.rule_version(tenant_id, rule_id, version_no)`; `FOREIGN KEY (tenant_id, check_run_id) REFERENCES compliance.check_run(tenant_id, check_run_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** `btree (tenant_id, order_id, order_version) WHERE (order_id IS NOT NULL)`; `btree (tenant_id, check_run_id)`
- **Check constraints:** 2 (see the DDL)
- **Triggers (rules enforced in the database):** `compliance.tg_check_result_rules`, `platform.tg_immutable`

### `compliance.check_run`

| Attribute | Value |
| --- | --- |
| Purpose | One run of checks (pre-trade for an order version, end-of-day for a scheme, what-if), grouping its results (event `COMPLIANCE_CHECK_COMPLETED`) *(source: DA-001 §4.11)* |
| First created in | DDL-003 |
| Time model | SM *(state-machine trigger (rule T7); DA-001 §4.11 says IO — see DBE-001 §7)* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `checked_on` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | COMPLIANCE_RISK_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `check_run_id` | uuid | NOT NULL | `gen_random_uuid()` |  | c3000000-0000-0000-0000-000000000001 |
| 3 | `check_kind` | text | NOT NULL |  |  | PRE_TRADE |
| 4 | `scheme_id` | uuid | NOT NULL |  |  | 30000000-0000-0000-0000-000000000001 |
| 5 | `order_id` | uuid | null |  |  | 70000000-0000-0000-0000-000000000010 |
| 6 | `order_version` | integer | null |  |  | 1 |
| 7 | `checked_on` | date | NOT NULL |  |  | 2026-11-24 |
| 8 | `engine_version` | text | NOT NULL |  |  | FE-04@0.1.0 |
| 9 | `input_manifest` | jsonb | NOT NULL |  |  | {"snapshot":"s-1"} |
| 10 | `state` | text | NOT NULL | `'RUNNING'::text` |  | COMPLETED |
| 11 | `overall_outcome` | text | null |  |  | BLOCK |
| 12 | `started_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.192362+05:30 |
| 13 | `completed_at` | timestamp with time zone | null |  |  | 2026-12-12T20:25:05.197339+05:30 |
| 14 | `requested_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000002 |

- **Primary key:** `PRIMARY KEY (tenant_id, check_run_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`; `FOREIGN KEY (tenant_id, scheme_id) REFERENCES product.scheme(tenant_id, scheme_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** `btree (tenant_id, order_id, order_version) WHERE (order_id IS NOT NULL)`
- **Check constraints:** 7 (see the DDL)
- **Triggers (rules enforced in the database):** `compliance.tg_check_run_rules`, `platform.tg_immutable`, `platform.tg_state_history`, `platform.tg_state_machine`

### `compliance.check_run_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `compliance.check_run` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-003 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | COMPLIANCE_RISK_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `check_run_id` | uuid | NOT NULL |  |  | c3000000-0000-0000-0000-000000000001 |
| 3 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.193664+05:30 |
| 4 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 5 | `to_state` | text | NOT NULL |  |  | RUNNING |
| 6 | `cause` | text | NOT NULL |  |  | CREATE |
| 7 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000002 |

- **Primary key:** `PRIMARY KEY (tenant_id, check_run_id, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, check_run_id) REFERENCES compliance.check_run(tenant_id, check_run_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `compliance.check_run_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of compliance.check_run.state (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-003 |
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

### `compliance.cure_plan`

| Attribute | Value |
| --- | --- |
| Purpose | Investigation notes and cure-plan versions *(source: DA-001 §4.11)* |
| First created in | DDL-003 |
| Time model | VR *(frozen-version trigger; its status is a state machine (rule T6))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `target_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | COMPLIANCE_RISK_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `breach_id` | uuid | NOT NULL |  |  | c7000000-0000-0000-0000-000000000001 |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `plan_text` | text | NOT NULL |  |  | Sell down within 5 days |
| 5 | `target_date` | date | NOT NULL |  |  | 2026-11-30 |
| 6 | `status` | text | NOT NULL | `'DRAFT'::text` |  | APPROVED |
| 7 | `maker_user_id` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000004 |
| 8 | `approval_request_id` | uuid | null |  |  | f0000000-0000-0000-0000-0000000000c6 |
| 9 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.24848+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, breach_id, version_no)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, breach_id) REFERENCES compliance.breach(tenant_id, breach_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 2 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_set_actor`, `platform.tg_state_history`, `platform.tg_state_machine`, `platform.tg_vr_frozen`

### `compliance.cure_plan_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `compliance.cure_plan` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-003 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | COMPLIANCE_RISK_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `breach_id` | uuid | NOT NULL |  |  | c7000000-0000-0000-0000-000000000001 |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.252066+05:30 |
| 5 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 6 | `to_state` | text | NOT NULL |  |  | DRAFT |
| 7 | `cause` | text | NOT NULL |  |  | CREATE |
| 8 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000004 |

- **Primary key:** `PRIMARY KEY (tenant_id, breach_id, version_no, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, breach_id, version_no) REFERENCES compliance.cure_plan(tenant_id, breach_id, version_no)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `compliance.cure_plan_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of compliance.cure_plan.status (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-003 |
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

### `compliance.evidence_pack`

| Attribute | Value |
| --- | --- |
| Purpose | Evidence packs (content in Documents) *(source: DA-001 §4.11)* |
| First created in | DDL-003 |
| Time model | IO *(insert-only trigger (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | COMPLIANCE_RISK_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `pack_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `subject_type` | text | NOT NULL |  |  | EXAMPLE |
| 4 | `subject_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 5 | `document_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 6 | `content_sha256` | bytea | NOT NULL |  |  | (bytea) |
| 7 | `created_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |
| 8 | `created_by` | uuid | null | `platform.current_user_id()` |  | NULL |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, pack_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 2 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`

### `compliance.exemption`

| Attribute | Value |
| --- | --- |
| Purpose | Temporary exemption with expiry *(source: DA-001 §4.11)* |
| First created in | DDL-003 |
| Time model | SM *(state-machine trigger (rule T7))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `valid_period` (business validity) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | COMPLIANCE_RISK_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `exemption_id` | uuid | NOT NULL | `gen_random_uuid()` |  | c5000000-0000-0000-0000-000000000001 |
| 3 | `rule_id` | uuid | NOT NULL |  |  | c2000000-0000-0000-0000-000000000001 |
| 4 | `scheme_id` | uuid | NOT NULL |  |  | 30000000-0000-0000-0000-000000000001 |
| 5 | `valid_period` | daterange | NOT NULL |  |  | [2026-11-20,2026-12-20) |
| 6 | `reason` | text | NOT NULL |  |  | Index rebalance overlap |
| 7 | `state` | text | NOT NULL | `'REQUESTED'::text` |  | GRANTED |
| 8 | `requested_by` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000001 |
| 9 | `granted_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000004 |
| 10 | `granted_at` | timestamp with time zone | null |  |  | 2026-12-12T20:25:05.204426+05:30 |
| 11 | `approval_request_id` | uuid | null |  |  | f0000000-0000-0000-0000-0000000000c4 |
| 12 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.199676+05:30 |
| 13 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.202639+05:30 |
| 14 | `row_version` | integer | NOT NULL | `1` |  | 2 |

- **Primary key:** `PRIMARY KEY (tenant_id, exemption_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, rule_id) REFERENCES compliance.rule(tenant_id, rule_id)`; `FOREIGN KEY (tenant_id, scheme_id) REFERENCES product.scheme(tenant_id, scheme_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 3 (see the DDL)
- **Triggers (rules enforced in the database):** `compliance.tg_exemption_fixed`, `platform.tg_bump_version`, `platform.tg_set_actor`, `platform.tg_set_checker`, `platform.tg_state_history`, `platform.tg_state_machine`

### `compliance.exemption_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `compliance.exemption` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-003 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | COMPLIANCE_RISK_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `exemption_id` | uuid | NOT NULL |  |  | c5000000-0000-0000-0000-000000000001 |
| 3 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.20118+05:30 |
| 4 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 5 | `to_state` | text | NOT NULL |  |  | REQUESTED |
| 6 | `cause` | text | NOT NULL |  |  | CREATE |
| 7 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000001 |

- **Primary key:** `PRIMARY KEY (tenant_id, exemption_id, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, exemption_id) REFERENCES compliance.exemption(tenant_id, exemption_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `compliance.exemption_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of compliance.exemption.state (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-003 |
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

### `compliance.impact_assessment`

| Attribute | Value |
| --- | --- |
| Purpose | Impact of a regulatory change, linked to register entries *(source: DA-001 §4.11)* |
| First created in | DDL-003 |
| Time model | VR *(frozen-version trigger; its status is a state machine (rule T6))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | COMPLIANCE_RISK_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `assessment_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `title` | text | NOT NULL |  |  | EXAMPLE |
| 5 | `summary` | text | NOT NULL |  |  | EXAMPLE |
| 6 | `affected_domains` | text[] | NOT NULL |  |  | {} |
| 7 | `status` | text | NOT NULL | `'DRAFT'::text` |  | EXAMPLE |
| 8 | `maker_user_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 9 | `approval_request_id` | uuid | null |  |  | NULL |
| 10 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-11-30T10:00:00+00:00 |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, assessment_id, version_no)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 3 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_set_actor`, `platform.tg_state_history`, `platform.tg_state_machine`, `platform.tg_vr_frozen`

### `compliance.impact_assessment_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `compliance.impact_assessment` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-003 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | COMPLIANCE_RISK_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `assessment_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |
| 5 | `from_state` | text | NOT NULL |  |  | EXAMPLE |
| 6 | `to_state` | text | NOT NULL |  |  | EXAMPLE |
| 7 | `cause` | text | NOT NULL |  |  | EXAMPLE |
| 8 | `changed_by` | uuid | null |  |  | NULL |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, assessment_id, version_no, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, assessment_id, version_no) REFERENCES compliance.impact_assessment(tenant_id, assessment_id, version_no)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `compliance.impact_assessment_link`

| Attribute | Value |
| --- | --- |
| Purpose | Links an impact-assessment version to each regulation-register entry it covers; rows change only while the version is `DRAFT` *(source: written for DBE-001 from the DDL)* |
| First created in | DDL-003 |
| Time model | MU *(rows of a parent record, changeable only while the parent is in its open state (rule T9))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | COMPLIANCE_RISK_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `assessment_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `regulation_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, assessment_id, version_no, regulation_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, assessment_id, version_no) REFERENCES compliance.impact_assessment(tenant_id, assessment_id, version_no)`; `FOREIGN KEY (tenant_id, regulation_id) REFERENCES compliance.regulation(tenant_id, regulation_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_parent_state_guard`

### `compliance.impact_assessment_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of compliance.impact_assessment.status (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-003 |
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

### `compliance.load_run`

| Attribute | Value |
| --- | --- |
| Purpose | Provenance of regulatory-source loads (INT-013) *(source: DA-001 §4.11)* |
| First created in | DDL-003 |
| Time model | MU *(no insert-only, state or version trigger (rule T10); DA-001 §4.11 says IO — see DBE-001 §7)* |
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

### `compliance.pretrade_override`

| Attribute | Value |
| --- | --- |
| Purpose | Override request and decision for a BLOCK result (T7) *(source: DA-001 §4.11)* |
| First created in | DDL-003 |
| Time model | SM *(state-machine trigger (rule T7))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | COMPLIANCE_RISK_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `override_id` | uuid | NOT NULL | `gen_random_uuid()` |  | c6000000-0000-0000-0000-000000000001 |
| 3 | `order_id` | uuid | NOT NULL |  |  | 70000000-0000-0000-0000-000000000010 |
| 4 | `order_version` | integer | NOT NULL |  |  | 1 |
| 5 | `check_run_id` | uuid | NOT NULL |  |  | c3000000-0000-0000-0000-000000000001 |
| 6 | `reason` | text | NOT NULL |  |  | Index event; breach cured within two days |
| 7 | `state` | text | NOT NULL | `'REQUESTED'::text` |  | APPROVED |
| 8 | `requested_by` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000002 |
| 9 | `approval_request_id` | uuid | null |  |  | f0000000-0000-0000-0000-0000000000c5 |
| 10 | `decided_at` | timestamp with time zone | null |  |  | 2026-12-12T20:25:05.217486+05:30 |
| 11 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.20901+05:30 |
| 12 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.20901+05:30 |
| 13 | `row_version` | integer | NOT NULL | `1` |  | 2 |

- **Primary key:** `PRIMARY KEY (tenant_id, override_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, check_run_id) REFERENCES compliance.check_run(tenant_id, check_run_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** `btree (tenant_id, order_id, order_version) WHERE (state = ANY (ARRAY['REQUESTED'::text, 'APPROVED'::text]))`
- **Check constraints:** 3 (see the DDL)
- **Triggers (rules enforced in the database):** `compliance.tg_override_rules`, `platform.tg_bump_version`, `platform.tg_set_actor`, `platform.tg_state_history`, `platform.tg_state_machine`

### `compliance.pretrade_override_approval`

| Attribute | Value |
| --- | --- |
| Purpose | Each approver's decision (CCO, CIO) on a pre-trade override: two different people; a rejection needs a comment (insert-only) *(source: written for DBE-001 from the DDL)* |
| First created in | DDL-003 |
| Time model | IO *(insert-only trigger (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | COMPLIANCE_RISK_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `override_id` | uuid | NOT NULL |  |  | c6000000-0000-0000-0000-000000000001 |
| 3 | `approver_role` | text | NOT NULL |  |  | CCO |
| 4 | `approver_user_id` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000004 |
| 5 | `decision` | text | NOT NULL |  |  | APPROVE |
| 6 | `comment` | text | null |  |  | NULL |
| 7 | `decided_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.214839+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, override_id, approver_role)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, override_id) REFERENCES compliance.pretrade_override(tenant_id, override_id)`
- **Unique and exclusion constraints:** `UNIQUE (tenant_id, override_id, approver_user_id)`
- **Other indexes:** none
- **Check constraints:** 3 (see the DDL)
- **Triggers (rules enforced in the database):** `compliance.tg_override_children`, `platform.tg_immutable`, `platform.tg_set_actor`

### `compliance.pretrade_override_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `compliance.pretrade_override` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-003 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | COMPLIANCE_RISK_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `override_id` | uuid | NOT NULL |  |  | c6000000-0000-0000-0000-000000000001 |
| 3 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.211999+05:30 |
| 4 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 5 | `to_state` | text | NOT NULL |  |  | REQUESTED |
| 6 | `cause` | text | NOT NULL |  |  | CREATE |
| 7 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000002 |

- **Primary key:** `PRIMARY KEY (tenant_id, override_id, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, override_id) REFERENCES compliance.pretrade_override(tenant_id, override_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `compliance.pretrade_override_result`

| Attribute | Value |
| --- | --- |
| Purpose | The BLOCK and INDETERMINATE check results that a pre-trade override names (insert-only) *(source: written for DBE-001 from the DDL)* |
| First created in | DDL-003 |
| Time model | IO *(insert-only trigger (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `checked_on` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | COMPLIANCE_RISK_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `override_id` | uuid | NOT NULL |  |  | c6000000-0000-0000-0000-000000000001 |
| 3 | `checked_on` | date | NOT NULL |  |  | 2026-11-24 |
| 4 | `result_id` | uuid | NOT NULL |  |  | c4000000-0000-0000-0000-000000000001 |

- **Primary key:** `PRIMARY KEY (tenant_id, override_id, checked_on, result_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, checked_on, result_id) REFERENCES compliance.check_result(tenant_id, checked_on, result_id)`; `FOREIGN KEY (tenant_id, checked_on, result_id) REFERENCES compliance.check_result_2026(tenant_id, checked_on, result_id)`; `FOREIGN KEY (tenant_id, checked_on, result_id) REFERENCES compliance.check_result_2027(tenant_id, checked_on, result_id)`; `FOREIGN KEY (tenant_id, override_id) REFERENCES compliance.pretrade_override(tenant_id, override_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `compliance.tg_override_children`, `platform.tg_immutable`

### `compliance.pretrade_override_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of compliance.pretrade_override.state (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-003 |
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

### `compliance.regulation`

| Attribute | Value |
| --- | --- |
| Purpose | Regulatory register entry (fields to be extended by REG-001) *(source: DA-001 §4.11)* |
| First created in | DDL-000 |
| Time model | BT *(anchor of a bi-temporal entity; versions in `compliance.regulation_version` (DA-001 §3.1))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | COMPLIANCE_RISK_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `regulation_id` | uuid | NOT NULL | `gen_random_uuid()` |  | c1000000-0000-0000-0000-000000000001 |
| 3 | `source` | text | NOT NULL |  |  | SEBI |
| 4 | `reference` | text | NOT NULL |  |  | MC-MF-2026 |
| 5 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.16747+05:30 |
| 6 | `created_by` | uuid | null | `platform.current_user_id()` |  | 10000000-0000-0000-0000-000000000004 |

- **Primary key:** `PRIMARY KEY (tenant_id, regulation_id)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** `UNIQUE (tenant_id, source, reference)`
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`

### `compliance.regulation_version`

| Attribute | Value |
| --- | --- |
| Purpose | Versions of `compliance.regulation` (anchor and versions, DA-001 §3.1) *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-003 |
| Time model | BT *(bi-temporal triggers (rule T5))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `valid_period` (business validity); `recorded_at` / `superseded_at` (system time); business date: `published_on`, `effective_on` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | COMPLIANCE_RISK_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `regulation_id` | uuid | NOT NULL |  |  | c1000000-0000-0000-0000-000000000001 |
| 3 | `valid_period` | daterange | NOT NULL |  |  | [2026-01-01,) |
| 4 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.168921+05:30 |
| 5 | `superseded_at` | timestamp with time zone | null |  |  | NULL |
| 6 | `document_title` | text | NOT NULL |  |  | Master Circular for Mutual Funds |
| 7 | `published_on` | date | null |  |  | NULL |
| 8 | `effective_on` | date | null |  |  | NULL |
| 9 | `domain` | text | NOT NULL |  |  | INVESTMENT_LIMITS |
| 10 | `system_control` | text | null |  |  | NULL |
| 11 | `responsible_dept` | text | NOT NULL |  |  | DEP-09 |
| 12 | `validation_requirement` | text | null |  |  | NULL |
| 13 | `verification_status` | text | NOT NULL |  |  | DOCUMENT_VERIFIED |
| 14 | `classification` | text | NOT NULL |  |  | REG |
| 15 | `source_url` | text | null |  |  | NULL |
| 16 | `load_run_id` | uuid | null |  |  | NULL |
| 17 | `source_system` | text | NOT NULL | `'AMC_OS_MANUAL'::text` |  | AMC_OS_MANUAL |
| 18 | `source_record_ref` | text | null |  |  | NULL |
| 19 | `source_as_of` | timestamp with time zone | null |  |  | NULL |
| 20 | `licence_tag` | text | null |  |  | NULL |
| 21 | `data_classification` | text | NOT NULL | `'INTERNAL'::text` |  | INTERNAL |
| 22 | `approval_request_id` | uuid | null |  |  | f0000000-0000-0000-0000-0000000000c1 |

- **Primary key:** `PRIMARY KEY (tenant_id, regulation_id, valid_period, recorded_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, load_run_id) REFERENCES compliance.load_run(tenant_id, load_run_id)`; `FOREIGN KEY (tenant_id, regulation_id) REFERENCES compliance.regulation(tenant_id, regulation_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING gist (tenant_id WITH =, regulation_id WITH =, valid_period WITH &&) WHERE ((superseded_at IS NULL)) DEFERRABLE INITIALLY DEFERRED`
- **Other indexes:** none
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_guard`, `platform.tg_bt_stamp`, `platform.tg_bt_supersede`, `platform.tg_load_run_open`

### `compliance.regulation_version_closure`

| Attribute | Value |
| --- | --- |
| Purpose | Ends (END) or retracts (RETRACT) versions of compliance.regulation_version, with who, when, why and under which request (DA-001 §11, BT-3, BT-4, D-76). Insert-only. *(source: table comment in the DDL)* |
| First created in | DDL-003 |
| Time model | IO *(BT closure rows, D-76 (rule T4))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `end_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | COMPLIANCE_RISK_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `regulation_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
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
- **Other indexes:** `btree (tenant_id, regulation_id, recorded_at)`
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_close`, `platform.tg_bt_closure_stamp`, `platform.tg_immutable`

### `compliance.report_definition`

| Attribute | Value |
| --- | --- |
| Purpose | Regulatory report definitions, runs and filing acknowledgements *(source: DA-001 §4.11)* |
| First created in | DDL-003 |
| Time model | VR *(frozen-version trigger; its status is a state machine (rule T6))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `valid_period` (business validity) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | COMPLIANCE_RISK_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `report_code` | text | NOT NULL |  |  | TRUSTEE_MONTHLY |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `name` | text | NOT NULL |  |  | Monthly breaches and overrides |
| 5 | `recipient` | text | NOT NULL |  |  | TRUSTEES |
| 6 | `frequency` | text | NOT NULL |  |  | MONTHLY |
| 7 | `template_document_id` | uuid | null |  |  | NULL |
| 8 | `valid_period` | daterange | NOT NULL |  |  | [2026-01-01,) |
| 9 | `status` | text | NOT NULL | `'DRAFT'::text` |  | APPROVED |
| 10 | `maker_user_id` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000004 |
| 11 | `approval_request_id` | uuid | null |  |  | f0000000-0000-0000-0000-0000000000c7 |
| 12 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.257159+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, report_code, version_no)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING gist (tenant_id WITH =, report_code WITH =, valid_period WITH &&) WHERE ((status = 'APPROVED'::text))`
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_set_actor`, `platform.tg_state_history`, `platform.tg_state_machine`, `platform.tg_vr_frozen`

### `compliance.report_definition_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `compliance.report_definition` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-003 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | COMPLIANCE_RISK_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `report_code` | text | NOT NULL |  |  | TRUSTEE_MONTHLY |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.259119+05:30 |
| 5 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 6 | `to_state` | text | NOT NULL |  |  | DRAFT |
| 7 | `cause` | text | NOT NULL |  |  | CREATE |
| 8 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000004 |

- **Primary key:** `PRIMARY KEY (tenant_id, report_code, version_no, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, report_code, version_no) REFERENCES compliance.report_definition(tenant_id, report_code, version_no)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `compliance.report_definition_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of compliance.report_definition.status (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-003 |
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

### `compliance.report_run`

| Attribute | Value |
| --- | --- |
| Purpose | Regulatory report definitions, runs and filing acknowledgements *(source: DA-001 §4.11)* |
| First created in | DDL-003 |
| Time model | SM *(state-machine trigger (rule T7))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | COMPLIANCE_RISK_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `report_run_id` | uuid | NOT NULL | `gen_random_uuid()` |  | c8000000-0000-0000-0000-000000000001 |
| 3 | `report_code` | text | NOT NULL |  |  | TRUSTEE_MONTHLY |
| 4 | `version_no` | integer | NOT NULL |  |  | 1 |
| 5 | `period` | daterange | NOT NULL |  |  | [2026-11-01,2026-12-01) |
| 6 | `content_document_id` | uuid | null |  |  | NULL |
| 7 | `content_sha256` | bytea | null |  |  | (bytea, 32 bytes) |
| 8 | `state` | text | NOT NULL | `'DRAFT'::text` |  | ACKNOWLEDGED |
| 9 | `prepared_by` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000004 |
| 10 | `approved_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000002 |
| 11 | `approved_at` | timestamp with time zone | null |  |  | 2026-12-12T20:25:05.26785+05:30 |
| 12 | `filed_at` | timestamp with time zone | null |  |  | 2026-12-12T20:25:05.257159+05:30 |
| 13 | `filing_ack_ref` | text | null |  |  | ACK-123 |
| 14 | `approval_request_id` | uuid | null |  |  | f0000000-0000-0000-0000-0000000000c8 |
| 15 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.257159+05:30 |
| 16 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.257159+05:30 |
| 17 | `row_version` | integer | NOT NULL | `1` |  | 5 |

- **Primary key:** `PRIMARY KEY (tenant_id, report_run_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, report_code, version_no) REFERENCES compliance.report_definition(tenant_id, report_code, version_no)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `compliance.tg_report_run_rules`, `platform.tg_bump_version`, `platform.tg_set_actor`, `platform.tg_set_checker`, `platform.tg_state_history`, `platform.tg_state_machine`

### `compliance.report_run_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `compliance.report_run` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-003 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | COMPLIANCE_RISK_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `report_run_id` | uuid | NOT NULL |  |  | c8000000-0000-0000-0000-000000000001 |
| 3 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.26491+05:30 |
| 4 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 5 | `to_state` | text | NOT NULL |  |  | DRAFT |
| 6 | `cause` | text | NOT NULL |  |  | CREATE |
| 7 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000004 |

- **Primary key:** `PRIMARY KEY (tenant_id, report_run_id, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, report_run_id) REFERENCES compliance.report_run(tenant_id, report_run_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `compliance.report_run_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of compliance.report_run.state (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-003 |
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

### `compliance.rule`

| Attribute | Value |
| --- | --- |
| Purpose | Rule header with class `REGULATORY`, `MANDATE`, `INTERNAL_RISK`, `HOUSE_LIMIT` *(source: DA-001 §4.11)* |
| First created in | DDL-000 |
| Time model | MU *(no insert-only, state or version trigger (rule T10))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | COMPLIANCE_RISK_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `rule_id` | uuid | NOT NULL | `gen_random_uuid()` |  | c2000000-0000-0000-0000-000000000001 |
| 3 | `rule_code` | text | NOT NULL |  |  | SINGLE_ISSUER_EQ |
| 4 | `regulation_id` | uuid | NOT NULL |  |  | c1000000-0000-0000-0000-000000000001 |
| 5 | `rule_class` | text | NOT NULL |  |  | REGULATORY |
| 6 | `name` | text | null |  |  | NULL |
| 7 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.16747+05:30 |
| 8 | `created_by` | uuid | null | `platform.current_user_id()` |  | 10000000-0000-0000-0000-000000000004 |

- **Primary key:** `PRIMARY KEY (tenant_id, rule_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, regulation_id) REFERENCES compliance.regulation(tenant_id, regulation_id)`
- **Unique and exclusion constraints:** `UNIQUE (tenant_id, rule_code)`
- **Other indexes:** none
- **Check constraints:** 1 (see the DDL)
- **Triggers (rules enforced in the database):** `compliance.tg_rule_fixed`

### `compliance.rule_parameter`

| Attribute | Value |
| --- | --- |
| Purpose | Threshold values per rule version and scope *(source: DA-001 §4.11)* |
| First created in | DDL-000 |
| Time model | VR *(rows of a parent record, changeable only while the parent is in its open state (rule T9))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | COMPLIANCE_RISK_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `rule_id` | uuid | NOT NULL |  |  | c2000000-0000-0000-0000-000000000001 |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `param_name` | text | NOT NULL |  |  | max_pct_net_assets |
| 5 | `scope_key` | text | NOT NULL | `'*'::text` |  | * |
| 6 | `param_value` | numeric(20,8) | NOT NULL |  |  | 10.00000000 |

- **Primary key:** `PRIMARY KEY (tenant_id, rule_id, version_no, param_name, scope_key)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, rule_id, version_no) REFERENCES compliance.rule_version(tenant_id, rule_id, version_no)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_parent_state_guard`

### `compliance.rule_test_case`

| Attribute | Value |
| --- | --- |
| Purpose | Test cases per rule version and each run's result *(source: DA-001 §4.11)* |
| First created in | DDL-003 |
| Time model | IO *(insert-only trigger (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | COMPLIANCE_RISK_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `test_case_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 0e0afade-86e8-4115-aae6-44982612fb97 |
| 3 | `rule_id` | uuid | NOT NULL |  |  | c2000000-0000-0000-0000-000000000001 |
| 4 | `version_no` | integer | NOT NULL |  |  | 1 |
| 5 | `name` | text | NOT NULL |  |  | over limit |
| 6 | `input` | jsonb | NOT NULL |  |  | {"issuer_pct":"10.5"} |
| 7 | `expected_outcome` | text | NOT NULL |  |  | BLOCK |
| 8 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.176705+05:30 |
| 9 | `created_by` | uuid | null | `platform.current_user_id()` |  | 10000000-0000-0000-0000-000000000004 |

- **Primary key:** `PRIMARY KEY (tenant_id, test_case_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, rule_id, version_no) REFERENCES compliance.rule_version(tenant_id, rule_id, version_no)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 1 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`, `platform.tg_parent_state_guard`

### `compliance.rule_test_run`

| Attribute | Value |
| --- | --- |
| Purpose | Test cases per rule version and each run's result *(source: DA-001 §4.11)* |
| First created in | DDL-003 |
| Time model | IO *(insert-only trigger (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | COMPLIANCE_RISK_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `test_run_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 1960a306-2d3e-4e00-a879-c411da8212e2 |
| 3 | `rule_id` | uuid | NOT NULL |  |  | c2000000-0000-0000-0000-000000000001 |
| 4 | `version_no` | integer | NOT NULL |  |  | 1 |
| 5 | `engine_version` | text | NOT NULL |  |  | FE-04@0.1.0 |
| 6 | `cases_total` | integer | NOT NULL |  |  | 1 |
| 7 | `cases_passed` | integer | NOT NULL |  |  | 1 |
| 8 | `outcome` | text | NOT NULL |  |  | PASSED |
| 9 | `run_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.179522+05:30 |
| 10 | `run_by` | uuid | null | `platform.current_user_id()` |  | 10000000-0000-0000-0000-000000000004 |

- **Primary key:** `PRIMARY KEY (tenant_id, test_run_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, rule_id, version_no) REFERENCES compliance.rule_version(tenant_id, rule_id, version_no)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 6 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`

### `compliance.rule_version`

| Attribute | Value |
| --- | --- |
| Purpose | Versioned rule definition, effective range, tests flag *(source: DA-001 §4.11)* |
| First created in | DDL-000 |
| Time model | VR *(state-machine trigger (rule T7); a version with a state-machine status)* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `valid_period` (business validity) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | COMPLIANCE_RISK_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `rule_id` | uuid | NOT NULL |  |  | c2000000-0000-0000-0000-000000000003 |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `definition` | jsonb | NOT NULL |  |  | {"measure":"issuer_pct"} |
| 5 | `severity` | text | NOT NULL |  |  | BLOCK |
| 6 | `timing` | text | NOT NULL |  |  | PRE |
| 7 | `valid_period` | daterange | NOT NULL |  |  | [2026-01-01,) |
| 8 | `status` | text | NOT NULL | `'DRAFT'::text` |  | DRAFT |
| 9 | `tests_passed` | boolean | NOT NULL | `false` |  | false |
| 10 | `author_user_id` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000004 |
| 11 | `approval_request_id` | uuid | null |  |  | NULL |
| 12 | `approved_by` | uuid | null |  |  | NULL |
| 13 | `approved_at` | timestamp with time zone | null |  |  | NULL |
| 14 | `committee_minute_ref` | text | null |  |  | NULL |
| 15 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.16747+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, rule_id, version_no)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, rule_id) REFERENCES compliance.rule(tenant_id, rule_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING gist (tenant_id WITH =, rule_id WITH =, valid_period WITH &&) WHERE ((status = 'APPROVED'::text))`
- **Other indexes:** none
- **Check constraints:** 7 (see the DDL)
- **Triggers (rules enforced in the database):** `compliance.tg_rule_version_rules`, `platform.tg_set_actor`, `platform.tg_set_checker`, `platform.tg_state_history`, `platform.tg_state_machine`

### `compliance.rule_version_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `compliance.rule_version` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-003 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | COMPLIANCE_RISK_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `rule_id` | uuid | NOT NULL |  |  | c2000000-0000-0000-0000-000000000001 |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.174038+05:30 |
| 5 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 6 | `to_state` | text | NOT NULL |  |  | DRAFT |
| 7 | `cause` | text | NOT NULL |  |  | CREATE |
| 8 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000004 |

- **Primary key:** `PRIMARY KEY (tenant_id, rule_id, version_no, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, rule_id, version_no) REFERENCES compliance.rule_version(tenant_id, rule_id, version_no)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `compliance.rule_version_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of compliance.rule_version.status (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-003 |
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

## risk

### `risk.alert_threshold`

| Attribute | Value |
| --- | --- |
| Purpose | Alert thresholds that make Risk raise an alert (early-warning levels). The **limits** themselves are Compliance rules of class `INTERNAL_RISK`, written by the Risk team and approved by the CRO inside the rule engine (owner decision D-33; PRD-009 BRL-D09-003) *(source: DA-001 §4.12)* |
| First created in | DDL-003 |
| Time model | VR *(frozen-version trigger; its status is a state machine (rule T6))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `valid_period` (business validity) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | COMPLIANCE_RISK_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `threshold_id` | uuid | NOT NULL |  |  | d3000000-0000-0000-0000-000000000002 |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `metric_code` | text | NOT NULL |  |  | MOD_DURATION |
| 5 | `scope_key` | text | NOT NULL | `'*'::text` |  | * |
| 6 | `direction` | text | NOT NULL |  |  | ABOVE |
| 7 | `threshold_value` | numeric(30,10) | NOT NULL |  |  | 6.0000000000 |
| 8 | `escalate_after` | interval | NOT NULL |  |  | 04:00:00 |
| 9 | `valid_period` | daterange | NOT NULL |  |  | [2026-01-01,) |
| 10 | `status` | text | NOT NULL | `'DRAFT'::text` |  | DRAFT |
| 11 | `maker_user_id` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000001 |
| 12 | `approval_request_id` | uuid | null |  |  | NULL |
| 13 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.27049+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, threshold_id, version_no)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING gist (tenant_id WITH =, threshold_id WITH =, valid_period WITH &&) WHERE ((status = 'APPROVED'::text))`
- **Other indexes:** none
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_set_actor`, `platform.tg_state_history`, `platform.tg_state_machine`, `platform.tg_vr_frozen`

### `risk.alert_threshold_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `risk.alert_threshold` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-003 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | COMPLIANCE_RISK_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `threshold_id` | uuid | NOT NULL |  |  | d3000000-0000-0000-0000-000000000001 |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.27968+05:30 |
| 5 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 6 | `to_state` | text | NOT NULL |  |  | DRAFT |
| 7 | `cause` | text | NOT NULL |  |  | CREATE |
| 8 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000001 |

- **Primary key:** `PRIMARY KEY (tenant_id, threshold_id, version_no, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, threshold_id, version_no) REFERENCES risk.alert_threshold(tenant_id, threshold_id, version_no)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `risk.alert_threshold_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of risk.alert_threshold.status (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-003 |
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

### `risk.attribution_result`

| Attribute | Value |
| --- | --- |
| Purpose | Risk attribution per run *(source: DA-001 §4.12)* |
| First created in | DDL-003 |
| Time model | IO *(insert-only trigger (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | COMPLIANCE_RISK_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `risk_run_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `factor_code` | text | NOT NULL |  |  | EXAMPLE |
| 4 | `contribution` | numeric(30,10) | NOT NULL |  |  | 1.0000000000 |
| 5 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, risk_run_id, factor_code)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, risk_run_id) REFERENCES risk.risk_run(tenant_id, risk_run_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`, `platform.tg_parent_state_guard`

### `risk.counterparty_exposure`

| Attribute | Value |
| --- | --- |
| Purpose | Exposure per counterparty per date (T5), summary only *(source: DA-001 §4.12)* |
| First created in | DDL-003 |
| Time model | IO *(insert-only trigger (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `as_of_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | COMPLIANCE_RISK_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `as_of_date` | date | NOT NULL |  |  | 2026-11-30 |
| 3 | `counterparty_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 4 | `risk_run_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 5 | `exposure_amount` | numeric(24,4) | NOT NULL |  |  | 1.0000 |
| 6 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, as_of_date, counterparty_id, risk_run_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, counterparty_id) REFERENCES master.counterparty(tenant_id, counterparty_id)`; `FOREIGN KEY (tenant_id, risk_run_id) REFERENCES risk.risk_run(tenant_id, risk_run_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`, `platform.tg_parent_state_guard`

### `risk.metric_result`

| Attribute | Value |
| --- | --- |
| Purpose | Summary result per run, measure and scope *(source: DA-001 §4.12)* |
| First created in | DDL-003 |
| Time model | IO *(insert-only trigger (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | COMPLIANCE_RISK_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `risk_run_id` | uuid | NOT NULL |  |  | d4000000-0000-0000-0000-000000000001 |
| 3 | `metric_code` | text | NOT NULL |  |  | MOD_DURATION |
| 4 | `scope_key` | text | NOT NULL | `'SCHEME'::text` |  | SCHEME |
| 5 | `model_id` | uuid | NOT NULL |  |  | d1000000-0000-0000-0000-000000000001 |
| 6 | `model_version_no` | integer | NOT NULL |  |  | 1 |
| 7 | `metric_value` | numeric(30,10) | NOT NULL |  |  | 5.2000000000 |
| 8 | `is_interpolated` | boolean | NOT NULL | `false` |  | false |
| 9 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.292097+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, risk_run_id, metric_code, scope_key)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, model_id, model_version_no) REFERENCES risk.risk_model_version(tenant_id, model_id, version_no)`; `FOREIGN KEY (tenant_id, risk_run_id) REFERENCES risk.risk_run(tenant_id, risk_run_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`, `platform.tg_parent_state_guard`, `risk.tg_result_inputs_approved`

### `risk.model_validation`

| Attribute | Value |
| --- | --- |
| Purpose | Validation records per model version *(source: DA-001 §4.12)* |
| First created in | DDL-003 |
| Time model | IO *(insert-only trigger (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | COMPLIANCE_RISK_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `validation_id` | uuid | NOT NULL | `gen_random_uuid()` |  | facfd754-66eb-42ad-811d-5cc94682431c |
| 3 | `model_id` | uuid | NOT NULL |  |  | d1000000-0000-0000-0000-000000000001 |
| 4 | `version_no` | integer | NOT NULL |  |  | 1 |
| 5 | `validator_kind` | text | NOT NULL |  |  | INTERNAL |
| 6 | `validator_user_id` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000004 |
| 7 | `external_validator_name` | text | null |  |  | NULL |
| 8 | `evidence_document_id` | uuid | null |  |  | NULL |
| 9 | `outcome` | text | NOT NULL |  |  | PASSED |
| 10 | `conditions` | text | null |  |  | NULL |
| 11 | `validated_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.28505+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, validation_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, model_id, version_no) REFERENCES risk.risk_model_version(tenant_id, model_id, version_no)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`, `platform.tg_set_actor`, `risk.tg_model_validation_independent`

### `risk.report_pack`

| Attribute | Value |
| --- | --- |
| Purpose | Risk packs and their approval *(source: DA-001 §4.12)* |
| First created in | DDL-003 |
| Time model | SM *(state-machine trigger (rule T7))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | COMPLIANCE_RISK_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `pack_id` | uuid | NOT NULL | `gen_random_uuid()` |  | d6000000-0000-0000-0000-000000000001 |
| 3 | `pack_kind` | text | NOT NULL |  |  | BOARD |
| 4 | `period` | daterange | NOT NULL |  |  | [2026-10-01,2026-11-01) |
| 5 | `content_document_id` | uuid | null |  |  | NULL |
| 6 | `content_sha256` | bytea | null |  |  | (bytea, 32 bytes) |
| 7 | `state` | text | NOT NULL | `'DRAFT'::text` |  | PENDING_APPROVAL |
| 8 | `prepared_by` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000002 |
| 9 | `approved_by` | uuid | null |  |  | NULL |
| 10 | `approved_at` | timestamp with time zone | null |  |  | NULL |
| 11 | `approval_request_id` | uuid | null |  |  | NULL |
| 12 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.289378+05:30 |
| 13 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.289378+05:30 |
| 14 | `row_version` | integer | NOT NULL | `1` |  | 2 |

- **Primary key:** `PRIMARY KEY (tenant_id, pack_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 3 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bump_version`, `platform.tg_set_actor`, `platform.tg_set_checker`, `platform.tg_state_history`, `platform.tg_state_machine`, `risk.tg_report_pack_fixed`

### `risk.report_pack_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `risk.report_pack` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-003 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | COMPLIANCE_RISK_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `pack_id` | uuid | NOT NULL |  |  | d6000000-0000-0000-0000-000000000001 |
| 3 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.301977+05:30 |
| 4 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 5 | `to_state` | text | NOT NULL |  |  | DRAFT |
| 6 | `cause` | text | NOT NULL |  |  | CREATE |
| 7 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000002 |

- **Primary key:** `PRIMARY KEY (tenant_id, pack_id, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, pack_id) REFERENCES risk.report_pack(tenant_id, pack_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `risk.report_pack_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of risk.report_pack.state (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-003 |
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

### `risk.risk_alert`

| Attribute | Value |
| --- | --- |
| Purpose | Alerts with owner, status and escalation history *(source: DA-001 §4.12)* |
| First created in | DDL-003 |
| Time model | SM *(state-machine trigger (rule T7))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | COMPLIANCE_RISK_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `alert_id` | uuid | NOT NULL | `gen_random_uuid()` |  | d5000000-0000-0000-0000-000000000001 |
| 3 | `risk_run_id` | uuid | NOT NULL |  |  | d4000000-0000-0000-0000-000000000001 |
| 4 | `threshold_id` | uuid | NOT NULL |  |  | d3000000-0000-0000-0000-000000000001 |
| 5 | `threshold_version_no` | integer | NOT NULL |  |  | 1 |
| 6 | `scheme_id` | uuid | NOT NULL |  |  | 30000000-0000-0000-0000-000000000001 |
| 7 | `metric_code` | text | NOT NULL |  |  | MOD_DURATION |
| 8 | `observed_value` | numeric(30,10) | NOT NULL |  |  | 5.2000000000 |
| 9 | `owner_user_id` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000002 |
| 10 | `due_at` | timestamp with time zone | NOT NULL |  |  | 2026-12-13T00:25:05.289378+05:30 |
| 11 | `state` | text | NOT NULL | `'RAISED'::text` |  | CLOSED |
| 12 | `closure_comment` | text | null |  |  | Duration reduced by switching to shorter paper |
| 13 | `closed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000002 |
| 14 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.289378+05:30 |
| 15 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.289378+05:30 |
| 16 | `row_version` | integer | NOT NULL | `1` |  | 4 |

- **Primary key:** `PRIMARY KEY (tenant_id, alert_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, risk_run_id) REFERENCES risk.risk_run(tenant_id, risk_run_id)`; `FOREIGN KEY (tenant_id, scheme_id) REFERENCES product.scheme(tenant_id, scheme_id)`; `FOREIGN KEY (tenant_id, threshold_id, threshold_version_no) REFERENCES risk.alert_threshold(tenant_id, threshold_id, version_no)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 2 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bump_version`, `platform.tg_set_checker`, `platform.tg_state_history`, `platform.tg_state_machine`, `risk.tg_risk_alert_rules`

### `risk.risk_alert_history`

| Attribute | Value |
| --- | --- |
| Purpose | Each status change and escalation of an alert *(source: DA-001 §4.12)* |
| First created in | DDL-003 |
| Time model | IO *(state history written by trigger (rule T3); IO / LOG split as DA-001)* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | COMPLIANCE_RISK_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `alert_id` | uuid | NOT NULL |  |  | d5000000-0000-0000-0000-000000000001 |
| 3 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.296316+05:30 |
| 4 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 5 | `to_state` | text | NOT NULL |  |  | RAISED |
| 6 | `cause` | text | NOT NULL |  |  | CREATE |
| 7 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000009 |

- **Primary key:** `PRIMARY KEY (tenant_id, alert_id, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, alert_id) REFERENCES risk.risk_alert(tenant_id, alert_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `risk.risk_alert_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of risk.risk_alert.state (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-003 |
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
| 2 | `to_state` | text | NOT NULL |  |  | RAISED |
| 3 | `cause` | text | NOT NULL |  |  | CREATE |

- **Primary key:** `PRIMARY KEY (from_state, to_state, cause)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** none

### `risk.risk_model`

| Attribute | Value |
| --- | --- |
| Purpose | Model inventory entry (metric family, owner) *(source: DA-001 §4.12)* |
| First created in | DDL-003 |
| Time model | MU *(no insert-only, state or version trigger (rule T10))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | COMPLIANCE_RISK_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `model_id` | uuid | NOT NULL | `gen_random_uuid()` |  | d1000000-0000-0000-0000-000000000001 |
| 3 | `model_code` | text | NOT NULL |  |  | MOD_DURATION |
| 4 | `metric_family` | text | NOT NULL |  |  | DURATION |
| 5 | `name` | text | NOT NULL |  |  | Modified duration |
| 6 | `owner_user_id` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000001 |
| 7 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.27049+05:30 |
| 8 | `created_by` | uuid | null | `platform.current_user_id()` |  | 10000000-0000-0000-0000-000000000001 |
| 9 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.27049+05:30 |
| 10 | `row_version` | integer | NOT NULL | `1` |  | 1 |

- **Primary key:** `PRIMARY KEY (tenant_id, model_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** `UNIQUE (tenant_id, model_code)`
- **Other indexes:** none
- **Check constraints:** 1 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bump_version`

### `risk.risk_model_version`

| Attribute | Value |
| --- | --- |
| Purpose | Model versions with validation status and validator *(source: DA-001 §4.12)* |
| First created in | DDL-003 |
| Time model | VR *(frozen-version trigger; its status is a state machine (rule T6))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `valid_period` (business validity) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | COMPLIANCE_RISK_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `model_id` | uuid | NOT NULL |  |  | d1000000-0000-0000-0000-000000000001 |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `engine_version` | text | NOT NULL |  |  | FE-05@0.1.0 |
| 5 | `parameters` | jsonb | NOT NULL |  |  | {"compounding":"annual"} |
| 6 | `valid_period` | daterange | NOT NULL |  |  | [2026-01-01,) |
| 7 | `status` | text | NOT NULL | `'DRAFT'::text` |  | APPROVED |
| 8 | `maker_user_id` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000001 |
| 9 | `approved_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000002 |
| 10 | `approved_at` | timestamp with time zone | null |  |  | 2026-12-12T20:25:05.286115+05:30 |
| 11 | `approval_request_id` | uuid | null |  |  | f0000000-0000-0000-0000-0000000000d2 |
| 12 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.27049+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, model_id, version_no)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, model_id) REFERENCES risk.risk_model(tenant_id, model_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING gist (tenant_id WITH =, model_id WITH =, valid_period WITH &&) WHERE ((status = 'APPROVED'::text))`
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_set_actor`, `platform.tg_set_checker`, `platform.tg_state_history`, `platform.tg_state_machine`, `platform.tg_vr_frozen`, `risk.tg_model_version_validated`

### `risk.risk_model_version_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `risk.risk_model_version` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-003 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | COMPLIANCE_RISK_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `model_id` | uuid | NOT NULL |  |  | d1000000-0000-0000-0000-000000000001 |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.273058+05:30 |
| 5 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 6 | `to_state` | text | NOT NULL |  |  | DRAFT |
| 7 | `cause` | text | NOT NULL |  |  | CREATE |
| 8 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000001 |

- **Primary key:** `PRIMARY KEY (tenant_id, model_id, version_no, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, model_id, version_no) REFERENCES risk.risk_model_version(tenant_id, model_id, version_no)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `risk.risk_model_version_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of risk.risk_model_version.status (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-003 |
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

### `risk.risk_run`

| Attribute | Value |
| --- | --- |
| Purpose | One risk run per scheme and date with input manifest (M13); re-runs are new versions *(source: DA-001 §4.12)* |
| First created in | DDL-003 |
| Time model | SM *(state-machine trigger (rule T7))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `as_of_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | COMPLIANCE_RISK_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `risk_run_id` | uuid | NOT NULL | `gen_random_uuid()` |  | d4000000-0000-0000-0000-000000000001 |
| 3 | `scheme_id` | uuid | NOT NULL |  |  | 30000000-0000-0000-0000-000000000001 |
| 4 | `as_of_date` | date | NOT NULL |  |  | 2026-11-24 |
| 5 | `run_no` | integer | NOT NULL | `1` |  | 1 |
| 6 | `supersedes_run_id` | uuid | null |  |  | NULL |
| 7 | `snapshot_id` | uuid | NOT NULL |  |  | 892a5f47-e65d-4c31-9511-98a433219d0f |
| 8 | `input_manifest` | jsonb | NOT NULL |  |  | {"curve":"c-1","snapshot":"s-1"} |
| 9 | `engine_version` | text | NOT NULL |  |  | FE-05@0.1.0 |
| 10 | `state` | text | NOT NULL | `'REQUESTED'::text` |  | COMPLETED |
| 11 | `status_reason` | text | null |  |  | NULL |
| 12 | `requested_by` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000009 |
| 13 | `started_at` | timestamp with time zone | null |  |  | 2026-12-12T20:25:05.289378+05:30 |
| 14 | `finished_at` | timestamp with time zone | null |  |  | 2026-12-12T20:25:05.289378+05:30 |
| 15 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.28719+05:30 |
| 16 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.289378+05:30 |
| 17 | `row_version` | integer | NOT NULL | `1` |  | 3 |

- **Primary key:** `PRIMARY KEY (tenant_id, risk_run_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, scheme_id) REFERENCES product.scheme(tenant_id, scheme_id)`; `FOREIGN KEY (tenant_id, supersedes_run_id) REFERENCES risk.risk_run(tenant_id, risk_run_id)`
- **Unique and exclusion constraints:** `UNIQUE (tenant_id, scheme_id, as_of_date, run_no)`
- **Other indexes:** none
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bump_version`, `platform.tg_run_fixed`, `platform.tg_set_actor`, `platform.tg_state_history`, `platform.tg_state_machine`

### `risk.risk_run_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `risk.risk_run` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-003 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | COMPLIANCE_RISK_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `risk_run_id` | uuid | NOT NULL |  |  | d4000000-0000-0000-0000-000000000001 |
| 3 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.288727+05:30 |
| 4 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 5 | `to_state` | text | NOT NULL |  |  | REQUESTED |
| 6 | `cause` | text | NOT NULL |  |  | CREATE |
| 7 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000009 |

- **Primary key:** `PRIMARY KEY (tenant_id, risk_run_id, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, risk_run_id) REFERENCES risk.risk_run(tenant_id, risk_run_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `risk.risk_run_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of risk.risk_run.state (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-003 |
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

### `risk.scenario`

| Attribute | Value |
| --- | --- |
| Purpose | Stress-scenario library with versions and shocks *(source: DA-001 §4.12)* |
| First created in | DDL-003 |
| Time model | VR *(frozen-version trigger; its status is a state machine (rule T6))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | COMPLIANCE_RISK_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `scenario_id` | uuid | NOT NULL |  |  | d2000000-0000-0000-0000-000000000001 |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `scenario_code` | text | NOT NULL |  |  | RATES_UP_100 |
| 5 | `name` | text | NOT NULL |  |  | Rates up 100 bp |
| 6 | `description` | text | null |  |  | NULL |
| 7 | `status` | text | NOT NULL | `'DRAFT'::text` |  | DRAFT |
| 8 | `maker_user_id` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000001 |
| 9 | `approval_request_id` | uuid | null |  |  | NULL |
| 10 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.27049+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, scenario_id, version_no)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 2 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_set_actor`, `platform.tg_state_history`, `platform.tg_state_machine`, `platform.tg_vr_frozen`

### `risk.scenario_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `risk.scenario` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-003 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | COMPLIANCE_RISK_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `scenario_id` | uuid | NOT NULL |  |  | d2000000-0000-0000-0000-000000000001 |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.27678+05:30 |
| 5 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 6 | `to_state` | text | NOT NULL |  |  | DRAFT |
| 7 | `cause` | text | NOT NULL |  |  | CREATE |
| 8 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000001 |

- **Primary key:** `PRIMARY KEY (tenant_id, scenario_id, version_no, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, scenario_id, version_no) REFERENCES risk.scenario(tenant_id, scenario_id, version_no)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `risk.scenario_shock`

| Attribute | Value |
| --- | --- |
| Purpose | Shock per risk factor (absolute or relative) in one stress-scenario version; rows change only while the version is `DRAFT` *(source: written for DBE-001 from the DDL)* |
| First created in | DDL-003 |
| Time model | MU *(rows of a parent record, changeable only while the parent is in its open state (rule T9))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | COMPLIANCE_RISK_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `scenario_id` | uuid | NOT NULL |  |  | d2000000-0000-0000-0000-000000000001 |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `risk_factor` | text | NOT NULL |  |  | GSEC_10Y |
| 5 | `shock_kind` | text | NOT NULL |  |  | ABSOLUTE |
| 6 | `shock_value` | numeric(20,10) | NOT NULL |  |  | 0.0100000000 |

- **Primary key:** `PRIMARY KEY (tenant_id, scenario_id, version_no, risk_factor)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, scenario_id, version_no) REFERENCES risk.scenario(tenant_id, scenario_id, version_no)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 1 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_parent_state_guard`

### `risk.scenario_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of risk.scenario.status (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-003 |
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

### `risk.stress_result`

| Attribute | Value |
| --- | --- |
| Purpose | Result per run and scenario *(source: DA-001 §4.12)* |
| First created in | DDL-003 |
| Time model | IO *(insert-only trigger (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | COMPLIANCE_RISK_RECORD — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `risk_run_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `scenario_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 4 | `version_no` | integer | NOT NULL |  |  | 1 |
| 5 | `metric_code` | text | NOT NULL |  |  | EXAMPLE |
| 6 | `result_value` | numeric(30,10) | NOT NULL |  |  | 1.0000000000 |
| 7 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, risk_run_id, scenario_id, version_no, metric_code)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, risk_run_id) REFERENCES risk.risk_run(tenant_id, risk_run_id)`; `FOREIGN KEY (tenant_id, scenario_id, version_no) REFERENCES risk.scenario(tenant_id, scenario_id, version_no)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`, `platform.tg_parent_state_guard`, `risk.tg_result_inputs_approved`

## accounting

### `accounting.account`

| Attribute | Value |
| --- | --- |
| Purpose | Chart of accounts of the tenant: anchor per account code (foreign-key target for journal lines, the parent link and scheme accounts), effective-dated versions with class and statement-line mapping (§3.1 rule 1) *(source: DA-001 §4.13)* |
| First created in | DDL-000 |
| Time model | BT *(anchor of a bi-temporal entity; versions in `accounting.account_version` (DA-001 §3.1))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | BOOKS_OF_ACCOUNT — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `account_code` | text | NOT NULL |  |  | 1100 |
| 3 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:04.221197+05:30 |
| 4 | `created_by` | uuid | null | `platform.current_user_id()` |  | 10000000-0000-0000-0000-000000000001 |

- **Primary key:** `PRIMARY KEY (tenant_id, account_code)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`

### `accounting.account_version`

| Attribute | Value |
| --- | --- |
| Purpose | Versions of `accounting.account` (anchor and versions, DA-001 §3.1) *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-003 |
| Time model | BT *(bi-temporal triggers (rule T5))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `valid_period` (business validity); `recorded_at` / `superseded_at` (system time) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | BOOKS_OF_ACCOUNT — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `account_code` | text | NOT NULL |  |  | 1100 |
| 3 | `valid_period` | daterange | NOT NULL |  |  | [2026-01-01,) |
| 4 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:04.233098+05:30 |
| 5 | `superseded_at` | timestamp with time zone | null |  |  | NULL |
| 6 | `account_name` | text | NOT NULL |  |  | Investments - Equity |
| 7 | `account_class` | text | NOT NULL |  |  | ASSET |
| 8 | `normal_balance` | character(1) | NOT NULL |  |  | D |
| 9 | `is_postable` | boolean | NOT NULL | `true` |  | true |
| 10 | `parent_code` | text | null |  |  | NULL |
| 11 | `statement_line` | text | null |  |  | NULL |
| 12 | `approval_request_id` | uuid | NOT NULL |  |  | f0000000-0000-0000-0000-000000000001 |

- **Primary key:** `PRIMARY KEY (tenant_id, account_code, valid_period, recorded_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, account_code) REFERENCES accounting.account(tenant_id, account_code)`; `FOREIGN KEY (tenant_id, parent_code) REFERENCES accounting.account(tenant_id, account_code)`
- **Unique and exclusion constraints:** `EXCLUDE USING gist (tenant_id WITH =, account_code WITH =, valid_period WITH &&) WHERE ((superseded_at IS NULL)) DEFERRABLE INITIALLY DEFERRED`
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_guard`, `platform.tg_bt_stamp`, `platform.tg_bt_supersede`

### `accounting.account_version_closure`

| Attribute | Value |
| --- | --- |
| Purpose | Ends (END) or retracts (RETRACT) versions of accounting.account_version, with who, when, why and under which request (DA-001 §11, BT-3, BT-4, D-76). Insert-only. *(source: table comment in the DDL)* |
| First created in | DDL-003 |
| Time model | IO *(BT closure rows, D-76 (rule T4))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `end_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | BOOKS_OF_ACCOUNT — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `account_code` | text | NOT NULL |  |  | EXAMPLE |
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
- **Other indexes:** `btree (tenant_id, account_code, recorded_at)`
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_close`, `platform.tg_bt_closure_stamp`, `platform.tg_immutable`

### `accounting.accrual_run`

| Attribute | Value |
| --- | --- |
| Purpose | Accrual runs with inputs and versions (M13) *(source: DA-001 §4.13)* |
| First created in | DDL-003 |
| Time model | SM *(state-machine trigger (rule T7))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `accrual_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | BOOKS_OF_ACCOUNT — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `accrual_run_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `scheme_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 4 | `accrual_date` | date | NOT NULL |  |  | 2026-11-30 |
| 5 | `run_no` | integer | NOT NULL | `1` |  | 1 |
| 6 | `supersedes_run_id` | uuid | null |  |  | NULL |
| 7 | `input_manifest` | jsonb | NOT NULL |  |  | {} |
| 8 | `engine_version` | text | NOT NULL |  |  | EXAMPLE |
| 9 | `state` | text | NOT NULL | `'REQUESTED'::text` |  | EXAMPLE |
| 10 | `requested_by` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 11 | `started_at` | timestamp with time zone | null |  |  | NULL |
| 12 | `finished_at` | timestamp with time zone | null |  |  | NULL |
| 13 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-11-30T10:00:00+00:00 |
| 14 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-11-30T10:00:00+00:00 |
| 15 | `row_version` | integer | NOT NULL | `1` |  | 1 |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, accrual_run_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, scheme_id) REFERENCES product.scheme(tenant_id, scheme_id)`; `FOREIGN KEY (tenant_id, supersedes_run_id) REFERENCES accounting.accrual_run(tenant_id, accrual_run_id)`
- **Unique and exclusion constraints:** `UNIQUE (tenant_id, scheme_id, accrual_date, run_no)`
- **Other indexes:** none
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bump_version`, `platform.tg_run_fixed`, `platform.tg_set_actor`, `platform.tg_state_history`, `platform.tg_state_machine`

### `accounting.accrual_run_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `accounting.accrual_run` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-003 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | BOOKS_OF_ACCOUNT — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `accrual_run_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |
| 4 | `from_state` | text | NOT NULL |  |  | EXAMPLE |
| 5 | `to_state` | text | NOT NULL |  |  | EXAMPLE |
| 6 | `cause` | text | NOT NULL |  |  | EXAMPLE |
| 7 | `changed_by` | uuid | null |  |  | NULL |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, accrual_run_id, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, accrual_run_id) REFERENCES accounting.accrual_run(tenant_id, accrual_run_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `accounting.accrual_run_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of accounting.accrual_run.state (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-003 |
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

### `accounting.journal_batch`

| Attribute | Value |
| --- | --- |
| Purpose | Balanced batch of lines from one source event, with posting-rule version, `accounting_date` and new `effective_date` *(source: DA-001 §4.13)* |
| First created in | DDL-000 |
| Time model | IO *(insert-only trigger (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `accounting_date`, `effective_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | BOOKS_OF_ACCOUNT — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `batch_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 50000000-0000-0000-0000-000000000002 |
| 3 | `scheme_id` | uuid | NOT NULL |  |  | 30000000-0000-0000-0000-000000000001 |
| 4 | `accounting_date` | date | NOT NULL |  |  | 2026-11-19 |
| 5 | `source_type` | text | NOT NULL |  |  | settlement.trade |
| 6 | `source_id` | uuid | null |  |  | NULL |
| 7 | `is_manual` | boolean | NOT NULL | `false` |  | false |
| 8 | `reverses_batch_id` | uuid | null |  |  | NULL |
| 9 | `approval_request_id` | uuid | null |  |  | NULL |
| 10 | `posted_by` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000001 |
| 11 | `posted_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:04.251755+05:30 |
| 12 | `idempotency_key` | text | NOT NULL |  |  | T2-balanced |
| 13 | `effective_date` | date | NOT NULL |  |  | 2026-11-19 |
| 14 | `posting_rule_code` | text | null |  |  | TRADE_BUY_EQ |
| 15 | `posting_rule_version_no` | integer | null |  |  | 1 |
| 16 | `correction_request_id` | uuid | null |  |  | NULL |

- **Primary key:** `PRIMARY KEY (tenant_id, batch_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, posting_rule_code, posting_rule_version_no) REFERENCES accounting.posting_rule(tenant_id, rule_code, version_no)`; `FOREIGN KEY (tenant_id, reverses_batch_id) REFERENCES accounting.journal_batch(tenant_id, batch_id)`; `FOREIGN KEY (tenant_id, scheme_id) REFERENCES product.scheme(tenant_id, scheme_id)`
- **Unique and exclusion constraints:** `UNIQUE (tenant_id, idempotency_key)`
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** `accounting.tg_check_batch`, `accounting.tg_journal_batch_rules`, `platform.tg_immutable`, `platform.tg_set_actor`

### `accounting.journal_line`

| Attribute | Value |
| --- | --- |
| Purpose | Debit or credit line with scheme, plan, security, counterparty dimensions *(source: DA-001 §4.13)* |
| First created in | DDL-000 |
| Time model | IO *(insert-only, log-shaped (rule T8); IO / LOG split as DA-001)* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `accounting_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | BOOKS_OF_ACCOUNT — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | RANGE (accounting_date); 3 partitions in the reference database after the DBT run (partition plan: DBE-002, Step 19) |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `accounting_date` | date | NOT NULL |  |  | 2026-11-19 |
| 3 | `line_id` | uuid | NOT NULL | `gen_random_uuid()` |  | bfc9d59f-356f-4366-9093-e339fcee637d |
| 4 | `batch_id` | uuid | NOT NULL |  |  | 50000000-0000-0000-0000-000000000002 |
| 5 | `scheme_id` | uuid | NOT NULL |  |  | 30000000-0000-0000-0000-000000000001 |
| 6 | `plan_id` | uuid | null |  |  | NULL |
| 7 | `account_code` | text | NOT NULL |  |  | 1100 |
| 8 | `dr_cr` | character(1) | NOT NULL |  |  | D |
| 9 | `amount` | numeric(24,4) | NOT NULL |  |  | 1000.0000 |
| 10 | `currency_code` | character(3) | NOT NULL | `'INR'::bpchar` |  | INR |
| 11 | `security_id` | uuid | null |  |  | NULL |
| 12 | `counterparty_code` | text | null |  |  | NULL |
| 13 | `narration` | text | null |  |  | NULL |

- **Primary key:** `PRIMARY KEY (tenant_id, accounting_date, line_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, account_code) REFERENCES accounting.account(tenant_id, account_code)`; `FOREIGN KEY (tenant_id, batch_id) REFERENCES accounting.journal_batch(tenant_id, batch_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** `btree (tenant_id, batch_id)`; `btree (tenant_id, scheme_id, account_code, accounting_date) INCLUDE (dr_cr, amount)`
- **Check constraints:** 2 (see the DDL)
- **Triggers (rules enforced in the database):** `accounting.tg_journal_line_account`, `platform.tg_immutable`

### `accounting.load_run`

| Attribute | Value |
| --- | --- |
| Purpose | Provenance of mirror loads (§3.3) *(source: DA-001 §4.13)* |
| First created in | DDL-003 |
| Time model | MU *(no insert-only, state or version trigger (rule T10); DA-001 §4.13 says IO — see DBE-001 §7)* |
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

### `accounting.mirror_ledger_line`

| Attribute | Value |
| --- | --- |
| Purpose | Custodian ledger lines loaded in mirror mode (D-16, D-40) *(source: DA-001 §4.13)* |
| First created in | DDL-003 |
| Time model | IO *(insert-only trigger (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `ledger_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | BOOKS_OF_ACCOUNT — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `ledger_date` | date | NOT NULL |  |  | 2026-11-30 |
| 3 | `line_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 00000000-0000-4000-8000-000000000001 |
| 4 | `scheme_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 5 | `custodian_account_code` | text | NOT NULL |  |  | EXAMPLE |
| 6 | `account_code` | text | null |  |  | NULL |
| 7 | `dr_cr` | character(1) | NOT NULL |  |  | … |
| 8 | `amount` | numeric(24,4) | NOT NULL |  |  | 1.0000 |
| 9 | `narration` | text | null |  |  | NULL |
| 10 | `load_run_id` | uuid | null |  |  | NULL |
| 11 | `source_system` | text | NOT NULL | `'AMC_OS_MANUAL'::text` |  | EXAMPLE |
| 12 | `source_record_ref` | text | null |  |  | NULL |
| 13 | `source_as_of` | timestamp with time zone | null |  |  | NULL |
| 14 | `licence_tag` | text | null |  |  | NULL |
| 15 | `data_classification` | text | NOT NULL | `'INTERNAL'::text` |  | EXAMPLE |
| 16 | `approval_request_id` | uuid | null |  |  | NULL |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, ledger_date, line_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, account_code) REFERENCES accounting.account(tenant_id, account_code)`; `FOREIGN KEY (tenant_id, scheme_id) REFERENCES product.scheme(tenant_id, scheme_id)`; `FOREIGN KEY (tenant_id, load_run_id) REFERENCES accounting.load_run(tenant_id, load_run_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`, `platform.tg_load_run_open`

### `accounting.mirror_trial_balance`

| Attribute | Value |
| --- | --- |
| Purpose | Custodian trial balance loaded in mirror mode *(source: DA-001 §4.13)* |
| First created in | DDL-003 |
| Time model | IO *(insert-only trigger (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `tb_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | BOOKS_OF_ACCOUNT — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `scheme_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `tb_date` | date | NOT NULL |  |  | 2026-11-30 |
| 4 | `custodian_account_code` | text | NOT NULL |  |  | EXAMPLE |
| 5 | `account_code` | text | null |  |  | NULL |
| 6 | `debit_balance` | numeric(26,4) | NOT NULL |  |  | 1.0000 |
| 7 | `credit_balance` | numeric(26,4) | NOT NULL |  |  | 1.0000 |
| 8 | `load_run_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 9 | `source_system` | text | NOT NULL | `'AMC_OS_MANUAL'::text` |  | EXAMPLE |
| 10 | `source_record_ref` | text | null |  |  | NULL |
| 11 | `source_as_of` | timestamp with time zone | null |  |  | NULL |
| 12 | `licence_tag` | text | null |  |  | NULL |
| 13 | `data_classification` | text | NOT NULL | `'INTERNAL'::text` |  | EXAMPLE |
| 14 | `approval_request_id` | uuid | null |  |  | NULL |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, scheme_id, tb_date, custodian_account_code, load_run_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, account_code) REFERENCES accounting.account(tenant_id, account_code)`; `FOREIGN KEY (tenant_id, scheme_id) REFERENCES product.scheme(tenant_id, scheme_id)`; `FOREIGN KEY (tenant_id, load_run_id) REFERENCES accounting.load_run(tenant_id, load_run_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`, `platform.tg_load_run_open`

### `accounting.open_item`

| Attribute | Value |
| --- | --- |
| Purpose | Receivable and payable open items with ageing *(source: DA-001 §4.13)* |
| First created in | DDL-003 |
| Time model | SM *(state-machine trigger (rule T7); DA-001 §4.13 says MU (each change has a journal) — see DBE-001 §7)* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `due_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | BOOKS_OF_ACCOUNT — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `open_item_id` | uuid | NOT NULL | `gen_random_uuid()` |  | e2000000-0000-0000-0000-000000000001 |
| 3 | `scheme_id` | uuid | NOT NULL |  |  | 30000000-0000-0000-0000-000000000001 |
| 4 | `item_kind` | text | NOT NULL |  |  | RECEIVABLE |
| 5 | `account_code` | text | NOT NULL |  |  | 1500 |
| 6 | `counterparty_ref` | text | NOT NULL |  |  | BRK1 |
| 7 | `document_ref` | text | null |  |  | NULL |
| 8 | `original_amount` | numeric(24,4) | NOT NULL |  |  | 1000.0000 |
| 9 | `outstanding_amount` | numeric(24,4) | NOT NULL |  |  | 0.0000 |
| 10 | `due_date` | date | NOT NULL |  |  | 2026-11-21 |
| 11 | `status` | text | NOT NULL | `'OPEN'::text` |  | WRITTEN_OFF |
| 12 | `last_batch_id` | uuid | NOT NULL |  |  | e1000000-0000-0000-0000-000000000010 |
| 13 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.32587+05:30 |
| 14 | `created_by` | uuid | null | `platform.current_user_id()` |  | 10000000-0000-0000-0000-000000000002 |
| 15 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.330763+05:30 |
| 16 | `row_version` | integer | NOT NULL | `1` |  | 2 |

- **Primary key:** `PRIMARY KEY (tenant_id, open_item_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, account_code) REFERENCES accounting.account(tenant_id, account_code)`; `FOREIGN KEY (tenant_id, last_batch_id) REFERENCES accounting.journal_batch(tenant_id, batch_id)`; `FOREIGN KEY (tenant_id, scheme_id) REFERENCES product.scheme(tenant_id, scheme_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `accounting.tg_open_item_rules`, `platform.tg_bump_version`, `platform.tg_state_history`, `platform.tg_state_machine`

### `accounting.open_item_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `accounting.open_item` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-003 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | BOOKS_OF_ACCOUNT — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `open_item_id` | uuid | NOT NULL |  |  | e2000000-0000-0000-0000-000000000001 |
| 3 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.329032+05:30 |
| 4 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 5 | `to_state` | text | NOT NULL |  |  | OPEN |
| 6 | `cause` | text | NOT NULL |  |  | CREATE |
| 7 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000002 |

- **Primary key:** `PRIMARY KEY (tenant_id, open_item_id, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, open_item_id) REFERENCES accounting.open_item(tenant_id, open_item_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `accounting.open_item_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of accounting.open_item.status (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-003 |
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

### `accounting.period`

| Attribute | Value |
| --- | --- |
| Purpose | Accounting periods per scheme with status and reopen record *(source: DA-001 §4.13)* |
| First created in | DDL-000 |
| Time model | SM *(state-machine trigger (rule T7))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | BOOKS_OF_ACCOUNT — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `scheme_id` | uuid | NOT NULL |  |  | 30000000-0000-0000-0000-000000000001 |
| 3 | `period_type` | text | NOT NULL |  |  | MONTH |
| 4 | `period_range` | daterange | NOT NULL |  |  | [2026-12-01,2027-01-01) |
| 5 | `status` | text | NOT NULL | `'OPEN'::text` |  | REOPENED |
| 6 | `closed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000002 |
| 7 | `closed_at` | timestamp with time zone | null |  |  | 2026-12-12T20:25:05.324179+05:30 |
| 8 | `reopen_reason` | text | null |  |  | Late custodian correction |
| 9 | `reopen_request_id` | uuid | null |  |  | f0000000-0000-0000-0000-0000000000e4 |
| 10 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.304088+05:30 |
| 11 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.315389+05:30 |
| 12 | `row_version` | integer | NOT NULL | `1` |  | 4 |

- **Primary key:** `PRIMARY KEY (tenant_id, scheme_id, period_type, period_range)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, scheme_id) REFERENCES product.scheme(tenant_id, scheme_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING gist (tenant_id WITH =, scheme_id WITH =, period_type WITH =, period_range WITH &&)`
- **Other indexes:** none
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `accounting.tg_period_rules`, `platform.tg_bump_version`, `platform.tg_state_history`, `platform.tg_state_machine`

### `accounting.period_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `accounting.period` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-003 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | BOOKS_OF_ACCOUNT — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `scheme_id` | uuid | NOT NULL |  |  | 30000000-0000-0000-0000-000000000001 |
| 3 | `period_type` | text | NOT NULL |  |  | MONTH |
| 4 | `period_range` | daterange | NOT NULL |  |  | [2026-12-01,2027-01-01) |
| 5 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.314348+05:30 |
| 6 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 7 | `to_state` | text | NOT NULL |  |  | OPEN |
| 8 | `cause` | text | NOT NULL |  |  | CREATE |
| 9 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000001 |

- **Primary key:** `PRIMARY KEY (tenant_id, scheme_id, period_type, period_range, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, scheme_id, period_type, period_range) REFERENCES accounting.period(tenant_id, scheme_id, period_type, period_range)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `accounting.period_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of accounting.period.status (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-003 |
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

### `accounting.posting_rule`

| Attribute | Value |
| --- | --- |
| Purpose | Posting rules with versions and test cases (accounting rule set) *(source: DA-001 §4.13)* |
| First created in | DDL-003 |
| Time model | VR *(frozen-version trigger; its status is a state machine (rule T6))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `valid_period` (business validity) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | BOOKS_OF_ACCOUNT — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `rule_code` | text | NOT NULL |  |  | TRADE_BUY_EQ |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `event_type` | text | NOT NULL |  |  | TRADE_SETTLED |
| 5 | `template` | jsonb | NOT NULL |  |  | {"cr":"1200","dr":"1100"} |
| 6 | `valid_period` | daterange | NOT NULL |  |  | [2026-01-01,) |
| 7 | `status` | text | NOT NULL | `'DRAFT'::text` |  | APPROVED |
| 8 | `maker_user_id` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000001 |
| 9 | `approval_request_id` | uuid | null |  |  | f0000000-0000-0000-0000-000000000001 |
| 10 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:04.221197+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, rule_code, version_no)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING gist (tenant_id WITH =, rule_code WITH =, valid_period WITH &&) WHERE ((status = 'APPROVED'::text))`
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** `accounting.tg_posting_rule_tested`, `platform.tg_set_actor`, `platform.tg_state_history`, `platform.tg_state_machine`, `platform.tg_vr_frozen`

### `accounting.posting_rule_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `accounting.posting_rule` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-003 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | BOOKS_OF_ACCOUNT — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `rule_code` | text | NOT NULL |  |  | TRADE_BUY_EQ |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:04.238798+05:30 |
| 5 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 6 | `to_state` | text | NOT NULL |  |  | DRAFT |
| 7 | `cause` | text | NOT NULL |  |  | CREATE |
| 8 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000001 |

- **Primary key:** `PRIMARY KEY (tenant_id, rule_code, version_no, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, rule_code, version_no) REFERENCES accounting.posting_rule(tenant_id, rule_code, version_no)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `accounting.posting_rule_test`

| Attribute | Value |
| --- | --- |
| Purpose | Test cases per posting-rule version *(source: DA-001 §4.13)* |
| First created in | DDL-003 |
| Time model | IO *(insert-only trigger (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | BOOKS_OF_ACCOUNT — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `test_id` | uuid | NOT NULL | `gen_random_uuid()` |  | c93ef02a-725a-4753-858c-9977dc317fe4 |
| 3 | `rule_code` | text | NOT NULL |  |  | TRADE_BUY_EQ |
| 4 | `version_no` | integer | NOT NULL |  |  | 1 |
| 5 | `input_event` | jsonb | NOT NULL |  |  | {"amount":"1000.00"} |
| 6 | `expected_lines` | jsonb | NOT NULL |  |  | [{"dr":"1100","amount":"1000.00"}] |
| 7 | `outcome` | text | NOT NULL |  |  | PASSED |
| 8 | `engine_version` | text | NOT NULL |  |  | FE-02@0.1.0 |
| 9 | `run_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:04.239697+05:30 |
| 10 | `run_by` | uuid | null | `platform.current_user_id()` |  | 10000000-0000-0000-0000-000000000001 |

- **Primary key:** `PRIMARY KEY (tenant_id, test_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, rule_code, version_no) REFERENCES accounting.posting_rule(tenant_id, rule_code, version_no)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 2 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`, `platform.tg_parent_state_guard`

### `accounting.posting_rule_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of accounting.posting_rule.status (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-003 |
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

### `accounting.scheme_account`

| Attribute | Value |
| --- | --- |
| Purpose | Which accounts each scheme uses, from when (replaces "cloned per scheme") *(source: DA-001 §4.13)* |
| First created in | DDL-003 |
| Time model | BT *(bi-temporal triggers (rule T5))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `valid_period` (business validity); `recorded_at` / `superseded_at` (system time) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | BOOKS_OF_ACCOUNT — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `scheme_id` | uuid | NOT NULL |  |  | 30000000-0000-0000-0000-000000000001 |
| 3 | `account_code` | text | NOT NULL |  |  | 1100 |
| 4 | `valid_period` | daterange | NOT NULL |  |  | [2026-01-01,) |
| 5 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:04.235449+05:30 |
| 6 | `superseded_at` | timestamp with time zone | null |  |  | NULL |
| 7 | `approval_request_id` | uuid | NOT NULL |  |  | f0000000-0000-0000-0000-000000000001 |

- **Primary key:** `PRIMARY KEY (tenant_id, scheme_id, account_code, valid_period, recorded_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, account_code) REFERENCES accounting.account(tenant_id, account_code)`; `FOREIGN KEY (tenant_id, scheme_id) REFERENCES product.scheme(tenant_id, scheme_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING gist (tenant_id WITH =, scheme_id WITH =, account_code WITH =, valid_period WITH &&) WHERE ((superseded_at IS NULL)) DEFERRABLE INITIALLY DEFERRED`
- **Other indexes:** none
- **Check constraints:** 1 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_guard`, `platform.tg_bt_stamp`, `platform.tg_bt_supersede`

### `accounting.scheme_account_closure`

| Attribute | Value |
| --- | --- |
| Purpose | Ends (END) or retracts (RETRACT) versions of accounting.scheme_account, with who, when, why and under which request (DA-001 §11, BT-3, BT-4, D-76). Insert-only. *(source: table comment in the DDL)* |
| First created in | DDL-003 |
| Time model | IO *(BT closure rows, D-76 (rule T4))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `end_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | BOOKS_OF_ACCOUNT — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `scheme_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `account_code` | text | NOT NULL |  |  | EXAMPLE |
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
- **Other indexes:** `btree (tenant_id, scheme_id, account_code, recorded_at)`
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_close`, `platform.tg_bt_closure_stamp`, `platform.tg_immutable`

### `accounting.suspense_item`

| Attribute | Value |
| --- | --- |
| Purpose | Items in suspense accounts and their clearing *(source: DA-001 §4.13)* |
| First created in | DDL-003 |
| Time model | SM *(state-machine trigger (rule T7))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | BOOKS_OF_ACCOUNT — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `suspense_item_id` | uuid | NOT NULL | `gen_random_uuid()` |  | e3000000-0000-0000-0000-000000000001 |
| 3 | `scheme_id` | uuid | NOT NULL |  |  | 30000000-0000-0000-0000-000000000001 |
| 4 | `account_code` | text | NOT NULL |  |  | 9999 |
| 5 | `batch_id` | uuid | NOT NULL |  |  | 50000000-0000-0000-0000-000000000002 |
| 6 | `source_event_type` | text | NOT NULL |  |  | UNKNOWN_FEE |
| 7 | `source_event_id` | uuid | null |  |  | NULL |
| 8 | `amount` | numeric(24,4) | NOT NULL |  |  | 12.5000 |
| 9 | `reason` | text | NOT NULL |  |  | No posting rule for event |
| 10 | `state` | text | NOT NULL | `'OPEN'::text` |  | OPEN |
| 11 | `clearing_batch_id` | uuid | null |  |  | NULL |
| 12 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.330763+05:30 |
| 13 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.330763+05:30 |
| 14 | `row_version` | integer | NOT NULL | `1` |  | 1 |

- **Primary key:** `PRIMARY KEY (tenant_id, suspense_item_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, account_code) REFERENCES accounting.account(tenant_id, account_code)`; `FOREIGN KEY (tenant_id, batch_id) REFERENCES accounting.journal_batch(tenant_id, batch_id)`; `FOREIGN KEY (tenant_id, clearing_batch_id) REFERENCES accounting.journal_batch(tenant_id, batch_id)`; `FOREIGN KEY (tenant_id, scheme_id) REFERENCES product.scheme(tenant_id, scheme_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 3 (see the DDL)
- **Triggers (rules enforced in the database):** `accounting.tg_suspense_fixed`, `platform.tg_bump_version`, `platform.tg_state_history`, `platform.tg_state_machine`

### `accounting.suspense_item_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `accounting.suspense_item` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-003 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | BOOKS_OF_ACCOUNT — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `suspense_item_id` | uuid | NOT NULL |  |  | e3000000-0000-0000-0000-000000000001 |
| 3 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.33425+05:30 |
| 4 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 5 | `to_state` | text | NOT NULL |  |  | OPEN |
| 6 | `cause` | text | NOT NULL |  |  | CREATE |
| 7 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000002 |

- **Primary key:** `PRIMARY KEY (tenant_id, suspense_item_id, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, suspense_item_id) REFERENCES accounting.suspense_item(tenant_id, suspense_item_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `accounting.suspense_item_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of accounting.suspense_item.state (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-003 |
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

## valuation

### `valuation.deviation_report`

| Attribute | Value |
| --- | --- |
| Purpose | Deviations from agency prices and their justification *(source: DA-001 §4.14)* |
| First created in | DDL-003 |
| Time model | IO *(insert-only trigger (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `valuation_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | BOOKS_OF_ACCOUNT — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `report_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 40dfb51a-8cad-466a-b426-da7d57d28bdd |
| 3 | `case_id` | uuid | NOT NULL |  |  | a3000000-0000-0000-0000-000000000001 |
| 4 | `security_id` | uuid | NOT NULL |  |  | 40000000-0000-0000-0000-000000000003 |
| 5 | `valuation_date` | date | NOT NULL |  |  | 2026-11-20 |
| 6 | `agency_price` | numeric(24,8) | NOT NULL |  |  | 90.00000000 |
| 7 | `used_price` | numeric(24,8) | NOT NULL |  |  | 87.50000000 |
| 8 | `rationale` | text | NOT NULL |  |  | Suspended security; last trade not representative |
| 9 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.356219+05:30 |
| 10 | `recorded_by` | uuid | null | `platform.current_user_id()` |  | 10000000-0000-0000-0000-000000000002 |

- **Primary key:** `PRIMARY KEY (tenant_id, report_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, case_id) REFERENCES valuation.fair_value_case(tenant_id, case_id)`
- **Unique and exclusion constraints:** `UNIQUE (tenant_id, case_id, valuation_date)`
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`, `valuation.tg_deviation_case`

### `valuation.fair_value_case`

| Attribute | Value |
| --- | --- |
| Purpose | Fair-value case, evidence and committee decision *(source: DA-001 §4.14)* |
| First created in | DDL-003 |
| Time model | SM *(state-machine trigger (rule T7))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `valid_period` (business validity) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | BOOKS_OF_ACCOUNT — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `case_id` | uuid | NOT NULL | `gen_random_uuid()` |  | a3000000-0000-0000-0000-000000000001 |
| 3 | `security_id` | uuid | NOT NULL |  |  | 40000000-0000-0000-0000-000000000003 |
| 4 | `valid_period` | daterange | NOT NULL |  |  | [2026-11-20,2026-11-27) |
| 5 | `trigger_kind` | text | NOT NULL |  |  | SUSPENDED |
| 6 | `policy_id` | uuid | NOT NULL |  |  | a1000000-0000-0000-0000-000000000001 |
| 7 | `policy_version_no` | integer | NOT NULL |  |  | 1 |
| 8 | `proposed_value` | numeric(24,8) | NOT NULL |  |  | 88.00000000 |
| 9 | `engine_version` | text | NOT NULL |  |  | FE-03@0.1.0 |
| 10 | `evidence_document_id` | uuid | null |  |  | NULL |
| 11 | `state` | text | NOT NULL | `'OPEN'::text` |  | APPROVED |
| 12 | `proposed_by` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000001 |
| 13 | `checked_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000002 |
| 14 | `checked_at` | timestamp with time zone | null |  |  | 2026-12-12T20:25:05.352331+05:30 |
| 15 | `decided_value` | numeric(24,8) | null |  |  | 87.50000000 |
| 16 | `committee_decision_ref` | text | null |  |  | VC/2026/11/07 |
| 17 | `deviation_from_agency` | boolean | null |  |  | true |
| 18 | `decided_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000002 |
| 19 | `decided_at` | timestamp with time zone | null |  |  | 2026-12-12T20:25:05.355181+05:30 |
| 20 | `approval_request_id` | uuid | null |  |  | f0000000-0000-0000-0000-0000000000a4 |
| 21 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.341491+05:30 |
| 22 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.341491+05:30 |
| 23 | `row_version` | integer | NOT NULL | `1` |  | 3 |

- **Primary key:** `PRIMARY KEY (tenant_id, case_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, policy_id, policy_version_no) REFERENCES valuation.valuation_policy(tenant_id, policy_id, version_no)`; `FOREIGN KEY (tenant_id, security_id) REFERENCES master.security(tenant_id, security_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 9 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bump_version`, `platform.tg_set_actor`, `platform.tg_set_checker`, `platform.tg_state_history`, `platform.tg_state_machine`, `valuation.tg_fair_value_policy`, `valuation.tg_terms_fixed_after_draft`

### `valuation.fair_value_case_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `valuation.fair_value_case` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-003 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | BOOKS_OF_ACCOUNT — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `case_id` | uuid | NOT NULL |  |  | a3000000-0000-0000-0000-000000000001 |
| 3 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.350927+05:30 |
| 4 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 5 | `to_state` | text | NOT NULL |  |  | OPEN |
| 6 | `cause` | text | NOT NULL |  |  | CREATE |
| 7 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000001 |

- **Primary key:** `PRIMARY KEY (tenant_id, case_id, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, case_id) REFERENCES valuation.fair_value_case(tenant_id, case_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `valuation.fair_value_case_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of valuation.fair_value_case.state (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-003 |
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

### `valuation.load_run`

| Attribute | Value |
| --- | --- |
| Purpose | Provenance of price loads *(source: DA-001 §4.14)* |
| First created in | DDL-003 |
| Time model | MU *(no insert-only, state or version trigger (rule T10); DA-001 §4.14 says IO — see DBE-001 §7)* |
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

### `valuation.price`

| Attribute | Value |
| --- | --- |
| Purpose | Prices per security, date and source, with type and validation flags *(source: DA-001 §4.14)* |
| First created in | DDL-000 |
| Time model | IO *(insert-only, log-shaped (rule T8); IO / LOG split as DA-001)* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `price_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | BOOKS_OF_ACCOUNT — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | RANGE (price_date); 2 partitions in the reference database after the DBT run (partition plan: DBE-002, Step 19) |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `price_date` | date | NOT NULL |  |  | 2026-11-20 |
| 3 | `security_id` | uuid | NOT NULL |  |  | 40000000-0000-0000-0000-000000000001 |
| 4 | `price_source` | text | NOT NULL |  |  | BSE |
| 5 | `price_type` | text | NOT NULL |  |  | CLOSE |
| 6 | `price` | numeric(24,8) | NOT NULL |  |  | 1500.30000000 |
| 7 | `yield_pct` | numeric(12,8) | null |  |  | NULL |
| 8 | `is_validated` | boolean | NOT NULL | `false` |  | false |
| 9 | `validation_flags` | text[] | NOT NULL | `'{}'::text[]` |  | [] |
| 10 | `loaded_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.335781+05:30 |
| 11 | `load_run_id` | uuid | null |  |  | NULL |
| 12 | `source_system` | text | NOT NULL | `'AMC_OS_MANUAL'::text` |  | AMC_OS_MANUAL |
| 13 | `source_record_ref` | text | null |  |  | NULL |
| 14 | `source_as_of` | timestamp with time zone | null |  |  | NULL |
| 15 | `licence_tag` | text | null |  |  | NULL |
| 16 | `data_classification` | text | NOT NULL | `'INTERNAL'::text` |  | INTERNAL |
| 17 | `approval_request_id` | uuid | null |  |  | f0000000-0000-0000-0000-0000000000a1 |

- **Primary key:** `PRIMARY KEY (tenant_id, price_date, security_id, price_source)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, load_run_id) REFERENCES valuation.load_run(tenant_id, load_run_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`, `platform.tg_load_run_open`, `valuation.tg_price_fixed`

### `valuation.price_override`

| Attribute | Value |
| --- | --- |
| Purpose | Manual price override with maker-checker *(source: DA-001 §4.14)* |
| First created in | DDL-003 |
| Time model | SM *(state-machine trigger (rule T7))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `price_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | BOOKS_OF_ACCOUNT — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `override_id` | uuid | NOT NULL | `gen_random_uuid()` |  | a2000000-0000-0000-0000-000000000001 |
| 3 | `security_id` | uuid | NOT NULL |  |  | 40000000-0000-0000-0000-000000000002 |
| 4 | `price_date` | date | NOT NULL |  |  | 2026-11-20 |
| 5 | `price` | numeric(24,8) | NOT NULL |  |  | 99.50000000 |
| 6 | `justification` | text | NOT NULL |  |  | Exchange feed missing; broker quote |
| 7 | `state` | text | NOT NULL | `'DRAFT'::text` |  | APPROVED |
| 8 | `maker_user_id` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000001 |
| 9 | `approved_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000002 |
| 10 | `approved_at` | timestamp with time zone | null |  |  | 2026-12-12T20:25:05.347677+05:30 |
| 11 | `approval_request_id` | uuid | null |  |  | f0000000-0000-0000-0000-0000000000a3 |
| 12 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.341491+05:30 |
| 13 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.341491+05:30 |
| 14 | `row_version` | integer | NOT NULL | `1` |  | 3 |

- **Primary key:** `PRIMARY KEY (tenant_id, override_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, security_id) REFERENCES master.security(tenant_id, security_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 3 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bump_version`, `platform.tg_set_actor`, `platform.tg_set_checker`, `platform.tg_state_history`, `platform.tg_state_machine`, `valuation.tg_terms_fixed_after_draft`

### `valuation.price_override_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `valuation.price_override` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-003 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | BOOKS_OF_ACCOUNT — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `override_id` | uuid | NOT NULL |  |  | a2000000-0000-0000-0000-000000000001 |
| 3 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.34526+05:30 |
| 4 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 5 | `to_state` | text | NOT NULL |  |  | DRAFT |
| 6 | `cause` | text | NOT NULL |  |  | CREATE |
| 7 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000001 |

- **Primary key:** `PRIMARY KEY (tenant_id, override_id, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, override_id) REFERENCES valuation.price_override(tenant_id, override_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `valuation.price_override_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of valuation.price_override.state (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-003 |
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

### `valuation.price_set`

| Attribute | Value |
| --- | --- |
| Purpose | The validated set of prices for one date and scope that valuation runs use (the "price set" of M13; event `PRICES_VALIDATED`) *(source: DA-001 §4.14)* |
| First created in | DDL-003 |
| Time model | SM *(state-machine trigger (rule T7))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `price_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | BOOKS_OF_ACCOUNT — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `price_set_id` | uuid | NOT NULL | `gen_random_uuid()` |  | a4000000-0000-0000-0000-000000000002 |
| 3 | `price_date` | date | NOT NULL |  |  | 2026-11-20 |
| 4 | `scope_kind` | text | NOT NULL |  |  | ALL_SCHEMES |
| 5 | `scheme_id` | uuid | null |  |  | NULL |
| 6 | `state` | text | NOT NULL | `'OPEN'::text` |  | OPEN |
| 7 | `content_hash` | bytea | null |  |  | NULL |
| 8 | `validated_at` | timestamp with time zone | null |  |  | NULL |
| 9 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.35695+05:30 |
| 10 | `created_by` | uuid | null | `platform.current_user_id()` |  | 10000000-0000-0000-0000-000000000001 |
| 11 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.35695+05:30 |
| 12 | `row_version` | integer | NOT NULL | `1` |  | 1 |

- **Primary key:** `PRIMARY KEY (tenant_id, price_set_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, scheme_id) REFERENCES product.scheme(tenant_id, scheme_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bump_version`, `platform.tg_state_history`, `platform.tg_state_machine`, `valuation.tg_price_set_fixed`

### `valuation.price_set_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `valuation.price_set` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-003 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | BOOKS_OF_ACCOUNT — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `price_set_id` | uuid | NOT NULL |  |  | a4000000-0000-0000-0000-000000000001 |
| 3 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.35823+05:30 |
| 4 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 5 | `to_state` | text | NOT NULL |  |  | OPEN |
| 6 | `cause` | text | NOT NULL |  |  | CREATE |
| 7 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000001 |

- **Primary key:** `PRIMARY KEY (tenant_id, price_set_id, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, price_set_id) REFERENCES valuation.price_set(tenant_id, price_set_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `valuation.price_set_member`

| Attribute | Value |
| --- | --- |
| Purpose | The price used for one security in a price set, with its basis (validated price, override or fair value), source and fallback level *(source: written for DBE-001 from the DDL)* |
| First created in | DDL-003 |
| Time model | MU *(rows of a parent record, changeable only while the parent is in its open state (rule T9))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | BOOKS_OF_ACCOUNT — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `price_set_id` | uuid | NOT NULL |  |  | a4000000-0000-0000-0000-000000000001 |
| 3 | `security_id` | uuid | NOT NULL |  |  | 40000000-0000-0000-0000-000000000001 |
| 4 | `basis` | text | NOT NULL |  |  | VALIDATED_PRICE |
| 5 | `price` | numeric(24,8) | NOT NULL |  |  | 1500.25000000 |
| 6 | `price_source` | text | NOT NULL |  |  | NSE |
| 7 | `fallback_level` | integer | NOT NULL |  |  | 1 |
| 8 | `override_id` | uuid | null |  |  | NULL |
| 9 | `case_id` | uuid | null |  |  | NULL |

- **Primary key:** `PRIMARY KEY (tenant_id, price_set_id, security_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, case_id) REFERENCES valuation.fair_value_case(tenant_id, case_id)`; `FOREIGN KEY (tenant_id, override_id) REFERENCES valuation.price_override(tenant_id, override_id)`; `FOREIGN KEY (tenant_id, price_set_id) REFERENCES valuation.price_set(tenant_id, price_set_id)`; `FOREIGN KEY (tenant_id, security_id) REFERENCES master.security(tenant_id, security_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_parent_state_guard`, `valuation.tg_price_set_member_basis`

### `valuation.price_set_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of valuation.price_set.state (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-003 |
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

### `valuation.source_hierarchy`

| Attribute | Value |
| --- | --- |
| Purpose | Which price source to use first, second … per instrument class *(source: DA-001 §4.14)* |
| First created in | DDL-003 |
| Time model | VR *(frozen-version trigger; its status is a state machine (rule T6))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `valid_period` (business validity) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | BOOKS_OF_ACCOUNT — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `hierarchy_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `instrument_class` | text | NOT NULL |  |  | EXAMPLE |
| 5 | `valid_period` | daterange | NOT NULL |  |  | [2026-04-01,) |
| 6 | `status` | text | NOT NULL | `'DRAFT'::text` |  | EXAMPLE |
| 7 | `maker_user_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 8 | `approval_request_id` | uuid | null |  |  | NULL |
| 9 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-11-30T10:00:00+00:00 |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, hierarchy_id, version_no)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING gist (tenant_id WITH =, instrument_class WITH =, valid_period WITH &&) WHERE ((status = 'APPROVED'::text))`
- **Other indexes:** none
- **Check constraints:** 3 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_set_actor`, `platform.tg_state_history`, `platform.tg_state_machine`, `platform.tg_vr_frozen`

### `valuation.source_hierarchy_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `valuation.source_hierarchy` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-003 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | BOOKS_OF_ACCOUNT — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `hierarchy_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |
| 5 | `from_state` | text | NOT NULL |  |  | EXAMPLE |
| 6 | `to_state` | text | NOT NULL |  |  | EXAMPLE |
| 7 | `cause` | text | NOT NULL |  |  | EXAMPLE |
| 8 | `changed_by` | uuid | null |  |  | NULL |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, hierarchy_id, version_no, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, hierarchy_id, version_no) REFERENCES valuation.source_hierarchy(tenant_id, hierarchy_id, version_no)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `valuation.source_hierarchy_level`

| Attribute | Value |
| --- | --- |
| Purpose | Order of price sources (fallback levels) in one source-hierarchy version; rows change only while the version is `DRAFT` *(source: written for DBE-001 from the DDL)* |
| First created in | DDL-003 |
| Time model | MU *(rows of a parent record, changeable only while the parent is in its open state (rule T9))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | BOOKS_OF_ACCOUNT — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `hierarchy_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `fallback_level` | integer | NOT NULL |  |  | 1 |
| 5 | `price_source` | text | NOT NULL |  |  | EXAMPLE |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, hierarchy_id, version_no, fallback_level)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, hierarchy_id, version_no) REFERENCES valuation.source_hierarchy(tenant_id, hierarchy_id, version_no)`
- **Unique and exclusion constraints:** `UNIQUE (tenant_id, hierarchy_id, version_no, price_source)`
- **Other indexes:** none
- **Check constraints:** 1 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_parent_state_guard`

### `valuation.source_hierarchy_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of valuation.source_hierarchy.status (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-003 |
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

### `valuation.valuation_policy`

| Attribute | Value |
| --- | --- |
| Purpose | Valuation policy versions (valuation rule set) *(source: DA-001 §4.14)* |
| First created in | DDL-003 |
| Time model | VR *(frozen-version trigger; its status is a state machine (rule T6))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `valid_period` (business validity) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | BOOKS_OF_ACCOUNT — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `policy_id` | uuid | NOT NULL |  |  | a1000000-0000-0000-0000-000000000002 |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `asset_class` | text | NOT NULL |  |  | DEBT |
| 5 | `method_summary` | text | NOT NULL |  |  | Agency average |
| 6 | `policy_document_id` | uuid | null |  |  | NULL |
| 7 | `valid_period` | daterange | NOT NULL |  |  | [2026-01-01,) |
| 8 | `status` | text | NOT NULL | `'DRAFT'::text` |  | DRAFT |
| 9 | `maker_user_id` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000001 |
| 10 | `approval_request_id` | uuid | null |  |  | NULL |
| 11 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.335781+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, policy_id, version_no)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING gist (tenant_id WITH =, policy_id WITH =, valid_period WITH &&) WHERE ((status = 'APPROVED'::text))`
- **Other indexes:** none
- **Check constraints:** 3 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_set_actor`, `platform.tg_state_history`, `platform.tg_state_machine`, `platform.tg_vr_frozen`

### `valuation.valuation_policy_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `valuation.valuation_policy` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-003 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | BOOKS_OF_ACCOUNT — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `policy_id` | uuid | NOT NULL |  |  | a1000000-0000-0000-0000-000000000001 |
| 3 | `version_no` | integer | NOT NULL |  |  | 1 |
| 4 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.338056+05:30 |
| 5 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 6 | `to_state` | text | NOT NULL |  |  | DRAFT |
| 7 | `cause` | text | NOT NULL |  |  | CREATE |
| 8 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000001 |

- **Primary key:** `PRIMARY KEY (tenant_id, policy_id, version_no, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, policy_id, version_no) REFERENCES valuation.valuation_policy(tenant_id, policy_id, version_no)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `valuation.valuation_policy_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of valuation.valuation_policy.status (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-003 |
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

### `valuation.valuation_result`

| Attribute | Value |
| --- | --- |
| Purpose | Value per position, date and run with the price used and fallback level (FE-03) *(source: DA-001 §4.14)* |
| First created in | DDL-003 |
| Time model | IO *(insert-only, log-shaped (rule T8); IO / LOG split as DA-001)* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `valuation_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | BOOKS_OF_ACCOUNT — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | RANGE (valuation_date); 3 partitions in the reference database after the DBT run (partition plan: DBE-002, Step 19) |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `valuation_date` | date | NOT NULL |  |  | 2026-11-20 |
| 3 | `run_id` | uuid | NOT NULL |  |  | a5000000-0000-0000-0000-000000000001 |
| 4 | `security_id` | uuid | NOT NULL |  |  | 40000000-0000-0000-0000-000000000001 |
| 5 | `quantity` | numeric(24,6) | NOT NULL |  |  | 100.000000 |
| 6 | `price` | numeric(24,8) | NOT NULL |  |  | 1500.25000000 |
| 7 | `market_value` | numeric(24,4) | NOT NULL |  |  | 150025.0000 |
| 8 | `accrued_interest` | numeric(24,4) | NOT NULL | `0` |  | 0.0000 |
| 9 | `price_source` | text | NOT NULL |  |  | NSE |
| 10 | `fallback_level` | integer | NOT NULL |  |  | 1 |
| 11 | `basis` | text | NOT NULL |  |  | VALIDATED_PRICE |
| 12 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.368914+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, valuation_date, run_id, security_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, run_id) REFERENCES valuation.valuation_run(tenant_id, run_id)`; `FOREIGN KEY (tenant_id, security_id) REFERENCES master.security(tenant_id, security_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 3 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`, `platform.tg_parent_state_guard`, `valuation.tg_valuation_result_price`

### `valuation.valuation_run`

| Attribute | Value |
| --- | --- |
| Purpose | One valuation run per scheme and date with input manifest *(source: DA-001 §4.14)* |
| First created in | DDL-003 |
| Time model | SM *(state-machine trigger (rule T7))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `valuation_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | BOOKS_OF_ACCOUNT — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `run_id` | uuid | NOT NULL | `gen_random_uuid()` |  | a5000000-0000-0000-0000-000000000001 |
| 3 | `scheme_id` | uuid | NOT NULL |  |  | 30000000-0000-0000-0000-000000000001 |
| 4 | `valuation_date` | date | NOT NULL |  |  | 2026-11-20 |
| 5 | `run_no` | integer | NOT NULL | `1` |  | 1 |
| 6 | `supersedes_run_id` | uuid | null |  |  | NULL |
| 7 | `price_set_id` | uuid | NOT NULL |  |  | a4000000-0000-0000-0000-000000000001 |
| 8 | `snapshot_id` | uuid | NOT NULL |  |  | d8bf91ad-71ce-448c-9cad-0f15e87e4596 |
| 9 | `input_manifest` | jsonb | NOT NULL |  |  | {"price_set":"a4"} |
| 10 | `engine_version` | text | NOT NULL |  |  | FE-03@0.1.0 |
| 11 | `state` | text | NOT NULL | `'REQUESTED'::text` |  | RUNNING |
| 12 | `requested_by` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000001 |
| 13 | `started_at` | timestamp with time zone | null |  |  | 2026-12-12T20:25:05.359067+05:30 |
| 14 | `finished_at` | timestamp with time zone | null |  |  | NULL |
| 15 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.359067+05:30 |
| 16 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:05.359067+05:30 |
| 17 | `row_version` | integer | NOT NULL | `1` |  | 2 |

- **Primary key:** `PRIMARY KEY (tenant_id, run_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, price_set_id) REFERENCES valuation.price_set(tenant_id, price_set_id)`; `FOREIGN KEY (tenant_id, scheme_id) REFERENCES product.scheme(tenant_id, scheme_id)`; `FOREIGN KEY (tenant_id, supersedes_run_id) REFERENCES valuation.valuation_run(tenant_id, run_id)`
- **Unique and exclusion constraints:** `UNIQUE (tenant_id, scheme_id, valuation_date, run_no)`
- **Other indexes:** none
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bump_version`, `platform.tg_run_fixed`, `platform.tg_set_actor`, `platform.tg_state_history`, `platform.tg_state_machine`, `valuation.tg_valuation_run_price_set`

### `valuation.valuation_run_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `valuation.valuation_run` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-003 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | BOOKS_OF_ACCOUNT — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `run_id` | uuid | NOT NULL |  |  | a5000000-0000-0000-0000-000000000001 |
| 3 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.366859+05:30 |
| 4 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 5 | `to_state` | text | NOT NULL |  |  | REQUESTED |
| 6 | `cause` | text | NOT NULL |  |  | CREATE |
| 7 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000001 |

- **Primary key:** `PRIMARY KEY (tenant_id, run_id, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, run_id) REFERENCES valuation.valuation_run(tenant_id, run_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `valuation.valuation_run_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of valuation.valuation_run.state (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-003 |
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

## nav

### `nav.custodian_nav`

| Attribute | Value |
| --- | --- |
| Purpose | Custodian NAV and components loaded in mirror mode (D-44) *(source: DA-001 §4.15)* |
| First created in | DDL-003 |
| Time model | IO *(insert-only trigger (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `nav_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | BOOKS_OF_ACCOUNT — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `nav_date` | date | NOT NULL |  |  | 2026-11-30 |
| 3 | `scheme_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 4 | `plan_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 5 | `nav_per_unit` | numeric(20,6) | NOT NULL |  |  | 1.000000 |
| 6 | `net_assets` | numeric(26,4) | NOT NULL |  |  | 1.0000 |
| 7 | `units_outstanding` | numeric(26,6) | NOT NULL |  |  | 1.000000 |
| 8 | `components` | jsonb | null |  |  | NULL |
| 9 | `load_run_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 10 | `source_system` | text | NOT NULL | `'AMC_OS_MANUAL'::text` |  | EXAMPLE |
| 11 | `source_record_ref` | text | null |  |  | NULL |
| 12 | `source_as_of` | timestamp with time zone | null |  |  | NULL |
| 13 | `licence_tag` | text | null |  |  | NULL |
| 14 | `data_classification` | text | NOT NULL | `'INTERNAL'::text` |  | EXAMPLE |
| 15 | `approval_request_id` | uuid | null |  |  | NULL |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, nav_date, scheme_id, plan_id, load_run_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, plan_id) REFERENCES product.plan(tenant_id, plan_id)`; `FOREIGN KEY (tenant_id, scheme_id) REFERENCES product.scheme(tenant_id, scheme_id)`; `FOREIGN KEY (tenant_id, load_run_id) REFERENCES nav.load_run(tenant_id, load_run_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`, `platform.tg_load_run_open`

### `nav.load_run`

| Attribute | Value |
| --- | --- |
| Purpose | Provenance of custodian NAV loads *(source: DA-001 §4.15)* |
| First created in | DDL-003 |
| Time model | MU *(no insert-only, state or version trigger (rule T10); DA-001 §4.15 says IO — see DBE-001 §7)* |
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

### `nav.nav_component`

| Attribute | Value |
| --- | --- |
| Purpose | Each component of NAV (assets, accruals, expenses, unit capital) with input hashes and versions *(source: DA-001 §4.15)* |
| First created in | DDL-003 |
| Time model | IO *(insert-only trigger (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | BOOKS_OF_ACCOUNT — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `nav_run_id` | uuid | NOT NULL |  |  | 90000000-0000-0000-0000-000000000003 |
| 3 | `component_code` | text | NOT NULL |  |  | INVESTMENTS |
| 4 | `plan_id` | uuid | NOT NULL |  |  | 31000000-0000-0000-0000-000000000001 |
| 5 | `amount` | numeric(26,4) | NOT NULL |  |  | 1000000000.0000 |
| 6 | `input_hash` | bytea | NOT NULL |  |  | (bytea, 32 bytes) |
| 7 | `source_ref` | text | NOT NULL |  |  | valuation_run a5000000 |
| 8 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.37768+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, nav_run_id, component_code, plan_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, nav_run_id) REFERENCES nav.nav_run(tenant_id, nav_run_id)`; `FOREIGN KEY (tenant_id, plan_id) REFERENCES product.plan(tenant_id, plan_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 1 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`, `platform.tg_parent_state_guard`

### `nav.nav_movement`

| Attribute | Value |
| --- | --- |
| Purpose | Explanation of the change from the previous NAV *(source: DA-001 §4.15)* |
| First created in | DDL-003 |
| Time model | IO *(insert-only trigger (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | BOOKS_OF_ACCOUNT — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `nav_run_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 3 | `plan_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |
| 4 | `driver_code` | text | NOT NULL |  |  | EXAMPLE |
| 5 | `amount_per_unit` | numeric(30,12) | NOT NULL |  |  | 1.000000000000 |
| 6 | `explanation` | text | null |  |  | NULL |
| 7 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |
| 8 | `recorded_by` | uuid | null | `platform.current_user_id()` |  | NULL |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, nav_run_id, plan_id, driver_code)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, nav_run_id, plan_id) REFERENCES nav.nav_result(tenant_id, nav_run_id, plan_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`, `platform.tg_parent_state_guard`

### `nav.nav_publication`

| Attribute | Value |
| --- | --- |
| Purpose | Publication of a NAV run to one channel, with A2 delivery states (§3.5) *(source: DA-001 §4.15)* |
| First created in | DDL-000 |
| Time model | SM *(state-machine trigger (rule T7))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | BOOKS_OF_ACCOUNT — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `publication_id` | uuid | NOT NULL | `gen_random_uuid()` |  | de67e8c8-7281-4c89-a59f-586f91629f99 |
| 3 | `nav_run_id` | uuid | NOT NULL |  |  | 90000000-0000-0000-0000-000000000001 |
| 4 | `channel` | text | NOT NULL |  |  | RTA |
| 5 | `connection_id` | uuid | NOT NULL |  |  | 4b000000-0000-0000-0000-000000000009 |
| 6 | `idempotency_key` | text | NOT NULL |  |  | wf-nav:publish:rta |
| 7 | `client_reference` | text | NOT NULL |  |  | NAV-20261119-RTA |
| 8 | `ack_deadline` | timestamp with time zone | null |  |  | NULL |
| 9 | `delivery_state` | text | NOT NULL | `'READY'::text` |  | ACKNOWLEDGED |
| 10 | `business_status` | text | NOT NULL | `'PENDING'::text` |  | ACCEPTED |
| 11 | `status_reason` | text | null |  |  | NULL |
| 12 | `sent_at` | timestamp with time zone | null |  |  | 2026-12-12T20:25:04.281308+05:30 |
| 13 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:04.281308+05:30 |
| 14 | `created_by` | uuid | null | `platform.current_user_id()` |  | 10000000-0000-0000-0000-000000000002 |
| 15 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:04.281308+05:30 |
| 16 | `row_version` | integer | NOT NULL | `1` |  | 4 |

- **Primary key:** `PRIMARY KEY (tenant_id, nav_run_id, channel)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, nav_run_id) REFERENCES nav.nav_run(tenant_id, nav_run_id)`
- **Unique and exclusion constraints:** `UNIQUE (tenant_id, idempotency_key)`; `UNIQUE (tenant_id, publication_id)`
- **Other indexes:** none
- **Check constraints:** 3 (see the DDL)
- **Triggers (rules enforced in the database):** `nav.tg_nav_publication_decisions`, `platform.tg_bump_version`, `platform.tg_instruction_keys_fixed`, `platform.tg_parent_state_guard`, `platform.tg_state_history`, `platform.tg_state_machine`

### `nav.nav_publication_attempt`

| Attribute | Value |
| --- | --- |
| Purpose | Attempt log per publication (§3.5) *(source: DA-001 §4.15)* |
| First created in | DDL-003 |
| Time model | LOG *(insert-only, log-shaped (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | BOOKS_OF_ACCOUNT — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `attempt_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 9a64489b-e49d-47c5-9624-8baf6314948b |
| 3 | `publication_id` | uuid | NOT NULL |  |  | b0000000-0000-0000-0000-000000000001 |
| 4 | `action` | text | NOT NULL |  |  | ACK |
| 5 | `outcome` | text | NOT NULL |  |  | ACKNOWLEDGED |
| 6 | `idempotency_key` | text | NOT NULL |  |  | wf-n3:amfi |
| 7 | `client_reference` | text | NOT NULL |  |  | N3-AMFI |
| 8 | `provider_reference` | text | null |  |  | AMFI-ACK-1 |
| 9 | `detail` | text | null |  |  | NULL |
| 10 | `actor_user_id` | uuid | null | `platform.current_user_id()` |  | 10000000-0000-0000-0000-000000000002 |
| 11 | `attempted_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.393008+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, attempt_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, publication_id) REFERENCES nav.nav_publication(tenant_id, publication_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** `btree (tenant_id, publication_id, attempted_at)`
- **Check constraints:** 2 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`

### `nav.nav_publication_business_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted move of the business state of `nav.nav_publication` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-003 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | BOOKS_OF_ACCOUNT — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `publication_id` | uuid | NOT NULL |  |  | de67e8c8-7281-4c89-a59f-586f91629f99 |
| 3 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:04.285899+05:30 |
| 4 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 5 | `to_state` | text | NOT NULL |  |  | PENDING |
| 6 | `cause` | text | NOT NULL |  |  | CREATE |
| 7 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000002 |

- **Primary key:** `PRIMARY KEY (tenant_id, publication_id, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, publication_id) REFERENCES nav.nav_publication(tenant_id, publication_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `nav.nav_publication_business_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of nav.nav_publication.business_status (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-003 |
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

### `nav.nav_publication_delivery_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted move of the delivery state of `nav.nav_publication` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-003 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | BOOKS_OF_ACCOUNT — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `publication_id` | uuid | NOT NULL |  |  | de67e8c8-7281-4c89-a59f-586f91629f99 |
| 3 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:04.286597+05:30 |
| 4 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 5 | `to_state` | text | NOT NULL |  |  | READY |
| 6 | `cause` | text | NOT NULL |  |  | CREATE |
| 7 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000002 |

- **Primary key:** `PRIMARY KEY (tenant_id, publication_id, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, publication_id) REFERENCES nav.nav_publication(tenant_id, publication_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `nav.nav_publication_delivery_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of nav.nav_publication.delivery_state (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-003 |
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

### `nav.nav_result`

| Attribute | Value |
| --- | --- |
| Purpose | Result per plan: unrounded and published NAV *(source: DA-001 §4.15)* |
| First created in | DDL-000 |
| Time model | IO *(insert-only trigger (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `nav_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | BOOKS_OF_ACCOUNT — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `nav_run_id` | uuid | NOT NULL |  |  | 90000000-0000-0000-0000-000000000001 |
| 3 | `plan_id` | uuid | NOT NULL |  |  | 31000000-0000-0000-0000-000000000001 |
| 4 | `nav_date` | date | NOT NULL |  |  | 2026-11-19 |
| 5 | `total_assets` | numeric(26,4) | NOT NULL |  |  | 1000000000.0000 |
| 6 | `total_liabilities` | numeric(26,4) | NOT NULL |  |  | 2500000.0000 |
| 7 | `net_assets` | numeric(26,4) | null | `(total_assets - total_liabilities)` |  | 997500000.0000 |
| 8 | `units_outstanding` | numeric(26,6) | NOT NULL |  |  | 23456789.123456 |
| 9 | `nav_unrounded` | numeric(30,12) | NOT NULL |  |  | 42.525001812909 |
| 10 | `nav_per_unit` | numeric(20,6) | NOT NULL |  |  | 42.525000 |

- **Primary key:** `PRIMARY KEY (tenant_id, nav_run_id, plan_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, nav_run_id) REFERENCES nav.nav_run(tenant_id, nav_run_id)`; `FOREIGN KEY (tenant_id, plan_id) REFERENCES product.plan(tenant_id, plan_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** `btree (tenant_id, plan_id, nav_date)`
- **Check constraints:** 6 (see the DDL)
- **Triggers (rules enforced in the database):** `nav.tg_nav_result_date`, `platform.tg_immutable`, `platform.tg_parent_state_guard`

### `nav.nav_run`

| Attribute | Value |
| --- | --- |
| Purpose | One NAV run per scheme and date, kinds REGULAR / CORRECTION / RECONSTRUCTION, with input manifest *(source: DA-001 §4.15)* |
| First created in | DDL-000 |
| Time model | SM *(state-machine trigger (rule T7))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `nav_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | BOOKS_OF_ACCOUNT — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `nav_run_id` | uuid | NOT NULL | `gen_random_uuid()` |  | 90000000-0000-0000-0000-000000000001 |
| 3 | `scheme_id` | uuid | NOT NULL |  |  | 30000000-0000-0000-0000-000000000001 |
| 4 | `nav_date` | date | NOT NULL |  |  | 2026-11-19 |
| 5 | `run_no` | integer | NOT NULL | `1` |  | 1 |
| 6 | `run_kind` | text | NOT NULL | `'REGULAR'::text` |  | REGULAR |
| 7 | `corrects_run_id` | uuid | null |  |  | NULL |
| 8 | `state` | text | NOT NULL | `'INITIATED'::text` |  | PUBLISHED |
| 9 | `prepared_by` | uuid | NOT NULL |  |  | 10000000-0000-0000-0000-000000000001 |
| 10 | `approved_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000002 |
| 11 | `approved_at` | timestamp with time zone | null |  |  | 2026-12-12T20:25:04.282345+05:30 |
| 12 | `input_manifest` | jsonb | null |  |  | {"tb":"v1","prices":"set-1"} |
| 13 | `updated_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:04.281308+05:30 |
| 14 | `row_version` | integer | NOT NULL | `1` |  | 8 |
| 15 | `engine_version` | text | null |  |  | FE-01@0.1.0 |
| 16 | `created_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:04.272126+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, nav_run_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, corrects_run_id) REFERENCES nav.nav_run(tenant_id, nav_run_id)`; `FOREIGN KEY (tenant_id, scheme_id) REFERENCES product.scheme(tenant_id, scheme_id)`
- **Unique and exclusion constraints:** `UNIQUE (tenant_id, scheme_id, nav_date, run_no)`
- **Other indexes:** `btree (tenant_id, scheme_id, nav_date) WHERE (state = ANY (ARRAY['APPROVED'::text, 'PUBLISHING'::text, 'PUBLISHED'::text]))`
- **Check constraints:** 7 (see the DDL)
- **Triggers (rules enforced in the database):** `nav.tg_nav_run_gates`, `nav.tg_nav_run_guard`, `nav.tg_nav_run_superseded`, `platform.tg_bump_version`, `platform.tg_set_actor`, `platform.tg_set_checker`, `platform.tg_state_history`, `platform.tg_state_machine`

### `nav.nav_run_history`

| Attribute | Value |
| --- | --- |
| Purpose | One row per accepted state move of `nav.nav_run` (M14), written only by the state-machine trigger *(source: table family (DBE-001 §3.3))* |
| First created in | DDL-003 |
| Time model | LOG *(state history written by trigger (rule T3))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | BOOKS_OF_ACCOUNT — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `nav_run_id` | uuid | NOT NULL |  |  | 90000000-0000-0000-0000-000000000001 |
| 3 | `changed_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:04.274179+05:30 |
| 4 | `from_state` | text | NOT NULL |  |  | (NEW) |
| 5 | `to_state` | text | NOT NULL |  |  | INITIATED |
| 6 | `cause` | text | NOT NULL |  |  | CREATE |
| 7 | `changed_by` | uuid | null |  |  | 10000000-0000-0000-0000-000000000001 |

- **Primary key:** `PRIMARY KEY (tenant_id, nav_run_id, changed_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, nav_run_id) REFERENCES nav.nav_run(tenant_id, nav_run_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 0 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_history_via_trigger_only`, `platform.tg_immutable`

### `nav.nav_run_transition`

| Attribute | Value |
| --- | --- |
| Purpose | Product-level list of allowed moves of nav.nav_run.state (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration. *(source: table comment in the DDL)* |
| First created in | DDL-003 |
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
| 2 | `to_state` | text | NOT NULL |  |  | INITIATED |
| 3 | `cause` | text | NOT NULL |  |  | CREATE |

- **Primary key:** `PRIMARY KEY (from_state, to_state, cause)`
- **Foreign keys:** none
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 4 (see the DDL)
- **Triggers (rules enforced in the database):** none

### `nav.nav_validation`

| Attribute | Value |
| --- | --- |
| Purpose | Validation checks with waivers *(source: DA-001 §4.15)* |
| First created in | DDL-000 |
| Time model | MU *(no insert-only, state or version trigger (rule T10); DA-001 §4.15 says IO — see DBE-001 §7)* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | none (system timestamps only) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | BOOKS_OF_ACCOUNT — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `nav_run_id` | uuid | NOT NULL |  |  | 90000000-0000-0000-0000-000000000001 |
| 3 | `check_code` | text | NOT NULL |  |  | TB_BALANCED |
| 4 | `outcome` | text | NOT NULL |  |  | PASS |
| 5 | `detail` | jsonb | null |  |  | NULL |
| 6 | `waiver_approval_id` | uuid | null |  |  | NULL |
| 7 | `checked_at` | timestamp with time zone | NOT NULL | `now()` |  | 2026-12-12T20:25:04.272126+05:30 |
| 8 | `waived_by` | uuid | null |  |  | NULL |
| 9 | `waived_at` | timestamp with time zone | null |  |  | NULL |

- **Primary key:** `PRIMARY KEY (tenant_id, nav_run_id, check_code)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, nav_run_id) REFERENCES nav.nav_run(tenant_id, nav_run_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 3 (see the DDL)
- **Triggers (rules enforced in the database):** `nav.tg_nav_validation_rules`

### `nav.publication_deadline`

| Attribute | Value |
| --- | --- |
| Purpose | Deadlines per channel (configuration-like, versioned) *(source: DA-001 §4.15)* |
| First created in | DDL-003 |
| Time model | BT *(bi-temporal triggers (rule T5))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | `valid_period` (business validity); `recorded_at` / `superseded_at` (system time) |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | BOOKS_OF_ACCOUNT — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | FULL *(changeable row: before / after images (rule U3))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `channel` | text | NOT NULL |  |  | EXAMPLE |
| 3 | `scheme_class` | text | NOT NULL | `'*'::text` |  | EXAMPLE |
| 4 | `valid_period` | daterange | NOT NULL |  |  | [2026-04-01,) |
| 5 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-11-30T10:00:00+00:00 |
| 6 | `superseded_at` | timestamp with time zone | null |  |  | NULL |
| 7 | `deadline_time` | time without time zone | NOT NULL |  |  | … |
| 8 | `business_days_after` | integer | NOT NULL | `0` |  | 1 |
| 9 | `time_zone` | text | NOT NULL | `'Asia/Kolkata'::text` |  | EXAMPLE |
| 10 | `approval_request_id` | uuid | NOT NULL |  |  | 00000000-0000-4000-8000-000000000001 |

*No DBT fixture leaves a row in this table; the example column shows the shape only and is not checked against the table's triggers (DBE-001 §3.4).*

- **Primary key:** `PRIMARY KEY (tenant_id, channel, scheme_class, valid_period, recorded_at)`
- **Foreign keys:** `FOREIGN KEY (tenant_id) REFERENCES platform.tenant(tenant_id)`
- **Unique and exclusion constraints:** `EXCLUDE USING gist (tenant_id WITH =, channel WITH =, scheme_class WITH =, valid_period WITH &&) WHERE ((superseded_at IS NULL)) DEFERRABLE INITIALLY DEFERRED`
- **Other indexes:** none
- **Check constraints:** 3 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_guard`, `platform.tg_bt_stamp`, `platform.tg_bt_supersede`

### `nav.publication_deadline_closure`

| Attribute | Value |
| --- | --- |
| Purpose | Ends (END) or retracts (RETRACT) versions of nav.publication_deadline, with who, when, why and under which request (DA-001 §11, BT-3, BT-4, D-76). Insert-only. *(source: table comment in the DDL)* |
| First created in | DDL-003 |
| Time model | IO *(BT closure rows, D-76 (rule T4))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `end_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | BOOKS_OF_ACCOUNT — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (illustrative) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 11111111-1111-4111-8111-111111111111 |
| 2 | `channel` | text | NOT NULL |  |  | EXAMPLE |
| 3 | `scheme_class` | text | NOT NULL |  |  | EXAMPLE |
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
- **Other indexes:** `btree (tenant_id, channel, scheme_class, recorded_at)`
- **Check constraints:** 5 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_bt_close`, `platform.tg_bt_closure_stamp`, `platform.tg_immutable`

### `nav.shadow_nav`

| Attribute | Value |
| --- | --- |
| Purpose | Shadow NAV computed for comparison *(source: DA-001 §4.15)* |
| First created in | DDL-003 |
| Time model | IO *(insert-only trigger (rule T8))* |
| Tenant ownership | `tenant_id`, first column of the primary key; RLS enabled and forced |
| Effective date | business date: `nav_date` |
| Data classification | CONFIDENTIAL *(tenant business data (rule C5))* |
| Retention class | BOOKS_OF_ACCOUNT — period **[VAL — REG-001]** *(owning schema (rule R1))* |
| Audit rule | EVENT *(insert-only: the row is the record (rule U2))* |
| Partitioning | not partitioned |

| # | Column | Data type | Null | Default | Personal data | Example (DBT fixture) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `tenant_id` | uuid | NOT NULL |  |  | 00000000-0000-0000-0000-00000000000a |
| 2 | `nav_date` | date | NOT NULL |  |  | 2026-11-20 |
| 3 | `plan_id` | uuid | NOT NULL |  |  | 31000000-0000-0000-0000-000000000001 |
| 4 | `shadow_run_id` | uuid | NOT NULL |  |  | 29a8a011-469a-4f30-a3f8-558a2c4c3560 |
| 5 | `nav_unrounded` | numeric(30,12) | NOT NULL |  |  | 42.525001812909 |
| 6 | `net_assets` | numeric(26,4) | NOT NULL |  |  | 997500000.0000 |
| 7 | `units_outstanding` | numeric(26,6) | NOT NULL |  |  | 23456789.123456 |
| 8 | `engine_version` | text | NOT NULL |  |  | FE-01@0.1.0 |
| 9 | `input_manifest` | jsonb | NOT NULL |  |  | {} |
| 10 | `recorded_at` | timestamp with time zone | NOT NULL | `clock_timestamp()` |  | 2026-12-12T20:25:05.40911+05:30 |

- **Primary key:** `PRIMARY KEY (tenant_id, nav_date, plan_id, shadow_run_id)`
- **Foreign keys:** `FOREIGN KEY (tenant_id, plan_id) REFERENCES product.plan(tenant_id, plan_id)`
- **Unique and exclusion constraints:** none
- **Other indexes:** none
- **Check constraints:** 3 (see the DDL)
- **Triggers (rules enforced in the database):** `platform.tg_immutable`
