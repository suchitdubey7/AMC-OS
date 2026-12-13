---
id: FE-00
title: Financial Control Framework — rules every financial engine (FE-01 … FE-10) must follow
status: Draft
version: 0.1
owner: Financial Systems Architect
approver: Project owner (interim ARB); external T1 reviewer before Approval (owner decision D-5)
work_package: WP5
step: 20
last_updated: 2026-12-13
---

# FE-00 — Financial Control Framework

This document says, in one place, how AMC OS keeps its money figures right. Master build prompt §8 names eight controls ("no silent financial adjustments", "no unapproved manual overrides", and so on). Here each control gets an ID, a precise rule, and the places where it is enforced: in the engine code, in the database, in the workflow, and in tests. It also sets the rules that all ten financial engines share (decimal arithmetic, rounding, versions, input manifests, duplicate protection, failure handling), the way engines are independently validated, and the test-ID scheme. The 15-point template every engine specification follows is the annex [FE-00-A1](FE-00-A1_engine_specification_template.md). The first two engine specifications built on it are [FE-01 NAV engine](FE-01_nav_engine.md) and [FE-03 Portfolio valuation engine](FE-03_portfolio_valuation_engine.md).

**Plain summary for the owner.** A financial engine is a piece of software that produces an official number (a NAV, a valuation, a journal, a commission). The framework says: the engine must give the same answer every time for the same inputs; it must record exactly which inputs and which version of itself it used; nobody may change a number quietly — a change is always a new, approved record with a reason; a person, never AI, approves; a failed run is visible, never half-saved; the same job cannot be booked twice; and every engine is checked against examples prepared by people before it is trusted.

**Builds on Draft documents** (owner decision D-3, [GOV-008](../00_governance/GOV-008_build_loop.md) §2 rule 3): master build prompt §3.1, §3.2, §8, §16, §17; [GOV-003](../00_governance/GOV-003_ai_assisted_development_policy.md) §2; [STD-001](../13_engineering_standards/STD-001_coding_standards.md) §3; [QA-001](../12_testing_and_quality/QA-001_testing_strategy.md); [EA-003](../04_enterprise_architecture/EA-003_domain_boundaries_and_service_catalogue.md); [EA-007](../04_enterprise_architecture/EA-007_event_architecture_and_process_workflows.md) E7, E8, E14, W1a, §9.3; [DA-001](../05_data_architecture/DA-001_canonical_enterprise_data_model.md) M13, M14, §11; DDL-000 … DDL-006 as built; [DBE-001](../06_database_engineering/DBE-001_data_dictionary.md). No document used here is Approved. FE documents are **T1** (GOV-004, QA-001 §2): they stay Draft until the paid external reviewer of owner decision D-5 has reviewed them.

## 1. Scope

| In scope | Out of scope |
| --- | --- |
| The eight controls of master prompt §8 as rules FC-1 … FC-8 (§2); shared engine rules ER-1 … ER-16 (§3); criticality and independent validation (§4); test IDs and test packs (§5); the 15-point template (annex A1) | The calculation method of any one engine (each FE-nn); regulatory parameter values (tolerances, thresholds, deadlines: tenant configuration, owner decision D-46, REG-001 in Step 25); code (no production code before WP7 approval, GOV-008 §2 rule 3) |

The engines (GOV-001 §5):

| ID | Engine | Domain | Tier (QA-001 §2) | Specified in |
| --- | --- | --- | --- | --- |
| FE-01 | NAV engine | D11 | T1 | Step 20 (this step) |
| FE-02 | Accounting (posting) engine | D10 | T1 | Step 21 |
| FE-03 | Portfolio valuation engine | D11 / D04 | T1 | Step 20 (this step) |
| FE-04 | Compliance rule engine | D08 | T1 | Step 21 |
| FE-05 | Risk engine | D09 | T2 | Step 22 |
| FE-06 | Settlement engine | D07 | T1 | Step 22 |
| FE-07 | Reconciliation engine | D12 | T1 | Step 22 |
| FE-08 | Revenue engine | D15 | T2 | Step 23 |
| FE-09 | Commission engine | D14 | T1 | Step 23 |
| FE-10 | Performance and attribution engine | D04 | T2 | Step 23 |

## 2. The eight controls

Each control is enforced in at least two independent places (defence in depth **[DES]**): the engine or module code, and the database (constraints and triggers that refuse a breach whatever the application does). The "Database today" column names what DDL-000 … DDL-006 already enforce, so the engines are written against real guards; the "Gap" column lists what is still missing and where it is closed.

| ID | Control (master prompt §8) | Rule | Engine / module | Database today | Workflow and people | Tests | Gap |
| --- | --- | --- | --- | --- | --- | --- | --- |
| FC-1 | No silent financial adjustments | A stored financial figure is never updated or deleted. A different figure is a **new** record (a new run, a correction run, a reversal journal, a new version) that names what it replaces and why (EA-007 E8) | Engines write results only inside their own run; never re-open a completed run | Insert-only results (`pg_temp.make_insert_only`, `platform.tg_immutable`); `nav.tg_nav_run_guard` (published NAV only to `SUPERSEDED`); `nav.tg_nav_run_superseded` (only by an approved correction); bi-temporal supersede rules BT-1 … BT-5 (DA-001 §11); `valuation.tg_price_fixed` (a price changes once, at validation) | Corrections only through their workflow (WF-017 NAV correction; reversal journals in D10) | DBT-003 immutability checks; TC-NAV-010, TC-VAL-009 | None for D11. Other schemas: each FE spec re-checks its tables |
| FC-2 | No unapproved manual overrides | A figure typed or chosen by a person (price override, fair value, waived check, manual rate) is used by an engine **only** if its override record is in the approved state. The engine never accepts a raw number from a request in place of its own input | Engine reads overrides only through the owning module's API and checks the state | `valuation.price_set_member` basis check (BRL-D11-005); `nav.tg_nav_validation_rules` (waiver only by an active human, not the preparer); `valuation.fair_value_case` decision constraint; `compliance.pretrade_override` gate | Maker-checker per BA-005 §4; Valuation Committee for fair values (D-45) | TC-VAL-004, TC-VAL-005, TC-NAV-006 | None for D11 |
| FC-3 | Every override has a reason and authorisation | Every override record carries a non-empty reason, the maker (acting user), the checker (acting human user, not the maker) and the approval request | The engine stores the override ID with the figure it affected | `valuation.price_override.justification` non-empty; `workflow.approval_request` `reason` non-empty (`approval_request_reason_ck`); `platform.tg_set_checker` | Reason shown to the approver; audit pack (WF-017, WF-035) | TC-VAL-004, TC-NAV-006 | `nav.nav_validation` has no reason column of its own: the waiver's reason is on its approval request (`waiver_approval_id`), which the database does not cross-check. Kept as **G1** for the next database step (DDL-007) |
| FC-4 | Financial outputs are reproducible | Same inputs + same engine version + same configuration version ⇒ the same outputs, to every stored decimal (ER-1). Every run stores an **input manifest** (ER-6) from which it can be re-run | Pure calculation core (ER-1); replay mode | `input_manifest` on `nav.nav_run`, `valuation.valuation_run`, `nav.shadow_nav`; `valuation.price_set.content_hash`; `nav.nav_component.input_hash` | Reconstruction runs (`run_kind = 'RECONSTRUCTION'`, FR-D11-012) answer regulator questions | Historical replay suite (QA-001 §1); TC-NAV-011, TC-VAL-010 | Configuration versions in the manifest are a rule here (ER-6), not yet a database check — **G2**, checked by the engine and by tests |
| FC-5 | Every calculation retains its version | Every run row carries `engine_version` = `FE-nn@<major>.<minor>.<patch>` (ER-5) and the versions of every rule, policy and configuration it used | Version constant compiled into the engine release | `engine_version ~ '^FE-01@'` / `'^FE-03@'` checks; rule, policy and hierarchy versions as approved-version tables (M7) | A new engine version reaches production only through the release gates (GOV-004 G5) | TC-NAV-012, TC-VAL-011 | Other engines' run tables: each FE spec checks |
| FC-6 | Failed calculations are observable | A run that cannot finish ends in a visible failed state with a typed error code (ER-11), raises an alert, and leaves no partial results (ER-10) | Typed errors `FEnn-E-nnn`; metrics and alerts (NFR-OBS) | Engine runs: `REQUESTED → RUNNING → COMPLETED / FAILED` with `finished_at` (`pg_temp.make_engine_run`); NAV run `VALIDATION_FAILED`, `CANCELLED` | Exception or task to the run owner; deadline timers (EA-007 §10.1) | TC-NAV-008, TC-VAL-007 | EA-007's catalogue has no `*_FAILED` event for engine runs — **G3**, next EA-007 revision |
| FC-7 | Duplicate financial processing is prevented | One business key ⇒ at most one live result. Every engine request carries an idempotency key (ER-8); the database holds the unique business key | Idempotency check before start; second request returns the first run | `nav_run_one_live_ux`; `UNIQUE (tenant_id, scheme_id, nav_date, run_no)`; `UNIQUE (tenant_id, scheme_id, valuation_date, run_no)`; `nav.nav_publication` unique idempotency key | Temporal start policy Allow Duplicate Failed Only plus the module's own key (EA-007 W1a) | TC-NAV-009, TC-VAL-008 | None for D11 |
| FC-8 | All critical transitions are audited | Every state change of a run, override, case or publication is recorded with who, when and cause; approvals record the approver | State changes only through the owning module's commands | State machines as data with history (`pg_temp.make_state_machine`, M14); actor columns set by the database (`platform.tg_set_actor`, `tg_set_checker`); audit chain (`audit` schema) | Approval requests (`workflow` schema) | DBT-001 … DBT-005 state-machine and actor checks | None for D11 |

**Control owner.** The Head of Fund Accounting owns FC-1 … FC-8 for D10 and D11; the module owners named in BA-002 §4 own them for other domains **[DES]**. Compliance (DEP-09) tests them each year as part of the internal control review **[ASSUMPTION — confirm with the pilot AMC's Compliance Officer; REG-001, Step 25]**.

## 3. Shared engine rules

| ID | Rule | Why / source |
| --- | --- | --- |
| ER-1 | **Deterministic core.** The calculation is a pure function of its input manifest: no wall clock, no random numbers, no network calls, no reading of mutable tables inside the calculation. Business dates come from the run (which got them from `platform.today_ist()`), never from the clock inside the core | Master prompt §3.1, §3.2 |
| ER-2 | **Inputs at calculation time from the owner.** An engine reads another module's data only through that module's interface, at calculation time, never from a read model or event copy that may lag (EA-007 E14; EA-003 B2). It writes only its own schema | Master prompt §3.3 |
| ER-3 | **Decimal arithmetic.** Python `decimal.Decimal` with a module-level context per engine: precision 34 significant digits, rounding `ROUND_HALF_UP`, traps on `InvalidOperation` and `DivisionByZero`; PostgreSQL `NUMERIC`; JSON amounts as strings. `float` is banned (STD-001 §3). An engine spec may set a different rounding mode only with a source | STD-001 §3; ADR-0005 |
| ER-4 | **Named rounding points.** Each spec lists its rounding points as `R-n` (what is rounded, to how many decimals, which mode, why). Nothing is rounded anywhere else. Where a stored column has fewer decimals than the calculation, writing to it **is** a rounding point and must be listed. Allocation of a rounded total across parts uses the largest-remainder rule of the spec, so parts add up exactly to the total | STD-001 §3 "only at steps the engine spec names" |
| ER-5 | **Engine version.** `FE-nn@<major>.<minor>.<patch>`. Any change that can change an output for the same inputs raises at least the minor number and needs a new expected-result pack run; a change that cannot (logging, performance) raises the patch number and must pass the unchanged packs. Workflows that run a business day are Pinned to the version they started with (EA-007 VW1) | FC-5 |
| ER-6 | **Input manifest.** Every run stores, as data: the business key (tenant, scheme/plan, date, run number); every input's identity and version or run ID (price set ID and content hash, snapshot ID, trial-balance or accrual run IDs, unit feed load run ID, policy / hierarchy / rule versions); every configuration value used, with its configuration version ID (EA-008); the engine version; and a SHA-256 over the canonical form of all of these | FC-4, NFR-AUD-011 |
| ER-7 | **Results immutable, runs superseded.** Results are insert-only and belong to one run. A re-run is a new run (`run_no + 1`) that names the run it supersedes; an earlier run's results stay | FC-1; DA-001 M13 |
| ER-8 | **Idempotency.** An engine request carries an idempotency key = workflow ID + activity + business key (EA-007 W1a, INT-001 §5). A repeated request with the same key returns the existing run; the same key with different inputs is refused (`FEnn-E-001`) | FC-7 |
| ER-9 | **One run lifecycle.** Engine runs use the shared state machine `REQUESTED → RUNNING → COMPLETED / FAILED`, `COMPLETED → SUPERSEDED` (`pg_temp.make_engine_run`) unless the spec defines a richer one (FE-01 uses the NAV run states of PRD-011 §4.1) | DA-001 M14 |
| ER-10 | **All or nothing.** Results of a run are written in the run's transaction(s) only while it is `RUNNING` (or `DATA_COLLECTED` for NAV); a run that fails part-way moves to `FAILED` and its partial rows are never used: every consumer reads only results of a `COMPLETED` (or later) run | FC-6 |
| ER-11 | **Typed errors.** Every refusal or failure has a stable code `FEnn-E-nnn` with a message, the offending key and no personal data (STD-001 §1 rule 2). Codes are listed in each spec's section 8. No exception is swallowed | FC-6; master prompt §21 |
| ER-12 | **Exceptions to people, not around them.** When an input is missing, stale or fails a check, the engine stops or flags; it never substitutes a value that the spec does not name. Fallbacks (for example the price source hierarchy) are part of the spec and of approved configuration | FC-2; GOV-003 §2 rule 2 |
| ER-13 | **Configuration, not code.** Tolerances, thresholds, decimals per scheme, deadlines and method choices are tenant configuration approved through WF-021; AMC OS ships no values (owner decision D-46). The engine refuses to run if a required setting has no approved version for the date (`FEnn-E-002`) | Master prompt §3.6; EA-008 |
| ER-14 | **AI boundary.** AI never computes, approves, overrides or publishes an engine output; an AI service identity lacks those permissions (ADR-0008; BRL-D11-004). AI may explain stored figures, quoting only stored components (FR-D11-022) | Master prompt §3.1 |
| ER-15 | **Tenant context.** The run takes its tenant from the authenticated identity of the workflow or user; every read and write is under that tenant's row-level security (ADR-0003, EA-005) | Master prompt §3.4 |
| ER-16 | **Spec citation in code.** Every engine function cites the spec section it implements (`# Implements FE-01 §5.3`); a financial function without a citation is rejected in review (GOV-003 §2 rule 1) | GOV-003 |

## 4. Criticality and independent validation

| Measure | T1 engines | T2 engines | Source |
| --- | --- | --- | --- |
| External expert review of the spec before Approval | Yes (paid reviewer, D-5) | Owner decides | D-5; CR-0001 §3 |
| Expected-result packs prepared by people, not by running the code | Yes; each pack row cites the spec section | Yes | GOV-003 §2 rule 3; QA-001 §1 |
| Property-based invariants | Yes (listed per spec) | Yes | QA-001 §1 |
| Coverage floor (line + branch) | ≥ 95 % | ≥ 85 % | QA-001 §2 |
| Historical replay on sampled dates | Nightly | Weekly **[DES]** | QA-001 §1 |
| Comparison with an independent source in production | FE-01: custodian or incumbent NAV in the parallel run of at least 3 months (D-12, FR-D11-021); FE-03: custodian valuation statement where available; others per spec | Per spec | PS-001 O5 |
| Second-person code review with domain knowledge | Yes (STD-001 §7) | Yes | GOV-004 |

**Who prepares the human worked examples** for each T1 engine (the pilot AMC's fund accountants, the D-5 external reviewer, or both) is owner question **Q117**. Until answered, the worked examples in FE-01 and FE-03 are **illustrations computed with `decimal.Decimal`**, not validation packs **[ASSUMPTION — Q117]**.

## 5. Test IDs and test packs

Test cases use the GOV-001 §4 format `TC-<area>-nnn`. Areas: `NAV` (FE-01), `ACC` (FE-02), `VAL` (FE-03), `CMP` (FE-04), `RSK` (FE-05), `STL` (FE-06), `REC` (FE-07), `REV` (FE-08), `COM` (FE-09), `PRF` (FE-10) **[DES]**. Expected-result packs live in `tests/financial/<FE-nn>/` as versioned CSV or YAML files (QA-001 §1), each row naming its test ID and spec section. An automated test's name includes its ID. `TC-NAV-021` is used as an example in GOV-001 §4 and is not assigned here.

## 6. How a spec is written

Every FE specification:

1. Uses the 15 sections of [FE-00-A1](FE-00-A1_engine_specification_template.md) in that order (master prompt §8), plus the front matter of GOV-001 §1;
2. Lists its rounding points `R-n` (ER-4), error codes (ER-11), input manifest fields (ER-6) and tests `TC-…`;
3. Labels every regulatory statement **[REG]** (with source), **[IND]**, **[DES]**, **[VAL]** or **[ASSUMPTION]** (GOV-001 §6) and writes no regulatory number without a source;
4. Shows how each of FC-1 … FC-8 applies to the engine (a short table);
5. Ends with its gaps and owner questions, which are also added to `LOOP_STATE.md`.

## 7. Gaps and open questions

| # | Gap | Where closed |
| --- | --- | --- |
| G1 | `nav.nav_validation` waivers: the reason sits on the approval request; the database does not check that the waiver's approval request exists, is approved and names this run | DDL-007 (next database step) |
| G2 | Configuration versions in input manifests are checked by the engine and tests, not by the database | Accepted **[DES]**; reviewed with FE-02 (Step 21) |
| G3 | No failure events for engine runs (`NAV_RUN_FAILED`, `VALUATION_RUN_FAILED`, …) in EA-007's catalogue; failures are visible only as run states and alerts | Next EA-007 revision (owner-only `contracts/`) |
| G4 | The yearly internal-control test of FC-1 … FC-8 by Compliance is an assumption | REG-001 (Step 25); owner |

Owner question raised here: **Q117** (who prepares the human worked examples for T1 engines). FE-01 and FE-03 raise Q114 … Q116.

## Sources

Repository: master build prompt §3, §8, §16, §17, §21; [AGENTS.md](../../AGENTS.md); [GOV-001](../00_governance/GOV-001_document_control_and_identifiers.md) §4–§6; [GOV-003](../00_governance/GOV-003_ai_assisted_development_policy.md) §2; [GOV-004](../00_governance/GOV-004_release_gates_and_operational_governance.md); [STD-001](../13_engineering_standards/STD-001_coding_standards.md) §1, §3, §7; [QA-001](../12_testing_and_quality/QA-001_testing_strategy.md); [EA-007](../04_enterprise_architecture/EA-007_event_architecture_and_process_workflows.md); [DA-001](../05_data_architecture/DA-001_canonical_enterprise_data_model.md); [DDL-000](../../database/ddl/DDL-000_core_schema_v0.9.sql), [DDL-003](../../database/ddl/DDL-003_step16c_compliance_risk_accounting_valuation_nav.sql), [DDL-004](../../database/ddl/DDL-004_step16d_operations_workflow_documents_investor.sql); [LOOP_STATE.md](../../LOOP_STATE.md) owner decisions D-3, D-5, D-12, D-46.
