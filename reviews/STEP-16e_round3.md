## AMC OS Review Agent — advisory review

**PR:** branch `wp4-step16e-ddl-distribution-finance-analytics-ai` (base `wp4-step16d-ddl-operations-workflow-documents-investor`, round 3) · **Step / WP:** WP4 / GOV-006 Step 16, part e (DA-001 §4.20–§4.23) · **Reviewed at:** dfa462dd7909a04aed8460b03879063b5a574144

**Verdict (advisory):** RECOMMEND CHANGES
All seven round-2 findings are fixed, and everything applies and passes. But the new rate re-check (the fix for round-2 finding 1) treats any new rate version as a correction. A rate change approved in advance for a future month therefore blocks every open commission run that cites the open-ended rate.

### Findings
| # | Severity | File:line | Finding | Suggested fix |
| --- | --- | --- | --- | --- |
| 1 | Major | DDL-005:936–954 (`tg_commission_run_rules`, `RATE_CORRECTED`); DA-001:981 | **The re-check refuses runs whose rate did not change for the month.** The check refuses `CALCULATED` / `APPROVED` whenever a cited rate row has `superseded_at` set. The bi-temporal triggers (`platform.tg_bt_supersede`) also set `superseded_at` when a later-dated version is added or an END closure is recorded: the open-ended row is split into a continuation row, and the original row is marked superseded. **Probe Q1 (as `amc_app`, rolled back):** a 2027-05 DRAFT run had a TRAIL line citing `TRAIL5` 0.50 `[2026-01-01,)`. A new version 0.60 `[2028-01-01,)` was then recorded, which left 0.50 `[2026-01-01,2028-01-01)` current. Moving the run to `CALCULATED` failed with `RATE_CORRECTED`, although the May 2027 rate is still 0.50. BRL-D14-005 (PRD-014:106) says rate versions are approved *before their effective date*, and only a change "for a past period" forces a superseding run. So the normal advance approval of next quarter's rates would block every DRAFT or CALCULATED run that cites an open-ended rate. Lines are insert-only, so each such run must be cancelled and rebuilt. No wrong money results (the check fails safe), but the database enforces a rule the spec does not contain (GOV-003 §2), and the DA-001 wording ("a correction after the line was written") does not match what is built. | Refuse only when the current rows (`superseded_at IS NULL`) covering the run's month do not carry the line's `trail_pct_pa` over the whole month. Alternatively, ignore supersessions whose replacement rows keep the same rate over that month. Keep the `FOR SHARE` read. Add a DBT-005 test: a future-dated version leaves the run movable, and a true correction is still refused. |
| 2 | Minor | DBT-005:618–629 (T2af2) | **Only the `CALCULATED` branch of the new check is tested.** A correction between `CALCULATED` and `APPROVED` has no test. I ran it by hand (see "Checks run"), and it works. | Add a test that corrects the rate after `CALCULATED` and expects `RATE_CORRECTED` at `APPROVED`. |
| 3 | Nit | DDL-005:2419 (`tg_dq_result_uncertify`) | The trigger runs `set_config('app.transition_cause','STATE_CHANGE', true)`, which stays set for the rest of the caller's transaction. **Probe DQ1:** after the insert, `current_setting('app.transition_cause')` was `STATE_CHANGE`, so any cause the caller set earlier is overwritten. This only fails safe, and DDL-005:976, :1774 and :2101 already use the same pattern. | Save the previous value and restore it after the UPDATE. |
| 4 | Nit | commits 917a852, 31e74fa, dfa462d | **The commit trailer is still wrong.** All three commits end with `Co-Authored-By: Claude <noreply@anthropic.com>` (open since round 1; the commit message says the loop prompt requires it). | As the loop prompt requires. |

**Status of the round-2 findings**
1. **Major, rate corrected after the line was written: fixed for real corrections.** Probe P9 is now refused at `CALCULATED` (`RATE_CORRECTED`). A two-session race was also run: session A recorded a correcting `RX` version and held its transaction 3 s; meanwhile session B approved the CALCULATED run. B waited on the `FOR SHARE` read, then failed with `RATE_CORRECTED`, and the run stayed `CALCULATED`. The fix catches too much, though: see finding 1.
2. **Minor, retire versus session start: fixed.** The race was re-run with `raceA` / `raceB`. The session waited for the retirement to commit and was then refused (`VERSION_NOT_APPROVED`, version `RETIRED`). The lock is taken on `ai.tool` too, and the tool-call gate reads the tool's status after the shared lock.
3. **Minor, certification stays after a later failure: fixed.**
   - DQ1: an `ERROR` result inserted by service identity `…0009` as `amc_app` moved the day from `CERTIFIED` to `UNCERTIFIED`, with the reason recorded.
   - Two-session race: session A certified 2026-12-04 and held its transaction 3 s; session B inserted a blocking `FAIL`. B waited about 2.3 s, and the day ended `UNCERTIFIED`.
   - DA-001 §11 is updated, and DBT-005 T4l2 tests it.
4. **Minor, payment-approval view: fixed.** The view now has a `WRONG_ACTION` branch for `distribution.payment_file.release`. T2at covers all four issues and checks that a correct two-signatory release is not listed. DA-001:982 is updated.
5. **Minor, out-of-date descriptions: fixed.** The GOV-001 DDL-005 / DBT-005 rows and the DDL-005 header (two views; sessions, messages, tool calls, retrievals and proposals gated) are updated.
6. **Minor, LOOP_STATE: fixed.** Row 34 and the "Done" paragraph record rounds 1 and 2 and the count of 201. The `ROUND3_VERDICT` / `CI_RESULT` placeholders were not counted, as instructed.
7. **Nit, T2g: fixed.** The row is now gross 0, claw-back 10, net −10.
8. **Nit, trailer: open** (finding 4).

### Checks run
| Check | Result |
| --- | --- |
| scripts/check_docs.py | "81 spec documents checked; 0 problem(s)." `python3 -m pytest -q tests/governance`: 28 passed. Both run on a `git archive` of dfa462d. |
| CI-equivalent run (PostgreSQL 16.15, socket /tmp, scratch DB `rev16e3`, from the `git archive`; nothing checked out) | DDL-000…DDL-005 applied in name order with ON_ERROR_STOP: all exit 0. DBT-000…DBT-005 with ON_ERROR_STOP: each exit 0 with "All tests passed.". PASS counts 23 / 43 / 91 / 157 / 139 / 201. 201 matches GOV-001, LOOP_STATE and the commit message. Forced-RLS query from ci.yml: 0 tables without forced RLS. Scratch DB dropped. |
| Earlier probes re-run | Round 1 (p1, p2, p3, p5, p7): all refused (`RATE_NOT_IN_FORCE` ×2, `RUN_IN_PAYMENT`, `KILL_SWITCH_ENGAGED`, `VERSION_NOT_APPROVED`, `NOT_A_PERSON`). Round 2 (p8, p9, raceA/raceB): p8 behaves as recorded in round 2; p9 is now refused; the race is now refused after waiting. |
| New probes | Q1 (finding 1). Rate correction during approval (race, refused correctly). DQ1 (service identity uncertifies; cause left set). DQ certification versus failure (race, ends uncertified). Run as `amc_app` / `amc_ai_agent`, rolled back except the setup rows in the scratch DB. |
| Arithmetic re-computed (python3, `decimal.Decimal`, ROUND_HALF_UP to 4 dp) | 73,000,000 × 0.40 % / 365 = 800.0000 (T2af2); 62,000,000 × 0.50 % / 365 = 849.3151; 30,000,000 × 0.80 % / 365 = 657.5342 (DBT-000 T7); 0 + 0 − 10 = −10 (T2g); 0 − 1,200 = −1,200 (T2af). All match. No float money columns. |
| Sources | No new market, regulatory or vendor facts. Re-opened BRL-D14-005 (PRD-014:106), FR-D16-024 and BRL-D16-008 (PRD-016:89, :108), FR-D17-017 and BRL-D17-005 (PRD-017:82, :131). No invented provider interfaces. |
| Scope vs GOV-006 step | Unchanged from rounds 1–2. Every table of DA-001 §4.20–§4.23 is present (`allocation_run` became `calc_run`, recorded), and the ADR-0020 items are declared as left out. The round-3 commit touches only the round-2 findings: DDL-005 triggers and one view, DBT-005 (+3 checks), DA-001 §11, GOV-001 and LOOP_STATE. |
| Instruction injection | None found in the diff, the comments or the commit messages. |

### Not checked
- **GitHub CI status:** the branch has no remote ref yet, so there is no CI run. The local run above copies ci.yml's steps.
- **Governance documents:** GOV-001…GOV-007, STD-001, QA-001 and the master prompt were not re-read in full this round. AGENTS.md, the round-1 and round-2 reviews and the PRD lines listed under Sources were used.
- **ERD annexes D14–D17:** not compared table by table. The ERDs use entity names that a plain search for table names does not match.
- **Retired prompt or model versions:** whether retiring a prompt or model version should stop an agent whose assistant version is still `APPROVED` was not assessed. `assert_agent_runs` checks only the assistant version, and the spec was not read closely enough to call this a gap.
- **Other races:** a possible deadlock (safe, one transaction aborted) between retiring an assistant version and activating an agent was reasoned through, not run.
- **Owner decisions** were taken as cited in the PRDs; the owner chat was not opened.

_This review is advisory. Only the project owner can merge (GOV-003, GOV-007)._

---
Notes for the caller:
- New probe scripts and their outputs are in /tmp/claude-0/-home-claude-amc-os/31419f08-81ba-59b6-b23b-2401bd8bd42b/scratchpad/probes3/:
  - q1.sql (finding 1)
  - rsetup.sql, rA.sql, rB.sql (correction versus approval race)
  - dqsetup.sql, dq1.sql, dqA.sql, dqB.sql (certification versus DQ failure)
  - setup.sql (activates RECON_AGENT for the retire race)
- The archived tree of dfa462d is in /tmp/claude-0/-home-claude-amc-os/31419f08-81ba-59b6-b23b-2401bd8bd42b/scratchpad/tree3.
- Nothing in /home/claude/amc-os was edited (`git status` clean). Scratch DB `rev16e3` was dropped. No memory was used.
