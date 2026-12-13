---
id: FE-00-A1
title: Financial engine specification template (annex to FE-00)
status: Draft
version: 0.1
owner: Financial Systems Architect
approver: Project owner (interim ARB)
work_package: WP5
step: 20
last_updated: 2026-12-13
---

# FE-00-A1 — Financial engine specification template

Copy this file to `docs/08_financial_engines/FE-nn_<name>.md`, fill every section, and delete the guidance in italics. The 15 numbered sections are master build prompt §8 in its order; sections 0 and 16–17 are added by [FE-00](FE-00_financial_control_framework.md) §6. A section that does not apply says "Not applicable" and why — it is never left out.

```markdown
---
id: FE-nn
title: <Engine name>
status: Draft
version: 0.1
owner: <role>
approver: Project owner (interim ARB); external T1 reviewer before Approval (D-5)   # T1 only
work_package: WP5
step: <GOV-006 step>
last_updated: <yyyy-mm-dd>
---

# FE-nn — <Engine name>

<One paragraph: what the engine produces and who relies on it. Then a short plain-language summary for the owner.>

**Builds on Draft documents:** <list, with sections>.

## 0. Summary card
| Field | Value |
| --- | --- |
| Engine ID and tier | FE-nn, T1 / T2 |
| Owning module and schema | <module>, `<schema>` (writes only this schema) |
| Requirements implemented | FR-Dxx-nnn …, BRL-Dxx-nnn … |
| Workflows | WF-nnn … |
| Runs per day / trigger | … |
| Run record | `<schema>.<table>` and its states |
| Output tables | … |
| Events raised | `<NAME>.v1` … (EA-007) |

## 1. Business purpose
_What number the engine produces, for whom, and what decision depends on it._

## 2. Regulatory or operational context
_Every statement labelled [REG] (with source), [IND], [DES], [VAL] or [ASSUMPTION]. No regulatory number without a source; parameters are tenant configuration (ER-13)._

## 3. Input data
| # | Input | Owner module and interface | Version / run identity stored in the manifest | Required? | If missing |
| --- | --- | --- | --- | --- | --- |

## 4. Data dependencies
_Order of upstream runs and readiness conditions; the input manifest fields (ER-6); configuration settings read (name, scope, who approves)._

## 5. Calculation methodology
_Numbered steps (§5.1, §5.2 …) that code cites (`# Implements FE-nn §5.3`). Formulas in plain notation. Each step says which inputs it reads and what it produces. A worked example computed with `decimal.Decimal` (state whether it is an illustration or a human-prepared validation pack, FE-00 §4)._

## 6. Precision and rounding
| Point | What is rounded | Decimals | Mode | Stored in | Reason / source |
| --- | --- | --- | --- | --- | --- |
| R-1 | … | … | ROUND_HALF_UP | … | … |
_Plus the allocation rule for rounded parts (largest remainder) where totals are split._

## 7. Output structure
_Tables and columns written, keys, which run state they are written in, and events raised with their `figure_source` (EA-007 E7)._

## 8. Error conditions
| Code | Condition | Run outcome |
| --- | --- | --- |
| FEnn-E-001 | Same idempotency key, different inputs | Refused |
| FEnn-E-002 | Required configuration has no approved version for the date | Refused / FAILED |

## 9. Exception handling
_Who is told, what the person can do (re-run, override through the approved path, waiver), what the engine never does on its own._

## 10. Audit requirements
_What is recorded for each run and each override; how FC-1 … FC-8 apply (table: control → how it applies here)._

## 11. Reconciliation method
_What the outputs are reconciled against (custodian, RTA, counterparty, previous day), through which FE-07 set, and the tolerance setting names (values are tenant configuration)._

## 12. Historical replay
_How a past run is re-run from its manifest; what must match (to every stored decimal); what happens if an input has been corrected since (correction run, never an edit)._

## 13. Performance requirements
_NFR IDs with targets and the volume assumption behind each._

## 14. Independent validation
_Expected-result packs (who prepares them, FE-00 §4), parallel run or external comparison, property invariants, external review (D-5)._

## 15. Unit and integration tests
| Test ID | Kind | Given / When / Then | Covers |
| --- | --- | --- | --- |
| TC-<area>-001 | … | … | §5.n, R-n, FC-n |

## 16. Gaps
| # | Gap | Where closed |
| --- | --- | --- |

## 17. Owner questions
_Each also added to `LOOP_STATE.md` "Questions for owner", with the default used meanwhile._

## Sources
_Repository sources, then external sources with links, primary or secondary, opened or not._
```

## Checklist for the reviewer of an FE spec

1. All 15 master-prompt points present, in order, none silently empty.
2. Every rounding point listed; nothing rounded elsewhere; stored-column decimals match R-n.
3. Every formula and worked example recomputed with `decimal.Decimal`.
4. No regulatory number, rate, threshold or deadline without [REG] and a source; otherwise [VAL] or configuration.
5. Inputs read from their owning modules' interfaces; outputs only in the engine's own schema.
6. FC-1 … FC-8 table present; AI boundary stated.
7. Tests cover each method step, each rounding point, each error code and each control.
