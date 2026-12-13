---
id: FE-03
title: Portfolio valuation engine — value of every position of a scheme on a date from an approved, validated price
status: Draft
version: 0.1
owner: Financial Systems Architect (with the Head of Fund Accounting as business owner)
approver: Project owner (interim ARB); external T1 reviewer before Approval (owner decision D-5)
work_package: WP5
step: 20
last_updated: 2026-12-13
---

# FE-03 — Portfolio valuation engine

FE-03 values every position a scheme holds on a business date: it takes the frozen holdings snapshot, picks each security's price from the validated price set (which already records the source, fallback level and basis of every price), and multiplies quantity by price with the security's quotation convention, converting foreign prices to rupees. It also computes the **proposed** value of a fair-value case by the method named in the approved valuation policy (WF-035), but it never decides a fair value — the Valuation Committee does (D-45). Its results feed FE-01 (NAV), Accounting (mark-to-market) and Risk. It follows [FE-00](FE-00_financial_control_framework.md) and the template [FE-00-A1](FE-00-A1_engine_specification_template.md).

**Plain summary for the owner.** For each holding: value = quantity × price (for bonds, price is per ₹100 of face value, so it is divided by 100; for foreign holdings, the rupee rate is applied). The price must come from the approved list of sources, in the approved order, and must have passed the checks — or be an approved override or an approved fair value. Each value is rounded once, to four decimals. Nothing else is invented: which method applies to which kind of security is the AMC's valuation policy, approved by its committee and board; where SEBI rules fix a method we cite them, and where we could not confirm the current rule we mark it for checking. Open questions: the bond price convention and whether agency prices include accrued interest (Q116).

**Builds on Draft documents** (D-3): [PRD-011](../03_product_requirements/PRD-011_valuation_and_nav.md) (FR-D11-001 … -004, -014 … -019, BRL-D11-005 … -009, WF-035); [PRD-004](../03_product_requirements/PRD-004_portfolio_management.md) (holdings snapshot); [PRD-010](../03_product_requirements/PRD-010_fund_accounting.md) (accrued interest); [PRD-016](../03_product_requirements/PRD-016_enterprise_data_platform.md) (security master, FX, index data); [EA-007](../04_enterprise_architecture/EA-007_event_architecture_and_process_workflows.md); [DA-001](../05_data_architecture/DA-001_canonical_enterprise_data_model.md) §4.14; DDL-000 and [DDL-003](../../database/ddl/DDL-003_step16c_compliance_risk_accounting_valuation_nav.sql) (`valuation` schema). None is Approved.

## 0. Summary card

| Field | Value |
| --- | --- |
| Engine ID and tier | FE-03, T1 |
| Owning module and schema | Valuation module (D11), schema `valuation` — writes only `valuation` |
| Requirements implemented | FR-D11-003, -004, -015 (precedence already applied in the price set), -017 (proposed value), BRL-D11-005 |
| Workflows | WF-007 (before FE-01), WF-035 (proposed fair value), WF-017 (re-valuation for a correction) |
| Trigger | `PRICES_VALIDATED.v1` for the date and a frozen holdings snapshot of the scheme; re-run by a Fund Accountant; reconstruction |
| Run record | `valuation.valuation_run` (`REQUESTED → RUNNING → COMPLETED / FAILED`, `COMPLETED → SUPERSEDED`) |
| Output tables | `valuation.valuation_result` (per position); proposed value on `valuation.fair_value_case` |
| Events raised | `VALUATION_APPROVED.v1` in EA-007 — see gap G1 (no person approves a valuation run; the event is raised at `COMPLETED`) |

## 1. Business purpose

The value of the holdings is most of a scheme's net assets, so FE-03's numbers drive the NAV, the AUM, mark-to-market accounting, risk and compliance limits. Every value must be traceable to one price from an approved source (BR-D11-002) or to an approved fair value (BR-D11-003).

## 2. Regulatory or operational context

| # | Statement | Label |
| --- | --- | --- |
| V1 | The AMC values investments under the investment valuation norms of the Eighth Schedule and its valuation policy (SEBI (Mutual Funds) Regulations, 1996, regulation 47, consolidated January 2026 [S1]) | **[REG]** [S1]; 2026 Regulations clause **[VAL]** [S2] |
| V2 | Principles of fair valuation: valuation reflects realisable value, in good faith and in a true and fair manner; methodologies for each type of asset are in policies approved by the AMC board; applied consistently; reviewed at least once a financial year by an independent auditor; a deviation from the disclosed policy is allowed only with appropriate reporting to the boards of the trustees and the AMC and appropriate disclosures to investors; rationale documented (Eighth Schedule of [S1]; summary in [S5]) | **[REG]** [S1] — the Eighth Schedule text was read by the independent reviewer (review STEP-20 round 1, finding 8), not by the writer; whether the 2026 Regulations keep it unchanged **[VAL]** |
| V3 | Money-market and debt securities are valued at the average of prices from valuation agencies appointed by AMFI; amortisation-based valuation ended from 1 Apr 2020; a deviation from the agency price is recorded with its rationale, reported to the AMC board and trustees and disclosed on the website (SEBI circular of 24 Sep 2019, PRD-011 [S3]) | **[REG]** (secondary source); current form **[VAL]** (PRD-011 C1) |
| V4 | Physical gold and silver are valued at polled domestic exchange spot prices from 1 Apr 2026 (SEBI circular of 26 Feb 2026, PRD-011 [S6]) | **[REG]**; method detail **[VAL]** |
| V5 | Listed equity at the closing price on the exchange where it is principally traded (Eighth Schedule of [S1], as read by the independent reviewer); units of other mutual funds at their latest NAV and exchange-traded derivatives at the exchange settlement price | Equity **[REG]** [S1]; MF units and derivatives **[IND]** — common in published AMC valuation policies, not confirmed — **[VAL]** |
| V6 | Foreign securities converted to INR at a rate from a source and time set by the policy | **[IND]**; source and time **[VAL]** (policy) |
| V7 | Each AMC sets its own stale-day limits and tolerances (D-46); FE-03 reads them only through the price set, which applied them | **[DES]** owner decision |

## 3. Input data

| # | Input | Owner module and interface | Identity in the manifest | Required? | If missing |
| --- | --- | --- | --- | --- | --- |
| J1 | Holdings snapshot of the scheme at end of the date: security, quantity (derivative positions are refused in this version, §5.4, G3) | Portfolio (D04) snapshot API (`portfolio.snapshot`, frozen) | `snapshot_id` and its hash | Yes | Not ready |
| J2 | Validated price set of the date: per security, price, source, fallback level, basis (validated price / approved override / approved fair value) | Valuation module itself (`valuation.price_set`, state `VALIDATED`; members checked by `valuation.tg_price_set_member_basis`) | `price_set_id`, `content_hash` | Yes | Not ready (WF-035 for securities without a price) |
| J3 | Security master: instrument type, currency, face value, quotation convention (gap G2), status | Enterprise data (D16) API (`master.security` version in force) | Security version identities | Yes | `FE03-E-004` |
| J4 | FX rates for non-INR securities, from the source and time in the policy | Enterprise data (D16) API | FX rate identities | For non-INR | `FE03-E-005` |
| J5 | Accrued interest per debt position for the date (where the policy says the agency price is clean, Q116) | Accounting (D10) accrual run (FE-02) API | Accrual run ID | For debt, per Q116 | Not ready |
| J6 | Valuation policy version in force per asset class | Valuation module (`valuation.valuation_policy`, `APPROVED`, valid on the date) | Policy ID and version | Yes | `FE03-E-002` |

## 4. Data dependencies

Order: holdings snapshot frozen (D04) and prices validated (`PRICES_VALIDATED.v1`, `valuation.price_set` → `VALIDATED`) → FE-03 run → FE-01. The database already refuses a run whose price set is not a `VALIDATED` set of its date and scope (`valuation.tg_valuation_run_price_set`) and a result whose price, source, level or basis differs from the set (`valuation.tg_valuation_result_price`).

**Input manifest** (`valuation.valuation_run.input_manifest`, ER-6): tenant, scheme, date, run number, supersedes; J1–J6 identities; configuration versions; FE-03 engine version; SHA-256 of the canonical form.

## 5. Calculation methodology

### 5.1 Positions in scope

Every position in the snapshot with quantity ≠ 0. A security in the snapshot with no member in the price set stops the run (`FE03-E-003`): the price set must be complete before FE-03 runs; the missing price goes to WF-035 (FR-D11-017), and FE-03 never values a position without a price.

### 5.2 Price

The price is the price set member of the security (J2), taken as is — FE-03 does not re-apply the source hierarchy, staleness or tolerance checks; that was done when the set was validated (FR-D11-002, -015). The member's `basis`, `price_source`, `fallback_level` and override or case ID are copied to the result (BRL-D11-005).

### 5.3 Quotation factor

| Quotation convention of the security (J3) | Quantity held as | Factor *f* |
| --- | --- | --- |
| `PER_UNIT` (equity, preference shares, ETF, REIT, InvIT, MF units) | Number of units / shares | 1 |
| `PER_100_FACE` (bonds, NCDs, CP, CD, T-bills, G-secs, SDLs) | Face value amount (₹) | 1/100 |
| `PER_GRAM` / `PER_KG` (gold, silver) | Grams / kilograms | 1 |

**[DES; ASSUMPTION — Q116]**: the convention is a security-master attribute (gap G2) and not inferred from the instrument type in code.

### 5.4 Market value

*MV* = quantity × price × *f* × *fx*, computed at full precision and rounded once to 4 decimals (R-V1), where *fx* = 1 for INR securities and the policy's FX rate (INR per unit of the security's currency) otherwise.

**Derivatives (`FUTURE`, `OPTION`) are not valued in this version.** For them quantity × price is the notional exposure, not a value the scheme owns: adding it to FE-01's investments would be wrong (review STEP-20 round 1, finding 2). Their value in net assets (unrealised mark-to-market of futures, net of daily variation margin already settled in cash; option premium) depends on FE-02's posting rules and the AMC's valuation policy, so FE-03 refuses a run that holds a derivative position (`FE03-E-009`) until a spec revision defines it (gap G3) **[DES]**.

### 5.5 Accrued interest

`accrued_interest` per debt position = the D10 accrual for the position and date (J5) when the scheme's setting `nav.accrued_interest_source` (FE-01 §4, approved through WF-021) is `VALUATION` and the policy states the agency price is clean; 0 when the setting is `TRIAL_BALANCE` (the interest accrual is taken from the trial balance by FE-01) or when the price already includes it (FE-01 §5.1 double-counting guard). The setting's version is recorded in the manifest. FE-03 never computes accrued interest itself (PRD-011 FR-D11-005).

### 5.6 Worked example (illustration, not a validation pack — FE-00 §4, Q117)

Same synthetic scheme as FE-01 §5.10. Accrued interest is booked in the trial balance in this scheme, so `accrued_interest` = 0 here.

| Security | Convention | Quantity | Price | *f* | *fx* | *MV* exact | *MV* stored (R-V1) |
| --- | --- | --- | --- | --- | --- | --- | --- |
| BOND-A | `PER_100_FACE` | 1,000,000 (face ₹) | 101.2345 | 1/100 | 1 | 1,012,345 | 1,012,345.0000 |
| TBILL-B | `PER_100_FACE` | 500,000 (face ₹) | 98.7654 | 1/100 | 1 | 493,827 | 493,827.0000 |
| MFUNIT-C | `PER_UNIT` | 100.000 | 1,520.4321 | 1 | 1 | 152,043.21 | 152,043.2100 |
| **Total** | | | | | | | **1,658,215.2100** (FE-01 *INV*) |

Rounding illustrations: 333 shares at 1,234.56785 → 411,111.09405 → **411,111.0941** (half up, TC-VAL-002); 10 shares at USD 123.45 with *fx* 83.123456 → 102,615.906432 → **102,615.9064** (no rounding before the FX step, TC-VAL-003).

### 5.7 Proposed fair value (WF-035)

When a fair-value case is opened (FR-D11-017), FE-03 computes `proposed_value` by the method named for the asset class in the valuation policy version in force (`valuation.fair_value_case.policy_id`, `policy_version_no`; the database checks the version is `APPROVED` and valid). FE-03 offers only methods whose formula is written in the approved policy document **and** added to this section by a spec revision; release 1 proposes the following method types:

**[ASSUMPTION — Q116 (d)]** These three types are a proposal; the pilot AMC's valuation policy decides which it uses.

| Method type | Proposed value |
| --- | --- |
| `LAST_VALIDATED_PRICE` | The security's most recent validated price before the date (source and date shown) |
| `ALTERNATE_SOURCE` | A price from a named source outside the hierarchy, with evidence attached |
| `COMMITTEE_INPUT` | A value entered by the proposer with the evidence; FE-03 only records it and computes the NAV impact |

Discounting, haircuts, yield-spread models and other valuation models are **not** implemented until the AMC's approved policy formula is supplied and written here **[VAL — policy]** (ER-12, GOV-003 §2 rule 2). For every method FE-03 also computes the NAV impact per plan-option = (proposed value − hierarchy price, or − last value) × quantity × *f* × *fx*, allocated by FE-01's weights of the previous NAV (FE-01 §5.3), so the committee sees the impact (FR-D11-017). The decided value is the committee's (D-45); FE-03 never writes `decided_value`.

## 6. Precision and rounding

| Point | What is rounded | Decimals | Mode | Stored in | Reason / source |
| --- | --- | --- | --- | --- | --- |
| R-V0 | Prices are used as stored | 8 | — | `valuation.price_set_member.price` `numeric(24,8)` | Price set |
| R-V1 | Market value per position, after quantity × price × *f* × *fx* at full precision | 4 | `ROUND_HALF_UP` | `valuation.valuation_result.market_value` `numeric(24,4)` | ER-4 (stored column) **[DES]**; per-position rounding vs scheme-total rounding is part of Q116 |
| R-V2 | Accrued interest copied from D10 (already 4 decimals) | 4 | — | `valuation.valuation_result.accrued_interest` | FE-02 |
| R-V3 | Proposed fair value per unit | 8 | `ROUND_HALF_UP` | `valuation.fair_value_case.proposed_value` `numeric(24,8)` | Column scale **[DES]** |
| R-V4 | NAV impact per plan-option of a proposed fair value | 4 | `ROUND_HALF_UP`, largest remainder across plan-options | Case evidence (document) | FE-01 R-2, R-3 |

## 7. Output structure

| Table | Rows | Written in run state | Key |
| --- | --- | --- | --- |
| `valuation.valuation_result` | One per position: quantity, price, market value, accrued interest, source, fallback level, basis | `RUNNING` (database-enforced) | (tenant, date, run, security) |
| `valuation.valuation_run` | Manifest and engine version (`^FE-03@`), `started_at`, `finished_at` | — | (tenant, run) |
| `valuation.fair_value_case.proposed_value`, `engine_version` | Proposed value (§5.7) | Case `OPEN` | (tenant, case) |

Event on `COMPLETED`: `VALUATION_APPROVED.v1` per EA-007 today (G1), with `valuation_run_id`, scheme, date, total value as string, `engine_version`, `figure_source = ENGINE`.

## 8. Error conditions

| Code | Condition | Run outcome |
| --- | --- | --- |
| FE03-E-001 | Same idempotency key, different inputs | Refused |
| FE03-E-002 | No `APPROVED` valuation policy version for an asset class held, on the date | `FAILED` |
| FE03-E-003 | A position's security has no member in the price set | `FAILED`; WF-035 must run |
| FE03-E-004 | Security master missing the quotation convention, currency or face value needed | `FAILED` |
| FE03-E-005 | No FX rate from the policy's source for the date | `FAILED` |
| FE03-E-006 | Snapshot not frozen, or snapshot date ≠ run date | Refused |
| FE03-E-007 | Fair-value method type not in §5.7 or not in the policy version | Case proposal refused |
| FE03-E-008 | Input content does not match its recorded hash (replay) | `FAILED`; critical alert |
| FE03-E-009 | The snapshot holds a `FUTURE` or `OPTION` position (§5.4; not valued in this version) | `FAILED`; exception |

## 9. Exception handling

A failed run is visible (`FAILED`, error code, alert to the Fund Accountant); WF-007 waits; the fix is in the owning module (price set completed through WF-035, security master corrected through WF-041, FX rate loaded), then a new run (`run_no + 1`). FE-03 never takes a price outside the set, never applies a fallback on its own and never decides a fair value.

## 10. Audit requirements

Per run: manifest, engine version, every result with source, fallback level and basis and the override or case ID behind it; state history with actors. Per case: method type, policy version, proposed value, NAV impact, evidence, engine version.

| Control | How it applies to FE-03 |
| --- | --- |
| FC-1 | Results insert-only; a re-run supersedes, never edits |
| FC-2 | Only validated prices, approved overrides, approved fair values (database basis check) |
| FC-3 | Override justification and fair-value committee reference on their records (DDL-003) |
| FC-4 | Manifest; price set content hash; reconstruction |
| FC-5 | `engine_version ~ '^FE-03@'` on runs and cases |
| FC-6 | `FAILED` with error code; alert |
| FC-7 | `UNIQUE (tenant, scheme, date, run_no)`; idempotency key |
| FC-8 | Run state machine history (`pg_temp.make_engine_run`) |

## 11. Reconciliation method

| What | Against | Engine / set | Tolerance setting |
| --- | --- | --- | --- |
| Quantity per security | Custodian holding statement (D07 `settlement` holding statements) | FE-07, holdings set (WF-015) | Exact **[DES]** |
| Market value per security (where the custodian reports values) | Custodian valuation | FE-07 | `valuation.custodian_value_tolerance` — tenant configuration (D-46) |
| Total investments (Σ `market_value` + Σ `accrued_interest`) | Sum over plan-options of FE-01's `INVESTMENTS` components (FE-01 stores no scheme-level row, FE-01 G3) | FE-01 | Exact |
| Debt prices used | Agency prices received (deviation only through an approved case, BRL-D11-006) | Database (`valuation.deviation_report`) | Exact |

## 12. Historical replay

A reconstruction reads the original snapshot ID, price set ID (content hash checked), security master versions, FX rate identities, accrual run IDs and policy versions from the manifest and runs the engine version recorded; results must equal the stored ones to every decimal. A changed hash stops the run (`FE03-E-008`). Later corrections never change a past run (FC-1).

## 13. Performance requirements

| ID | Requirement | Source |
| --- | --- | --- |
| NFR-PERF-030 | Valuation of one scheme with up to 2,000 positions completes in < 10 s at p95 once inputs are ready, so that 500 plans' NAV fits NFR-PERF-016 **[ASSUMPTION — volume to confirm with the pilot AMC; new in this step]** | **[DES]** |

## 14. Independent validation

1. Human-prepared expected-result packs in `tests/financial/FE-03/` (who: Q117) for each instrument type and convention, FX conversion and rounding.
2. Property invariants: |*MV* − quantity × price × *f* × *fx*| ≤ 0.00005; every result's price equals its price set member; total (Σ `market_value` + Σ `accrued_interest` when the accrued-interest source is `VALUATION`) equals the sum over plan-options of FE-01's `INVESTMENTS` components (§11).
3. Comparison with the custodian's valuation statement during the parallel run (D-12).
4. External review of this spec (D-5).

## 15. Unit and integration tests

| Test ID | Kind | Given / When / Then | Covers |
| --- | --- | --- | --- |
| TC-VAL-001 | Expected result | §5.6 positions → values and total 1,658,215.2100 | §5.3, §5.4 |
| TC-VAL-002 | Unit | 333 × 1,234.56785 → 411,111.0941 | R-V1 |
| TC-VAL-003 | Unit | 10 × USD 123.45 × 83.123456 → 102,615.9064, no earlier rounding | §5.4, R-V1 |
| TC-VAL-004 | Database | A price set member with basis `OVERRIDE` whose override is not `APPROVED` → refused | FC-2, BRL-D11-005 |
| TC-VAL-005 | Database | A `FAIR_VALUE` member without an `APPROVED` case valid on the date → refused | FC-2, D-45 |
| TC-VAL-006 | Integration | Security without a price set member → `FE03-E-003`, run `FAILED`, no results used | §5.1, ER-10 |
| TC-VAL-007 | Integration | Missing FX rate → `FE03-E-005`, alert | FC-6 |
| TC-VAL-008 | Integration | Same idempotency key twice → one run | FC-7 |
| TC-VAL-009 | Database | Update of a `valuation_result` row → refused | FC-1 |
| TC-VAL-010 | Replay | Reconstruction equals the original; changed price set hash → `FE03-E-008` | §12 |
| TC-VAL-011 | Unit | Run stores `FE-03@x.y.z` and policy versions | FC-5 |
| TC-VAL-012 | Integration | Snapshot with a futures or options position → `FE03-E-009`, run `FAILED`, nothing passed to FE-01 | §5.4, G3 |
| TC-VAL-013 | Unit | Each §5.7 method type gives the expected proposed value and NAV impact; an unlisted method → `FE03-E-007` | §5.7 |
| TC-VAL-014 | Property | Invariants of §14 item 2 on random portfolios | R-V1 |
| TC-VAL-015 | Performance | NFR-PERF-030 on synthetic data | §13 |
| TC-VAL-016 | Tenant isolation | Tenant-B identity cannot use tenant-A price sets or snapshots | ER-15 |

## 16. Gaps

| # | Gap | Where closed |
| --- | --- | --- |
| G1 | EA-007 names `VALUATION_APPROVED.v1` on aggregate `valuation.valuation`, but the table is `valuation.valuation_run` and no person approves a valuation run (NAV approval covers it). Proposal: rename to `VALUATION_COMPLETED.v1` on `valuation.valuation_run`, raised at `COMPLETED` | Next EA-007 / `contracts/events/` revision (owner-only) |
| G2 | `master.security` has `face_value` but no quotation convention (`PER_UNIT`, `PER_100_FACE`, `PER_GRAM`, …) | DDL-007 (master data, D16) after Q116 |
| G3 | Valuation methods for derivatives (futures mark-to-market and variation margin, option premium), TREPS, repo, deposits, unlisted, suspended and thinly traded securities are policy content not yet supplied; derivatives are refused until then (§5.4) | Pilot AMC's valuation policy; FE-02 (Step 21); REG-001 (Step 25) |
| G4 | The fair-value methods that model a value (discounts, spreads) are not specified (§5.7) | Spec revision once the policy formula is supplied |

## 17. Owner questions

| # | Question | Default meanwhile |
| --- | --- | --- |
| Q116 | Valuation conventions: (a) bonds and money-market prices held per ₹100 of face value with quantity as face value amount; (b) do the AMFI-appointed agencies' prices include accrued interest (clean or dirty), so FE-03 knows whether to add D10's accrued interest; (c) round each position's value to 4 decimals (as the database stores it) rather than only the scheme total; (d) the fair-value proposal methods in release 1 — last validated price, a price from another named source, or a value entered with evidence — are these the ones the pilot AMC's policy uses? | (a) yes, (b) clean — accrued interest added from D10, (c) per position, (d) these three **[ASSUMPTION]** |

## Sources

Repository: as listed under "Builds on"; [FE-00](FE-00_financial_control_framework.md); [FE-01](FE-01_nav_engine.md); [LOOP_STATE.md](../../LOOP_STATE.md) owner decisions D-5, D-12, D-45, D-46.

External (searched and opened 13 Dec 2026 unless stated):

| # | Source | Used for |
| --- | --- | --- |
| S1 | [SEBI — SEBI (Mutual Funds) Regulations, 1996, consolidated January 2026 (PDF)](https://www.sebi.gov.in/sebi_data/attachdocs/jan-2026/1768571780322.pdf) — primary; regulation 47 read by the writer through an automated summary; the Eighth Schedule read by the independent reviewer (review STEP-20 round 1) | V1, V2, V5 |
| S2 | [SEBI — SEBI (Mutual Funds) Regulations, 2026 (page)](https://www.sebi.gov.in/legal/regulations/apr-2026/securities-and-exchange-board-of-india-mutual-funds-regulations-2026_100744.html) — primary; regulation text not opened | V1 **[VAL]** |
| S3 | SEBI circular of 24 Sep 2019 on valuation of money-market and debt securities — as cited in PRD-011 [S3] (secondary) | V3 |
| S4 | SEBI circular of 26 Feb 2026 on valuation of physical gold and silver — as cited in PRD-011 [S6] (primary) | V4 |
| S5 | [Taxmann — Fair valuation in mutual funds: principles and methods](https://www.taxmann.com/post/blog/fair-valuation-in-mutual-funds) — secondary | V2 |
