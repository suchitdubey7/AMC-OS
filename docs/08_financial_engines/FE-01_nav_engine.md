---
id: FE-01
title: NAV engine — calculation, validation and reproduction of the NAV per unit of every plan and option
status: Draft
version: 0.1
owner: Financial Systems Architect (with the Head of Fund Accounting as business owner)
approver: Project owner (interim ARB); external T1 reviewer before Approval (owner decision D-5)
work_package: WP5
step: 20
last_updated: 2026-12-13
---

# FE-01 — NAV engine

FE-01 computes the net asset value (NAV) per unit of every plan and option of a scheme for a business date, runs the validation gates on it, stores every component and the day-on-day movement, and can re-compute any past date exactly. A person (the Head of Fund Accounting) approves it; FE-01 never approves or publishes. In the outsourced mode (owner decision D-16) the same engine computes the **shadow NAV** that is reconciled with the custodian's NAV. It follows [FE-00](FE-00_financial_control_framework.md) and the template [FE-00-A1](FE-00-A1_engine_specification_template.md).

**Plain summary for the owner.** NAV per unit = (what the scheme owns − what it owes) ÷ units in issue. FE-01 takes the values of the holdings from FE-03, the income and expense accruals and other balances from the accounts, and the units from the registrar (RTA) copy; splits the scheme's money between its plans (for example Regular and Direct) and takes off each plan's own expenses; divides by each plan's units; and rounds only at the very end, to the number of decimals set for the plan. Every input and version is recorded, so the same NAV can be produced again years later. Three method choices are not ours to make and are open questions: how the scheme's money is split between plans (Q114), how many decimals and which rounding (Q115), and the exact treatment of the day's subscriptions and redemptions (Q114).

**Builds on Draft documents** (D-3): [PRD-011](../03_product_requirements/PRD-011_valuation_and_nav.md) (FR-D11-004 … -013, -020 … -023, BRL-D11-001 … -010, §8 stories, NFR-PERF-016, -017, NFR-AUD-011); [PRD-010](../03_product_requirements/PRD-010_fund_accounting.md) (accruals, trial balance); [PRD-013](../03_product_requirements/PRD-013_investor_management.md) (RTA unit mirror); [BA-004](../02_business_architecture/BA-004_end_to_end_workflows.md) WF-007, WF-017; [EA-007](../04_enterprise_architecture/EA-007_event_architecture_and_process_workflows.md) §10.1; [DA-001](../05_data_architecture/DA-001_canonical_enterprise_data_model.md) §4.15, §11; DDL-000 and [DDL-003](../../database/ddl/DDL-003_step16c_compliance_risk_accounting_valuation_nav.sql) (`nav` schema); [FE-03](FE-03_portfolio_valuation_engine.md). None is Approved.

## 0. Summary card

| Field | Value |
| --- | --- |
| Engine ID and tier | FE-01, T1 |
| Owning module and schema | NAV module (D11), schema `nav` — writes only `nav` |
| Requirements implemented | FR-D11-004 (via FE-03), -005 … -010, -012, -013 (correction run), -020 (shadow NAV), -021, -022; BRL-D11-001 … -005, -008, -010 |
| Workflows | WF-007 Daily NAV (`NavDay` / `SchemeNav`, EA-007 §10.1), WF-017 NAV correction, WF-015 (shadow NAV reconciliation) |
| Trigger | Readiness of a scheme for the date (EA-007 §10.1 "Readiness"); re-run by a Fund Accountant; correction or reconstruction request |
| Run record | `nav.nav_run` (`INITIATED → DATA_COLLECTED → CALCULATED → VALIDATED → PENDING_APPROVAL → APPROVED → PUBLISHING → PUBLISHED`; `CALCULATED → VALIDATION_FAILED → (waiver) VALIDATED`; `PUBLISHED → SUPERSEDED`; `CANCELLED` before approval) |
| Output tables | `nav.nav_result`, `nav.nav_component`, `nav.nav_validation`, `nav.nav_movement`, `nav.shadow_nav` |
| Events raised | `NAV_CALCULATED.v1` (FE-01 engine figures, `figure_source = ENGINE`); `NAV_APPROVED.v1` and `NAV_PUBLISHED.v1` are raised by the NAV module on the person's approval and on delivery, not by the engine |

## 1. Business purpose

Investors buy and redeem at the NAV per unit of their plan and option (applicable NAV); the AMC publishes it daily; fees, AUM, risk and performance all start from it. An error moves money between investors who enter, leave and stay. FE-01 produces the one official NAV per plan and date (BRL-D11-001, -010) in the in-house mode, and the independent shadow NAV in the outsourced and parallel-run modes (FR-D11-020, -021).

## 2. Regulatory or operational context

| # | Statement | Label |
| --- | --- | --- |
| C1 | The AMC computes the NAV of each scheme by dividing the scheme's net assets by the number of units outstanding on the valuation date (SEBI (Mutual Funds) Regulations, 1996, regulation 48(1), as consolidated by SEBI in January 2026 [S1]) | **[REG]** [S1]; the corresponding clause of the SEBI (Mutual Funds) Regulations, 2026 [S2] was not opened — **[VAL]**, REG-001 (Step 25) |
| C2 | The NAV is calculated on a daily basis and disclosed as the Board specifies (regulation 48(2) [S1]) | **[REG]** [S1]; 2026 clause **[VAL]** |
| C3 | Net assets = market or fair value of the scheme's investments + current assets (including accrued income) − current liabilities and provisions (including accrued expenses) | **[IND]** (standard definition used in SEBI scheme documents; the exact wording of the 1996 Regulations' definition of net assets was not opened) — **[VAL]** |
| C4 | Investments are valued by the AMC under the investment valuation norms (Eighth Schedule) and its board-approved valuation policy (regulation 47 [S1]; principles summarised in [S5]) — FE-03 does this | **[REG]** [S1]; detail **[VAL]** |
| C5 | NAVs are rounded to four decimals for index funds and debt-oriented schemes and to two decimals (or more, if the AMC wishes) for equity-oriented and balanced schemes (SEBI circular MFD/CIR/11/16159/2002, 22 Aug 2002 [S3]) | **[REG]** [S3] (old circular; whether it is unchanged in the Master Circular of 20 Mar 2026 is **[VAL]**, PRD-011 C1) |
| C6 | Publication deadlines (11 p.m. on the business day; 10 a.m. next business day for schemes with at least 80 % overseas) — PRD-011 FR-D11-011 | **[REG]** [S4] (PRD-011); not an FE-01 concern: FE-01 has no clock (ER-1); deadlines are monitored by WF-007 |
| C7 | Error in a published NAV: treatment, materiality thresholds, compensation — PRD-011 FR-D11-013 | **[VAL]** (regulatory source not found; PRD-011 C1) — FE-01 provides the correction run and the impact figures only |
| C8 | Swing pricing not supported in release 1 (D-47); a swung NAV is blocked (FR-D11-025) | **[DES]** owner decision |
| C9 | Each AMC sets its own tolerances, materiality and decimals per scheme (D-46); AMC OS ships no values | **[DES]** owner decision |

## 3. Input data

| # | Input | Owner module and interface | Identity stored in the manifest | Required? | If missing |
| --- | --- | --- | --- | --- | --- |
| I1 | Scheme, its plans and options, NAV mode on the date (FR-D11-021) | Product (D02) API; NAV mode is NAV configuration | Scheme version, plan list, mode configuration version | Yes | `FE01-E-003` |
| I2 | Valuation of every position at the date: quantity, price, market value, accrued interest, basis | FE-03 run of the scheme and date in state `COMPLETED` (`valuation.valuation_run`) | `valuation_run` ID, `price_set_id`, price set `content_hash`, FE-03 engine version | Yes | Not ready (WF-007 waits) |
| I3 | Accrued income and accrued expenses for the day, per scheme and, for plan-specific expenses, per plan | Accounting (D10) accrual runs (`accounting.accrual_run`), FE-02 | Accrual run IDs | Yes | Not ready |
| I4 | Other assets and liabilities as of the NAV date (cash, receivables, payables, provisions, unit capital and reserves are **not** read as assets) | Accounting (D10) trial balance API as of the date, accounting day closed (WF-008) — in-house mode; in mirror mode `accounting.mirror_trial_balance` | Trial balance identity (accounting day close ID / mirror load run ID) and its hash | Yes | Not ready |
| I5 | Units outstanding per plan and option for the date; provisional flag | Investor (D13) RTA mirror API (`investor.unit_balance`, RTA capital-stock feed load run) | Load run ID; provisional flag | Yes (provisional allowed with a flag, PRD-011 FR-D11-007) | Not ready |
| I6 | Allocation base per plan-option (§5.3): its share of the common pool in the previous approved NAV run (`total_assets` − component `COMMON_LIABILITIES`), its own liabilities paid from common assets since then, and its capital changes since then that are already in I5 | NAV module (own previous run), Accounting (D10) payment journals, Investor (D13) mirror | Previous `nav_run_id`; journal batch IDs; flow batch IDs | Yes, except the first NAV of a plan | First NAV: §5.3 rule A3 |
| I7 | Benchmark or index move for the day (validation only) | Enterprise data (D16) index levels | Index level identities | For the gate DOD_VS_BENCHMARK | Gate FAIL (`FE01-E-025`) |
| I8 | Reconciliation status: open breaks of the scheme above materiality | Operations (D12) FE-07 API | Reconciliation run IDs | For the gate RECON_BREAKS | Gate FAIL |
| I9 | Configuration: tolerance bands, materiality, allocation method (Q114), accrued-interest source (§5.1) | NAV configuration (EA-008, WF-021) | Configuration version IDs | Yes | `FE01-E-002` |
| I10 | Custodian NAV and components (outsourced mode only) | NAV module's own load (`nav.custodian_nav`) | Load run ID | Only in `OUTSOURCED` / `PARALLEL_RUN` | Exception (PRD-011 §9) |
| I11 | NAV decimals per plan: `product.plan.nav_decimals` (DDL-000, 2 … 6, default 4) — the authoritative setting (Q115) | Product (D02) API, plan version in force | Plan version identity | Yes | `FE01-E-002` |

## 4. Data dependencies

```mermaid
flowchart LR
  P[Prices validated - price set VALIDATED] --> V[FE-03 valuation run COMPLETED]
  T[Trades booked, accrual runs done - FE-02] --> A[Accounting day closed - WF-008]
  U[RTA units loaded - D13] --> R{NAV readiness API}
  V --> R
  A --> R
  REC[Reconciliation runs - FE-07] --> R
  R -- ready --> N[FE-01 NAV run]
```

**Readiness** is decided by the NAV module's readiness API, not by FE-01 (EA-007 §10.1): price set validated, FE-03 run completed, accounting day closed for the scheme, reconciliation status known, units available (provisional allowed with a flag).

**Input manifest** (ER-6), stored in `nav.nav_run.input_manifest` when the run moves to `CALCULATED`: tenant, scheme, NAV date, run number, run kind, NAV mode; I1–I11 identities above (including the plan version that sets the decimals); every configuration version used; FE-01 engine version; SHA-256 over the canonical JSON of all of these (keys sorted, amounts as strings). Each `nav.nav_component` row also stores the SHA-256 of the input it came from (`input_hash`) and its source reference (`source_ref`).

**Configuration read** (tenant settings, approved through WF-021, no shipped values, D-46): `nav.allocation_method` per scheme (Q114); `nav.accrued_interest_source` per scheme (`VALUATION` = from FE-03's `accrued_interest`, or `TRIAL_BALANCE`; §5.1); tolerance bands for DOD_VS_BENCHMARK, PLAN_CONSISTENCY and MOVEMENT_OTHER; materiality for RECON_BREAKS; custodian reconciliation tolerances (FE-07 set). NAV decimals come from the plan record (I11), not from NAV configuration, so there is one source of truth.

## 5. Calculation methodology

### 5.1 Scheme-level assets and liabilities

For the scheme and date, from I2–I4 (all amounts INR, 4 decimals as received — R-1):

- **Investments** *INV* = Σ over positions of (market value + accrued interest) from the FE-03 run (FE-03 §5).
- **Other assets** *OA* = Σ of the trial-balance asset lines that are not investments (cash and bank, receivables, accrued income not already in FE-03's accrued interest) — the line-to-component map is the D10 chart-of-accounts mapping (FE-02, Step 21) **[ASSUMPTION — FE-02 defines the map]**.
- **Common liabilities** *CL* = Σ of liability and provision lines that belong to the whole scheme (payables for purchases, other payables).
- **Plan-specific liabilities** *PL_p* = Σ of liability lines booked against plan *p* (expense accruals at the plan's expense ratio, IDCW payable of the option) — from I3/I4.

Total scheme assets *TA* = *INV* + *OA*; common pool = *TA* − *CL*. Every term is stored as a `nav.nav_component` row (component codes such as `INVESTMENTS`, `ACCRUED_INCOME`, `CASH`, `RECEIVABLES`, `PAYABLES`, `COMMON_LIABILITIES` (the plan-option's *CL_p*, needed for the next day's base, §5.3), `EXPENSE_ACCRUAL` — codes are data), so the NAV can be explained and reconciled line by line (FR-D11-022, NFR-AUD-011).

**Double counting guard.** Accrued interest on debt positions enters once: through FE-03's `accrued_interest` when the scheme's setting `nav.accrued_interest_source` is `VALUATION`, or through the trial balance when it is `TRIAL_BALANCE`, never both **[DES]**. The setting is recorded in both FE-01's and FE-03's manifests; a run that finds accrued interest in both places stops (`FE01-E-010`, TC-NAV-004).

### 5.2 Check before allocation

Assets minus liabilities of the scheme must equal the trial balance's net assets (unit capital + reserves + current-period result) to the 4 decimals stored **[DES]** — against the accounts in the in-house mode and against the mirrored trial balance in the outsourced and parallel-run modes (§5.6). A difference is gate `TB_BALANCED` FAIL (§5.6).

### 5.3 Allocation between plans and options

A scheme's plans (Regular, Direct) and options (Growth, IDCW) share one portfolio but differ in expense ratio and distributions. FE-01 splits only the **common pool** (*TA* − *CL*: everything that belongs to the whole scheme) between plan-options, then takes off each plan-option's own liabilities *PL_p*. A plan-option's own items are never allocated; they are carried by that plan-option alone.

**Default method (A1) [ASSUMPTION — Q114; IND practice, not verified]:** for each plan-option *p*:

- base *B_p* = the plan-option's **share of the common pool** in the previous approved (or published) NAV run, that is that run's *TA_p* − *CL_p* (stored: `total_assets` and component `COMMON_LIABILITIES`), **minus** the plan-option's own liabilities (*PL_p*: expense accruals, IDCW payable) **paid from the scheme's common assets** since that run (D10 payment journals), **plus** the capital changes of *p* since that NAV that are included in today's units outstanding (subscriptions − redemptions − switches out + switches in, each at its applicable NAV). The base is **gross of the plan-option's unpaid own liabilities**, because those are subtracted separately below; otherwise a plan with accrued expenses would be charged twice (review STEP-20 round 1, finding 1). Payments are taken out of the paying plan-option's base, because paying its own liability lowers the common pool only on its account; otherwise the fall would be shared by every plan-option (review STEP-20 round 2, finding 1);
- weight *w_p* = *B_p* / Σ*B*, kept at full precision (34 digits);
- each scheme-level asset component *c* (§5.1) is allocated as *c* × *w_p*, rounded to 4 decimals (R-2) with the largest-remainder rule per component code (R-3); allocated assets *TA_p* = sum of the plan-option's allocated asset components; common liabilities *CL_p* = Σ of the allocated common liability components, the same way. So every component code adds up exactly across plan-options, Σ*TA_p* = *TA* and Σ*CL_p* = *CL*.

**No-change checks (property, TC-NAV-022).** (a) If nothing changes between two dates (same prices, no flows, no new accruals, no payments), every plan-option's NAV per unit is unchanged. Example: two plan-options each with a common-pool share of 100; Regular owes 10 of its own expenses, Direct owes 0; units 9 and 10. NAVs (100 − 10) / 9 = 10 and 100 / 10 = 10. Next day, same pool 200, bases 100 and 100, weights ½ and ½: Regular (100 − 10) / 9 = 10, Direct 100 / 10 = 10 — unchanged. (b) If Regular instead **pays** its 10 from the scheme's cash and nothing else changes, the pool falls to 190 and Regular's own liability to 0; bases 100 − 10 = 90 and 100, weights 90/190 and 100/190, shares 90 and 100: Regular 90 / 9 = 10, Direct 100 / 10 = 10 — still unchanged. The same holds for an IDCW payout of an option.

**A2.** An AMC may configure another method (for example weights from units × previous NAV); any alternative must be written into this section before it is offered — no method is chosen by code alone (ER-12).

**A3. First NAV of a plan-option** (scheme launch, WF-001, or a new plan): the base is the plan-option's unit capital received in the NFO / on the plan's start, at the allotment price; if all bases are zero the run fails `FE01-E-005`.

### 5.4 Plan-option net assets

*NA_p* = *TA_p* − (*CL_p* + *PL_p*). Stored in `nav.nav_result` as `total_assets = TA_p`, `total_liabilities = CL_p + PL_p`, `net_assets` (generated). *NA_p* must be > 0, else `FE01-E-006`.

### 5.5 NAV per unit

- Units *U_p* from I5 (6 decimals as stored, `numeric(26,6)`).
- Unrounded NAV *N_p* = *NA_p* / *U_p*, rounded to 12 decimals (R-4) — this is what `nav.nav_result.nav_unrounded` holds and what DDL-000 checks (`nav_unrounded = round(net_assets / units_outstanding, 12)`).
- Published NAV = *N_p* rounded to the plan's decimals *d* = `product.plan.nav_decimals` (I11, R-5). That column allows 2 … 6, but `nav.nav_result` accepts only 2, 4 or 6; a plan set to 3 or 5 decimals cannot be stored today, so FE-01 refuses it (`FE01-E-011`) until the DDL is aligned — gap **G2**. [S3] allows two **or more** decimals for equity-oriented schemes.

**Which units, which flows [IND; VAL — Q114].** The applicable NAV of date *T* prices the subscriptions and redemptions accepted for *T*; those transactions therefore are **not** in *U_p* for *T* and their money is **not** in *TA* for *T*. FE-01 relies on the RTA capital-stock feed for "units before *T*'s allotments" and on D10 keeping *T*'s unallotted subscription money out of net assets (or as an equal asset and liability) **[ASSUMPTION — confirm with the pilot AMC's fund accounting and FE-02]**.

### 5.6 Validation gates (FR-D11-009)

Run while the NAV run is `CALCULATED`; each writes one `nav.nav_validation` row (`PASS` / `FAIL`, details in `detail`); thresholds are configuration (D-46).

| Error code on FAIL | Check code | Rule | Mode |
| --- | --- | --- | --- |
| FE01-E-020 | `PRICES_VALIDATED` | The FE-03 run used a `VALIDATED` price set of the date (database-enforced already; recorded for the approver) | All |
| FE01-E-021 | `TB_BALANCED` | §5.2 holds (name as in the DDL-000 comment on `nav.nav_validation`); in the outsourced mode against the mirrored trial balance (`accounting.mirror_trial_balance`) | All |
| FE01-E-022 | `TRADES_BOOKED` | Every executed trade of the scheme up to the date has a posted journal (D10 API) | In-house (in the outsourced mode the custodian keeps the books; `CUSTODIAN_RECON` covers them) |
| FE01-E-023 | `UNITS_RECONCILED` | Units used = RTA units for the date; a provisional flag makes this `FAIL` until final units arrive (re-run) | All |
| FE01-E-024 | `RECON_BREAKS` | No open reconciliation break of the scheme above materiality (FE-07), unless acknowledged through its approval | All |
| FE01-E-025 | `DOD_VS_BENCHMARK` | Day-on-day change of *N_p* vs the benchmark move is inside the configured band | All |
| FE01-E-026 | `PLAN_CONSISTENCY` | Day-on-day returns of plan-options of the scheme differ by no more than the configured band (they share one portfolio) | All |
| FE01-E-027 | `MOVEMENT_OTHER` | The `OTHER` movement driver (§5.7) is inside its configured band | All |
| FE01-E-028 | `NO_SWING` | No market-dislocation declaration is in force for the scheme (FR-D11-025, D-47) — if one is, `FAIL`, and FE-01 never applies a swing factor | All |
| FE01-E-029 | `CUSTODIAN_RECON` | Shadow NAV vs custodian NAV reconciled with no break above tolerance (FR-D11-020, BRL-D11-008) | Outsourced, parallel run |

In the outsourced and parallel-run modes the gates marked "All" run on the **shadow** NAV, as FR-D11-009 asks; they are recorded against the shadow run, which needs a run record first (gap G1).

A `FAIL` moves the run to `VALIDATION_FAILED`; a person (not the preparer) may waive it with an approval (DDL-003 `nav.tg_nav_validation_rules`), or the run is cancelled and re-run. FE-01 never waives.

### 5.7 Movement explanation (FR-D11-022)

For each plan-option, the day-on-day change Δ = *N_p*(T) − *N_p*(previous NAV date), at 12 decimals, is split into the drivers FR-D11-022 asks for ("price moves by asset class, income, expenses, flows effect"), stored in `nav.nav_movement.amount_per_unit` (12 decimals) **[DES]**. Notation: for a position, *q* is quantity, *f* the quotation factor and *P*, *X* the price and FX rate of FE-03 §5.3 – §5.4, on T and on the previous NAV date T−1; "held on both dates" uses the FE-03 results of both runs.

| Driver code | Amount per unit |
| --- | --- |
| `MARKET_MOVE_<asset class>` (asset class = `asset_class` of the valuation policy version FE-03 used for the security, whose identity is in FE-03's manifest and so in FE-01's through the valuation run ID **[DES]**; one driver per asset class held, for example `MARKET_MOVE_EQUITY`, `MARKET_MOVE_DEBT`) | Σ over positions of that class held on both dates of *q*(T) × *f* × (*P*(T) − *P*(T−1)) × *X*(T−1), × *w_p* / *U_p* — the price change at the previous day's FX rate |
| `FX_MOVE` | Σ over non-INR positions held on both dates of *q*(T) × *f* × *P*(T) × (*X*(T) − *X*(T−1)), × *w_p* / *U_p* |
| `INCOME` | Accrued income of the day × *w_p* / *U_p* |
| `EXPENSES` | − (plan-specific expense accrual of the day + common expense accrual of the day × *w_p*) / *U_p* |
| `FLOWS` | (capital changes of *p* since T−1 − (*U_p*(T) − *U_p*(T−1)) × *N_p*(T−1)) / *U_p*(T) — the effect of units issued or redeemed at a price other than the unrounded previous NAV (for example the rounded published NAV) |
| `OTHER` | Δ − sum of the drivers above, so the drivers add up exactly to Δ. It holds the result of positions bought or sold during the day, corporate actions and rounding; a large `OTHER` fails gate `MOVEMENT_OTHER` for a person to look at |

The `MARKET_MOVE_*` and `FX_MOVE` terms add up to the change in FE-03 value of the positions held on both dates at today's quantity (*q*(T)·*f*·(*P*(T)·*X*(T) − *P*(T−1)·*X*(T−1))), so the split matches, up to FE-03's per-position rounding (R-V1, which goes to `OTHER`), FE-03's stored values. Drivers are computed from the same manifest inputs and rounded to 12 decimals (R-6). AI explanations quote only these stored figures (US-D11-003).

### 5.8 Shadow NAV (outsourced and parallel-run modes)

The same steps §5.1 – §5.5 run on AMC OS's own inputs; results go to `nav.shadow_nav` (labelled shadow, never published, BRL-D11-010), not to `nav.nav_result`. FE-07 reconciles net assets, units, NAV per unit and each component with the custodian's figures (`nav.custodian_nav`). How a shadow run is recorded as a run (DDL-003 names only `shadow_run_id`) is gap **G1**.

### 5.9 Correction and reconstruction runs

- **Correction (WF-017):** a new `nav_run` with `run_kind = 'CORRECTION'`, `corrects_run_id` set, using the corrected inputs; FE-01 also stores, per plan-option, the difference between corrected and original **net assets** (component code `CORRECTION_DIFFERENCE`, an exact difference of two 4-decimal amounts, so no rounding). The per-unit difference is not stored: it is read as the difference of the two runs' stored `nav_unrounded` and `nav_per_unit` (ER-4). Materiality, investor impact and compensation are computed by the WF-017 process under thresholds that are **[VAL]** (PRD-011 FR-D11-013), not by FE-01.
- **Reconstruction (FR-D11-012):** a new `nav_run` with `run_kind = 'RECONSTRUCTION'` that re-reads exactly the input identities of the original manifest and the original engine version (§12); never approved or published.

### 5.10 Worked example (illustration, not a validation pack — FE-00 §4, Q117)

Synthetic debt scheme, two plan-options, NAV decimals *d* = 4 (C5), all figures INR, computed with `decimal.Decimal` (precision 34, `ROUND_HALF_UP`):

| Item | Regular-Growth | Direct-Growth | Scheme |
| --- | --- | --- | --- |
| Investments incl. accrued interest (from FE-03 §5.6 example) | | | 1,658,215.2100 |
| Accrued income (trial balance) | | | 12,345.6789 |
| Cash | | | 250,000.0000 |
| Receivables | | | 1,000.0000 |
| *TA* | | | 1,921,560.8889 |
| *CL* (payables) | | | 5,000.0000 |
| Previous run's common-pool share (*TA_p* − *CL_p*) | 1,150,000.0000 | 760,000.0000 | |
| Capital changes since then, in today's units | +10,000.0000 | −5,000.0000 | |
| Base *B_p* | 1,160,000.0000 | 755,000.0000 | 1,915,000.0000 |
| `INVESTMENTS` allocated (R-2, R-3) | 1,004,454.1220 | 653,761.0880 | 1,658,215.2100 |
| `ACCRUED_INCOME` allocated | 7,478.3225 | 4,867.3564 | 12,345.6789 |
| `CASH` allocated | 151,436.0313 | 98,563.9687 | 250,000.0000 |
| `RECEIVABLES` allocated | 605.7441 | 394.2559 | 1,000.0000 |
| *TA_p* (sum of the allocated asset components) | 1,163,974.2199 | 757,586.6690 | 1,921,560.8889 |
| *CL_p* (R-2, R-3) | 3,028.7206 | 1,971.2794 | 5,000.0000 |
| *PL_p* expense accrual | 1,234.5678 | 345.6789 | |
| `total_liabilities` | 4,263.2884 | 2,316.9583 | |
| *NA_p* | 1,159,710.9315 | 755,269.7107 | |
| Units *U_p* | 50,000.000000 | 32,000.000000 | |
| *N_p* (R-4, 12 dp) | 23.194218630000 | 23.602178459375 | |
| Published NAV, 4 dp (R-5) | **23.1942** | **23.6022** | |
| (Published NAV if *d* = 2) | 23.19 | 23.60 | |

Raw weights: *w*(Regular) = 1,160,000 / 1,915,000 = 0.6057441253263707571801566579634465. Each component's rounded shares add to the component with no remainder in this example. **Largest-remainder illustration (R-3):** 100.0001 split equally between three plan-options gives raw shares 33.33336666…; each rounds to 33.3334, the sum 100.0002 is 0.0001 too high, so 0.0001 is taken away (R-3). All three remainders are equal and so are the bases, so plan code order decides: the plan-option with the lowest plan code loses 0.0001. With plan codes P1, P2, P3 the result is P1 33.3333, P2 33.3334, P3 33.3334 (TC-NAV-003).

## 6. Precision and rounding

| Point | What is rounded | Decimals | Mode | Stored in | Reason / source |
| --- | --- | --- | --- | --- | --- |
| R-1 | Input amounts are taken as stored by their owners (FE-03 market value and accrued interest, D10 balances) | 4 | — (no re-rounding) | `nav.nav_component.amount` `numeric(26,4)` | Owners' rounding points (FE-03 R-V2; FE-02) |
| R-2 | Allocated *TA_p*, *CL_p*, each allocated component row of `nav.nav_component` (one allocation per component code, with R-3 per code; *TA_p* is then the sum of the plan-option's asset components, so components add up to *TA_p* and, across plan-options, to the scheme total), and common expenses in §5.7 | 4 | `ROUND_HALF_UP` | `nav.nav_result.total_assets`, `total_liabilities` `numeric(26,4)` | ER-4 (stored column); **[DES]** |
| R-3 | Allocation remainder | 4 | Largest remainder. Let *r_p* = raw share − rounded share. If the rounded parts sum to less than the total, add 0.0001 to the parts with the **largest** *r_p* first; if more, take 0.0001 from the parts with the **smallest** *r_p* first; one step per part, until the sum equals the total. Ties in *r_p*: when adding, the larger base first, then the **lowest** plan code; when taking away, the smaller base first, then the **lowest** plan code | — | ER-4 **[DES]** |
| R-4 | Unrounded NAV per unit *N_p* | 12 | `ROUND_HALF_UP` | `nav.nav_result.nav_unrounded` `numeric(30,12)` | DDL-000 check **[DES]** |
| R-5 | Published NAV per unit | *d* = `product.plan.nav_decimals` (2, 4 or 6 storable today, G2) | `ROUND_HALF_UP` **[ASSUMPTION — Q115]** ("round off", [S3]) | `nav.nav_result.nav_per_unit` `numeric(20,6)` | C5 [S3] **[REG; VAL]** |
| R-6 | Movement drivers per unit | 12 | `ROUND_HALF_UP` | `nav.nav_movement.amount_per_unit` `numeric(30,12)` | **[DES]** |

R-5 is applied to *N_p* (already at 12 decimals, R-4). Rounding twice (to 12, then to *d*) gives a different result from rounding the exact quotient once only when the exact quotient lies just below a half at decimal *d* and the 12-decimal step rounds it up to exactly that half. Example with *d* = 4: exact 10.123449999999999 → 12 decimals 10.123450000000 → 4 decimals 10.1235, whereas rounding once gives 10.1234. FE-01 accepts this because DDL-000 fixes the 12-decimal intermediate **[DES]**; the external reviewer is asked to confirm (Q115).

## 7. Output structure

| Table | Rows | Written in run state | Key |
| --- | --- | --- | --- |
| `nav.nav_result` | One per plan-option: `total_assets`, `total_liabilities`, `net_assets` (generated), `units_outstanding`, `nav_unrounded`, `nav_per_unit` | `DATA_COLLECTED` (then the run moves to `CALCULATED`) | (tenant, run, plan) |
| `nav.nav_component` | One per component code and plan-option, holding the plan-option's allocated share (§5.3) or its own amount (plan-specific lines); where scheme totals before allocation are stored is gap G3 | `DATA_COLLECTED` | (tenant, run, code, plan) |
| `nav.nav_validation` | One per check code (§5.6) | `CALCULATED` | (tenant, run, check) |
| `nav.nav_movement` | One per driver and plan-option (§5.7) | `CALCULATED` … `PENDING_APPROVAL` | (tenant, run, plan, driver) |
| `nav.shadow_nav` | Shadow results (§5.8) | — (G1) | (tenant, date, plan, shadow run) |
| `nav.nav_run` | `input_manifest`, `engine_version` set at `CALCULATED` and fixed from then on (`nav.tg_nav_run_gates`) | — | (tenant, run) |

Event `NAV_CALCULATED.v1` carries `nav_run_id`, scheme, date, plan-option NAVs as strings, `engine_version`, `figure_source = ENGINE` (EA-007 E7).

## 8. Error conditions

| Code | Condition | Run outcome |
| --- | --- | --- |
| FE01-E-001 | Same idempotency key, different inputs (ER-8) | Request refused |
| FE01-E-002 | A required setting (decimals, allocation method, tolerances) has no approved version for the date (ER-13) | Run stays `INITIATED`; task to Fund Accountant |
| FE01-E-003 | Scheme not `ACTIVE` on the date, no plan-options, or NAV mode unknown | Refused |
| FE01-E-004 | An input is not in its required state (valuation run not `COMPLETED`, accounting day not closed, units missing) | Not ready; WF-007 waits (not a failure) |
| FE01-E-005 | All allocation bases are zero or one is negative | Run `CANCELLED` with error; exception |
| FE01-E-006 | Plan-option net assets ≤ 0 or units ≤ 0 | Run `CANCELLED` with error; exception |
| FE01-E-007 | Allocated parts do not add to the total after R-3 (must never happen) | Run `CANCELLED`; critical alert |
| FE01-E-008 | Input hash mismatch: an input's content differs from the identity recorded (replay or re-read) | Run `CANCELLED`; critical alert |
| FE01-E-009 | A swing factor or swung NAV requested (D-47) | Refused |
| FE01-E-010 | Accrued interest found both in FE-03 results and in the trial balance for a scheme (§5.1 guard) | Run `CANCELLED`; exception |
| FE01-E-011 | Plan NAV decimals not storable in `nav.nav_result` (3 or 5, G2) | Refused |
| FE01-E-020 … -029 | One per validation gate failure, as mapped in §5.6, recorded as `FAIL` | Run `VALIDATION_FAILED` |

DDL-003 has no `FAILED` state for `nav.nav_run`; an engine failure after `INITIATED` ends as `CANCELLED` with the error code in the run's history cause and an alert **[DES]**. A dedicated failure state and event is part of FE-00 G3.

## 9. Exception handling

| Situation | What happens | Who acts |
| --- | --- | --- |
| Input late (prices, units, accounting day) | WF-007 waits and re-checks readiness; the deadline timer alerts the Head of Fund Accounting and COO (FR-D11-023) | Fund Accountant |
| Provisional units | NAV computed with the flag; `UNITS_RECONCILED` fails until final units arrive; re-run as `run_no + 1` | Fund Accountant |
| Gate failure | `VALIDATION_FAILED`; preparer investigates; a waiver needs a person other than the preparer and an approved request with a reason (FE-00 FC-2, FC-3) | Head of Fund Accounting |
| Fair value not decided by cut-off | The FE-03 run cannot complete with the proposed value (BRL-D11-005); NAV held; policy fallback only if allowed **[VAL]** (PRD-011 WF-035) | Valuation Committee |
| Engine error (§8) | Run `CANCELLED`, error code recorded, alert; never a partial NAV | Fund Accountant, technology on-call |
| Error found after publication | WF-017 correction run (§5.9); the published run is `SUPERSEDED` only by an approved correction | Fund Accountant, Compliance Officer |

FE-01 never substitutes a price, a unit count or an accrual (ER-12), never waives, never approves, never publishes.

## 10. Audit requirements

Per run: manifest (§4), engine version, every component with input hash and source, every check with outcome and detail, waivers with who and approval, movement drivers, state history with actors (FC-8), approver ≠ preparer (SOD-02, BRL-D11-003, database-enforced). Retention of NAV records follows DBE-001's retention class for NAV **[VAL — REG-001]**.

| Control | How it applies to FE-01 |
| --- | --- |
| FC-1 | Results insert-only; published runs immutable; correction runs only |
| FC-2 | Uses only validated prices / approved overrides / approved fair values (through FE-03); waivers only by an approved person |
| FC-3 | Waiver reason on the approval request (FE-00 G1) |
| FC-4 | Manifest + reconstruction run (§5.9, §12) |
| FC-5 | `engine_version ~ '^FE-01@'` on the run and on shadow NAVs |
| FC-6 | Error codes §8; `CANCELLED` with cause; alerts |
| FC-7 | One live run per scheme and date (`nav_run_one_live_ux`); idempotency key; WF-007 start policy |
| FC-8 | `nav.nav_run` state machine history; approver set by the database |

## 11. Reconciliation method

| What | Against | Engine / set | Tolerance setting |
| --- | --- | --- | --- |
| Scheme net assets | Trial balance (`TB_BALANCED`, §5.2) | FE-01 gate | None (exact at 4 decimals) |
| Units per plan-option | RTA capital stock | FE-07, D11 set (WF-015) | Exact **[DES]** |
| NAV, net assets, units, components (outsourced, parallel run) | Custodian NAV (`nav.custodian_nav`) | FE-07, D11 set | `nav.custodian_tolerance.*` — tenant configuration (D-46) |
| Published NAV per channel | Channel acknowledgement | NAV module publication (not FE-01) | — |
| Σ plan-option *TA_p* | Scheme *TA* | FE-01 internal (R-3, `FE01-E-007`) | Exact |
| Σ plan-option `INVESTMENTS` components | FE-03 run total (Σ `market_value` + Σ `accrued_interest` when the accrued-interest source is `VALUATION`) | FE-01 internal | Exact |

## 12. Historical replay

A reconstruction run (§5.9) reads the **same** input identities from the original manifest (price set ID and content hash, valuation run, accrual runs, trial balance identity, unit load run, configuration versions) and runs the engine version named in the manifest (engine releases are kept runnable for the retention period **[DES]**, NFR-MAINT to be set in INF-001, Step 26). It must reproduce `nav_unrounded`, `nav_per_unit`, every component and every driver exactly (AC-US-D11-002-1). If any input content no longer matches its stored hash, the run stops with `FE01-E-008`. If an input was corrected after the original NAV, the reconstruction still uses the original identity; the correction is shown by the correction run, never by changing history (FC-1).

## 13. Performance requirements

| ID | Requirement | Source |
| --- | --- | --- |
| NFR-PERF-016 | NAV for 500 plans computed in < 10 min after data complete (also the shadow NAV) | PRD-011 (proposed) |
| NFR-PERF-017 | Reconstruction of any past date < 2 min per scheme | PRD-011 (proposed) |
| NFR-PERF-029 | One scheme's NAV calculation (§5.1 – §5.7, excluding waiting for inputs) completes in < 30 s at p95 for a scheme with up to 2,000 positions and 8 plan-options **[ASSUMPTION — volume to be confirmed with the pilot AMC; new in this step]** | **[DES]** |

## 14. Independent validation

1. Expected-result packs in `tests/financial/FE-01/` prepared by people (who: Q117), covering every rounding point, the allocation rule, first NAV, correction and reconstruction, IDCW option after a distribution.
2. Property invariants (Hypothesis): Σ*TA_p* = *TA* and Σ*CL_p* = *CL* exactly; *N_p* × *U_p* differs from *NA_p* by at most *U_p* × 0.5 × 10⁻¹²; a day with no change leaves every NAV per unit unchanged (§5.3); drivers sum exactly to Δ; reconstruction equals original.
3. Parallel run of at least 3 months (`PARALLEL_RUN` mode, D-12, FR-D11-021): FE-01's NAV vs the incumbent's official NAV each day, through FE-07; every difference explained before go-live.
4. External review of this spec by the D-5 reviewer before Approval.

## 15. Unit and integration tests

| Test ID | Kind | Given / When / Then | Covers |
| --- | --- | --- | --- |
| TC-NAV-001 | Expected result | Given the §5.10 inputs, when FE-01 runs, then the NAVs are 23.1942 and 23.6022 and every intermediate equals the table | §5.1–§5.5, R-2, R-4, R-5 |
| TC-NAV-002 | Expected result | Same inputs with *d* = 2: 23.19 and 23.60 | R-5 |
| TC-NAV-003 | Unit | 100.0001 split equally in three gives 33.3333 / 33.3334 / 33.3334 | R-3 |
| TC-NAV-004 | Unit | Accrued interest present both in FE-03 and the trial balance map → refused, not double counted | §5.1 guard |
| TC-NAV-005 | Unit | First NAV of a plan uses the NFO base (A3); all bases zero → `FE01-E-005` | §5.3 |
| TC-NAV-006 | Database + integration | A FAIL is waived by the preparer → refused; by another active human with approval → `WAIVED` | §5.6, FC-2, FC-3 |
| TC-NAV-007 | Integration | Market-dislocation declaration in force → `NO_SWING` FAIL; swing request → `FE01-E-009` | §5.6, D-47 |
| TC-NAV-008 | Integration | Engine error mid-run → run `CANCELLED`, no results usable, alert raised | ER-10, FC-6 |
| TC-NAV-009 | Integration | Same idempotency key twice → one run; same key with other inputs → `FE01-E-001` | ER-8, FC-7 |
| TC-NAV-010 | Database | Update or delete of a `nav_result` of a published run → refused | FC-1 |
| TC-NAV-011 | Replay | Reconstruction of a stored run reproduces all stored decimals; a changed input hash → `FE01-E-008` | §12, FC-4 |
| TC-NAV-012 | Unit | Run stores `engine_version` `FE-01@x.y.z` and the configuration versions in the manifest | FC-5, ER-6 |
| TC-NAV-013 | Property | Invariants of §14 item 2 on random schemes | §5, R-2 … R-6 |
| TC-NAV-014 | Integration | Provisional units → `UNITS_RECONCILED` FAIL; final units → re-run passes | §9 |
| TC-NAV-015 | Integration | Outsourced mode: shadow NAV stored in `nav.shadow_nav`, never in publication; break above tolerance blocks acceptance | §5.8, BRL-D11-008, -010 |
| TC-NAV-016 | Unit | Movement drivers sum exactly to Δ; `MARKET_MOVE_DEBT` for a bond quoted per ₹100 uses *f* = 1/100; a non-INR position splits into price and `FX_MOVE`; `OTHER` beyond band → `MOVEMENT_OTHER` FAIL | §5.7 |
| TC-NAV-017 | Integration | AI service identity calls approve or publish → 403 and audited | ER-14, US-D11-008 |
| TC-NAV-018 | Performance | NFR-PERF-016, -017, -029 on synthetic production-size data | §13 |
| TC-NAV-019 | Integration | Correction run stores `CORRECTION_DIFFERENCE`; original becomes `SUPERSEDED` only after the correction is approved | §5.9 |
| TC-NAV-020 | Tenant isolation | A tenant-B identity cannot read tenant-A inputs or runs through the engine | ER-15 |
| TC-NAV-022 | Property | Two plan-options with different own expenses: (a) a day with no price move, no flows, no new accruals, no payments → both NAVs per unit unchanged; (b) one plan-option pays its accrued expense (or an IDCW option its payout) from common cash and nothing else changes → every NAV per unit unchanged (§5.3 examples: 10 and 10) | §5.3 |

`TC-NAV-021` is skipped: it is the example ID in GOV-001 §4 (FE-00 §5).

## 16. Gaps

| # | Gap | Where closed |
| --- | --- | --- |
| G1 | A shadow NAV computation has no run record: `nav.shadow_nav.shadow_run_id` names nothing (`nav.nav_run.run_kind` has no `SHADOW` value, and a shadow run must never be approvable) | DDL-007: add `run_kind = 'SHADOW'` that can never reach `PENDING_APPROVAL`, or a `nav.shadow_run` table |
| G2 | `product.plan.nav_decimals` allows 2 … 6 but `nav.nav_result.nav_per_unit` accepts only rounding to 2, 4 or 6 decimals — an existing mismatch in the DDL; [S3] allows "two or more" for equity-oriented schemes | DDL-007, after Q115 |
| G3 | `nav.nav_component` is keyed per plan-option; scheme-level totals before allocation have no row of their own. Proposal: store scheme totals under component codes with suffix `_SCHEME` against the plan-option of the largest base, or add a scheme-level component table | DDL-007 / next FE-01 revision |
| G4 | The trial-balance-to-component map and the treatment of unallotted subscription money (§5.1, §5.5) | FE-02 (Step 21) |
| G5 | `nav.nav_run` has no `FAILED` state; engine failures end `CANCELLED` (§8) | FE-00 G3; DDL-007 |
| G6 | Which clauses of the 2026 Regulations and the Master Circular of 20 Mar 2026 replace C1–C5 | REG-001 (Step 25), PRD-011 C1 |

## 17. Owner questions

| # | Question | Default meanwhile |
| --- | --- | --- |
| Q114 | How should a scheme's assets and common liabilities be split between its plans and options (§5.3), and what exactly is in the allocation base? Please confirm with the pilot AMC's fund accounting how they do it today | Method A1 **[ASSUMPTION]**: base = the plan-option's share of the common pool in the previous NAV run, minus its own liabilities paid from common assets since then, plus its capital changes already in today's units; only the common pool is allocated; own liabilities are subtracted per plan-option |
| Q115 | NAV decimals and rounding: keep the 2002 rule (4 decimals for debt and index schemes, 2 or more for equity and hybrid) as the per-plan setting `product.plan.nav_decimals`, round half up, and allow 3 or 5 decimals (the plan setting already allows them; the NAV result table does not — needs a database change)? | Per-plan setting, only 2, 4 or 6 accepted; round half up **[ASSUMPTION]** |

## Sources

Repository: as listed under "Builds on"; [FE-00](FE-00_financial_control_framework.md); [LOOP_STATE.md](../../LOOP_STATE.md) owner decisions D-5, D-12, D-16, D-44 … D-47.

External (searched and opened 13 Dec 2026 unless stated):

| # | Source | Used for |
| --- | --- | --- |
| S1 | [SEBI — SEBI (Mutual Funds) Regulations, 1996, consolidated text dated January 2026 (PDF)](https://www.sebi.gov.in/sebi_data/attachdocs/jan-2026/1768571780322.pdf) — primary; regulations 47, 48(1), 48(2) read through an automated summary of the page, not word by word | C1, C2, C4 |
| S2 | [SEBI — SEBI (Mutual Funds) Regulations, 2026 (page, 1 Apr 2026)](https://www.sebi.gov.in/legal/regulations/apr-2026/securities-and-exchange-board-of-india-mutual-funds-regulations-2026_100744.html) — primary; the regulation text (PDF) was **not opened** | C1, C2 **[VAL]** |
| S3 | [SEBI circular MFD/CIR/11/16159/2002 — Rounding off NAVs (22 Aug 2002)](https://www.sebi.gov.in/legal/circulars/aug-2002/rounding-off-navs_16470.html) — primary, old | C5, R-5 |
| S4 | SEBI circular of 29 Mar 2023 on NAV disclosure time — cited in PRD-011 [S4] | C6 |
| S5 | [Taxmann — Fair valuation in mutual funds: principles and methods](https://www.taxmann.com/post/blog/fair-valuation-in-mutual-funds) — secondary | C4 |
