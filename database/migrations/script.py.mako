"""${message}

Migration ID: MIG-nnn (GOV-001 register; DBE-003 §3).  Revision ${up_revision}, after ${down_revision | comma,n}.
Rules (DBE-003 §3): a matching reference DDL file DDL-nnn is added in database/ddl in the same
change (MG-1); the schema-diff check must pass (MG-4); a downgrade is written and tested (MG-5);
the revision ends with platform.apply_tenant_rls() when it adds tables (DA-001 M19).
"""
from ddl_runner import execute_raw  # noqa: F401

revision = ${repr(up_revision)}
down_revision = ${repr(down_revision)}
branch_labels = ${repr(branch_labels)}
depends_on = ${repr(depends_on)}


def upgrade() -> None:
    ${upgrades if upgrades else "raise NotImplementedError"}


def downgrade() -> None:
    ${downgrades if downgrades else "raise NotImplementedError"}
