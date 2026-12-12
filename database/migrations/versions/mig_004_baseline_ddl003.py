"""MIG-004: baseline — apply DDL-003 as frozen in Step 18 (Step 16c: compliance, risk, accounting, valuation, nav).

Migration ID: MIG-004 (GOV-001 register; DBE-003 §3).  Part of the frozen baseline MIG-001 … MIG-006,
which reproduces the reference DDL files DDL-000 … DDL-005 exactly (DA-001 M19).  The file is run
unchanged; its SHA-256 is pinned below, so an edited file stops the upgrade (rule MG-2).
"""
from ddl_runner import apply_frozen_ddl, baseline_downgrade

revision = "mig_004"
down_revision = 'mig_003'
branch_labels = None
depends_on = None

DDL_FILE = "DDL-003_step16c_compliance_risk_accounting_valuation_nav.sql"
DDL_SHA256 = "af794f0ab228427d91be7e8d1cc4b45360a6d896b8541bf91f2606eae439e516"


def upgrade() -> None:
    apply_frozen_ddl(DDL_FILE, DDL_SHA256)


def downgrade() -> None:
    baseline_downgrade("MIG-004")
