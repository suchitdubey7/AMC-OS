-- =====================================================================
-- DDL-006  AMC OS - Step 18 DDL addition: personal-data column comments (status: Draft, WP4 / GOV-006 Step 18)
-- Target: PostgreSQL 16+.  Applied after DDL-000 v0.9 and DDL-001 ... DDL-005.
-- Tested on PostgreSQL 16.15.
-- Run as a superuser / migration owner:  psql -v ON_ERROR_STOP=1 -f <this file>
-- Alembic: applied by revision mig_007 (MIG-007), which also holds the reverse (DBE-003 §3).
--
-- What this file does (DBE-001 §8 G5, DBE-003 §6):
--   Marks every personal-data column with a column comment that starts with "PII".  The comment
--   is the single place that says a column holds personal data: the DBE-001 generator reads it
--   (instead of guessing from column names) and DBT-006 R7 checks that every column whose name
--   matches the DBE-001 rule C2 pattern carries it, so a new personal-data column cannot be
--   added without the mark.  Convention [DES]:  COMMENT ON COLUMN <s>.<t>.<c> IS 'PII: <why>'.
--   The list is the DBE-001 rule C2 list (36 columns), including the two columns G5 names
--   (distribution.external_identifier.value, platform.notification_channel.address).
--
-- What this file does NOT do: it changes no column, type, constraint, grant or row.  Masking and
-- encryption stay as DDL-000 ... DDL-005 built them (DA-001 M22; owner question Q106 for staff
-- IP addresses).  No column had a comment before this file, so nothing is overwritten.
-- =====================================================================

BEGIN;

DO $$
DECLARE n int;
BEGIN
  SELECT count(*) INTO n FROM pg_description d JOIN pg_class c ON c.oid = d.objoid
   WHERE d.classoid = 'pg_class'::regclass AND d.objsubid > 0
     AND c.relnamespace::regnamespace::text NOT IN ('pg_catalog','information_schema','public');
  IF n <> 0 THEN
    RAISE EXCEPTION 'DDL-006: % column comments already exist; this file expects none (it would overwrite them)', n;
  END IF;
END $$;

COMMENT ON COLUMN audit.audit_event.client_ip IS 'PII: IP address of a staff member; kept as a security record [DES], owner question Q106';
COMMENT ON COLUMN distribution.distributor.arn IS 'PII: registration number of a distributor or employee, who may be an individual';
COMMENT ON COLUMN distribution.distributor.name IS 'PII: name of a distributor, who may be an individual';
COMMENT ON COLUMN distribution.distributor.pan_ciphertext IS 'PII: encrypted with the tenant data key';
COMMENT ON COLUMN distribution.distributor.pan_hmac IS 'PII: keyed hash used for search';
COMMENT ON COLUMN distribution.distributor.pan_last4 IS 'PII: last four characters, shown to identify the record';
COMMENT ON COLUMN distribution.euin.euin IS 'PII: registration number of a distributor or employee, who may be an individual';
COMMENT ON COLUMN distribution.euin.holder_name_ciphertext IS 'PII: encrypted with the tenant data key';
COMMENT ON COLUMN distribution.euin_closure.euin IS 'PII: registration number of a distributor or employee, who may be an individual';
COMMENT ON COLUMN distribution.external_identifier.value IS 'PII: outside code of a distributor, who may be an individual (DBE-001 G5)';
COMMENT ON COLUMN distribution.opportunity.prospect_name IS 'PII: name of a prospect, who may be an individual';
COMMENT ON COLUMN identity.app_user.display_name IS 'PII: identity of a staff user';
COMMENT ON COLUMN identity.app_user.email IS 'PII: identity of a staff user';
COMMENT ON COLUMN identity.app_user.external_subject IS 'PII: identity of a staff user';
COMMENT ON COLUMN identity.session.client_ip IS 'PII: IP address of a staff member; kept as a security record [DES], owner question Q106';
COMMENT ON COLUMN investor.bank_account_version.account_hmac IS 'PII: keyed hash used for search';
COMMENT ON COLUMN investor.bank_account_version.account_last4 IS 'PII: last four characters, shown to identify the record';
COMMENT ON COLUMN investor.bank_account_version.account_number_ciphertext IS 'PII: encrypted with the tenant data key';
COMMENT ON COLUMN investor.bank_account_version.ifsc IS 'PII: investor attribute';
COMMENT ON COLUMN investor.folio.folio_number IS 'PII: investor attribute';
COMMENT ON COLUMN investor.investor.pan_ciphertext IS 'PII: encrypted with the tenant data key';
COMMENT ON COLUMN investor.investor.pan_hmac IS 'PII: keyed hash used for search';
COMMENT ON COLUMN investor.investor.pan_last4 IS 'PII: last four characters, shown to identify the record';
COMMENT ON COLUMN investor.investor_txn.arn IS 'PII: registration number of a distributor or employee, who may be an individual';
COMMENT ON COLUMN investor.investor_txn.euin IS 'PII: registration number of a distributor or employee, who may be an individual';
COMMENT ON COLUMN investor.investor_version.birth_or_incorporation_ciphertext IS 'PII: encrypted with the tenant data key';
COMMENT ON COLUMN investor.investor_version.ckyc_number_ciphertext IS 'PII: encrypted with the tenant data key';
COMMENT ON COLUMN investor.investor_version.contact_ciphertext IS 'PII: encrypted with the tenant data key';
COMMENT ON COLUMN investor.investor_version.fatca_reportable IS 'PII: investor attribute';
COMMENT ON COLUMN investor.investor_version.name_ciphertext IS 'PII: encrypted with the tenant data key';
COMMENT ON COLUMN investor.investor_version.residency IS 'PII: investor attribute';
COMMENT ON COLUMN investor.investor_version.tax_status IS 'PII: investor attribute';
COMMENT ON COLUMN investor.nominee.guardian_name_ciphertext IS 'PII: encrypted with the tenant data key';
COMMENT ON COLUMN investor.nominee.name_ciphertext IS 'PII: encrypted with the tenant data key';
COMMENT ON COLUMN investor.sip_registration.arn IS 'PII: registration number of a distributor or employee, who may be an individual';
COMMENT ON COLUMN platform.notification_channel.address IS 'PII: address may be a person''s own mailbox; DA-001 §4.1 intends role mailboxes (DBE-001 G5)';

COMMIT;

-- End of DDL-006.
