"""MIG-007: personal-data column comments (DDL-006; DBE-001 §8 G5).

Migration ID: MIG-007 (GOV-001 register; DBE-003 §3).  First revision after the frozen baseline.
Upgrade applies the reference file DDL-006 unchanged (its SHA-256 is pinned, rule MG-2).
Downgrade removes the 36 comments again (rule MG-5); no column had a comment before DDL-006.
"""
from ddl_runner import apply_frozen_ddl, execute_raw

revision = "mig_007"
down_revision = "mig_006"
branch_labels = None
depends_on = None

DDL_FILE = "DDL-006_step18_pii_column_comments.sql"
DDL_SHA256 = "f33a7c9ab9765d172c73f6e2882829910bd6e8c33e5bb59848a08d78c90d132a"

DOWNGRADE_SQL = """
COMMENT ON COLUMN audit.audit_event.client_ip IS NULL;
COMMENT ON COLUMN distribution.distributor.arn IS NULL;
COMMENT ON COLUMN distribution.distributor.name IS NULL;
COMMENT ON COLUMN distribution.distributor.pan_ciphertext IS NULL;
COMMENT ON COLUMN distribution.distributor.pan_hmac IS NULL;
COMMENT ON COLUMN distribution.distributor.pan_last4 IS NULL;
COMMENT ON COLUMN distribution.euin.euin IS NULL;
COMMENT ON COLUMN distribution.euin.holder_name_ciphertext IS NULL;
COMMENT ON COLUMN distribution.euin_closure.euin IS NULL;
COMMENT ON COLUMN distribution.external_identifier.value IS NULL;
COMMENT ON COLUMN distribution.opportunity.prospect_name IS NULL;
COMMENT ON COLUMN identity.app_user.display_name IS NULL;
COMMENT ON COLUMN identity.app_user.email IS NULL;
COMMENT ON COLUMN identity.app_user.external_subject IS NULL;
COMMENT ON COLUMN identity.session.client_ip IS NULL;
COMMENT ON COLUMN investor.bank_account_version.account_hmac IS NULL;
COMMENT ON COLUMN investor.bank_account_version.account_last4 IS NULL;
COMMENT ON COLUMN investor.bank_account_version.account_number_ciphertext IS NULL;
COMMENT ON COLUMN investor.bank_account_version.ifsc IS NULL;
COMMENT ON COLUMN investor.folio.folio_number IS NULL;
COMMENT ON COLUMN investor.investor.pan_ciphertext IS NULL;
COMMENT ON COLUMN investor.investor.pan_hmac IS NULL;
COMMENT ON COLUMN investor.investor.pan_last4 IS NULL;
COMMENT ON COLUMN investor.investor_txn.arn IS NULL;
COMMENT ON COLUMN investor.investor_txn.euin IS NULL;
COMMENT ON COLUMN investor.investor_version.birth_or_incorporation_ciphertext IS NULL;
COMMENT ON COLUMN investor.investor_version.ckyc_number_ciphertext IS NULL;
COMMENT ON COLUMN investor.investor_version.contact_ciphertext IS NULL;
COMMENT ON COLUMN investor.investor_version.fatca_reportable IS NULL;
COMMENT ON COLUMN investor.investor_version.name_ciphertext IS NULL;
COMMENT ON COLUMN investor.investor_version.residency IS NULL;
COMMENT ON COLUMN investor.investor_version.tax_status IS NULL;
COMMENT ON COLUMN investor.nominee.guardian_name_ciphertext IS NULL;
COMMENT ON COLUMN investor.nominee.name_ciphertext IS NULL;
COMMENT ON COLUMN investor.sip_registration.arn IS NULL;
COMMENT ON COLUMN platform.notification_channel.address IS NULL;
"""


def upgrade() -> None:
    apply_frozen_ddl(DDL_FILE, DDL_SHA256)


def downgrade() -> None:
    execute_raw(DOWNGRADE_SQL)
