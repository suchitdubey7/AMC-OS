#!/usr/bin/env python3
"""Generate DA-002-A1, the register of ID references without a foreign key (DBE-003 G3).

Documentation tool for DA-002 (Step 19).  It is not application code and is not run by CI.
It reads, never writes, a PostgreSQL 16 database on which every database/ddl/*.sql file has
been applied in order (the test files need not have run).  It lists the same columns as
DBT-006 R6: every `*_id` column (other than `tenant_id`) of a non-partition table in the 23
AMC OS schemas that is in no foreign key or primary key, leaving out the 40 same-schema
references of the DBT-006 register (DBE-003 §5.2) — part A.  Part B adds every other `uuid`
column in no foreign key or primary key (the `*_by` person columns, `*_ref` columns and the like;
review STEP-19 round 1, finding 2).  Each column is given a target, a kind and
a reconciliation method by the ordered rules in RULES below (first match wins); DA-002 §7
explains the kinds and the methods XR-1 … XR-8.

Usage (from the repository root):
  python3 docs/05_data_architecture/tools/da002_id_reference_register.py \
      --psql "psql -h /tmp -U postgres -d amcos" --doc-version 0.1 --date 2026-12-13

Writes docs/05_data_architecture/DA-002-A1_id_reference_register.md and prints the counts per
kind on standard output.  Stops if a column matches no rule, so a new reference cannot be left
out silently.
"""
from __future__ import annotations

import argparse
import re
import shlex
import subprocess
from collections import Counter, OrderedDict
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
OUT = ROOT / "docs" / "05_data_architecture" / "DA-002-A1_id_reference_register.md"
DBT006 = ROOT / "database" / "tests" / "DBT-006_step18_referential_integrity_tests.sql"

SCHEMAS = ("platform identity audit master product investment portfolio trading execution settlement "
           "compliance risk accounting valuation nav operations workflow documents investor "
           "distribution finance analytics ai").split()

# M3: schemas a foreign key may point at from another schema (DA-001 M3)
FK_ALLOWED_TARGET_SCHEMAS = {"platform", "master", "product"}

KINDS = OrderedDict([
    ("APPROVAL", ("XR-1", "Approval request (DA-001 M21, §3.6)")),
    ("PERSON", ("XR-2", "Person or service identity")),
    ("FK_POSSIBLE", ("XR-3", "Target in `platform`, `master` or `product`: a foreign key is allowed by M3 but not declared")),
    ("SAME_SCHEMA", ("XR-4", "Same schema, column named differently from the target (breaks M4 as written; not found by DBT-006 R4)")),
    ("CROSS_MODULE", ("XR-5", "Record of another module")),
    ("PROVENANCE", ("XR-6", "Connection or file register of the Operations module (INT-001 I2, M9)")),
    ("POLYMORPHIC", ("XR-7", "Typed reference: a type column says which table the ID points at")),
    ("NOT_A_ROW", ("XR-8", "Not a reference to a row: outside identifier, run or correlation number")),
])

# Exact (table, column) rules: target, kind.  Checked first.
EXACT = {
    ("platform.reporting_line_version", "subject_id"): ("identity.app_user or platform.organisation_unit (by `subject_type`)", "POLYMORPHIC"),
    ("platform.reporting_line_version", "manager_id"): ("identity.app_user or platform.organisation_unit (by `manager_type`)", "POLYMORPHIC"),
    ("compliance.evidence_pack", "subject_id"): ("compliance check run, breach, override, exemption, report run or rule version (by `subject_type`)", "POLYMORPHIC"),
    ("operations.outbound_file", "instruction_id"): ("the instruction named by `instruction_type` (for example `settlement.payment_instruction`)", "POLYMORPHIC"),
    ("accounting.journal_batch", "source_id"): ("record named by `source_type` (for example `settlement.trade`)", "POLYMORPHIC"),
    ("accounting.suspense_item", "source_event_id"): ("event named by `source_event_type`", "POLYMORPHIC"),
    ("nav.nav_publication", "publication_id"): ("the row's own identifier (unique key `(tenant_id, publication_id)`; the primary key is `(tenant_id, nav_run_id, channel)`)", "NOT_A_ROW"),
    ("ai.evaluation_result", "eval_run_id"): ("groups the results of one evaluation run (no run table)", "NOT_A_ROW"),
    ("identity.app_user", "idp_connection_id"): ("operations.connection", "PROVENANCE"),
    ("distribution.brokerage_comparison", "break_id"): ("operations.recon_break", "CROSS_MODULE"),
    ("investment.internal_limit_request", "compliance_rule_id"): ("compliance.rule", "CROSS_MODULE"),
    ("trading.rfq_quote", "broker_id"): ("execution.broker", "CROSS_MODULE"),
    ("trading.approval_ref", "config_version_id"): ("platform.config_version", "FK_POSSIBLE"),
    ("master.issuer_group_version_closure", "group_id"): ("master.issuer_group", "SAME_SCHEMA"),
    ("master.credit_rating_version_closure", "rating_id"): ("master.credit_rating", "SAME_SCHEMA"),
    ("identity.approval_authority_version_closure", "authority_id"): ("identity.approval_authority", "SAME_SCHEMA"),
    ("investment.restricted_list_entry_version_closure", "entry_id"): ("investment.restricted_list_entry", "SAME_SCHEMA"),
    ("platform.organisation_unit_version_closure", "org_unit_id"): ("platform.organisation_unit", "SAME_SCHEMA"),
    ("distribution.rm_mapping", "org_unit_id"): ("platform.organisation_unit", "FK_POSSIBLE"),
    ("settlement.scheme_bank_account_version_closure", "account_id"): ("settlement.scheme_bank_account", "SAME_SCHEMA"),
    ("distribution.hierarchy_link_closure", "parent_id"): ("distribution.distributor", "SAME_SCHEMA"),
    ("distribution.hierarchy_link_closure", "child_id"): ("distribution.distributor", "SAME_SCHEMA"),
    ("investor.investor_txn", "linked_txn_id"): ("investor.investor_txn", "SAME_SCHEMA"),
    ("investor.investor_txn", "reverses_txn_id"): ("investor.investor_txn", "SAME_SCHEMA"),
    ("nav.nav_validation", "waiver_approval_id"): ("workflow.approval_request", "APPROVAL"),
    ("operations.recon_break", "resolution_approval_id"): ("workflow.approval_request", "APPROVAL"),
    ("trading.block_allocation", "deviation_approval_id"): ("workflow.approval_request", "APPROVAL"),
    # DDL-004 says "an approved correction (INT-001 IN6)"; two other investor tables point their
    # correction_request_id at investor.service_request (review STEP-19 round 1, finding 11)
    ("investor.investor_txn", "correction_request_id"): ("`workflow.approval_request` (\"approved correction\", DDL-004) — or `investor.service_request`, as in `investor.data_flag` and `investor.complaint`; target to be fixed with Q112", "APPROVAL"),
    # part B (uuid columns not named *_id)
    ("master.match_candidate", "entity_id_a"): ("record of the type in `entity_type`", "POLYMORPHIC"),
    ("master.match_candidate", "entity_id_b"): ("record of the type in `entity_type`", "POLYMORPHIC"),
    ("operations.exception", "dead_letter_ref"): ("`<schema>.dead_letter_event` (not built: DM-4, ADR-0020)", "CROSS_MODULE"),
    ("investor.txn_check_result", "operations_ref"): ("Operations check or break (`operations.*`)", "CROSS_MODULE"),
    ("distribution.commission_line", "eligible_txn_ref"): ("investor.investor_txn", "CROSS_MODULE"),
}

APPROVAL_COLUMNS = re.compile(r"^(approval_request_id|request_id|[a-z_]+_request_id)$")
PERSON_COLUMNS = re.compile(r"(^|_)user_id$")
POLYMORPHIC_COLUMNS = {"object_id", "linked_object_id", "entity_id", "source_id", "aggregate_id"}
NOT_A_ROW_COLUMNS = {"correlation_id", "provider_message_id", "broker_exec_id", "process_workflow_id"}
PROVENANCE_COLUMNS = {"inbound_file_id": "operations.inbound_file", "connection_id": "operations.connection",
                      "outbound_file_id": "operations.outbound_file"}
# stem → target table, where the stem is not itself a table name
STEM_TARGET = {
    "order": "trading.order",
    "block": "trading.block",
    # execution.trade does not exist before ADR-0020; today the trade record is settlement.trade (DDL-002)
    "trade": "settlement.trade (execution.trade after ADR-0020)",
    "nav_run": "nav.nav_run",
    "snapshot": "portfolio.snapshot",
    "check_result": "compliance.check_result",
    "publication": "nav.nav_publication",
    "break": "operations.recon_break",
}


def psql(cmd: str, sql: str) -> list[list[str]]:
    out = subprocess.run(shlex.split(cmd) + ["-X", "-At", "-F", "\t", "-v", "ON_ERROR_STOP=1"],
                         input=sql, capture_output=True, text=True, check=True).stdout
    return [line.split("\t") for line in out.splitlines() if line]


def register_40() -> set[tuple[str, str]]:
    text = DBT006.read_text()
    block = text.split("INSERT INTO ri_register VALUES", 1)[1].split(";", 1)[0]
    return {(t, c) for t, c in re.findall(r"\('([a-z_.]+)','([a-z_]+)','[A-Z_]+'\)", block)}


def classify(table: str, col: str, tables: set[str]) -> tuple[str, str]:
    schema = table.split(".")[0]
    if (table, col) in EXACT:
        return EXACT[(table, col)]
    if not col.endswith("_id"):            # part B
        if col.endswith("_by"):
            # inside identity itself a person column is a same-schema reference without a foreign key
            return "identity.app_user", "SAME_SCHEMA" if schema == "identity" else "PERSON"
        raise SystemExit(f"no rule for {table}.{col} (part B)")
    if APPROVAL_COLUMNS.match(col):
        return "workflow.approval_request", "APPROVAL"
    if PERSON_COLUMNS.search(col):
        return "identity.app_user", "SAME_SCHEMA" if schema == "identity" else "PERSON"
    if col in POLYMORPHIC_COLUMNS:
        return "by the row's type column", "POLYMORPHIC"
    if col in NOT_A_ROW_COLUMNS:
        return "outside or run identifier", "NOT_A_ROW"
    if col in PROVENANCE_COLUMNS:
        return PROVENANCE_COLUMNS[col], "PROVENANCE"
    if col == "document_id" or col.endswith("_document_id"):
        return "documents.document", "CROSS_MODULE"
    stem = col[:-3]
    candidates = [t for t in tables if t.split(".")[1] == stem]
    target = STEM_TARGET.get(stem)
    if target is None and len(candidates) == 1:
        target = candidates[0]
    if target is None:
        raise SystemExit(f"no rule for {table}.{col} (candidates: {candidates})")
    tschema = target.split(".")[0]
    if tschema == schema:
        return target, "SAME_SCHEMA"
    if tschema in FK_ALLOWED_TARGET_SCHEMAS:
        return target, "FK_POSSIBLE"
    return target, "CROSS_MODULE"


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--psql", required=True)
    ap.add_argument("--doc-version", required=True)
    ap.add_argument("--date", required=True)
    a = ap.parse_args()
    schemas = ",".join(f"'{s}'" for s in SCHEMAS)
    tables = {r[0] for r in psql(a.psql, f"""
        SELECT n.nspname||'.'||c.relname FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
         WHERE c.relkind IN ('r','p') AND NOT c.relispartition AND n.nspname IN ({schemas})""")}
    rows = psql(a.psql, f"""
        SELECT s.nspname||'.'||c.relname, a.attname, CASE WHEN a.attnotnull THEN 'NOT NULL' ELSE 'NULL' END
          FROM pg_attribute a JOIN pg_class c ON c.oid=a.attrelid JOIN pg_namespace s ON s.oid=c.relnamespace
         WHERE c.relkind IN ('r','p') AND NOT c.relispartition AND s.nspname IN ({schemas})
           AND a.attnum > 0 AND NOT a.attisdropped AND a.attname LIKE '%\\_id' AND a.attname <> 'tenant_id'
           AND NOT EXISTS (SELECT 1 FROM pg_constraint k WHERE k.conrelid=c.oid AND k.contype IN ('f','p')
                            AND a.attnum = ANY (k.conkey))
         ORDER BY 1, 2""")
    reg = register_40()
    rows = [r for r in rows if (r[0], r[1]) not in reg]
    rows_b = psql(a.psql, f"""
        SELECT s.nspname||'.'||c.relname, a.attname, CASE WHEN a.attnotnull THEN 'NOT NULL' ELSE 'NULL' END
          FROM pg_attribute a JOIN pg_class c ON c.oid=a.attrelid JOIN pg_namespace s ON s.oid=c.relnamespace
         WHERE c.relkind IN ('r','p') AND NOT c.relispartition AND s.nspname IN ({schemas})
           AND a.attnum > 0 AND NOT a.attisdropped AND a.atttypid = 'uuid'::regtype
           AND a.attname NOT LIKE '%\\_id'
           AND NOT EXISTS (SELECT 1 FROM pg_constraint k WHERE k.conrelid=c.oid AND k.contype IN ('f','p')
                            AND a.attnum = ANY (k.conkey))
         ORDER BY 1, 2""")
    counts: Counter = Counter()
    per_schema: dict[str, Counter] = {}
    parts = {}
    for part, src in (("A", rows), ("B", rows_b)):
        out = []
        for table, col, null in src:
            target, kind = classify(table, col, tables)
            counts[kind] += 1
            per_schema.setdefault(table.split(".")[0], Counter())[kind] += 1
            out.append((table, col, null, target, kind))
        parts[part] = out
    total = len(parts["A"]) + len(parts["B"])

    lines = [
        "---",
        "id: DA-002-A1",
        "title: Register of ID references without a foreign key (annex to DA-002)",
        "status: Draft",
        f"version: {a.doc_version}",
        "owner: Data Architect",
        "approver: Project owner (interim ARB)",
        "work_package: WP4",
        f"last_updated: {a.date}",
        "---",
        "",
        "# DA-002-A1 — Register of ID References Without a Foreign Key",
        "",
        "Generated by `docs/05_data_architecture/tools/da002_id_reference_register.py` from the reference "
        "database's catalogue (DDL-000 … DDL-006). Do not edit by hand: change the rules in the script and "
        "run it again. It closes DBE-003 gap G3 in design. Kinds and reconciliation methods XR-1 … XR-8 are "
        "explained in [DA-002 §7](DA-002_ingestion_lineage_and_data_quality.md#7-register-of-id-references-without-a-foreign-key-dbe-003-g3). "
        "Every assignment is **[DES]**.",
        "",
        "Columns listed. **Part A:** every `*_id` column (other than `tenant_id`) that is in no foreign key or "
        "primary key — the same set DBT-006 R6 counts — without the 40 same-schema references of the DBT-006 "
        "register (DBE-003 §5.2). **Part B:** every other `uuid` column in no foreign key or primary key — "
        "mostly the `*_by` columns that name a person (maker, checker, closer, recorder).",
        "",
        f"**Total: {total} columns — part A {len(parts['A'])}, part B {len(parts['B'])}.**",
        "",
        "## Counts per kind",
        "",
        "| Kind | Method | Meaning | Columns |",
        "| --- | --- | --- | --- |",
    ]
    for k, (xr, meaning) in KINDS.items():
        lines.append(f"| {k} | {xr} | {meaning} | {counts.get(k, 0)} |")
    lines += ["", "## Counts per schema", "",
              "| Schema | " + " | ".join(KINDS) + " | Total |",
              "| --- | " + " | ".join("---" for _ in KINDS) + " | --- |"]
    for s in SCHEMAS:
        c = per_schema.get(s, Counter())
        if not c:
            continue
        lines.append(f"| `{s}` | " + " | ".join(str(c.get(k, 0)) for k in KINDS) + f" | {sum(c.values())} |")
    for part, title in (("A", "Part A — `*_id` columns (DBT-006 R6)"), ("B", "Part B — other `uuid` columns")):
        lines += ["", f"## {title}", "", "| # | Table | Column | Null | Points at | Kind | Method |",
                  "| --- | --- | --- | --- | --- | --- | --- |"]
        for i, (table, col, null, target, kind) in enumerate(parts[part], 1):
            if re.fullmatch(r"[a-z_]+\.[a-z_]+", target):
                tgt = f"`{target}`"
            elif target.startswith("settlement.trade"):
                tgt = "`settlement.trade` (`execution.trade` after ADR-0020)"
            else:
                tgt = target
            if part == "A" and table.endswith("_closure") and kind != "APPROVAL":
                tgt += " *(closure key)*"
            lines.append(f"| {part}{i} | `{table}` | `{col}` | {null} | {tgt} | {kind} | {KINDS[kind][0]} |")
    OUT.write_text("\n".join(lines) + "\n")
    print(f"total {total} (A {len(parts['A'])}, B {len(parts['B'])})")
    for k in KINDS:
        print(f"{k} {counts.get(k, 0)}")


if __name__ == "__main__":
    main()
