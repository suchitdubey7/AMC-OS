"""MIG-002: baseline — apply DDL-001 as frozen in Step 18 (Step 16a: shared building blocks, numeric widening, platform, identity, audit, master).

Migration ID: MIG-002 (GOV-001 register; DBE-003 §3).  Part of the frozen baseline MIG-001 … MIG-006,
which reproduces the reference DDL files DDL-000 … DDL-005 exactly (DA-001 M19).  The file is run
unchanged; its SHA-256 is pinned below, so an edited file stops the upgrade (rule MG-2).
"""
from ddl_runner import apply_frozen_ddl, baseline_downgrade

revision = "mig_002"
down_revision = 'mig_001'
branch_labels = None
depends_on = None

DDL_FILE = "DDL-001_step16a_foundation_platform_identity_audit_master.sql"
DDL_SHA256 = "600a9f8edf86be96246cceb14ecc2b0fd95965761d0e68670b92cba456fb3138"


def upgrade() -> None:
    apply_frozen_ddl(DDL_FILE, DDL_SHA256)


def downgrade() -> None:
    baseline_downgrade("MIG-002")
