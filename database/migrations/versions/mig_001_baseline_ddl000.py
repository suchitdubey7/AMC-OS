"""MIG-001: baseline — apply DDL-000 as frozen in Step 18 (core schema v0.9 (23 schemas, roles, RLS helper, first tables)).

Migration ID: MIG-001 (GOV-001 register; DBE-003 §3).  Part of the frozen baseline MIG-001 … MIG-006,
which reproduces the reference DDL files DDL-000 … DDL-005 exactly (DA-001 M19).  The file is run
unchanged; its SHA-256 is pinned below, so an edited file stops the upgrade (rule MG-2).
"""
from ddl_runner import apply_frozen_ddl, baseline_downgrade

revision = "mig_001"
down_revision = None
branch_labels = None
depends_on = None

DDL_FILE = "DDL-000_core_schema_v0.9.sql"
DDL_SHA256 = "157a70d609fad66998a5cb27df938b16822e6e1a80abeea60439d032c25a908e"


def upgrade() -> None:
    apply_frozen_ddl(DDL_FILE, DDL_SHA256)


def downgrade() -> None:
    baseline_downgrade("MIG-001")
