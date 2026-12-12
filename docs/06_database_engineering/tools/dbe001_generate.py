#!/usr/bin/env python3
"""Generate the DBE-001 data dictionary annexes from the reference database's catalogue.

Documentation tool for DBE-001 (Step 17; Step 18 reads the "PII:" column comments of DDL-006).  It is not application code and is not run by CI.
It reads, never writes, a PostgreSQL 16 database on which every database/ddl/*.sql file has
been applied in order and every database/tests/*.sql file has been run (the test fixtures give
the example rows).  The classification, retention-class and audit-rule assignment rules are
those of DBE-001 §4; each table entry says which rule gave its value.

Usage (from the repository root):
  python3 docs/06_database_engineering/tools/dbe001_generate.py \
      --psql "psql -h /tmp -U postgres -d amcos" \
      --origin-dir <dir with after_DDL-00n.txt table lists>   # optional, see DBE-001 §3
      --doc-version 0.2 --date 2026-12-13                    # front matter of the annexes (required)

The --origin-dir lists ("First created in") come from a second, empty database on which the DDL
files are applied one at a time, listing the tables and views after each:
  createdb amcos_origin
  for f in database/ddl/*.sql; do
    psql -d amcos_origin -v ON_ERROR_STOP=1 -q -f "$f"
    psql -d amcos_origin -At -c "SELECT n.nspname||'.'||c.relname FROM pg_class c
        JOIN pg_namespace n ON n.oid = c.relnamespace WHERE c.relkind IN ('r','p','v','m')
        AND NOT c.relispartition AND n.nspname NOT IN ('pg_catalog','information_schema','pg_toast')
        ORDER BY 1" > "$DIR/after_$(basename "$f" .sql | cut -d_ -f1).txt"
  done
Writes docs/06_database_engineering/DBE-001-A1 … A5 and prints the table index (Markdown)
for DBE-001 §6 and the completeness counts for §7 on standard output.
"""
from __future__ import annotations

import argparse
import decimal
import json
import re
import shlex
import subprocess
from collections import OrderedDict
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
OUT = ROOT / "docs" / "06_database_engineering"
DA001 = ROOT / "docs" / "05_data_architecture" / "DA-001_canonical_enterprise_data_model.md"
DDL_DIR = ROOT / "database" / "ddl"
DDL_FILES = sorted(DDL_DIR.glob("DDL-*.sql"))

GROUPS = OrderedDict([
    ("A1", ("platform_identity_audit_master", "Platform, identity, audit and master data (D01, D16)",
            ["platform", "identity", "audit", "master"])),
    ("A2", ("product_front_office", "Product, investment, portfolio, OMS, execution, settlement (D02–D07)",
            ["product", "investment", "portfolio", "trading", "execution", "settlement"])),
    ("A3", ("compliance_risk_accounting_nav", "Compliance, risk, accounting, valuation, NAV (D08–D11)",
            ["compliance", "risk", "accounting", "valuation", "nav"])),
    ("A4", ("operations_workflow_documents_investor", "Operations, workflow, documents, investor (D12, D13)",
            ["operations", "workflow", "documents", "investor"])),
    ("A5", ("distribution_finance_analytics_ai", "Distribution, finance, analytics, AI (D14–D17)",
            ["distribution", "finance", "analytics", "ai"])),
])

# ---------------------------------------------------------------- DBE-001 §4.2 retention classes
SCHEMA_RETENTION = {
    "platform": "CONFIGURATION", "identity": "ACCESS_CONTROL", "audit": "AUDIT_LOG",
    "master": "REFERENCE_DATA", "product": "PRODUCT_RECORD", "investment": "TRADE_RECORD",
    "portfolio": "TRADE_RECORD", "trading": "TRADE_RECORD", "execution": "TRADE_RECORD",
    "settlement": "TRADE_RECORD", "compliance": "COMPLIANCE_RISK_RECORD", "risk": "COMPLIANCE_RISK_RECORD",
    "accounting": "BOOKS_OF_ACCOUNT", "valuation": "BOOKS_OF_ACCOUNT", "nav": "BOOKS_OF_ACCOUNT",
    "operations": "OPERATIONS_RECORD", "workflow": "OPERATIONS_RECORD", "documents": "DOCUMENT_RECORD",
    "investor": "INVESTOR_RECORD", "distribution": "DISTRIBUTION_RECORD", "finance": "FINANCE_RECORD",
    "analytics": "ANALYTICS_RECORD", "ai": "AI_RECORD",
}
MESSAGING_TABLES = {"platform.outbox_event", "platform.idempotency_key"}
# Tables without a tenant column that are records of this cell, not lists shipped with a release.
CELL_RECORDS = {"platform.tenant", "platform.cell", "platform.environment_release"}

# ---------------------------------------------------------------- DBE-001 §4.1 personal-data columns
# Since Step 18 (DDL-006, DBE-001 G5) a personal-data column is one whose column comment starts with
# "PII:".  The name pattern below is kept only as a cross-check: a column that matches it but has no
# PII comment is reported (DBT-006 R7 fails on the same condition).
PII_COLUMN = re.compile(r"(_ciphertext$|_hmac$|^pan_last4$|^account_last4$|^email$|^display_name$|^external_subject$"
                        r"|^prospect_name$|^ifsc$|^folio_number$|^euin$|^arn$|^client_ip$|^residency$"
                        r"|^fatca_reportable$|^tax_status$)")
# investor tables that hold no row about a person: configuration, provenance and scheme-level totals (rule C3).
INVESTOR_NOT_PERSONAL = {"load_run", "code_map", "purpose", "flow_batch", "platform_file"}
CHILD_SUFFIXES = ("_history", "_closure", "_version", "_attempt")
CLS_ORDER = {"PUBLIC": 0, "INTERNAL": 1, "CONFIDENTIAL": 2, "RESTRICTED_PII": 3}
# Individual distributors' and EUIN holders' names (M22): plain-text name of a distributor.

NO_TENANT_OK = "product-level list (DA-001 M3)"

# Purposes written for DBE-001 where neither DA-001 §4 nor the DDL describes the table (DBE-001 §3.2).
PURPOSE_OVERRIDE = {
    "platform.idempotency_key": "API replay protection from DDL-000: one row per idempotency key with the request hash and the stored response; expires after 7 days by default. To be replaced by one table per module schema under ADR-0020 (DA-001 §3.2)",
    "settlement.trade": "The trade record of DDL-000: one executed and allocated trade per scheme with its charges and settlement status. Under ADR-0020 it becomes `execution.trade` plus `settlement.settlement` (DA-001 DM-7); until then it stays here",
    "portfolio.model_portfolio_line": "Target weight per security in one model-portfolio version; rows change only while the version is `DRAFT`",
    "portfolio.rebalance_proposal_line": "One proposed buy or sell (quantity or amount) per security in a rebalance proposal; `order_id` points at the OMS order once it is raised (ID reference, M4)",
    "compliance.impact_assessment_link": "Links an impact-assessment version to each regulation-register entry it covers; rows change only while the version is `DRAFT`",
    "compliance.pretrade_override_result": "The BLOCK and INDETERMINATE check results that a pre-trade override names (insert-only)",
    "compliance.pretrade_override_approval": "Each approver's decision (CCO, CIO) on a pre-trade override: two different people; a rejection needs a comment (insert-only)",
    "risk.scenario_shock": "Shock per risk factor (absolute or relative) in one stress-scenario version; rows change only while the version is `DRAFT`",
    "valuation.price_set_member": "The price used for one security in a price set, with its basis (validated price, override or fair value), source and fallback level",
    "valuation.source_hierarchy_level": "Order of price sources (fallback levels) in one source-hierarchy version; rows change only while the version is `DRAFT`",
    "operations.checklist_item": "Items of one checklist-definition version: code, description, owning department, whether critical; rows change only while the version is `DRAFT`",
    "operations.day_close_item": "Status of each checklist item in one business day's close (`OPEN`, `DONE`, or `CARRIED` with an exception); rows change only while the day close is `IN_PROGRESS`",
    "investor.unit_lot_use": "Units of a purchase lot used by a later transaction of the same folio and plan, with the engine version that allocated them (insert-only)",
    "distribution.sales_forecast_line": "Forecast amount per month, channel, scheme and measure (gross sales, redemptions, net flows, SIP book) in one sales-forecast version; rows change only while the version is `DRAFT`",
    "finance.allocation_key_weight": "Weight per target (cost centre or scheme) in one cost-allocation key version; fixed weights must add up to 1 when the version is submitted",
    "finance.board_pack_commentary": "Commentary per section of one board-pack version, with its author and whether an AI assistant drafted it; rows change only while the version is `DRAFT`",
    "finance.forecast_accuracy": "Forecast against actual per month and driver for one finance-forecast version; error = actual − forecast (insert-only)",
    "analytics.v_daily_aum": "Security-barrier view over `analytics.mv_daily_aum` that shows only the current tenant's rows (a materialized view has no row-level security)",
    "analytics.mv_daily_aum": "Materialized daily AUM per plan from published NAVs (DDL-000); not readable by application roles — read through `analytics.v_daily_aum`",
}


def run_psql(psql: str, sql: str) -> str:
    cmd = shlex.split(psql) + ["-At", "-v", "ON_ERROR_STOP=1", "-c", sql]
    return subprocess.run(cmd, check=True, capture_output=True, text=True).stdout


def md(s) -> str:
    """Escape a value for a Markdown table cell."""
    if s is None:
        return ""
    s = str(s).replace("\\", "\\\\").replace("|", "\\|").replace("\n", " ").replace("\r", " ")
    return s


def code(s: str) -> str:
    s = str(s).replace("|", "\\|").replace("\n", " ")
    if "`" in s:
        return "``" + s + "``"
    return f"`{s}`"


# ---------------------------------------------------------------- sources of purpose and time model
def parse_da001() -> dict[str, tuple[str, str, str]]:
    """Entity -> (purpose, time code, section) from DA-001 §4.1–§4.23."""
    out: dict[str, tuple[str, str, str]] = {}
    section = None
    in_scope = False
    for line in DA001.read_text(encoding="utf-8").splitlines():
        m = re.match(r"^### (4\.(\d+)) ", line)
        if m:
            section = m.group(1)
            in_scope = int(m.group(2)) <= 23
            continue
        if line.startswith("## ") and not line.startswith("## 4."):
            in_scope = False
        if not in_scope or not line.startswith("| `"):
            continue
        cells = [c.strip() for c in re.split(r"(?<!\\)\|", line)[1:-1]]
        if len(cells) < 3:
            continue
        names = re.findall(r"`([a-z_]+\.[a-z_\"]+)`", cells[0])
        for n in names:
            n = n.replace('"', "")
            out.setdefault(n, (cells[1], cells[2], section))
    return out


def parse_ddl_comments() -> dict[str, tuple[str, str]]:
    """Table -> (comment block written above its CREATE TABLE, DDL file id)."""
    out: dict[str, tuple[str, str]] = {}
    for f in DDL_FILES:
        lines = f.read_text(encoding="utf-8").splitlines()
        for i, line in enumerate(lines):
            m = re.match(r"^CREATE (?:TABLE|VIEW|MATERIALIZED VIEW|OR REPLACE VIEW) (?:IF NOT EXISTS )?([a-z_]+)\.(\"?[a-z_]+\"?)", line)
            if not m:
                continue
            name = f"{m.group(1)}.{m.group(2).strip(chr(34))}"
            block = []
            j = i - 1
            while j >= 0 and lines[j].startswith("--"):
                block.insert(0, lines[j].lstrip("-").strip())
                j -= 1
            # Drop rules and section headers such as "07e Settlement".
            block = [b for b in block if b and not set(b) <= set("=-") and not re.match(r"^\d+[a-z]?\s+\S+(\s\S+){0,3}$", b)]
            text = " ".join(block)
            if len(text.split()) >= 4 and name not in out:
                out[name] = (text, f.name.split("_")[0])
    return out


def origin_map(origin_dir: Path | None) -> dict[str, str]:
    if origin_dir is None:
        return {}
    seen: dict[str, str] = {}
    for f in sorted(origin_dir.glob("after_DDL-*.txt")):
        ddl = f.stem.replace("after_", "")
        for n in f.read_text().split():
            seen.setdefault(n, ddl)
    return seen


# ---------------------------------------------------------------- classification rules (DBE-001 §4)
def base_of(name: str) -> str | None:
    for suf in ("_transition", "_history", "_closure", "_version"):
        if name.endswith(suf):
            return name[: -len(suf)]
    return None


def has_col(t, col: str) -> bool:
    return any(c["name"] == col for c in t["columns"] or [])


def trig_funcs(t) -> set[str]:
    return {g["function"].split(".")[-1] for g in (t["triggers"] or [])}


def is_product_list(t) -> bool:
    return not has_col(t, "tenant_id") and t["kind"] not in ("v", "m")


def root_of(name: str) -> str:
    """Strip family suffixes: x_version_closure -> x, x_business_history -> x."""
    prev = None
    while prev != name:
        prev = name
        for suf in ("_closure", "_transition", "_history", "_version", "_business", "_delivery", "_attempt"):
            if name.endswith(suf):
                name = name[: -len(suf)]
                break
    return name


def time_model(t) -> tuple[str, str]:
    """Time-model code of the table as built, read from its triggers (DBE-001 §4.4)."""
    f = trig_funcs(t)
    if t["kind"] in ("v", "m"):
        return "DER", "view (rule T1)"
    if is_product_list(t) and f"{t['schema']}.{t['name']}" != "platform.tenant":
        if t["name"].endswith("_transition"):
            return "M3", "transition table (rule T2)"
        if not ({"tg_bt_stamp", "tg_state_machine"} & f):
            return "M3", "no tenant column (rule T2)"
    if t["name"].endswith("_history") and "tg_history_via_trigger_only" in f:
        return "LOG", "state history written by trigger (rule T3)"
    if t["name"].endswith("_closure"):
        return "IO", "BT closure rows, D-76 (rule T4)"
    if {"tg_bt_stamp", "tg_bt_supersede"} & f:
        return "BT", "bi-temporal triggers (rule T5)"
    if "tg_vr_frozen" in f:
        return "VR", "frozen-version trigger; its status is a state machine (rule T6)"
    if {"tg_state_machine", "tg_order_state"} & f:
        return "SM", "state-machine trigger (rule T7)"
    if {"tg_immutable", "tg_txn_fixed"} & f:
        if t["partition_key"] or re.search(r"(log|raw_message|attempt|event)$", t["name"]):
            return "LOG", "insert-only, log-shaped (rule T8)"
        return "IO", "insert-only trigger (rule T8)"
    if {"tg_parent_state_guard", "tg_config_value_draft_only"} & f:
        return "CHILD", "rows of a parent record, changeable only while the parent is in its open state (rule T9)"
    return "MU", "no insert-only, state or version trigger (rule T10)"


def da_code(cell: str) -> str:
    return " ".join(re.findall(r"\b(BT|VR|SM|IO|LOG|MU|DER)\b", cell)) or cell


def pii_columns(t) -> list[str]:
    return [c["name"] for c in (t["columns"] or []) if (c.get("comment") or "").startswith("PII:")]


def unmarked_pii(cat) -> list[str]:
    return [f"{t['schema']}.{t['name']}.{c['name']}" for t in cat for c in (t["columns"] or [])
            if PII_COLUMN.search(c["name"]) and not (c.get("comment") or "").startswith("PII:")]


def classification(t, tm: str) -> tuple[str, str]:
    for k in t["constraints"] or []:
        if k["type"] == "c" and "data_classification = 'RESTRICTED_PII'" in k["def"]:
            return "RESTRICTED_PII", "fixed by a DDL check (rule C1)"
    if pii_columns(t):
        return "RESTRICTED_PII", "holds personal-data columns (rule C2)"
    if (t["schema"] == "investor" and has_col(t, "tenant_id")
            and root_of(t["name"]) not in INVESTOR_NOT_PERSONAL):
        return "RESTRICTED_PII", "investor record linked to a person (rule C3)"
    if not has_col(t, "tenant_id") and t["kind"] not in ("v", "m"):
        if f"{t['schema']}.{t['name']}" == "platform.tenant":
            return "CONFIDENTIAL", "tenant register (rule C5)"
        return "INTERNAL", "product-level list or record of this cell, no tenant data (rule C4)"
    return "CONFIDENTIAL", "tenant business data (rule C5)"


def retention(t, tm: str) -> tuple[str, str]:
    full = f"{t['schema']}.{t['name']}"
    if is_product_list(t) and full not in CELL_RECORDS:
        return "PRODUCT_DEFINITION", "product-level list shipped with a release (rule R2)"
    if full in MESSAGING_TABLES:
        return "MESSAGING", "event delivery and replay protection (rule R3)"
    if t["name"] in ("load_run",) or t["name"].endswith("raw_message") or t["name"] in (
            "inbound_file", "outbound_file", "file_load", "mf_platform_file"):
        return "RAW_INBOUND", "provenance or raw inbound / outbound file (rule R4)"
    if full in ("audit.access_log",) or t["schema"] == "audit":
        return "AUDIT_LOG", "audit schema (rule R1)"
    return SCHEMA_RETENTION[t["schema"]], "owning schema (rule R1)"


def audit_rule(t, tm: str, cls: str) -> tuple[str, str]:
    if cls == "RESTRICTED_PII":
        return "ACCESS", "RESTRICTED_PII (rule U1)"
    if t["kind"] in ("v", "m"):
        return "—", "view: rows are audited in their base tables (rule U4)"
    if tm in ("IO", "LOG", "M3"):
        return "EVENT", "insert-only: the row is the record (rule U2)"
    if "tg_immutable" in trig_funcs(t):
        return "EVENT", "insert-only: the row is the record (rule U2)"
    return "FULL", "changeable row: before / after images (rule U3)"


def effective_date(t) -> str:
    cols = [c["name"] for c in t["columns"] or []]
    parts = []
    if "valid_period" in cols:
        parts.append("`valid_period` (business validity)")
    if "recorded_at" in cols and "superseded_at" in cols:
        parts.append("`recorded_at` / `superseded_at` (system time)")
    dates = [c["name"] for c in t["columns"] or [] if c["type"] == "date"]
    if dates:
        parts.append("business date: " + ", ".join(f"`{d}`" for d in dates))
    return "; ".join(parts) if parts else "none (system timestamps only)"


# ---------------------------------------------------------------- examples
def example_rows(psql: str, tables) -> dict[str, dict]:
    """One row per table, the first in physical order.  A view that cannot be read without a
    tenant context (or fails for another reason) simply has no example."""
    out: dict[str, dict] = {}
    for t in tables:
        q = f'"{t["schema"]}"."{t["name"]}"'
        key = f"{t['schema']}.{t['name']}"
        try:
            res = run_psql(psql, f"SELECT to_jsonb(x) FROM {q} x LIMIT 1").strip()
        except subprocess.CalledProcessError:
            continue
        if res:
            out[key] = json.loads(res, parse_float=decimal.Decimal)
    return out


def show_value(col, v) -> str:
    if v is None:
        return "NULL"
    if col["type"] == "bytea":
        hexs = str(v)[2:] if str(v).startswith("\\x") else str(v)
        return f"(bytea, {len(hexs) // 2} bytes)"
    if isinstance(v, bool):
        return str(v).lower()
    if isinstance(v, (dict, list)):
        v = json.dumps(v, separators=(",", ":"))
    s = str(v)
    if len(s) > 70:
        s = s[:67] + "…"
    return s


ILLUSTRATIVE = {
    "uuid": "00000000-0000-4000-8000-000000000001", "text": "EXAMPLE", "date": "2026-11-30",
    "timestamp with time zone": "2026-11-30T10:00:00+00:00", "boolean": "false", "integer": "1",
    "smallint": "1", "bigint": "1", "jsonb": "{}", "daterange": "[2026-04-01,)",
    "bytea": "(bytea)", "character(4)": "1234", "interval": "1 year",
}


def illustrative_value(col) -> str:
    t = col["type"]
    if col["name"] == "tenant_id":
        return "11111111-1111-4111-8111-111111111111"
    if t.startswith("numeric"):
        m = re.search(r"\((\d+),(\d+)\)", t)
        return "1." + "0" * int(m.group(2)) if m and int(m.group(2)) > 0 else "1"
    if t.endswith("[]"):
        return "{}"
    if not col["not_null"]:
        return "NULL"
    return ILLUSTRATIVE.get(t, "…")


# ---------------------------------------------------------------- rendering
def constraint_list(t, typ: str) -> list[str]:
    return [k["def"] for k in (t["constraints"] or []) if k["type"] == typ]


def render_table(t, info, example) -> list[str]:
    full = f"{t['schema']}.{t['name']}"
    L = [f"### `{full}`", ""]
    L.append("| Attribute | Value |")
    L.append("| --- | --- |")
    for label, val in info:
        L.append(f"| {label} | {val} |")
    L.append("")
    if example is not None:
        ex_head = "Example (DBT fixture)"
    else:
        ex_head = "Example (illustrative)"
    L.append(f"| # | Column | Data type | Null | Default | Personal data | {ex_head} |")
    L.append("| --- | --- | --- | --- | --- | --- | --- |")
    pii = set(pii_columns(t))
    for i, c in enumerate(t["columns"] or [], 1):
        dflt = c["default"]
        if dflt and len(dflt) > 60:
            dflt = dflt[:57] + "…"
        if c["name"] in pii:
            exv = "(masked: personal data, DA-001 M22)"
        else:
            exv = show_value(c, example.get(c["name"])) if example is not None else illustrative_value(c)
        L.append(f"| {i} | `{c['name']}` | {md(c['type'])} | {'NOT NULL' if c['not_null'] else 'null'} | "
                 f"{code(dflt) if dflt else ''} | {'yes' if c['name'] in pii else ''} | {md(exv)} |")
    L.append("")
    if example is None:
        L.append("*No DBT fixture leaves a row in this table; the example column shows the shape only and is not "
                 "checked against the table's triggers (DBE-001 §3.4).*")
        L.append("")
    if t["kind"] in ("r", "p", "m"):
        pk = constraint_list(t, "p")
        fks = constraint_list(t, "f")
        uqs = constraint_list(t, "u") + constraint_list(t, "x")
        chk = constraint_list(t, "c")
        idx = [i["def"].split(" USING ", 1)[-1] for i in (t["indexes"] or []) if not i["constraint"]]
        L.append(f"- **Primary key:** {code(pk[0]) if pk else 'none'}")
        L.append("- **Foreign keys:** " + ("; ".join(code(x) for x in fks) if fks else "none"))
        L.append("- **Unique and exclusion constraints:** " + ("; ".join(code(x) for x in uqs) if uqs else "none"))
        L.append("- **Other indexes:** " + ("; ".join(code(x) for x in idx) if idx else "none"))
        L.append(f"- **Check constraints:** {len(chk)} (see the DDL)")
        trg = sorted({g["function"] for g in (t["triggers"] or [])})
        L.append("- **Triggers (rules enforced in the database):** " + (", ".join(f"`{x}`" for x in trg) if trg else "none"))
        L.append("")
    return L


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--psql", required=True)
    ap.add_argument("--origin-dir", type=Path)
    ap.add_argument("--doc-version", required=True, help="front-matter version of the annexes, e.g. 0.2")
    ap.add_argument("--date", required=True, help="front-matter last_updated of the annexes, YYYY-MM-DD")
    a = ap.parse_args()

    cat = json.loads(run_psql(a.psql, (Path(__file__).parent / "catalogue.sql").read_text()))
    missing = unmarked_pii(cat)
    if missing:
        raise SystemExit("Columns named like personal data but without a 'PII:' comment (add them to a new "
                         "DDL file; DBT-006 R7): " + ", ".join(missing))
    da = parse_da001()
    ddlc = parse_ddl_comments()
    origin = origin_map(a.origin_dir)
    examples = example_rows(a.psql, cat)
    da_roots = {root_of(n.split(".", 1)[1]) for n in da}
    cat_names = {f"{t['schema']}.{t['name']}" for t in cat}

    index_rows = []
    counts = {"tables": 0, "views": 0, "columns": 0, "examples": 0, "illustrative": 0,
              "purpose_da": 0, "purpose_override": 0, "purpose_comment": 0, "purpose_ddl": 0,
              "purpose_pattern": 0, "not_in_da": [], "tm_differs": [], "no_rls": [],
              "cls": {}, "ret": {}, "aud": {}, "tm": {}, "unexplained": []}
    covered = {s_ for g in GROUPS.values() for s_ in g[2]}
    missing_schema = sorted({t["schema"] for t in cat} - covered)
    if missing_schema:
        raise SystemExit(f"schemas not in any annex group: {missing_schema}")

    # Pass 1: each table's own classification and retention class.  Pass 2: a child table
    # (history, closure, version, attempt) takes its parent's retention class and the stricter
    # of the two classifications (rules C6, R5).
    by_name = {f"{t['schema']}.{t['name']}": t for t in cat}
    final_cls = {n: classification(t, time_model(t)[0]) for n, t in by_name.items()}
    final_ret = {n: retention(t, time_model(t)[0]) for n, t in by_name.items()}

    def parent_of(n: str) -> str | None:
        schema, name = n.split(".", 1)
        cur = name
        while True:
            for suf in CHILD_SUFFIXES + ("_business", "_delivery"):
                if cur.endswith(suf):
                    cur = cur[: -len(suf)]
                    break
            else:
                return None
            if f"{schema}.{cur}" in by_name and f"{schema}.{cur}" != n:
                return f"{schema}.{cur}"

    def top_parent(n: str) -> str | None:
        p, seen = parent_of(n), set()
        while p and parent_of(p) and p not in seen:
            seen.add(p)
            p = parent_of(p)
        return p

    for n, t in by_name.items():
        if not has_col(t, "tenant_id") or not t["name"].endswith(CHILD_SUFFIXES):
            continue
        par = top_parent(n)
        if par is None or not has_col(by_name[par], "tenant_id"):
            continue
        pc, pr = final_cls[par][0], final_ret[par][0]
        if CLS_ORDER[pc] > CLS_ORDER[final_cls[n][0]]:
            final_cls[n] = (pc, f"stricter class of its parent `{par}` (rule C6)")
        if pr != final_ret[n][0]:
            final_ret[n] = (pr, f"retention class of its parent `{par}` (rule R5)")

    for gid, (slug, title, schemas) in GROUPS.items():
        body: list[str] = []
        for schema in schemas:
            tabs = [t for t in cat if t["schema"] == schema]
            body += [f"## {schema}", ""]
            for t in tabs:
                full = f"{t['schema']}.{t['name']}"
                tm, tm_src = time_model(t)
                tm_note = ""
                if tm == "M3" and not t["name"].endswith("_transition") and full in da:
                    tm, tm_src = da_code(da[full][1]).split()[0], f"DA-001 §{da[full][2]}; product-level table without tenant column (M3)"
                elif tm == "CHILD":
                    tm = da_code(da[full][1]).split()[0] if full in da else "MU"
                elif full in da and tm != "M3":
                    want = da_code(da[full][1]).split()
                    has_bt_versions = f"{full}_version" in cat_names
                    if tm in want:
                        pass
                    elif tm in ("IO", "LOG") and set(want) & {"IO", "LOG"}:
                        tm, tm_src = [w for w in want if w in ("IO", "LOG")][0], tm_src + "; IO / LOG split as DA-001"
                    elif "BT" in want and has_bt_versions:
                        tm, tm_src = "BT", f"anchor of a bi-temporal entity; versions in `{full}_version` (DA-001 §3.1)"
                    elif "VR" in want and tm == "SM":
                        tm, tm_src = "VR", tm_src + "; a version with a state-machine status"
                    else:
                        tm_note = f"; DA-001 §{da[full][2]} says {md(da[full][1])} — see DBE-001 §7"
                        counts["tm_differs"].append(f"{full}: DA-001 {' '.join(want)}, as built {tm}")
                cls, cls_src = final_cls[full]
                ret, ret_src = final_ret[full]
                aud, aud_src = audit_rule(t, tm, cls)
                base = base_of(t["name"])
                if full in da:
                    purpose, psrc = da[full][0], f"DA-001 §{da[full][2]}"
                    counts["purpose_da"] += 1
                elif full in PURPOSE_OVERRIDE:
                    purpose, psrc = PURPOSE_OVERRIDE[full], "written for DBE-001 from the DDL"
                    counts["purpose_override"] += 1
                elif t["comment"]:
                    purpose, psrc = md(t["comment"]), "table comment in the DDL"
                    counts["purpose_comment"] += 1
                elif full in ddlc:
                    purpose, psrc = md(ddlc[full][0]), f"comment above the table in {ddlc[full][1]}"
                    counts["purpose_ddl"] += 1
                else:
                    counts["purpose_pattern"] += 1
                    psrc = "table family (DBE-001 §3.3)"
                    m2 = re.match(r"(.+)_(business|delivery)_(history|transition)$", t["name"])
                    bname = f"`{t['schema']}.{base}`" if base else None
                    if m2:
                        what = "business state" if m2.group(2) == "business" else "delivery state"
                        obj = f"`{t['schema']}.{m2.group(1)}`"
                        purpose = (f"One row per accepted move of the {what} of {obj} (M14), written only by the state-machine trigger"
                                   if m2.group(3) == "history" else f"Allowed moves of the {what} of {obj} (M14)")
                    elif t["name"].endswith("_history"):
                        purpose = f"One row per accepted state move of {bname} (M14), written only by the state-machine trigger"
                    elif t["name"].endswith("_closure"):
                        purpose = f"End and retract marker rows (D-76) for the bi-temporal rows of {bname}"
                    elif t["name"].endswith("_transition"):
                        purpose = f"Allowed state moves of {bname} (M14)"
                    elif t["name"].endswith("_version"):
                        purpose = f"Versions of {bname} (anchor and versions, DA-001 §3.1)"
                    elif t["name"] == "load_run":
                        purpose = f"Load runs of the `{schema}` schema: provider, file, adapter version and checksum for every loaded row (M9, DA-001 §3.3)"
                    else:
                        purpose = "**Not described** in DA-001 §4 or the DDL (DBE-001 §8)"
                        counts["unexplained"].append(full)
                if full not in da and root_of(t["name"]) not in da_roots and t["name"] != "load_run":
                    counts["not_in_da"].append(full)
                if t["kind"] in ("r", "p") and has_col(t, "tenant_id") and not (t["rls"] and t["rls_forced"]):
                    counts["no_rls"].append(full)
                if t["kind"] == "v":
                    tenant = "view over tenant tables (row-level security of the base tables applies)"
                elif t["kind"] == "m":
                    tenant = "materialized view: no row-level security; application roles may not read it"
                elif has_col(t, "tenant_id"):
                    pk = constraint_list(t, "p")
                    first = pk and re.match(r"PRIMARY KEY \(tenant_id\b", pk[0])
                    tenant = ("`tenant_id`, first column of the primary key; " if first else "`tenant_id` column; ") + \
                             ("RLS enabled and forced" if t["rls"] and t["rls_forced"] else "**RLS not forced**")
                elif full == "platform.tenant":
                    tenant = "is the tenant register (one row per AMC); the only table without RLS"
                else:
                    tenant = "no tenant column — " + NO_TENANT_OK
                part = (f"{t['partition_key']}; {t['partitions']} partitions in the reference database after the DBT run (partition plan: DBE-002, Step 19)"
                        if t["partition_key"] else "not partitioned")
                ex = examples.get(full)
                info = [
                    ("Purpose", f"{purpose} *(source: {psrc})*"),
                    ("First created in", origin.get(full, "—")),
                    ("Time model", f"{tm} *({tm_src}{tm_note})*"),
                    ("Tenant ownership", tenant),
                    ("Effective date", effective_date(t)),
                    ("Data classification", f"{cls} *({cls_src})*"),
                    ("Retention class", f"{ret} — period **[VAL — REG-001]** *({ret_src})*"),
                    ("Audit rule", f"{aud} *({aud_src})*"),
                    ("Partitioning", part),
                ]
                body += render_table(t, info, ex)
                counts["views" if t["kind"] in ("v", "m") else "tables"] += 1
                counts["columns"] += len(t["columns"] or [])
                counts["examples" if ex is not None else "illustrative"] += 1
                for key, val in (("cls", cls), ("ret", ret), ("aud", aud), ("tm", tm)):
                    counts[key][val] = counts[key].get(val, 0) + 1
                index_rows.append((gid, slug, full, t["kind"], tm, cls, ret, aud,
                                   len(t["columns"] or []), "fixture" if ex is not None else "illustrative"))
        head = [
            "---",
            f"id: DBE-001-{gid}",
            f"title: Data dictionary annex {gid} — {title}",
            "status: Draft",
            f"version: {a.doc_version}",
            "owner: Data Architect",
            "approver: Project owner (interim ARB)",
            "work_package: WP4",
            f"last_updated: {a.date}",
            "---",
            "",
            f"# DBE-001-{gid} — Data dictionary: {title}",
            "",
            f"Annex of [DBE-001](DBE-001_data_dictionary.md). **Generated** from the PostgreSQL catalogue of the "
            "reference database (every `database/ddl/*.sql` applied, every `database/tests/*.sql` run) by "
            "[`tools/dbe001_generate.py`](tools/dbe001_generate.py); do not edit by hand — change the DDL or the "
            "rules in DBE-001 §4 and generate again. Rules (C…, R…, U…, T…) are DBE-001 §4. Retention periods are "
            "**[VAL — REG-001, Step 25]**. Everything here is **[DES]** unless labelled otherwise.",
            "",
            "Schemas: " + ", ".join(f"[`{s}`](#{s})" for s in schemas) + ".",
            "",
        ]
        (OUT / f"DBE-001-{gid}_{slug}.md").write_text("\n".join(head + body).rstrip() + "\n", encoding="utf-8")

    print("INDEX")
    for gid, slug, full, kind, tm, cls, ret, aud, ncol, exs in index_rows:
        anchor = re.sub(r"[^a-z0-9_ -]", "", full.lower()).replace(" ", "-").replace(".", "")
        kname = {"v": "view", "m": "mat. view", "p": "partitioned"}.get(kind, "table")
        print(f"| [`{full}`](DBE-001-{gid}_{slug}.md#{anchor}) | {kname} | {tm} | {cls} | {ret} | {aud} | {ncol} | {exs} |")
    print("COUNTS")
    print(json.dumps(counts, indent=1, sort_keys=True))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
