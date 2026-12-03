## AMC OS Review Agent — advisory review

**PR:** branch `wp4-step16e-ddl-distribution-finance-analytics-ai` (base `wp4-step16d-ddl-operations-workflow-documents-investor`, round 2) · **Step / WP:** WP4 / GOV-006 Step 16, part e (DA-001 §4.20–§4.23) · **Reviewed at:** 31e74fa2a3e6ba523b874500104a38cdcce99208

**Verdict (advisory):** RECOMMEND CHANGES
The fix commit closes round-1 findings 1 and 3–8, and everything applies and passes. One Major is left: finding 2 is only partly closed. A commission run can still be approved with a line whose rate version was corrected after the line was written.

### Findings
| # | Severity | File:line | Finding | Suggested fix |
| --- | --- | --- | --- | --- |
| 1 | Major | DDL-005:1014–1035 (`tg_commission_line_rules`), :904–949 (`tg_commission_run_rules`); DA-001 §11 row "commission_run, commission_line" | **Round-1 finding 2 is only partly fixed.** The "current rate version in force for the month" check runs only when a line is inserted. Nothing checks again at `CALCULATED` or `APPROVED`. **Probe P9 (as `amc_app`, rolled back):** (1) a 2027-05 DRAFT run got a TRAIL line citing `TRAIL5` 0.50; (2) a correcting `TRAIL5` version 0.55 from 2027-01-01 was inserted, so the cited row now has `superseded_at` set; (3) the run was moved to `CALCULATED` and then approved by `…0007`. Every step was accepted. BRL-D14-005 says a corrected rate "forces a superseding run", and FR-D14-021 says a run uses approved rate versions. A run can still be approved and paid on a rate that has been officially corrected. The `FOR SHARE` read only protects the moment the line is inserted. | When a run moves to `CALCULATED` and to `APPROVED`, refuse it if any `TRAIL` line cites a `commission_rate` row whose `superseded_at` is set. Read those rows `FOR SHARE` so a correction cannot slip in at the same moment. Add a DBT-005 test. |
| 2 | Minor | DDL-005:2864–2890 (`ai.assert_agent_runs`); `make_delivered` status moves on `ai.assistant_version` | **A retired assistant version can still be used by a session that starts at the same moment.** Retiring a version does not take the tenant's exclusive `ai.gate` lock. Only agent changes (:2795) and kill-switch engagement (:2854) take it, and `assert_agent_runs` reads `assistant_version` without a lock. **Two-session probe:** session A retired `RECON_ASSISTANT/1` and held its transaction 3 s. Meanwhile the AI role (`…0009`) opened a session; it did not wait and was accepted. After both committed, the session pointed at a `RETIRED` version. The DDL comment says only "an engagement or an agent status change being committed is waited for". Sequential cases are refused (P5). | Take `pg_advisory_xact_lock(ai.gate|tenant)` in a BEFORE UPDATE trigger on `ai.assistant_version` (and on `ai.tool`) when the status leaves `APPROVED`. Alternatively, refuse that move while an `ACTIVE` agent runs the version. |
| 3 | Minor | DDL-005:2330–2386; FR-D16-024; commit message §10 | **A dataset stays certified after a later blocking failure.** FR-D16-024 (M) says a blocking DQ failure marks dependent outputs "uncertified". A `CERTIFIED` row stays certified when a later blocking `dq_result` fails. No trigger, view or DA-001 §11 note covers this, and the gate reads results without a lock. This is listed as a known limitation in the commit message only. Found by reading the code; not run. | Either let a failing blocking `dq_result` insert move that day's certification to `UNCERTIFIED`, or add a reconciliation view, and record the rule in DA-001 §11. |
| 4 | Minor | DDL-005:2495–2516 (`analytics.commission_payment_mismatch`); DBT-005:566 | **The payment-file approval view is only partly tested and does not check the action.** Only the `REQUEST_NOT_FOUND` branch is tested. `REQUEST_OF_OTHER_OBJECT`, `REQUEST_NOT_APPROVED` and `FEWER_THAN_TWO_APPROVERS` have no test. The view does not check `approval_request.action`, so an approved request for the same file but another action passes. (The view itself works: as `amc_app` it listed the probe file with a random request ID.) | Add one test per branch. Add an expected `action` (for example `RELEASE`) to the view and to the DA-001 §11 row. |
| 5 | Minor | GOV-001:209; DDL-005 header lines 14–18 | **Two descriptions are out of date after the fixes.** The register row still says "kill switch gating tool calls, proposals" and "one reconciliation view in `analytics`". The kill switch now gates sessions, messages, tool calls, retrievals and proposals, and there are two views (`commission_break_open`, `commission_payment_mismatch`). The DDL-005 header still mentions one view and tool calls only. | Update both descriptions. |
| 6 | Minor | LOOP_STATE.md row 34 | **LOOP_STATE points at review files that do not exist yet.** The run-history row says "round 2: see reviews/STEP-16e_round2.md" and "CI: see run report", but neither file exists on the branch. | Fill the row in after this review is recorded. |
| 7 | Nit | DBT-005:443–447 (T2g) | **A test row no longer meets the new rule.** T2g still inserts a `CLAWBACK` line with gross −10, which the new `commission_line_clawback_ck` would refuse. The test passes only because the trigger's `BAD_ADJUSTMENT` fires before the CHECK. | Use `gross_commission 0, clawback 10, net_payable -10` so the test checks only what it names. |
| 8 | Nit | commits 917a852, 31e74fa | **The commit trailer is still wrong.** Both commits end with `Co-Authored-By: Claude <noreply@anthropic.com>` (open from earlier rounds). | Use the trailer the loop prompt requires. |

**Status of the round-1 findings**
1. **Major, double payment: fixed.** The new `check_not_in_payment` runs both when a superseding run is inserted and when it is approved. There is now at most one live payment file per run (a partial unique index), and only a person can create one (`tg_set_person`). Updates by the bank worker are still allowed because `created_by` is kept on UPDATE. Probes P2 and P7 are now refused. **Two-session race:** a payment file was inserted and held 3 s while another session approved the superseding run. The approval waited on the `FOR UPDATE` of the old run, then failed with `RUN_IN_PAYMENT`. DA-001 now says honestly that the database stores the request reference and a view checks it.
2. **Major, stale rate versions: partly fixed.** P1 and P1b are refused (`RATE_NOT_IN_FORCE`); the remaining gap is finding 1 above.
3. **Major, partial AI gates: fixed.** P3 and P5 are refused. New probe P8 showed:
   - Refused: a session opened while `app.user_id` named a human (`NOT_THE_AGENT`); a session on behalf of DISABLED user `…0003` or service identity `…0009` (`NOT_A_PERSON`); a proposal naming an unknown or other session (`WRONG_SESSION`).
   - Under a TOOL switch: the `OK` call was refused, while a `DENIED` call and a message were recorded.
   - Under an ALL switch: messages, proposals and retrievals were refused.
   - A person could still reject an existing proposal under the switch, which is acceptable.
   - The one remaining gap is finding 2 above.
4. **Minor, evaluation gates: fixed.** `gate_codes` must be covered and passed; the column is frozen with the version by `make_vr`.
5. **Minor, `calc_run`: fixed.** There is one `COMPLETED` run per kind and month (a deferrable exclusion constraint). A re-run must supersede a `COMPLETED` run of the same kind and month, and `SUPERSEDED` is reached only when the re-run completes (tested by DBT-005 lines 816–829). The event mapping is recorded in DA-001 §11 and in LOOP_STATE's owner actions for the next EA-007 revision.
6. **Minor, citations: fixed.** FR-D16-024 and FR-D16-025 were checked against PRD-016 lines 89–90. The DPO / data-owner chain is now stated.
7. **Minor, LOOP_STATE: fixed.** Q102 is added, "Next action" now points to Step 17, the "Done" paragraph is written, and row 34 is added.
8. **Minor, claw-backs: fixed.** The CHECK now requires a `CLAWBACK` line to have gross 0 and `clawback > 0`, and every other line to have `clawback = 0`. The statement trigger sums `clawback` separately (DDL-005:1153).

### Checks run
| Check | Result |
| --- | --- |
| scripts/check_docs.py | "81 spec documents checked; 0 problem(s)." `pytest tests/governance`: 28 passed. |
| CI-equivalent run (PostgreSQL 16, socket /tmp, scratch DB `rev16e2`, from a `git archive` of 31e74fa; nothing checked out) | DDL-000…DDL-005 applied in name order with ON_ERROR_STOP: all exit 0. DBT-000…DBT-005 run with ON_ERROR_STOP: each exit 0 with "All tests passed.". PASS counts 23 / 43 / 91 / 157 / 139 / 198; 198 matches the GOV-001 register and the commit message. Forced-RLS query from ci.yml: 0 tables without forced RLS. Scratch DB dropped. |
| Round-1 probes re-run (p1, p2, p3, p5, p7) | All now refused: `RATE_NOT_IN_FORCE` ×2, `RUN_IN_PAYMENT`, `KILL_SWITCH_ENGAGED`, `VERSION_NOT_APPROVED`, `NOT_A_PERSON`. |
| New probes | P8 (AI gates, session and proposal identity, TOOL and ALL switch scopes), P9 (finding 1), two-session race for retiring a version during a session start (finding 2), two-session race for a payment file during a supersede approval (handled correctly). Run as `amc_app` / `amc_ai_agent`, rolled back except for setup rows in the scratch DB. |
| Arithmetic re-computed (python3, `decimal.Decimal`, ROUND_HALF_UP to 4 dp) | 30,000,000 × 0.80 % / 365 = 657.5342 (DBT-000 T7); 62,000,000 × 0.50 % / 365 = 849.3151; 31,000,000 × 0.40 % / 365 = 339.7260; claw-back line 0 + 0 − 0 − 1,200 = −1,200 (T2af). All match. No float money columns. |
| Sources | No new market, regulatory or vendor facts. Opened PRD-014 FR-D14-021, -023, -024 and BRL-D14-005; PRD-016 FR-D16-009, -011, -024, -025; PRD-017 FR-D17-020. No invented provider interfaces. |
| Scope vs GOV-006 step | Unchanged from round 1: every table of DA-001 §4.20–§4.23 is present (`allocation_run` became `calc_run`, recorded); ADR-0020 items are left out and declared. GOV-001 rows, GOV-006 Step 16 cell, DA-001 v0.9 §11 and LOOP_STATE are updated. The fix commit touches only the round-1 findings, plus one new view and the AI role's column grant on `identity.app_user` (tenant, user, status, service flag), which is documented in DA-001 §11. |

### Not checked
- **GitHub CI status:** the branch has no remote ref, so there is no CI run; the local run above copies ci.yml's steps.
- **Governance documents:** GOV-001…GOV-007, STD-001, QA-001 and the master prompt were not re-read in full this round; AGENTS.md, the round-1 review and the PRD sections listed under Sources were used.
- **ERD annexes D14–D17:** not compared with the new tables (open since round 1).
- **Finding 3:** found by reading the code; no probe was run.
- **Other races:** not run with two sessions — tool retirement during an `OK` call, and two `calc_run` re-runs completing at the same time (reasoned: the deferred exclusion constraint refuses the second at commit).
- **Owner decisions** were taken as cited in the PRDs; the owner chat was not opened.

_This review is advisory. Only the project owner can merge (GOV-003, GOV-007)._

---
Notes for the caller:
- New probe scripts are in /tmp/claude-0/-home-claude-amc-os/31419f08-81ba-59b6-b23b-2401bd8bd42b/scratchpad/probes2/ (p8.sql, p9.sql, raceA.sql / raceB.sql, setup10.sql / A10.sql / B10.sql).
- The archived tree of 31e74fa is in /tmp/claude-0/-home-claude-amc-os/31419f08-81ba-59b6-b23b-2401bd8bd42b/scratchpad/tree2.
- Nothing in /home/claude/amc-os was edited (`git status` clean). Scratch DB `rev16e2` was dropped. No memory was used.
