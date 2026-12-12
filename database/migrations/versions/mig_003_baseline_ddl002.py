"""MIG-003: baseline — apply DDL-002 as frozen in Step 18 (Step 16b: product, investment, portfolio, trading, execution, settlement).

Migration ID: MIG-003 (GOV-001 register; DBE-003 §3).  Part of the frozen baseline MIG-001 … MIG-006,
which reproduces the reference DDL files DDL-000 … DDL-005 exactly (DA-001 M19).  The file is run
unchanged; its SHA-256 is pinned below, so an edited file stops the upgrade (rule MG-2).
"""
from ddl_runner import apply_frozen_ddl, baseline_downgrade

revision = "mig_003"
down_revision = 'mig_002'
branch_labels = None
depends_on = None

DDL_FILE = "DDL-002_step16b_product_investment_portfolio_trading_execution_settlement.sql"
DDL_SHA256 = "5b851b3afa5b9ec73d7cec32a5c36b0e440b28cafbe1d784846cb1f7692d5768"


def upgrade() -> None:
    apply_frozen_ddl(DDL_FILE, DDL_SHA256)


def downgrade() -> None:
    baseline_downgrade("MIG-003")
