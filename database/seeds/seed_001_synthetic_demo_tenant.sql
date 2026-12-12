-- =====================================================================
-- Seed 001  AMC OS - synthetic demonstration tenant (status: Draft, WP4 / GOV-006 Step 18; DBE-003 §7)
-- Target: a NON-PRODUCTION database built by `alembic upgrade head` (or by the reference DDL).
-- Run as the migration owner, saying on purpose that the target is not production:
--   psql -v ON_ERROR_STOP=1 -v seed_non_production=yes -f database/seeds/seed_001_synthetic_demo_tenant.sql
--
-- What it loads (all invented, GOV-003 §5 - no real person, AMC, scheme or account):
--   * one non-production cell DEMO-CELL-1 (shared shape, region ap-south-1 as ADR-0018);
--   * one tenant DEMO_AMC "Demo AMC (synthetic data)", ACTIVE in that cell;
--   * currency INR with 2 minor-unit digits (ISO 4217 list, maintained by SIX:
--     https://www.six-group.com/en/products-services/financial-information/data-standards.html;
--     source not opened in Step 18) [IND];
--   * four users of the demo tenant: an administrator, a fund manager, a fund accountant (all
--     people, provisioned MANUAL, e-mail addresses in the reserved domain demo-amc.example,
--     RFC 2606) and one service identity.
-- What it does NOT load: role grants, schemes, securities, prices, calendars, configuration values
-- or any rule.  Those need approvals (maker-checker) and business facts only the AMC can give; a
-- seed must not invent them (AGENTS.md §3.3).  Test fixtures stay in database/tests.
--
-- Safe to run twice: every insert is skipped if the row is already there.  It refuses to run unless
-- the caller passes -v seed_non_production=yes, and always on a database that has a PRODUCTION cell
-- (synthetic data must never reach production, DBE-003 §7, rule S2).
-- =====================================================================
\set ON_ERROR_STOP on
\if :{?seed_non_production}
\else
\set seed_non_production no
\endif
BEGIN;
SELECT set_config('amcos.seed_non_production', :'seed_non_production', true) \gset

DO $$
BEGIN
  IF current_setting('amcos.seed_non_production', true) IS DISTINCT FROM 'yes' THEN
    RAISE EXCEPTION 'SEED_REFUSED: pass -v seed_non_production=yes to confirm that this database is not a production database';
  END IF;
  IF EXISTS (SELECT 1 FROM platform.cell WHERE cell_kind = 'PRODUCTION') THEN
    RAISE EXCEPTION 'SEED_REFUSED: this database has a PRODUCTION cell; synthetic seed data is for non-production databases only';
  END IF;
END $$;

INSERT INTO platform.cell (cell_id, cell_code, cell_kind, cell_shape, region) VALUES
 ('dec00000-0000-0000-0000-000000000001', 'DEMO-CELL-1', 'NON_PRODUCTION', 'SHARED', 'ap-south-1')
ON CONFLICT DO NOTHING;

INSERT INTO platform.tenant (tenant_id, tenant_code, legal_name, kms_key_ref, status, cell_id) VALUES
 ('dec00000-0000-0000-0000-0000000000a1', 'DEMO_AMC', 'Demo AMC (synthetic data)', 'kms/demo-synthetic', 'ACTIVE',
  'dec00000-0000-0000-0000-000000000001')
ON CONFLICT DO NOTHING;

INSERT INTO master.currency VALUES ('INR', 2) ON CONFLICT DO NOTHING;

-- Tenant rows are written as the application role inside the tenant, as the application would.
SET LOCAL ROLE amc_app;
SET LOCAL app.tenant_id = 'dec00000-0000-0000-0000-0000000000a1';
INSERT INTO identity.app_user (tenant_id, user_id, external_subject, email, display_name, is_service_identity) VALUES
 ('dec00000-0000-0000-0000-0000000000a1', 'dec00000-0000-0000-0000-000000000101', 'demo-sub-admin',
  'admin@demo-amc.example', 'Demo Administrator', false),
 ('dec00000-0000-0000-0000-0000000000a1', 'dec00000-0000-0000-0000-000000000102', 'demo-sub-fm',
  'fund.manager@demo-amc.example', 'Demo Fund Manager', false),
 ('dec00000-0000-0000-0000-0000000000a1', 'dec00000-0000-0000-0000-000000000103', 'demo-sub-fa',
  'fund.accountant@demo-amc.example', 'Demo Fund Accountant', false),
 ('dec00000-0000-0000-0000-0000000000a1', 'dec00000-0000-0000-0000-000000000109', 'demo-svc-worker',
  'worker@demo-amc.example', 'Demo Service Worker', true)
ON CONFLICT DO NOTHING;
RESET ROLE;

-- Check what is there (fails the run if a row is missing).
DO $$
DECLARE n int;
BEGIN
  SELECT count(*) INTO n FROM identity.app_user WHERE tenant_id = 'dec00000-0000-0000-0000-0000000000a1'
     AND user_id IN ('dec00000-0000-0000-0000-000000000101','dec00000-0000-0000-0000-000000000102',
                     'dec00000-0000-0000-0000-000000000103','dec00000-0000-0000-0000-000000000109');
  IF n <> 4 THEN RAISE EXCEPTION 'SEED_CHECK: expected 4 demo users, found %', n; END IF;
  IF NOT EXISTS (SELECT 1 FROM platform.tenant WHERE tenant_code = 'DEMO_AMC' AND status = 'ACTIVE') THEN
    RAISE EXCEPTION 'SEED_CHECK: demo tenant missing or not ACTIVE';
  END IF;
END $$;

COMMIT;
\echo 'Seed 001 loaded.'
-- End of seed 001.
