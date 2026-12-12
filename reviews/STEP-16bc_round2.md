## AMC OS Review Agent — advisory review

**PR:** branch `wp4-step16bc-owner-answers-q93-q94` (base `wp4-step16bb-review-fixes`, round 2) · **Step / WP:** WP4 / GOV-006 Step 16b, owner answers D-79 (Q93) and D-80 (Q94) · **Reviewed at:** 505754721ecfee78eaf1e68e1381eb6214d5836b

**Verdict (advisory):** RECOMMEND MERGE AFTER FIXES
Both round-1 Majors are fixed and all checks pass. What is left is a few Minor and Nit items: one stale status line, a check that lets a change through when the session names no user, and gaps that existed before this change and that the new wording could hide.

### Findings
| # | Severity | File:line | Finding | Suggested fix |
| --- | --- | --- | --- | --- |
| 1 | Minor | database/ddl/DDL-002_…sql:1576-1582; DA-001:914 | **The "a service identity never amends" check lets the change through when the session names no user.** The check only fires when `platform.current_user_id()` is a service identity. Tested as `amc_app` with `app.tenant_id` set and `app.user_id` unset. (S1) Order `…0002` was amended from `COMPLIANCE_BLOCKED` (quantity ×10, v5) and sent back to `PENDING_COMPLIANCE`: accepted. The new `order_version` row has `recorded_by` NULL, so nobody is recorded as having made the amendment. (S1b) An amend in place in `PENDING_COMPLIANCE` with no user: accepted. The AI-drafted submit check does refuse when no user is set (S7, good). INSERT already refuses with NO_ACTOR (`tg_set_actor`), but UPDATE does not. This existed before the change, but DA-001 now states the rule without this limit. | Refuse any UPDATE of `trading.order` that moves state or makes a new version when `platform.current_user_id()` is NULL (same NO_ACTOR rule as INSERT), and add a negative test. If that is not done, list it under "not yet checked" in DA-001 §11. |
| 2 | Minor | LOOP_STATE.md:11 | The "Done after the fix round" line still says "only the owner submits (`DRAFT → PENDING_COMPLIANCE`)". That contradicts the reworded D-80 row, DA-001 §11, DDL-002 and test T8aa: a person-created order may be submitted by any fund manager of the scheme. This is what is left of round-1 finding 1. | Reword to "an AI-drafted order is submitted only by its owner; a person-created order by any fund manager of the scheme". |
| 3 | Minor | DA-001:914; LOOP_STATE.md D-80 row | **Wider gap that the new wording could hide (existed before this change).** Tested as service identity `…0009`: `PENDING_APPROVAL → APPROVED` on order `…0003` was accepted (S2), and `COMPLIANCE_BLOCKED → OVERRIDE_REQUESTED` was accepted (S3). DA-001 §11 lists the override moves as not checked until 16c, but not the approval move. DA-001 line 197 says the owning module checks a `workflow.approval_request` before the state change, and that is not built for orders. A reader of "a service identity never submits, amends or re-routes" may assume service identities are fully restricted, but under ADR-0008 and AGENTS.md §2.1 an AI may never approve. | Add to DA-001 §11 "not yet checked": `PENDING_APPROVAL → APPROVED` is not tied to an approved `workflow.approval_request` (and is not refused for service identities) until the workflow part (16d). Or refuse service identities on that move now. |
| 4 | Nit | database/ddl/DDL-002_…sql:1555-1559 | Round-1 finding 5 is only partly fixed. The backfill from `created_by` works (`created_by` is NOT NULL in DDL-000). But on a database that already holds orders, an order an AI drafted would get a service identity as its owner, because the owner check runs only on INSERT. There is still no rollback note. | Add a note on how to back-fill AI-authored rows (or refuse them in the migration) and how to roll back (drop the column and the trigger). |
| 5 | Nit | Commits 1115392 and 5057547 (trailer) | The trailer is still `Co-Authored-By: Claude <noreply@anthropic.com>`, as recorded in earlier rounds (loop prompt). | As previously recorded. |

Round-1 findings, one by one:
- **1 (Major): fixed.** D-80 now repeats the owner's answer, option (b), and labels the rest as "Built as". Submit rights follow FR-D05-015 / AC-US-D05-010-1 for AI-drafted orders (checked against PRD-005:76 and :179) and BA-005 for person-created orders. The left-over wording is finding 2.
- **2 (Major): fixed.** The check now covers every entry into `PENDING_COMPLIANCE` and any new version outside `DRAFT`. T8y and T8z prove it. The remaining edge case when no user is set is finding 1.
- **3: fixed.** DA-001 §11 now says the owner's role and scheme scope are not checked by the database.
- **4: fixed.** D-78 is marked "refined by D-80".
- **5: partly fixed** (finding 4 above).
- **6, 7 and 8: fixed.** The test comment is updated, the Status line names D-78, D-79 and D-80, and DA-001 is v0.6 with D-79 and D-80 in the Source column.
- **9:** see finding 5 above.

### Checks run
| Check | Result |
| --- | --- |
| scripts/check_docs.py | "81 spec documents checked; 0 problem(s)." |
| pytest tests/governance | 28 passed |
| PostgreSQL 16: DDL-000…002, then DBT-000…002 with ON_ERROR_STOP on a fresh scratch database | All applied. DBT-000: 23 PASS. DBT-001: 43 PASS. DBT-002: 89 PASS. Each ended with "All tests passed.", which matches the commit message and the GOV-001 register cell "89 checks". Scratch database `amcos_rev16bc2` was dropped afterwards. |
| Own scenarios (as `amc_app`, all rolled back) | S1 / S1b: amend with no acting user accepted (finding 1). S2: service identity approves an order, accepted (finding 3). S3: service identity requests an override, accepted (finding 3; already listed for 16c). S5: another human amends an AI-drafted order from `PENDING_APPROVAL` back to `PENDING_COMPLIANCE`, accepted; consistent with BA-005 because a person submits their own terms. S6: service identity edits a person's DRAFT (allowed, no submit) and cancels a `PENDING_COMPLIANCE` order (allowed; D-79 does not limit who may cancel). S7: AI-drafted order submitted with no acting user, refused (correct). S8: owner set to a DISABLED user, refused with BAD_ORDER_OWNER (correct). `amc_ai_agent` has no grant on `trading.order`. |
| Trigger order | `order_author` < `order_owner` < `order_state_machine` (alphabetical BEFORE order), as the comments state. |
| Arithmetic re-computed | No financial numbers in this change. Test count: 86 + 3 new (T8y, T8z, T8aa) = 89, which matches. |
| Sources | Q93 / Q94 answers are taken from the task brief (owner chat, 3 Dec 2026); the chat was not opened. PRD-005 FR-D05-015 (line 76), AC-US-D05-010-1 (line 179) and §7 AI note (line 218) were opened and match the new submit rule. BA-005 "own" scope is relied on as in round 1 and was not re-opened this round. Q95 is raised with an [ASSUMPTION] label. The PRD-005 revision is listed as waiting. |
| Scope vs GOV-006 step | Records D-79 and D-80 and builds the owner field and submit / amend controls, which is in scope. Nothing outside scope was found. |

### Not checked
- CI status of the branch: no PR number was given and `gh` was not used, so CI was not verified. Only the local runs above were done.
- The owner's chat answers themselves: not verified; taken from the task brief.
- REROUTE from `REJECTED_BY_BROKER` by a service identity was not run end to end, because it needs a routed order fixture. The code path is covered by the same `NEW.state = 'PENDING_COMPLIANCE'` condition that T8y tests.
- Concurrency between an owner's submit and a parallel amend: not tested.
- BA-005 §1 / §3 and the full GOV-001…GOV-007, STD-001, QA-001 and master prompt were not re-read for this small fix-round change. The round-1 reading of the sections that apply was relied on.

_This review is advisory. Only the project owner can merge (GOV-003, GOV-007)._
