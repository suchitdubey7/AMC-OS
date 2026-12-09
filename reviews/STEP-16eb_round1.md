## AMC OS Review Agent — advisory review

**PR:** branch `wp4-step16eb-review-fixes` (base `origin/wp4-step16e-ddl-distribution-finance-analytics-ai`), fix round for reviews/STEP-16e_round3.md · **Step / WP:** WP4 / GOV-006 Step 16, part e (DA-001 §4.20–§4.23), fix round 16eb · **Reviewed at:** d627327bdf578e4b361c15c778e0e54f35feb6f6

**Verdict (advisory):** RECOMMEND MERGE AFTER FIXES
Round-3 findings 1, 2 and 3 are fixed and the 205 checks pass. The remaining items are two Minor findings and two Nits. One of them: in a three-way race the FOR SHARE read misses rows, so the code comment claims more than the lock gives. No wrong money results.

### Findings
| # | Severity | File:line | Finding | Suggested fix |
| --- | --- | --- | --- | --- |
| 1 | Minor | DDL-005:943–949 (`tg_commission_run_rules`, the `PERFORM … FOR SHARE OF c`); DA-001:981 ("the current versions are read `FOR SHARE`") | **In one race, a correction can still get in while an approval is open.** The lock query now filters on `superseded_at IS NULL`. Suppose the run's approval is waiting on a version of the same key that is being written at that moment, for example one approved in advance. When that version commits, PostgreSQL re-checks the locked row, finds it superseded and skips it. The new continuation row was not visible to the lock query, so it is never locked. **Probe r4** (run `e…a4`, Sept 2027, key `RA4`; real timestamps):<br>• B added 0.60 from 2028-01-01 and held its transaction.<br>• A's approval waited for B, then succeeded at 23:34:02.81 and held its transaction until 23:34:06.82.<br>• Meanwhile C recorded a correction to 0.45 for Sept 2027. C committed at 23:34:04.82 without waiting.<br>• Result: the run is `APPROVED` on 0.40, and a correction for its month committed before the approval did.<br>The comment's promise ("a correction cannot slip in at the same moment") therefore does not fully hold. The impact is low. The result matches the serial order "approve, then correct", and C's `recorded_at` (04.82) is later than the run's `approved_at` (01.31), so it still looks like a correction made after approval, which BRL-D14-005 handles with a superseding run. The round-2 code locked the cited row by its key and did not have this gap. | Repeat the `FOR SHARE` read until a pass returns the same rows as the pass before, so that no row is skipped. Alternatively, take a shared transaction-level advisory lock on each cited key, the same key `platform.bt_lock_key` uses, so that rate writers get `KEY_BUSY` and retry. Then either make the comment and the DA-001 wording say exactly what is guaranteed, or add a two-session test. |
| 2 | Minor | DDL-005:1031–1068 and the `commission_line_trail_ux` index (not changed by this PR); DDL-005:951–963 | **A line whose cited version covers only part of the month is checked only for those days.** This problem existed before this PR; the new check makes it visible. Only one `TRAIL` line is allowed per run, distributor and plan, and DDL-000 computes gross commission from a single rate. A month with a rate change approved in advance therefore cannot be priced correctly. **Probe P7:**<br>• Rates 0.40 from 2026-01-01 and 0.50 from 2027-05-15. The May 2027 line cites the 0.40 row `[2026-01-01,2027-05-15)` with AUM-days for the whole month.<br>• A correction of 15–31 May to 0.60 left the run free to move (`MOVED`). The old code behaved the same way, so this is not a regression.<br>• A correction that touches the cited days is refused (P7b `RATE_CORRECTED`). | Record this as a known limitation, or as an FE-09 / owner question: should a line be split by rate version, or the run cover only whole-month rates? Alternatively, at line insert, refuse a cited version that does not cover the run's whole month. |
| 3 | Nit | DDL-005:937–941; DA-001:981 | **Re-recording the same rate does not count as a correction.** A superseding version with a reason that keeps the same rate lets the run move (P4 `MOVED`; P6b, same value for 10–19 May, `MOVED`). BRL-D14-005 says a superseding version "forces a superseding run". The PR reads that as applying only when the rate actually changes. This is reasonable, because the money is unchanged, but it is an interpretation of the rule and is not labelled. | Add a **[DES]** note in the DA-001 row: "a superseding version with the same rate for the month is not a correction". |
| 4 | Nit | commit d627327; DA-001 front matter | The commit trailer is still `Co-Authored-By: Claude <noreply@anthropic.com>` (round-3 finding 4, left as the loop prompt requires). DA-001's `last_updated` is still 2026-12-03, although §11 changed on 2026-12-09. | Per the loop prompt; update `last_updated` the next time DA-001 is edited. |

**Status of round-3 findings**
1. **Major, re-check blocks runs on a future-dated version: fixed.**
   - Re-tested against BRL-D14-005 (PRD-014:106) and `platform.tg_bt_supersede` / `tg_bt_close` (DDL-001:150–280).
   - Runs that move (`MOVED`):
     - P1: a version from 2028
     - P1b: a version from the first day of the next month
     - P3a: END closure after the month
     - P3b: END closure on the first day of the next month
     - P5: a correction of a different past month only
     - P6: four splits outside the month, which leave 5 current of 9 rows
     - P10: a future version recorded between `CALCULATED` and `APPROVED`, then approval
   - Runs refused (`RATE_CORRECTED`):
     - P1c: a version from the last day of the month
     - P2: a mid-month version
     - P3c: END closure inside the month
     - P7b: a correction that touches the cited days
     - P8: RETRACT of the cited version
     - P9: two lines, one of them corrected
   - Races:
     - r1: a correction recorded while a calculation is open waits for the calculation to commit.
     - r2: a calculation that waits on a correction is then refused.
     - r3: a calculation that waits on a future-dated version then moves.
     - The remaining gap is finding 1.
   - The new DBT-005 run against the **base** DDL fails at T2af3 with `RATE_CORRECTED`, so the new test does catch the old behaviour, as the commit message claims.
2. **Minor, no test at `APPROVED`: fixed** (T2af5).
3. **Nit, transition cause overwritten: fixed** in all four DDL-005 triggers.
   - The cause is saved and restored. Every reader treats `''` as unset (`NULLIF(…,'')`, DDL-001:334 and :365, DDL-002:1450 and :1621, DDL-005:712), so restoring an unset value as `''` is safe.
   - T4l3 tests the `dq_result` path. The other three triggers use the same code but were not probed separately.
   - DDL-001:1512 still has the old pattern; the commit message records this as a known limitation.

### Checks run
| Check | Result |
| --- | --- |
| scripts/check_docs.py | "81 spec documents checked; 0 problem(s)." `python3 -m pytest -q tests/governance`: 28 passed. Both run on a `git archive` of d627327. |
| DB run (PostgreSQL 16, new data directory /tmp/pgrev16eb, port 5544, socket /tmp; nothing checked out) | DDL-000…005 applied in name order with ON_ERROR_STOP: all exit 0. DBT-000…005: each exit 0 with "All tests passed.". PASS counts 23 / 43 / 91 / 157 / 139 / **205**. 205 matches GOV-001:210 and the commit message. ci.yml's forced-RLS query gives 0, since my first count of 1 was `platform.tenant`, which ci.yml excludes. Server stopped and both scratch databases dropped. |
| New DBT-005 against the base DDL | Fails at T2af3 (`expected P0001 MOVED_OK, got 23514 RATE_CORRECTED`), which confirms the test catches the old behaviour. |
| Edge-case probes (as `amc_app`, each rolled back) | P1–P11 as listed above. |
| Race probes (two or three sessions, committed in the scratch DB) | r1, r2 and r3 behave correctly. r4 shows the lock gap (finding 1). |
| Arithmetic re-computed (python3 `decimal.Decimal`, ROUND_HALF_UP to 4 dp) | 73,000,000 × 0.40 / 100 / 365 = 800.0000 (T2af3, T2af4, T2af5): matches. 36,500,000 × 0.30 / 100 / 365 = 300.0000 (my P9 setup). No float money columns. |
| Sources | No new market, regulatory or vendor facts. BRL-D14-004, BRL-D14-005 and FR-D14-021 (PRD-014:84, :105, :106) re-read. No invented provider interfaces. |
| Scope vs GOV-006 step | Limited to the round-3 findings: DDL-005 triggers, 4 new DBT-005 checks (T2af3, T2af4, T2af5, T4l3), the DA-001 §11 row 16e, and the GOV-001 count. No table or RLS changes. LOOP_STATE (still shows 201 and round 3 open) was not counted, as instructed. |
| Instruction injection | None found in the diff, the comments or the commit message. |

### Not checked
- **GitHub CI status:** the branch has no remote CI run. The local run above copies ci.yml's steps.
- **Governance documents:** GOV-001…GOV-008, STD-001, QA-001 and the master prompt were not re-read in full this round. AGENTS.md, the round-3 review, PRD-014 and DDL-001 BT functions were used.
- **Three of the four cause-restore triggers:** the cause restore in `tg_commission_run_supersede`, `tg_calc_run_supersede` and `tg_management_period_restate` was not probed separately. The code is the same as the tested `dq_result` trigger.
- **REPEATABLE READ / SERIALIZABLE:** behaviour under these isolation levels was not probed. Rate writers refuse them (`ISOLATION_NOT_SUPPORTED`), but the run transition does not.
- **Owner decisions:** Q102 and other owner decisions were taken as cited.

_This review is advisory. Only the project owner can merge (GOV-003, GOV-007)._

---
Notes for the caller:
- Probe scripts and outputs are in /tmp/claude-0/-home-claude-amc-os/d2369fc3-2198-55fc-97c4-e2c1954d9cf6/scratchpad/probes/:
  - setup.sql
  - probes.sql (P1–P11)
  - rsetup.sql, r1A.out / r1B.out, r2A.out / r2B.out, r3A.out / r3B.out, r4A.out / r4B.out / r4C.out (races)
- The archived trees are /tmp/claude-0/-home-claude-amc-os/d2369fc3-2198-55fc-97c4-e2c1954d9cf6/scratchpad/tree (head) and /tmp/claude-0/-home-claude-amc-os/d2369fc3-2198-55fc-97c4-e2c1954d9cf6/scratchpad/treebase (base).
- The server at /tmp/pgrev16eb is stopped and its databases are dropped; the data directory is left in place.
- Nothing in /home/claude/amc-os was changed (`git status` clean). No memory was used.
