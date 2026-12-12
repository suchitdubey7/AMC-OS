## AMC OS Review Agent — advisory review

**PR:** branch `wp4-step17-data-dictionary` (no PR open), round 2 · **Step / WP:** GOV-006 Step 17 / WP4 · **Reviewed at:** ba6ca6e08b7c9ce6d5eb4737f0f5c2f0d31e804b

**Verdict (advisory):** RECOMMEND MERGE AFTER FIXES
The round 1 Major (finding 1) and findings 3–6 and 8–11 are fixed and check out against the reference database. Finding 2 is only partly fixed, finding 7 is now recorded for the owner as G10, and I found no new Blocker or Major. What is left is four Minor findings and two Nits.

### Findings
| # | Severity | File:line | Finding | Suggested fix |
| --- | --- | --- | --- | --- |
| 1 | Minor | docs/06_database_engineering/DBE-001_data_dictionary.md:129; §8 (:945-960); §9 | This is new and comes from the fix for round 1 finding 1. `audit.audit_event` is now `RESTRICTED_PII` because of `client_ip`, which holds staff IP addresses as plain `inet`. DA-001 M22 (DA-001:65) says personal data is held **only** in `investor`, `distribution` and `identity`, and only encrypted with tenant keys. DM-19 (DA-001:781) also depends on audit holding no readable personal data when a tenant's keys are destroyed at exit ("crypto-shredding"). DBE-001 does not say it contradicts DA-001, and neither §8 nor §9 asks for a DA-001 change. GOV-007 §2.E says a contradiction must be stated and come with a change request. I rate this Minor rather than Major because DA-001 is still a Draft. | In §9, add a DA-001 change (M22: add `audit` and staff IP addresses, or say IP addresses are kept out of personal data). Add a gap or owner question on whether `audit_event.client_ip` should be masked, encrypted or exempt, so that DM-19 still holds. |
| 2 | Minor | DBE-001_data_dictionary.md:122; DBE-001-A4…:3604, :3647, :3683, :3741 | Round 1 finding 2 is only partly fixed. The new C3 text is "whose rows are about a folio or an investor". But `investor.platform_file` and its `_attempt`, `_business_history` and `_delivery_history` tables are still classed C3 → `RESTRICTED_PII` / `ACCESS`. Their rows record a file sent to an MF platform (platform_code, file_type, business_date, delivery state) and hold no investor or folio key. Round 1 named `investor.platform_file` explicitly. The table that holds the file itself, `operations.outbound_file`, is `CONFIDENTIAL`, so the file's tracking record is classed stricter than the file it tracks. | Add `platform_file` to `INVESTOR_NOT_PERSONAL` and regenerate. This moves 4 tables, so C3 37 → 33 and C5 493 → 497; update the totals and G2. Or keep the tables in C3 and state the reason in the rule text. |
| 3 | Minor | DBE-001-A5…:986 (`distribution.external_identifier.value`); DBE-001-A1…:486 (`platform.notification_channel.address`); DBE-001_data_dictionary.md:954 (G5) | The C2 name list now treats `arn` as personal data, but it still misses two similar columns. (a) `distribution.external_identifier.value` holds an RTA broker code for a distributor, which may be an individual. It is the same kind of identifier as an ARN, yet the column is unmarked and the table is `CONFIDENTIAL` (example `B1001`). (b) `platform.notification_channel.address` holds an e-mail address when `channel_type = 'EMAIL'`, and that can be a person's own address. Both examples are synthetic, so nothing real is exposed. G5 describes this kind of miss only in general terms. | Name these two columns in G5 as known cases for the Step 18 PII column-comment convention. Or add the rule "`value` where `entity_type = 'DISTRIBUTOR'`" next to G9. |
| 4 | Minor | DBE-001_data_dictionary.md:18 | The fix commit adds citations to PRD-012 (C12), PRD-015 (NFR-AUD-015) and PRD-017 (NFR-AUD-017), all Drafts. The "Builds on Draft documents" list still names only PRD-001, -002, -006, -010, -013, -014 and -016. AGENTS.md §1 requires every Draft a document relies on to be named. | Add PRD-012, PRD-015 and PRD-017 to the list. |
| 5 | Nit | DBE-001-A*.md (28 cells), e.g. `ai.message.pii_masked` = `True`; tools/dbe001_generate.py:329 | Fixture examples show booleans in Python form (`True`/`False`, 28 cells), but the illustrative examples show `false` (9 cells). PostgreSQL writes `true`/`false`. | In the value formatter, write `bool` values as `str(v).lower()`. |
| 6 | Nit | DBE-001_data_dictionary.md:74; tools/dbe001_generate.py:10-13 | §3.1 point 3 says the commands for building the `--origin-dir` lists "are in the generator's header". The header shows only the placeholder `--origin-dir <dir with after_DDL-00n.txt table lists>`, not how to produce those lists. So "First created in" cannot be rebuilt from the repository alone. | Add the per-file `psql` loop, including `relkind` r/p/v/m, to the header. |

**Status of round 1 findings**
- **1 (Major): fixed.** The C2 list now includes `account_last4`, `folio_number`, `euin`, `arn`, `client_ip`, `external_subject`, `residency`, `fatca_reportable` and `tax_status`. All 33 matching columns in the database are masked in the annexes, and §3.4 is reworded.
- **2: partly fixed.** See finding 2 above.
- **3: fixed.** NFR-AUD-015 (PRD-015:216), NFR-AUD-016 (PRD-016:268), NFR-AUD-017 (PRD-017:258), PRD-012 C12 (:288) and NFR-RET-003 (PRD-006:211) all exist and say what DBE-001 claims. Classes with no source are now marked [DES] with Q105.
- **4: fixed.** EA-007:124 D8 is the 35-day [ASSUMPTION].
- **5: fixed.** The new rules C6 and R5 are in the generator. I checked the index: no child table differs from its parent in classification or retention class.
- **6: fixed.** The generator uses `parse_float=decimal.Decimal`, and `152065.2050` appears in A2.
- **7: recorded** as G10 for the owner.
- **8: fixed.** No "First created in | —" is left, and `mv_daily_aum` shows DDL-000.
- **9, 10, 11: fixed.**
- **12: deferred** to the LOOP_STATE commit, as stated.

### Checks run
| Check | Result |
| --- | --- |
| scripts/check_docs.py | `87 spec documents checked; 0 problem(s).` (run on the branch in a scratch copy) |
| Arithmetic re-computed | Classification: 13 + 7 + 37 + 3 = 60 RESTRICTED_PII; with 493 + 138 that makes 691. Audit: 60 + 407 + 216 + 8 = 691. I also traced the changes from round 1 (FULL 214 − 1 + 3 = 216; EVENT 409 − 1 + 3 − 4 = 407). Retention classes add to 691 (OPERATIONS_RECORD 37, RAW_INBOUND 19). R1–R5 add to 534 + 136 + 2 + 17 + 2 = 691. Purposes: 324 + 196 (187 + 9) + 18 + 153 = 691. Annex rule labels give C1 13, C2 7, C3 37, C6 3 and R5 2, matching the text. |
| Generator reproducibility | Re-ran tools/dbe001_generate.py in /tmp/review-copy2 against the reference database. The §6 index is identical (691 rows) and the printed counts match §4/§5. The annexes differ only in the 691 "First created in" rows, because I did not supply `--origin-dir` (finding 6). |
| Personal-data scan | Catalogue scan of all column names. Every column the C2 list matches is marked and masked. Two misses remain (finding 3). |
| Sources | All citations in §4.2 were opened and checked (see above). No external facts and no provider interfaces. Retention periods are still [VAL — REG-001]. |
| Front matter / register / GOV-006 | Unchanged since round 1 and still correct. The review file `reviews/STEP-17_round1.md` is committed, in line with earlier rounds in `reviews/`. |
| Scope vs GOV-006 step | Delivers Step 17: all 691 tables and views and all 23 schemas, D01–D17 covered. The fix commit adds nothing outside the scope. |

### Not checked
- CI status: no PR is open, so there was no CI run to check.
- Finding 12 (LOOP_STATE Q104/Q105): it is to be committed after this review, so I could not verify it.
- How the `--origin-dir` lists were made for the finding 8 fix: the process is not in the repository. I checked only the result (no "—" left; `mv_daily_aum` shows DDL-000).
- Whether DPDP treats staff IP addresses, ARNs and broker codes as personal data: left to the DPO ([VAL]).

_This review is advisory. Only the project owner can merge (GOV-003, GOV-007)._
