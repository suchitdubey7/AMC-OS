---
id: ADR-0023
title: Data pipeline orchestrator — Apache Airflow 3 for data pipelines, Temporal stays for business workflows
status: Draft
date: 2026-12-13
deciders: ARB (interim: project owner)
domains: D16 (+ every module whose data reaches analytics)
related: ADR-0006; ADR-0007; DA-002 §2, §5, §8; PRD-016 FR-D16-001, FR-D16-007; EA-007; GOV-006 Step 19
---

# ADR-0023 — Data pipeline orchestrator

## Status
Draft — proposed in Step 19. Not in force until the owner (interim ARB) accepts it (owner question Q110 in LOOP_STATE.md).

## Context
ADR-0007 (Draft) leaves the pipeline orchestrator open: "Airflow or Dagster chosen by ADR with DA-002 (GOV-006 Step 19, WP4), because the choice depends on the ingestion design". DA-002 now fixes that design: outside files are loaded by each module's adapter inside the operational application (INT-001), operational data reaches a separate analytics PostgreSQL database through the tenant-by-tenant reporting extract of ADR-0020 part 5 (role `amc_sys_extract`), dbt models build staging, curated and mart layers, a DQ runner writes `analytics.dq_result`, and every run must emit OpenLineage events (DA-002 LN-1; PRD-016 FR-D16-007 names OpenLineage). Temporal already runs the 21 business workflows (EA-007, ADR-0006).

What the orchestrator must do: schedule per tenant and business date (DA-002 IG-7), re-run a date range after a correction (IG-6), run dbt and the DQ runner in order, record each run in `analytics.pipeline_run`, and emit OpenLineage events with dataset and column lineage — all inside a cell, with no tenant data leaving it.

## Decision
1. **Apache Airflow 3** orchestrates data pipelines (reporting extracts, dbt runs, DQ runs, outbound extracts). One Airflow deployment per cell, in the `worker`-type process role of EA-004, with one run per tenant and business date, started from the tenant's schedule entry (ADR-0020 part 5): the platform scheduler reads due entries per tenant and triggers the matching Airflow run with that tenant as a run parameter; Airflow's own time-based scheduling is not used for tenant runs. Extract steps connect as `amc_sys_extract` (read only); registry rows (`analytics.pipeline_run`, `dq_result`, `dataset_certification`) are written by `amc_mod_reporting` under the same tenant context.
2. **Temporal stays** the engine for business workflows (EA-007). A business workflow that needs analytics output (for example a board pack) waits for the dataset's certification state, never for an Airflow task directly.
3. **Lineage** comes from Airflow's OpenLineage provider and from dbt through `openlineage-dbt`, sent to an OpenLineage-compatible store in the cell (product chosen in WP7).
4. Versions are pinned at build time (WP7) to releases then current and supported; this ADR does not fix a version number.

## Alternatives considered
| Option | Pros | Cons | Why not chosen |
| --- | --- | --- | --- |
| **Airflow 3** (chosen) | Widely used for batch data pipelines; OpenLineage provider maintained as part of Airflow — changelog shows release 2.21.2 on 8 Dec 2026 [S1]; Apache 2.0 licence; runs dbt through standard operators | One more runtime beside Temporal; its scheduler, metadata database and workers must be run per cell | — |
| **Dagster** | Asset-based model fits dbt models and datasets well; good local testing | Its OpenLineage integration package `openlineage-dagster` was last released on 1 Oct 2025 (1.38.0) and its page asks for new maintainers [S2], so lineage — a hard requirement here — rests on an integration that may not keep up | Lineage integration risk |
| **Temporal for data pipelines too** | No new runtime; one place for every workflow; strong retries and history | No lineage integration found in this step: every activity would need hand-written OpenLineage events; no dbt integration; date-range back-fills and per-dataset scheduling to be built by us | More custom code for the core lineage requirement |
| **Cron plus scripts** | Simplest | No run history, back-fill or dependency handling; lineage all by hand | Does not meet FR-D16-007 or IG-6 |

## Consequences
- Two orchestration runtimes in each cell (Temporal and Airflow): more to operate and monitor; EA-004's process roles and the INF-001 (Step 26) runbooks must include Airflow.
- Airflow's metadata database is a separate database in the cell's PostgreSQL cluster, holding run metadata only, never business data or personal data (DA-002 LN-5).
- If the owner prefers the smallest technology set, the Temporal option remains workable at the cost of hand-built lineage; the DA-002 rules do not change.

## Validation
Data platform increment (WP7): one RTA transaction feed from raw file to `fct_investor_txn` with L1–L3 lineage visible, a DQ failure that uncertifies the date, and a re-run of a corrected date that gives identical rows (DA-002 tests T-DA-3 … T-DA-5).

## Sources
| # | Source |
| --- | --- |
| S1 | Apache Airflow OpenLineage provider changelog, <https://airflow.apache.org/docs/apache-airflow-providers-openlineage/stable/changelog.html> (opened 13 Dec 2026) |
| S2 | PyPI `openlineage-dagster`, <https://pypi.org/project/openlineage-dagster> (opened 13 Dec 2026) |
