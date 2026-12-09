## AMC OS Review Agent — advisory review

**PR:** branch `wp4-step16eb-review-fixes` (base `origin/wp4-step16e-ddl-distribution-finance-analytics-ai`), round 2. This round covers the fixes for reviews/STEP-16e_round3.md and reviews/STEP-16eb_round1.md · **Step / WP:** WP4 / GOV-006 Step 16, part e (DA-001 §4.20–§4.23), fix round 16eb · **Reviewed at:** a3b590f1691e0e81112bd34c2f2c9b18461d6bda

**Verdict (advisory):** RECOMMEND MERGE AFTER FIXES
The lock fix works: in every race I ran, a run approval and a rate change on the same key can no longer get past each other. What is left is three Minor findings and one carried Nit. None of them gives a wrong money result.

### Findings
| # | Severity | File:line | Finding | Suggested fix |
| --- | --- | --- | --- | --- |
| 1 | Minor | DDL-005:949–959 (`tg_commission_run_rules`, the `platform.bt_lock_key` call); DA-001:981 | **Two runs that use the same rate key now block each other, and no document says so.** A rate key is structure, plan and distributor category. Many runs share these keys (for example, different months or a superseding run). The code takes the *exclusive* rate-writer lock (`pg_try_advisory_xact_lock`), so a second run that tries to move while the first is still open is refused. **Probe r5:**<br>• A calculated the Sept run on key `RB5` and held its transaction.<br>• B calculated the Oct run on the same key 1 s later and got `REFUSED 40001 KEY_BUSY`.<br>DA-001 and the code comment only describe the conflict between a run and a rate write. **A related limit:** one run takes one lock per distinct key it cites. With default settings (`max_locks_per_transaction` 64, `max_connections` 100):<br>• 8,000 `bt_lock_key` calls in one transaction succeeded.<br>• 20,000 failed with `out of shared memory`.<br>• Not verified against realistic AMC key counts. | On the run side, take the lock in *shared* mode (`pg_try_advisory_xact_lock_shared` on the same hash, for example through a small reader variant of `bt_lock_key` in DDL-005). Shared and exclusive advisory locks on the same key still conflict, so rate writers stay excluded and runs stop blocking each other. Also write in DA-001 §11 that a run transition may get `KEY_BUSY` and should retry, and note the limit on keys per run (or record it as an NFR/ops note). |
| 2 | Minor | DDL-005:950–953; DBT-005 (no new check) | **The new READ COMMITTED rule has no automated test.** It can be tested in one session: I ran it (probe r8) and got `ISOLATION_NOT_SUPPORTED` (0A000) under both REPEATABLE READ and SERIALIZABLE, and `MOVED` under READ COMMITTED. The KEY_BUSY behaviour needs two sessions and was only checked by hand, by the author and by me. DBT-005 stays at 205 checks. | Add one DBT-005 check that a calculation under `REPEATABLE READ` is refused with `ISOLATION_NOT_SUPPORTED`. Write in the PR or DBT-005 header that the two-session lock behaviour was checked by hand (scripts in the scratchpad). |
| 3 | Minor | LOOP_STATE.md:11 ("Next free numbers: … owner question Q103") | **The "next free number" list still offers Q103, which this PR already uses** (LOOP_STATE:285, DA-001:981). The next run could reuse the ID, which breaks GOV-001 (IDs are never reused). | Change it to "owner question Q104". |
| 4 | Nit | commits f64a42f, a3b590f | The trailer is still `Co-Authored-By: Claude <noreply@anthropic.com>` (carried over from earlier rounds; kept as the loop prompt requires). | As the loop prompt requires. |

**Status of round-1 (STEP-16eb) findings**
1. **Minor, lock gap: fixed.** I checked it myself on a new server (PostgreSQL 16, port 5545):
   - **r4 again (three sessions, key `RB4`, run already `CALCULATED`):**
     - B added a future version (0.60 from 2028) and held its transaction.
     - A's approval was refused at once with `KEY_BUSY`; it no longer waits.
     - After B committed, A retried: `MOVED`, then A held its transaction.
     - C's correction for Sept 2027 during that time was refused with `KEY_BUSY`.
     - Final state: the run is `APPROVED` and no correction for September exists. The r4 gap is closed.
   - **r6a:** an END closure inside the month held open, then a calculation: `KEY_BUSY`.
   - **r6b:** a calculation held open, then an END: `KEY_BUSY`. The calculation then committed (`MOVED`).
   - **r7:** an approval held open, then a RETRACT of the cited version: `KEY_BUSY`. The same RETRACT after the approval ended: `CLOSED`.
   - **r8:** REPEATABLE READ and SERIALIZABLE are refused. An update to a `CALCULATED` run that does not change its status, under REPEATABLE READ, is not affected.
   - **Lock key match:** the run side and the writer side (`tg_bt_supersede` builds the name with `format('%I.%I')`; `tg_bt_close` gets `TG_ARGV[0]`) build the same table name and key order. r4, r6 and r7 show the locks really conflict.
   - The `FOR SHARE` read is kept. It is harmless.
2. **Minor, partial-month pricing:** recorded as owner question Q103, labelled [ASSUMPTION — owner Q103] in DA-001:981 and in the LOOP_STATE Q103 row. Accepted as a recorded gap.
3. **Nit, same-rate re-record:** labelled **[DES]** in the DDL comment and in DA-001:981. Fixed.
4. **Nit, DA-001 `last_updated`:** now 2026-12-09. Fixed. The trailer is still open (finding 4 above).

### Checks run
| Check | Result |
| --- | --- |
| scripts/check_docs.py | "81 spec documents checked; 0 problem(s)." `pytest -q tests/governance`: 28 passed. Both run on a `git archive` of a3b590f. |
| DB run (PostgreSQL 16, new data directory /tmp/pgrev16eb2/data, port 5545, socket /tmp) | DDL-000…005 applied in name order with ON_ERROR_STOP: all exit 0. DBT-000…005: all exit 0, "All tests passed.", PASS counts 23 / 43 / 91 / 157 / 139 / 205, matching the commit message. Server stopped afterwards. |
| Race probes (two or three sessions, committed in the scratch DB) | r4 (approval against a future version and a correction): fixed. r5 (two runs, same key): second run gets `KEY_BUSY` (finding 1). r6a/r6b (END against a calculation, both orders): `KEY_BUSY` either way. r7 (RETRACT against an approval): `KEY_BUSY`, then succeeds after the approval ends. r8 (isolation levels): refused as designed. |
| Lock capacity probe | 8,000 key locks in one transaction: OK. 20,000: `out of shared memory` (default settings, no other load). |
| Arithmetic re-computed | No new or derived numbers in this round. The DDL change is lock and isolation logic only. No float money columns. |
| Sources | No new market, regulatory or vendor facts. No provider interfaces. [DES] and [ASSUMPTION — Q103] labels are present. |
| Scope vs GOV-006 step | Matches the claimed fix round: a DDL-005 trigger change; the DA-001 §11 row 16e plus `last_updated`; LOOP_STATE (chain row 35, Q103, waiting-for-owner rows); reviews/STEP-16eb_round1.md added. It matches my round-1 output. No table, RLS or test changes. The "7 unmerged branches → stop" note matches GOV-008:51 and the chain table (rows 29–35 not merged). ROUND_VERDICTS and CI_RESULT placeholders not counted, as instructed. |
| Instruction injection | None found in the diff, the comments or the commit messages. |

### Not checked
- **GitHub CI status:** the branch has no remote CI run. The local run above copies ci.yml's steps.
- **Owner restart:** the LOOP_STATE statement that the owner restarted the loop in chat ("full autonomy") cannot be checked from the repo.
- **Realistic lock volume:** a run with realistic numbers of plans, categories and structures was not built. The capacity limit in finding 1 was measured with synthetic `bt_lock_key` calls.
- **Governance documents:** GOV-001…GOV-008, STD-001, QA-001 and the master prompt were not re-read in full this round. I used AGENTS.md, the DDL-001 BT functions (lines 75–290), GOV-008 §3 and the round-1/round-3 reviews.
- **Earlier code paths:** the transition-cause pattern at DDL-001:1512 is unchanged (a known limitation recorded by the author).

_This review is advisory. Only the project owner can merge (GOV-003, GOV-007)._

---
Notes for the caller:
- My round-2 race scripts and outputs (r4a*, r5*, r6a*, r6b*, r7*, r8, plus setup.sql and rsetup.sql) are in /tmp/claude-0/-home-claude-amc-os/d2369fc3-2198-55fc-97c4-e2c1954d9cf6/scratchpad/r2/
- The archived head tree is /tmp/claude-0/-home-claude-amc-os/d2369fc3-2198-55fc-97c4-e2c1954d9cf6/scratchpad/tree2
- The server at /tmp/pgrev16eb2 is stopped. Its data directory is left in place. /tmp/pg16eb was not touched.
- Nothing in /home/claude/amc-os was changed (`git status` is clean). No memory was used.
