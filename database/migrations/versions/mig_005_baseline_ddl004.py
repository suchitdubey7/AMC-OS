"""MIG-005: baseline — apply DDL-004 as frozen in Step 18 (Step 16d: operations, workflow, documents, investor).

Migration ID: MIG-005 (GOV-001 register; DBE-003 §3).  Part of the frozen baseline MIG-001 … MIG-006,
which reproduces the reference DDL files DDL-000 … DDL-005 exactly (DA-001 M19).  The file is run
unchanged; its SHA-256 is pinned below, so an edited file stops the upgrade (rule MG-2).
"""
from ddl_runner import apply_frozen_ddl, baseline_downgrade

revision = "mig_005"
down_revision = 'mig_004'
branch_labels = None
depends_on = None

DDL_FILE = "DDL-004_step16d_operations_workflow_documents_investor.sql"
DDL_SHA256 = "0bd62c422df41e6d50a477a551a52a875ced332e4b4cd04272ffc957bdc1e399"


def upgrade() -> None:
    apply_frozen_ddl(DDL_FILE, DDL_SHA256)


def downgrade() -> None:
    baseline_downgrade("MIG-005")
