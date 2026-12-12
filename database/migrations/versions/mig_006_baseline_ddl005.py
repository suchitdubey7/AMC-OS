"""MIG-006: baseline — apply DDL-005 as frozen in Step 18 (Step 16e: distribution, finance, analytics, ai).

Migration ID: MIG-006 (GOV-001 register; DBE-003 §3).  Part of the frozen baseline MIG-001 … MIG-006,
which reproduces the reference DDL files DDL-000 … DDL-005 exactly (DA-001 M19).  The file is run
unchanged; its SHA-256 is pinned below, so an edited file stops the upgrade (rule MG-2).
"""
from ddl_runner import apply_frozen_ddl, baseline_downgrade

revision = "mig_006"
down_revision = 'mig_005'
branch_labels = None
depends_on = None

DDL_FILE = "DDL-005_step16e_distribution_finance_analytics_ai.sql"
DDL_SHA256 = "fb7fe26cf346bf9291ce1eb5538e240e9b6f309b249556de80722d6313b350ee"


def upgrade() -> None:
    apply_frozen_ddl(DDL_FILE, DDL_SHA256)


def downgrade() -> None:
    baseline_downgrade("MIG-006")
