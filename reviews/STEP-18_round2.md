## AMC OS Review Agent — advisory review

**PR:** branch `wp4-step18-migrations-ri-seeds` (base 057fd55, review round 2) · **Step / WP:** GOV-006 Step 18 / WP4 · **Reviewed at:** 59284c3485448306319ca47befd460a819d8922d

**Verdict (advisory):** RECOMMEND MERGE AFTER FIXES
All 12 round 1 findings are dealt with, including both Majors. Every check I ran passed, and every number I re-checked is right. Only Minor and Nit points are left.

### How the round 1 findings were handled
| R1 # | Handling | Status |
| --- | --- | --- |
| 1 (Major, departure from ADR-0004) | DBE-003 §2 now states the departure. ADR-0022 (Draft, "amends ADR-0004") was added and registered in GOV-001 §7. G9 now says the owner **must** accept or reject it. ADR-0021 is reserved in LOOP_STATE (control plane), so skipping it is correct | Resolved |
| 2 (Major, plain `pan` not caught) | 29 plain names were added (`plain_pii_name`), giving 53 key names in total. R8b now plants a plain `pan` inside an array. I verified it: a planted `{"x":[{"mobile":…}]}` in `trading.order_event.detail` makes R8 FAIL. G4 is reworded to "closed as a guard", and L5 is added | Resolved |
| 3 | DBE-001:129 now points to R8 and its limits | Resolved |
| 4 | R3a/R3b now pin `plan_tenant_id_scheme_id_fkey`. R3c accepts any foreign key to `product.scheme`, and the wording matches | Resolved |
| 5 | The R7 wording in DBE-001 §3.4 and DBE-003 §6 is narrowed, and plain names were added to R7. Verified: an unmarked `investor.investor.date_of_birth` makes R7 FAIL | Resolved (see finding 3) |
| 6 | The seed now also needs `-v seed_non_production=yes`. CI and the README are updated | Resolved |
| 7 | G1 and MG-5 are tied to ADR-0022 decision 3 | Resolved |
| 8 | Link to the SIX ISO 4217 page, marked "source not opened" | Resolved (source not opened by me either) |
| 9 | The final count now covers only the 4 seeded user IDs | Resolved |
| 10 | `ri_undeclared()` now skips only a table's own key column. Verified: `product.zz_child(tenant_id, scheme_id)` as primary key with no foreign key makes R4 FAIL | Resolved |
| 11 | MG-6 now says "no psql meta-commands" | Resolved |
| 12 | Annexes A1 and A5 are now v0.2. The generator takes `--doc-version` and `--date` | Resolved (see finding 6) |

### Findings
| # | Severity | File:line | Finding | Suggested fix |
| --- | --- | --- | --- | --- |
| 1 | Minor | docs/06_database_engineering/DBE-003_migrations_referential_integrity_and_seeds.md:165 | Out-of-date sentence: "DBT-006 R8 takes the key names it looks for from the marked columns." Since the fix round, R8 also uses the 29 plain names (§5 R8 row, L5). | Change it to "from the marked columns plus the fixed plain-name list (§5, L5)". |
| 2 | Minor | LOOP_STATE.md owner-question register (around line 288); DBE-003:87, 185, 188 | DBE-003 and DBT-006 use owner questions Q107 and Q108, but they are not in the register yet: LOOP_STATE stops at Q106 and still says "next free Q107". Round 0 used Q109, and the fix round removed every mention of it, so its status is not recorded anywhere. Step 17 updated LOOP_STATE in its last fix commit, so this may just be pending. | Before hand-off, add Q107 and Q108 to the register. Say whether Q109 is withdrawn (never reused) or still free, and update "next free". |
| 3 | Nit | database/tests/DBT-006_step18_referential_integrity_tests.sql:211-218, 297 | R7 and R8 match plain names exactly. Prefixed forms of the same data are not caught. Verified: an unmarked `investor.investor.nominee_dob` column passes DBT-006. `guardian_pan` and `investor_mobile` would pass the same way. This is disclosed ("unusual name", L5), but these names are not unusual. | Also match suffixes, for example `(_pan|_dob|_mobile|_phone|_aadhaar)$`, at least in the R7 column check. |
| 4 | Nit | DBE-003:153-157 | The limitations table is out of order: L1, L2, L3, L5, L4. | Put L4 before L5. |
| 5 | Nit | architecture/adrs/ADR-0004_backend_stack.md (Decision); GOV-006:110 | Someone reading ADR-0004 on its own cannot tell that ADR-0022 proposes to amend it. The GOV-006 row 18 status text also does not mention ADR-0022. | Add a "see ADR-0022 (Draft)" note to ADR-0004's change log or related list. Add ADR-0022 to the row 18 text. |
| 6 | Nit | docs/06_database_engineering/tools/dbe001_generate.py:432-433 | `--doc-version` defaults to "0.2" and `--date` to "2026-12-13". A later run without the flags would silently stamp those values on every annex, including A2–A4, which are still v0.1 dated 2026-12-12. | Make both flags required, or default `--date` to today. |

### Checks run
| Check | Result |
| --- | --- |
| scripts/check_docs.py | 89 spec documents checked; 0 problems |
| tests/governance (pytest) | 28 passed |
| schema_diff.py --round-trip --prefix rv2 | PASS ×3. Upgrade head matches the reference (27,825 lines). Downgrade to mig_006 matches the baseline (27,789 lines). Re-upgrade matches the reference. Same numbers as DBE-003 §4 |
| Fresh reference database (DDL-000…DDL-006 with psql), then DBT-000…DBT-006 | All passed on the first run: 23 / 43 / 91 / 157 / 139 / 207 / 10 checks. DBT-006 also passes when run a second time. (DBT-000…005 fail on a second run with duplicate fixtures; this predates the change and is outside the scope) |
| Planted violations (copies of the reference database) | Plain `mobile` nested in an order-event payload: R8 FAIL. Unmarked `date_of_birth` column: R7 FAIL. Undeclared reference in a primary key: R4 FAIL. Unmarked `nominee_dob`: not detected (finding 3) |
| Seed 001 (on an `alembic upgrade head` database, at mig_007) | No marker: SEED_REFUSED. `seed_non_production=no`: refused. A quote-injection value: refused (value is quoted with `:'…'`). `=yes` twice: "Seed 001 loaded." both times, 4 users. With a `PRODUCTION` cell: SEED_REFUSED |
| Arithmetic re-computed | 36 `PII:` comments. 24 distinct marked names (excluding name/value/address) + 29 plain names = 53, with no overlap. Only `settlement.scheme_bank_account_version.account_number` carries a plain name, and it is exempt from the column check as documented. 682 tables (666 + 16 partitioned parents) + 9 views (8 + 1 materialised) = 691. 842 foreign keys. DDL-000…005 total 937,026 bytes ("937 kB"). All match ADR-0022, DBE-001 and DBE-003 |
| Governance / IDs | ADR-0022 front matter follows the ADR-0000 template, status Draft, and the ID matches the file name. Registered in GOV-001 §7. ADR-0021 is reserved, so there is no duplicate. Annexes A1 and A5 are v0.2. The commit has a Co-Authored-By trailer |
| Sources | No market or regulatory figures. The ISO 4217 / SIX link was added but not opened (no network check). RFC 2606 was not opened |
| Scope vs GOV-006 step | Migrations and the schema diff in CI, the referential-integrity suite, seeds, DBE-001 G4 (as a guard) and G5, and the annex regeneration are all delivered. The migration approach depends on Draft ADR-0022, which the owner must decide (G9) |
| Instruction injection | None found in the changed files or the commit messages |

### Not checked
- I could not verify the CI run. `git ls-remote` shows the branch is not on the remote, so the `migrations` job (Python 3.12, `postgres:16` service, TCP/password connection) has never run (DBE-003 G8). I tested only the unix-socket path.
- I did not open the external sources (SIX ISO 4217 page, RFC 2606).
- I did not check every column in the schema by hand for a missing `PII:` mark. I tested only the R7 name patterns and one prefixed name.
- I did not re-check the migration runner, revisions and CI job beyond the fix-round changes (the seed step in CI). The round 1 review checked them, and the fix commit does not touch them apart from that step.

Housekeeping: all review databases (rv2_ref, rv2_mig, rv2_base, rv2_full, rv2_seed, rv2_prod, rv2_p) were dropped (0 left). The working tree is unchanged and clean.

_This review is advisory. Only the project owner can merge (GOV-003, GOV-007)._
