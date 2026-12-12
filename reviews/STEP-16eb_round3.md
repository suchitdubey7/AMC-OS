## AMC OS Review Agent — advisory review

**PR:** branch `wp4-step16eb-review-fixes` (base `origin/wp4-step16e-ddl-distribution-finance-analytics-ai`), round 3 (last). Covers the fixes for reviews/STEP-16e_round3.md, STEP-16eb_round1.md and STEP-16eb_round2.md · **Step / WP:** WP4 / GOV-006 Step 16, part e (DA-001 §4.20–§4.23), fix round 16eb · **Reviewed at:** ba0b412

**Verdict (advisory):** RECOMMEND MERGE AFTER FIXES
All three round-2 findings are fixed, and every race I ran behaved as the documents say. What is left is one Minor test gap and the trailer Nit carried over from earlier rounds.

### Findings
| # | Severity | File:line | Finding | Suggested fix |
| --- | --- | --- | --- | --- |
| 1 | Minor | DDL-005:962–965 (`tg_commission_run_rules`, the hand-built lock text); DBT-005:728–742 | **The run-side lock text is a hand copy of `platform.bt_lock_key`'s formula, and no automated test checks that the two still match.** Today they match byte for byte (see Checks run). But if someone later changes `bt_lock_key` (DDL-001:213), the key order given to `make_bitemporal` (DDL-005:795), or the column types, the run's lock and the rate writer's lock would quietly stop conflicting. Nothing would fail: the race that round 2 closed would simply come back. The comment at DDL-005:962 is the only guard. The T2af6 comment says the lock behaviour "needs two sessions", but a match check works in one session: I ran a `CALCULATED` move, then compared `pg_locks` (advisory, this backend) with `hashtextextended()` of the text `bt_lock_key` would build from the cited rate row. Result: `ShareLock | t`. | Add one DBT-005 check that does this. After a run moves to `CALCULATED` (or `APPROVED`), assert that `pg_locks` holds an advisory `ShareLock` whose key `(classid<<32 \| objid)` equals `hashtextextended('distribution.commission_rate' \|\| '\|' \|\| string_agg(to_jsonb(rate) ->> k, '\|'), 0)` over the `bt_supersede` trigger's key list. My probe script is p9.sql in the scratchpad folder listed below. Another option is a small `platform.bt_lock_key_shared(p_table, p_keys, p_row)` next to `bt_lock_key`, so both build the key in one place. |
| 2 | Nit | commit ba0b412 | The trailer is still `Co-Authored-By: Claude <noreply@anthropic.com>`. Carried over from earlier rounds; kept because the loop prompt requires it. | As the loop prompt requires. |

**Status of round-2 (STEP-16eb) findings**
1. **Minor, runs blocking each other: fixed.** The run side now calls `pg_try_advisory_xact_lock_shared` and raises `KEY_BUSY` (40001) itself. Two or three runs on one key no longer block each other (probe P1). A rate writer is still refused while any of them is open. Lock capacity is labelled [ASSUMPTION] in the DDL comment (DDL-005:946–948) and in DA-001:981. DA-001 also says a run transition may get `KEY_BUSY` and should retry.
2. **Minor, no test for the READ COMMITTED rule: fixed.** DBT-005 T2af6 refuses a calculation under REPEATABLE READ with 0A000 `ISOLATION_NOT_SUPPORTED`. It passed in my run (DBT-005 output line 105). The two-session behaviour is noted as checked by hand (DBT-005:728–731).
3. **Minor, next free question number: fixed.** LOOP_STATE:11 now offers Q104. Q103 is used once (LOOP_STATE:285, DA-001:981). Q104 is not used anywhere in docs/.
4. **Nit, trailer:** still open (finding 2).

### Checks run
| Check | Result |
| --- | --- |
| scripts/check_docs.py | "81 spec documents checked; 0 problem(s)." `pytest -q tests/governance`: 28 passed. Both run on a `git archive` of ba0b412. |
| DB run (PostgreSQL 16, new data directory /tmp/pgrev16eb3/data, port 5546, socket /tmp) | DDL-000…005 applied in name order with ON_ERROR_STOP: all exit 0. DBT-000…005: all exit 0, "All tests passed.", PASS counts 23 / 43 / 91 / 157 / 139 / 206. These match the commit message and GOV-001:210. Server stopped afterwards. |
| Lock key, byte-for-byte | **Matches.** (a) Trigger arguments in the catalogue: `bt_supersede` gets `tenant_id, structure_code, plan_id, distributor_category`, and `bt_close` gets `distribution.commission_rate` followed by the same four. The table name built with `format('%I.%I')` is the same string. This is the same text and order the run side uses. (b) For every committed TRAIL line, the run-side string equals `'distribution.commission_rate' \|\| '\|' \|\| string_agg(coalesce(to_jsonb(rate)->>k,''),'\|')`: 3 of 3 equal. (c) `uuid::text` equals jsonb `->>` for uuid, and text with quotes, a backslash, `\|` and non-ASCII characters comes back unchanged through jsonb: both true. (d) In one session, the lock taken by a calculation is an advisory `ShareLock` on exactly `bt_lock_key`'s hash (`t`). NULL parts cannot skip the lock in practice: a TRAIL line needs `structure_code`, and a NULL `distributor_category` already fails `RATE_MISMATCH` at insert (DDL-005:1080–1086). |
| Race probes (two to four sessions; fixtures RC1–RC7 committed in the scratch DB) | **P1, two runs on one key:** A calculated the Sep run and held its transaction; B calculated the Oct run while A was open (`MOVED`); C calculated the Nov run while A and B were open (`MOVED`). A correction while A and B were open: `KEY_BUSY`. With only B open: `KEY_BUSY`. After all had ended: `WROTE`. Approving the Sep run afterwards: `RATE_CORRECTED`. **Rate write first, run second:** with a future version open (P2) the run gets `KEY_BUSY`, and the retry gives `MOVED`. With a correction open (P3) the run gets `KEY_BUSY`, and the retry gives `RATE_CORRECTED`. **Run first, rate write second (P8):** a correction while the run is open gets `KEY_BUSY`; after the run ends, `WROTE`. **END:** END open, then run (P4): run `KEY_BUSY`, retry `RATE_CORRECTED`. Run open, then END (P5): END `KEY_BUSY`; after the run ends, `CLOSED`. **RETRACT:** RETRACT open, then run (P6): run `KEY_BUSY`, retry `RATE_CORRECTED`. Run open, then RETRACT (P7): RETRACT `KEY_BUSY`; after the run ends, `CLOSED`. (My first P5 and P8 runs used the same run at the same time, so their results were mixed up. I re-ran each alone; the results above are from the clean runs.) |
| Arithmetic re-computed | No new or derived numbers in this round. The DDL change is lock logic only. No float money. |
| Sources | No new market, regulatory or vendor facts, and no provider interfaces. The [ASSUMPTION] (lock capacity), [DES] and [ASSUMPTION — owner Q103] labels are present. |
| Scope vs GOV-006 step | Matches the claimed fix round. Changed: the DDL-005 trigger (shared lock), DBT-005 T2af6, DA-001 §11 row 16e, GOV-001 (DBT-005 206 checks), LOOP_STATE (Q104, notes, chain row 35), and reviews/STEP-16eb_round2.md added unchanged from my round-2 output. No table, RLS or key changes. ROUND_VERDICTS and CI_RESULT placeholders not counted, as instructed. |
| Instruction injection | None found in the diff, the comments or the commit message. |

### Not checked
- **GitHub CI status:** the branch has no remote CI run. The local run above follows ci.yml's steps.
- **Realistic lock volume:** not re-measured. The [ASSUMPTION] defers it to the performance step, and the round-2 synthetic figures still stand.
- **Governance documents:** GOV-001…GOV-008, STD-001, QA-001 and the master prompt were not re-read in full this round. I used AGENTS.md, DDL-001 `bt_lock_key`, `tg_bt_supersede` and `tg_bt_close`, the DDL-005 helpers, and the earlier review files.
- **DDL-001:1512** (transition-cause pattern on `main`): unchanged; the author records it as a known limitation.

_This review is advisory. Only the project owner can merge (GOV-003, GOV-007)._

---
Notes for the caller:
- My round-3 probe scripts and outputs are in /tmp/claude-0/-home-claude-amc-os/d2369fc3-2198-55fc-97c4-e2c1954d9cf6/scratchpad/r3/: rsetup.sql, setup.sql, p1A/B/C/W, p2–p8 W/T, p9.sql (the one-session `pg_locks` key check), and the DBT outputs.
- The archived head tree is /tmp/claude-0/-home-claude-amc-os/d2369fc3-2198-55fc-97c4-e2c1954d9cf6/scratchpad/tree3.
- The server at /tmp/pgrev16eb3 (port 5546) is stopped, and its data directory is left in place. /tmp/pg16eb and /tmp/pgrev16eb2 were not touched.
- Nothing in /home/claude/amc-os was changed (`git status` is clean). No memory was used.
