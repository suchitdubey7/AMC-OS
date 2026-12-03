-- =====================================================================
-- DBT-004  AMC OS - Step 16d database tests (status: Draft, WP4 / GOV-006 Step 16, part d)
-- Run after every file in database/ddl and after DBT-000 ... DBT-003 (it reuses their tenants,
-- users, scheme, plan, security and decision):
--   psql -v ON_ERROR_STOP=1 -f DBT-004_step16d_tests.sql
-- Every test prints PASS or raises an exception (which stops the run).
-- Rule numbers (M5, M7, M12, M14 ...) are DA-001 §1 modelling rules; BT-n are DDL-001 §00.
-- Users (DBT-000 / DBT-001): ...0001 fund accountant, ...0002 head of fund accounting,
-- ...0004 compliance officer, ...0005 operations manager (added here; all people), ...0009 service
-- identity (AI agent / worker).  ...0003 is DISABLED by DBT-001.  IDs of this file start with d4.
-- =====================================================================
\set QUIET on
CREATE OR REPLACE FUNCTION pg_temp.ok(msg text) RETURNS void LANGUAGE plpgsql AS $$
BEGIN RAISE NOTICE 'PASS  %', msg; END $$;

CREATE OR REPLACE FUNCTION pg_temp.as_a(p_user text DEFAULT '10000000-0000-0000-0000-000000000002') RETURNS void
LANGUAGE plpgsql AS $$
BEGIN
  PERFORM set_config('app.tenant_id', '00000000-0000-0000-0000-00000000000a', true);
  PERFORM set_config('app.user_id', p_user, true);
  PERFORM set_config('app.transition_cause', '', true);
END $$;

-- Runs p_sql (and then every deferred check); PASS only if it fails with SQLSTATE p_state and,
-- when given, a message starting with p_msg.  The statement's effects are rolled back.
CREATE OR REPLACE FUNCTION pg_temp.expect_fail(p_label text, p_sql text, p_state text, p_msg text DEFAULT NULL) RETURNS void
LANGUAGE plpgsql AS $$
BEGIN
  BEGIN
    EXECUTE p_sql;
    SET CONSTRAINTS ALL IMMEDIATE;
    RAISE EXCEPTION 'NO_ERROR';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'NO_ERROR' THEN
      RAISE EXCEPTION '% FAIL: statement was accepted', p_label;
    END IF;
    IF SQLSTATE <> p_state OR (p_msg IS NOT NULL AND SQLERRM NOT LIKE p_msg || '%') THEN
      RAISE EXCEPTION '% FAIL: expected % %, got % %', p_label, p_state, coalesce(p_msg, ''), SQLSTATE, SQLERRM;
    END IF;
  END;
  SET CONSTRAINTS ALL DEFERRED;
  PERFORM pg_temp.ok(p_label);
END $$;

-- =====================================================================
-- C  Catalogue checks (run as migration owner)
-- =====================================================================
DO $$
DECLARE n int; v text;
BEGIN
  -- M7 / BT: every version table of part d has the three bi-temporal triggers and an insert-only
  -- closure table the application cannot update.
  SELECT count(*), string_agg(s.nspname || '.' || k.relname, ', ') INTO n, v
    FROM pg_class k JOIN pg_namespace s ON s.oid = k.relnamespace
   WHERE k.relkind = 'r' AND s.nspname IN ('workflow','operations','documents','investor')
     AND EXISTS (SELECT 1 FROM pg_attribute a WHERE a.attrelid = k.oid AND a.attname = 'superseded_at' AND NOT a.attisdropped)
     AND ((SELECT count(*) FROM pg_trigger t WHERE t.tgrelid = k.oid AND t.tgname IN ('bt_stamp','bt_supersede','bt_guard')) <> 3
          OR to_regclass(format('%I.%I', s.nspname, k.relname || '_closure')) IS NULL
          OR has_table_privilege('amc_app', format('%I.%I', s.nspname, k.relname || '_closure'), 'UPDATE'));
  IF n <> 0 THEN RAISE EXCEPTION 'C1 FAIL: version tables without the BT triggers or a closed closure table: %', v; END IF;
  SELECT count(*), string_agg(s.nspname || '.' || k.relname, ', ' ORDER BY 1) INTO n, v
    FROM pg_class k JOIN pg_namespace s ON s.oid = k.relnamespace
   WHERE k.relkind = 'r' AND s.nspname IN ('workflow','operations','documents','investor')
     AND EXISTS (SELECT 1 FROM pg_attribute a WHERE a.attrelid = k.oid AND a.attname = 'superseded_at' AND NOT a.attisdropped);
  IF n <> 10 THEN RAISE EXCEPTION 'C1 FAIL: expected 10 version tables in part d, found % (%)', n, v; END IF;
  PERFORM pg_temp.ok('C1 all 10 version tables of part d have the BT triggers and an insert-only closure table');
END $$;

DO $$
DECLARE n int; v text;
BEGIN
  -- M14: every transition table has exactly one or more (NEW) rows (only where a mirrored record may
  -- be loaded in a later state: investor.mandate) and is read-only for the application.
  SELECT count(*), string_agg(s.nspname || '.' || k.relname, ', ') INTO n, v
    FROM pg_class k JOIN pg_namespace s ON s.oid = k.relnamespace
   WHERE k.relkind = 'r' AND s.nspname IN ('workflow','operations','documents','investor')
     AND k.relname LIKE '%\_transition'
     AND (has_table_privilege('amc_app', k.oid, 'INSERT') OR has_table_privilege('amc_app', k.oid, 'UPDATE'));
  IF n <> 0 THEN RAISE EXCEPTION 'C2 FAIL: transition tables writable by amc_app: %', v; END IF;
  FOR v IN SELECT format('%I.%I', s.nspname, k.relname) FROM pg_class k JOIN pg_namespace s ON s.oid = k.relnamespace
            WHERE k.relkind = 'r' AND s.nspname IN ('workflow','operations','documents','investor') AND k.relname LIKE '%\_transition'
  LOOP
    EXECUTE format('SELECT count(*) FROM %s WHERE from_state = ''(NEW)'' AND cause = ''CREATE''', v) INTO n;
    IF n <> 1 AND v <> 'investor.mandate_transition' THEN RAISE EXCEPTION 'C2 FAIL: % has % initial-state rows, expected 1', v, n; END IF;
  END LOOP;
  SELECT count(*) INTO n FROM pg_class k JOIN pg_namespace s ON s.oid = k.relnamespace
   WHERE k.relkind = 'r' AND s.nspname IN ('workflow','operations','documents','investor') AND k.relname LIKE '%\_transition';
  IF n <> 29 THEN RAISE EXCEPTION 'C2 FAIL: expected 29 transition tables in part d, found %', n; END IF;
  PERFORM pg_temp.ok('C2 all 29 transition tables of part d: initial states as listed, read-only for the application');
END $$;

DO $$
DECLARE n int; v text;
BEGIN
  -- M6: no "effective" column; M5: amounts at least numeric(24,4), units numeric(24,6); no float or money.
  SELECT count(*), string_agg(table_schema || '.' || table_name, ', ') INTO n, v
    FROM information_schema.columns
   WHERE table_schema IN ('workflow','operations','documents','investor') AND column_name = 'effective';
  IF n <> 0 THEN RAISE EXCEPTION 'C3 FAIL: effective columns left: %', v; END IF;
  SELECT count(*), string_agg(table_schema || '.' || table_name || '.' || column_name || '=' || numeric_precision || ',' || numeric_scale, ', ')
    INTO n, v
    FROM information_schema.columns
   WHERE table_schema IN ('workflow','operations','documents','investor') AND data_type = 'numeric'
     AND ((column_name ~ '(amount|_value$|net_amount|gross_amount|stamp_duty|exit_load|^tds$)' AND column_name !~ '(our_value|their_value|difference|expected_value|actual_value)'
           AND (numeric_scale <> 4 OR numeric_precision < 24))
       OR (column_name ~ '(units|quantity)' AND (numeric_scale <> 6 OR numeric_precision < 24)));
  IF n <> 0 THEN RAISE EXCEPTION 'C3 FAIL: columns below the M5 minimum: %', v; END IF;
  SELECT count(*) INTO n FROM information_schema.columns
   WHERE table_schema IN ('workflow','operations','documents','investor','trading','analytics')
     AND data_type IN ('real','double precision','money');
  IF n <> 0 THEN RAISE EXCEPTION 'C3 FAIL: % float or money columns', n; END IF;
  PERFORM pg_temp.ok('C3 no "effective" columns (M6); amounts and units meet the M5 minimum; no float or money');
END $$;

DO $$
DECLARE n int; v text;
BEGIN
  -- M2: every tenant table of part d (partitions included) has forced row-level security; the two
  -- new views run with the reader's rights.
  SELECT count(*), string_agg(s.nspname || '.' || k.relname, ', ') INTO n, v
    FROM pg_class k JOIN pg_namespace s ON s.oid = k.relnamespace
   WHERE k.relkind IN ('r','p') AND s.nspname IN ('workflow','operations','documents','investor','trading')
     AND EXISTS (SELECT 1 FROM pg_attribute a WHERE a.attrelid = k.oid AND a.attname = 'tenant_id' AND NOT a.attisdropped)
     AND NOT (k.relrowsecurity AND k.relforcerowsecurity);
  IF n <> 0 THEN RAISE EXCEPTION 'C4 FAIL: tenant tables without forced RLS: %', v; END IF;
  SELECT count(*) INTO n FROM pg_class
   WHERE oid IN ('analytics.order_approval_mismatch'::regclass, 'investor.unit_balance'::regclass)
     AND reloptions @> ARRAY['security_invoker=true'];
  IF n <> 2 THEN RAISE EXCEPTION 'C4 FAIL: the new views are not security_invoker'; END IF;
  PERFORM pg_temp.ok('C4 every tenant table of part d has forced RLS; the new views are security_invoker');
END $$;

DO $$
DECLARE n int; v text;
BEGIN
  -- D-53 / Q2: every investor table that carries provenance is loaded only (never AMC_OS_MANUAL)
  -- and checks its loader; personal-data mirror tables are RESTRICTED_PII.
  SELECT count(*), string_agg(k.relname, ', ') INTO n, v
    FROM pg_class k JOIN pg_namespace s ON s.oid = k.relnamespace
   WHERE k.relkind IN ('r','p') AND s.nspname = 'investor' AND NOT k.relispartition
     AND EXISTS (SELECT 1 FROM pg_attribute a WHERE a.attrelid = k.oid AND a.attname = 'source_system' AND NOT a.attisdropped)
     AND k.relname NOT LIKE '%\_closure' AND k.relname <> 'consent_version'
     AND (NOT EXISTS (SELECT 1 FROM pg_constraint c WHERE c.conrelid = k.oid AND c.conname = k.relname || '_loaded_ck')
          OR NOT EXISTS (SELECT 1 FROM pg_trigger t WHERE t.tgrelid = k.oid AND t.tgname = 'mirror_loader'));
  IF n <> 0 THEN RAISE EXCEPTION 'C5 FAIL: investor tables with provenance that are not loaded-only: %', v; END IF;
  SELECT count(*) INTO n FROM pg_constraint c JOIN pg_class k ON k.oid = c.conrelid JOIN pg_namespace s ON s.oid = k.relnamespace
   WHERE s.nspname = 'investor' AND c.conname LIKE '%\_pii\_ck' AND NOT k.relispartition;
  IF n < 12 THEN RAISE EXCEPTION 'C5 FAIL: only % RESTRICTED_PII mirror tables', n; END IF;
  PERFORM pg_temp.ok('C5 every mirrored investor table is loaded only (D-53) and checks its loader; personal-data tables are RESTRICTED_PII');
END $$;

-- =====================================================================
-- Fixtures for tenant A (as the application role)
-- =====================================================================
SET ROLE amc_app;
BEGIN;
SELECT pg_temp.as_a('10000000-0000-0000-0000-000000000002');
INSERT INTO identity.app_user (user_id, tenant_id, external_subject, email, display_name) VALUES
 ('10000000-0000-0000-0000-000000000005','00000000-0000-0000-0000-00000000000a','sub-om','om@alpha.in','Operations Manager A');
-- Approval chain needing two approvers, made by 0002 and approved by 0001.
INSERT INTO workflow.approval_chain (tenant_id, chain_code, version_no, object_type, action, required_approvals, description, maker_user_id)
VALUES ('00000000-0000-0000-0000-00000000000a','NAV_RUN',1,'nav.run','nav.run.approve',2,'Daily NAV approval','10000000-0000-0000-0000-000000000004');
UPDATE workflow.approval_chain SET status = 'PENDING_APPROVAL' WHERE chain_code = 'NAV_RUN';
-- Retention classes (periods are test values, not real ones: REG-001 sets them [VAL]).
INSERT INTO documents.retention_class (tenant_id, class_code, version_no, description, period_reference, retention_period, maker_user_id) VALUES
 ('00000000-0000-0000-0000-00000000000a','TEST_SHORT',1,'test only','TEST',interval '1 microsecond','10000000-0000-0000-0000-000000000002'),
 ('00000000-0000-0000-0000-00000000000a','NO_PERIOD',1,'period not yet set','REG-001 [VAL]',NULL,'10000000-0000-0000-0000-000000000002'),
 ('00000000-0000-0000-0000-00000000000a','LONG',1,'test only','TEST',interval '100 years','10000000-0000-0000-0000-000000000002'),
 ('00000000-0000-0000-0000-00000000000a','DRAFT_CLASS',1,'never approved','TEST',interval '1 year','10000000-0000-0000-0000-000000000002');
UPDATE documents.retention_class SET status = 'PENDING_APPROVAL' WHERE class_code IN ('TEST_SHORT','NO_PERIOD','LONG');
SELECT pg_temp.as_a('10000000-0000-0000-0000-000000000001');
UPDATE documents.retention_class SET status = 'APPROVED', approval_request_id = 'd4000000-0000-0000-0000-0000000000a1'
 WHERE class_code IN ('TEST_SHORT','NO_PERIOD','LONG');
-- Operations: a custodian connection.
INSERT INTO operations.connection (tenant_id, connection_id, provider_code, channel, owning_module, direction)
VALUES ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000000c01','CUSTODIAN_X','SFTP','D12','INBOUND');
INSERT INTO operations.connection_version (tenant_id, connection_id, valid_period, endpoint_ref, credentials_ref, ack_time_limit, status, approval_request_id)
VALUES ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000000c01','[2026-01-01,)','sftp-endpoint-1','secret://custodian-x/sftp',
        interval '30 minutes','ACTIVE','d4000000-0000-0000-0000-0000000000a2');
-- Investor: a load run by the RTA adapter worker (service identity 0009), approved code maps.
SELECT pg_temp.as_a('10000000-0000-0000-0000-000000000002');
INSERT INTO investor.code_map (tenant_id, rta_code, code_kind, source_code, version_no, canonical_value, maker_user_id) VALUES
 ('00000000-0000-0000-0000-00000000000a','CAMS','TXN_TYPE','P',1,'PURCHASE','10000000-0000-0000-0000-000000000002'),
 ('00000000-0000-0000-0000-00000000000a','CAMS','TXN_TYPE','R',1,'REDEMPTION','10000000-0000-0000-0000-000000000002'),
 ('00000000-0000-0000-0000-00000000000a','CAMS','TXN_STATUS','OK',1,'PROCESSED','10000000-0000-0000-0000-000000000002'),
 ('00000000-0000-0000-0000-00000000000a','CAMS','TXN_STATUS','RV',1,'REVERSED','10000000-0000-0000-0000-000000000002');
UPDATE investor.code_map SET status = 'PENDING_APPROVAL';
SELECT pg_temp.as_a('10000000-0000-0000-0000-000000000004');
UPDATE investor.code_map SET status = 'APPROVED', approval_request_id = 'd4000000-0000-0000-0000-0000000000a3';
INSERT INTO investor.purpose (tenant_id, purpose_code, version_no, description, legal_basis, retention_class_code, maker_user_id) VALUES
 ('00000000-0000-0000-0000-00000000000a','MARKETING',1,'Product news','CONSENT','INVESTOR_RECORDS','10000000-0000-0000-0000-000000000004');
UPDATE investor.purpose SET status = 'PENDING_APPROVAL';
SELECT pg_temp.as_a('10000000-0000-0000-0000-000000000002');
UPDATE investor.purpose SET status = 'APPROVED', approval_request_id = 'd4000000-0000-0000-0000-0000000000a4';
SELECT pg_temp.as_a('10000000-0000-0000-0000-000000000009');
INSERT INTO investor.load_run (tenant_id, load_run_id, inbound_file_id, adapter_name, adapter_version, canonical_family, business_date)
VALUES ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000000101','d4000000-0000-0000-0000-000000000f01',
        'cams_feed','1.0.0','INVESTOR_TRANSACTIONS','2026-12-01');
INSERT INTO investor.investor (tenant_id, investor_id, pan_ciphertext, pan_hmac, pan_last4, load_run_id, source_system, source_record_ref)
VALUES ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000000201','\x01', decode(repeat('11', 32), 'hex'),'234F',
        'd4000000-0000-0000-0000-000000000101','CAMS','INV-1');
INSERT INTO investor.investor_version (tenant_id, investor_id, valid_period, investor_type, name_ciphertext, tax_status, residency, kyc_status,
                                       load_run_id, source_system, source_record_ref)
VALUES ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000000201','[2026-01-01,)','INDIVIDUAL','\x02','RESIDENT_INDIVIDUAL',
        'RESIDENT','VALIDATED','d4000000-0000-0000-0000-000000000101','CAMS','INV-1');
INSERT INTO investor.folio (tenant_id, folio_id, folio_number, primary_investor_id, holding_mode, load_run_id, source_system, source_record_ref)
VALUES ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000000301','F-1001','d4000000-0000-0000-0000-000000000201','SINGLE',
        'd4000000-0000-0000-0000-000000000101','CAMS','FOL-1');
INSERT INTO investor.bank_account (tenant_id, bank_account_id, folio_id, load_run_id, source_system, source_record_ref)
VALUES ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000000401','d4000000-0000-0000-0000-000000000301',
        'd4000000-0000-0000-0000-000000000101','CAMS','BA-1'),
       ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000000402','d4000000-0000-0000-0000-000000000301',
        'd4000000-0000-0000-0000-000000000101','CAMS','BA-2');
INSERT INTO investor.bank_account_version (tenant_id, bank_account_id, folio_id, valid_period, account_number_ciphertext, account_hmac, account_last4,
                                           ifsc, account_type, is_default_payout, verification_status, load_run_id, source_system, source_record_ref)
VALUES ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000000401','d4000000-0000-0000-0000-000000000301','[2026-01-01,)',
        '\x03', decode(repeat('22', 32), 'hex'),'6789','HDFC0001234','SAVINGS',true,'VERIFIED','d4000000-0000-0000-0000-000000000101','CAMS','BA-1');
COMMIT;

-- =====================================================================
-- T1  Workflow: approval requests, decisions, chains, delegation, tasks (DA-001 §3.6, §4.17)
-- =====================================================================
DO $$
DECLARE v uuid; v_at timestamptz; v_status text;
BEGIN
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000001');
  INSERT INTO workflow.approval_request (tenant_id, request_id, object_type, object_id, action, maker_user_id, reason)
  VALUES ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000001001','nav.run','d4000000-0000-0000-0000-00000000aa01',
          'nav.run.approve','10000000-0000-0000-0000-000000000004','NAV 1 Dec');
  SELECT maker_user_id INTO v FROM workflow.approval_request WHERE request_id = 'd4000000-0000-0000-0000-000000001001';
  IF v <> '10000000-0000-0000-0000-000000000001' THEN RAISE EXCEPTION 'T1a FAIL: maker %', v; END IF;
  PERFORM pg_temp.ok('T1a the maker of an approval request is the acting user, not a typed-in value (SOD-01)');
  PERFORM pg_temp.expect_fail('T1b what a request approves never changes',
    $q$UPDATE workflow.approval_request SET object_version = 2 WHERE request_id = 'd4000000-0000-0000-0000-000000001001'$q$, '42501', 'IMMUTABLE_RECORD');
  PERFORM pg_temp.expect_fail('T1c APPROVED needs the approvals',
    $q$UPDATE workflow.approval_request SET status = 'APPROVED' WHERE request_id = 'd4000000-0000-0000-0000-000000001001'$q$, '23514', 'APPROVALS_MISSING');
  PERFORM pg_temp.expect_fail('T1d a second PENDING request for the same object, version and action is refused',
    $q$INSERT INTO workflow.approval_request (tenant_id, object_type, object_id, action, maker_user_id, reason)
       VALUES ('00000000-0000-0000-0000-00000000000a','nav.run','d4000000-0000-0000-0000-00000000aa01','nav.run.approve',
               '10000000-0000-0000-0000-000000000001','again')$q$, '23505');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000002');
  PERFORM pg_temp.expect_fail('T1e a REJECT needs a comment',
    $q$INSERT INTO workflow.approval_decision (tenant_id, request_id, approver_user_id, decision)
       VALUES ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000001001','10000000-0000-0000-0000-000000000002','REJECT')$q$,
    '23514', 'new row for relation "approval_decision" violates check constraint');
  INSERT INTO workflow.approval_decision (tenant_id, request_id, approver_user_id, decision)
  VALUES ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000001001','10000000-0000-0000-0000-000000000005','APPROVE');
  SELECT approver_user_id INTO v FROM workflow.approval_decision WHERE request_id = 'd4000000-0000-0000-0000-000000001001';
  IF v <> '10000000-0000-0000-0000-000000000002' THEN RAISE EXCEPTION 'T1f FAIL: approver %', v; END IF;
  PERFORM pg_temp.ok('T1f the approver is the acting user, not a typed-in value (DDL-000 took any approver ID)');
  PERFORM pg_temp.expect_fail('T1g only the maker withdraws a request',
    $q$UPDATE workflow.approval_request SET status = 'WITHDRAWN' WHERE request_id = 'd4000000-0000-0000-0000-000000001001'$q$, '42501', 'NOT_THE_MAKER');
  PERFORM pg_temp.expect_fail('T1h EXPIRED needs an expiry time in the past',
    $q$UPDATE workflow.approval_request SET status = 'EXPIRED' WHERE request_id = 'd4000000-0000-0000-0000-000000001001'$q$, '23514', 'NOT_EXPIRED');
  UPDATE workflow.approval_request SET status = 'APPROVED', decided_at = '2000-01-01' WHERE request_id = 'd4000000-0000-0000-0000-000000001001';
  SELECT decided_at, status INTO v_at, v_status FROM workflow.approval_request WHERE request_id = 'd4000000-0000-0000-0000-000000001001';
  IF v_status <> 'APPROVED' OR v_at < now() - interval '1 minute' THEN RAISE EXCEPTION 'T1i FAIL: % %', v_status, v_at; END IF;
  PERFORM pg_temp.ok('T1i with the approval the request is APPROVED; decided_at is set by the database');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000005');
  PERFORM pg_temp.expect_fail('T1j no decision on a request that is no longer PENDING',
    $q$INSERT INTO workflow.approval_decision (tenant_id, request_id, approver_user_id, decision, comment)
       VALUES ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000001001','10000000-0000-0000-0000-000000000005','REJECT','late')$q$,
    '23514', 'PARENT_FROZEN');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000001');
  INSERT INTO workflow.approval_request (tenant_id, request_id, object_type, object_id, action, maker_user_id, reason, expires_at)
  VALUES ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000001003','nav.run','d4000000-0000-0000-0000-00000000aa03',
          'nav.run.approve','10000000-0000-0000-0000-000000000001','NAV 3 Dec', now() - interval '1 minute');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000002');
  PERFORM pg_temp.expect_fail('T1j2 no decision on an expired request',
    $q$INSERT INTO workflow.approval_decision (tenant_id, request_id, approver_user_id, decision)
       VALUES ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000001003','10000000-0000-0000-0000-000000000002','APPROVE')$q$,
    '23514', 'REQUEST_EXPIRED');
  UPDATE workflow.approval_request SET status = 'EXPIRED' WHERE request_id = 'd4000000-0000-0000-0000-000000001003';
  PERFORM pg_temp.ok('T1j3 a request past its expiry time is moved to EXPIRED');
END $$;

DO $$
BEGIN
  -- Approval chains (VR, maker-checker) and requests that name them.
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000002');
  PERFORM pg_temp.expect_fail('T1k a request may not name a chain that is not APPROVED',
    $q$INSERT INTO workflow.approval_request (tenant_id, object_type, object_id, action, required_approvals, chain_code, chain_version_no, maker_user_id, reason)
       VALUES ('00000000-0000-0000-0000-00000000000a','nav.run','d4000000-0000-0000-0000-00000000aa02','nav.run.approve',2,'NAV_RUN',1,
               '10000000-0000-0000-0000-000000000002','x')$q$, '23514', 'CHAIN_NOT_APPROVED');
  PERFORM pg_temp.expect_fail('T1l the maker of a chain cannot approve it (maker <> checker)',
    $q$UPDATE workflow.approval_chain SET status = 'APPROVED', approval_request_id = 'd4000000-0000-0000-0000-0000000000b1' WHERE chain_code = 'NAV_RUN'$q$,
    '42501', 'MAKER_CHECKER');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000001');
  UPDATE workflow.approval_chain SET status = 'APPROVED', approval_request_id = 'd4000000-0000-0000-0000-0000000000b1' WHERE chain_code = 'NAV_RUN';
  PERFORM pg_temp.ok('T1m another person approves the chain');
  PERFORM pg_temp.expect_fail('T1n a request takes the chain''s number of approvers',
    $q$INSERT INTO workflow.approval_request (tenant_id, object_type, object_id, action, required_approvals, chain_code, chain_version_no, maker_user_id, reason)
       VALUES ('00000000-0000-0000-0000-00000000000a','nav.run','d4000000-0000-0000-0000-00000000aa02','nav.run.approve',1,'NAV_RUN',1,
               '10000000-0000-0000-0000-000000000001','x')$q$, '23514', 'CHAIN_MISMATCH');
  INSERT INTO workflow.approval_request (tenant_id, request_id, object_type, object_id, action, required_approvals, chain_code, chain_version_no,
                                         maker_user_id, reason)
  VALUES ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000001002','nav.run','d4000000-0000-0000-0000-00000000aa02',
          'nav.run.approve',2,'NAV_RUN',1,'10000000-0000-0000-0000-000000000001','NAV 2 Dec');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000002');
  INSERT INTO workflow.approval_decision (tenant_id, request_id, approver_user_id, decision)
  VALUES ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000001002','10000000-0000-0000-0000-000000000002','APPROVE');
  PERFORM pg_temp.expect_fail('T1o one approval of two is not enough',
    $q$UPDATE workflow.approval_request SET status = 'APPROVED' WHERE request_id = 'd4000000-0000-0000-0000-000000001002'$q$, '23514', 'APPROVALS_MISSING');
END $$;

DO $$
BEGIN
  -- Delegation (BT; time-limited; delegator = acting user; people only).
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000004');
  PERFORM pg_temp.expect_fail('T1p a delegation to a service identity is refused (AI never approves)',
    $q$INSERT INTO workflow.delegation (tenant_id, delegator_user_id, delegate_user_id, action)
       VALUES ('00000000-0000-0000-0000-00000000000a','10000000-0000-0000-0000-000000000004','10000000-0000-0000-0000-000000000009','nav.run.approve')$q$,
    '23514', 'BAD_DELEGATION');
  INSERT INTO workflow.delegation (tenant_id, delegation_id, delegator_user_id, delegate_user_id, action)
  VALUES ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000001101','10000000-0000-0000-0000-000000000002',
          '10000000-0000-0000-0000-000000000005','nav.run.approve');
  IF NOT EXISTS (SELECT 1 FROM workflow.delegation WHERE delegation_id = 'd4000000-0000-0000-0000-000000001101'
                    AND delegator_user_id = '10000000-0000-0000-0000-000000000004') THEN
    RAISE EXCEPTION 'T1q FAIL: delegator is not the acting user';
  END IF;
  PERFORM pg_temp.ok('T1q the delegator is the acting user, not a typed-in value');
  PERFORM pg_temp.expect_fail('T1r a delegation always has an end date (time-limited)',
    $q$INSERT INTO workflow.delegation_version (tenant_id, delegation_id, valid_period, reason, approval_request_id)
       VALUES ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000001101','[2026-01-01,)','leave','d4000000-0000-0000-0000-0000000000b2')$q$,
    '23514', 'new row for relation "delegation_version" violates check constraint');
  INSERT INTO workflow.delegation_version (tenant_id, delegation_id, valid_period, reason, approval_request_id)
  VALUES ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000001101','[2026-01-01,2027-12-31)','leave','d4000000-0000-0000-0000-0000000000b2');
END $$;

DO $$
DECLARE v_status text;
BEGIN
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000005');
  PERFORM pg_temp.expect_fail('T1s deciding for someone needs a delegation from that person for this action',
    $q$INSERT INTO workflow.approval_decision (tenant_id, request_id, approver_user_id, decision, on_behalf_of_user_id, delegation_id)
       VALUES ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000001002','10000000-0000-0000-0000-000000000005','APPROVE',
               '10000000-0000-0000-0000-000000000002','d4000000-0000-0000-0000-000000001101')$q$, '42501', 'NO_DELEGATION');
  INSERT INTO workflow.approval_decision (tenant_id, request_id, approver_user_id, decision, on_behalf_of_user_id, delegation_id)
  VALUES ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000001002','10000000-0000-0000-0000-000000000005','APPROVE',
          '10000000-0000-0000-0000-000000000004','d4000000-0000-0000-0000-000000001101');
  UPDATE workflow.approval_request SET status = 'APPROVED' WHERE request_id = 'd4000000-0000-0000-0000-000000001002';
  SELECT status INTO v_status FROM workflow.approval_request WHERE request_id = 'd4000000-0000-0000-0000-000000001002';
  IF v_status <> 'APPROVED' THEN RAISE EXCEPTION 'T1t FAIL: %', v_status; END IF;
  PERFORM pg_temp.ok('T1t a decision under a delegation in force counts; with two approvals the chain''s request is APPROVED');
END $$;

DO $$
DECLARE v uuid;
BEGIN
  -- Human tasks.
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000009');
  INSERT INTO workflow.task (tenant_id, task_id, task_type, title, assigned_role, assignee_user_id)
  VALUES ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000001201','ISIN_REQUEST','Ask NSDL for an ISIN','OPS_ANALYST',
          '10000000-0000-0000-0000-000000000004');
  SELECT assignee_user_id INTO v FROM workflow.task WHERE task_id = 'd4000000-0000-0000-0000-000000001201';
  IF v IS NOT NULL THEN RAISE EXCEPTION 'T1u FAIL: an OPEN task has assignee %', v; END IF;
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000001');
  UPDATE workflow.task SET state = 'CLAIMED', assignee_user_id = '10000000-0000-0000-0000-000000000004' WHERE task_id = 'd4000000-0000-0000-0000-000000001201';
  SELECT assignee_user_id INTO v FROM workflow.task WHERE task_id = 'd4000000-0000-0000-0000-000000001201';
  IF v <> '10000000-0000-0000-0000-000000000001' THEN RAISE EXCEPTION 'T1u FAIL: assignee %', v; END IF;
  PERFORM pg_temp.ok('T1u a task is claimed by the acting user for themselves');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000002');
  PERFORM pg_temp.expect_fail('T1v only the person holding a task completes it',
    $q$UPDATE workflow.task SET state = 'DONE', outcome = 'done' WHERE task_id = 'd4000000-0000-0000-0000-000000001201'$q$, '42501', 'NOT_THE_ASSIGNEE');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000001');
  PERFORM pg_temp.expect_fail('T1w a task is done only with an outcome',
    $q$UPDATE workflow.task SET state = 'DONE' WHERE task_id = 'd4000000-0000-0000-0000-000000001201'$q$, '23514',
    'new row for relation "task" violates check constraint');
  UPDATE workflow.task SET state = 'DONE', outcome = 'ISIN INE000X01010 received' WHERE task_id = 'd4000000-0000-0000-0000-000000001201';
  PERFORM pg_temp.expect_fail('T1x a done task never changes',
    $q$UPDATE workflow.task SET title = 'changed' WHERE task_id = 'd4000000-0000-0000-0000-000000001201'$q$, '42501', 'IMMUTABLE_RECORD');
END $$;

-- =====================================================================
-- T2  Order approval tied to an approval copy for the current version (review STEP-16bc r2 f3)
-- =====================================================================
BEGIN;
SELECT pg_temp.as_a('10000000-0000-0000-0000-000000000002');
INSERT INTO trading.order (tenant_id, order_id, scheme_id, security_id, side, order_type, quantity, decision_id, created_by, trade_date, idempotency_key)
VALUES ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000002001','30000000-0000-0000-0000-000000000001',
        '40000000-0000-0000-0000-000000000001','BUY','MARKET',100,'60000000-0000-0000-0000-000000000001',NULL,'2026-12-02','idem-d4-1'),
       ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000002002','30000000-0000-0000-0000-000000000001',
        '40000000-0000-0000-0000-000000000001','BUY','MARKET',200,'60000000-0000-0000-0000-000000000001',NULL,'2026-12-02','idem-d4-2'),
       ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000002003','30000000-0000-0000-0000-000000000001',
        '40000000-0000-0000-0000-000000000001','BUY','MARKET',300,'60000000-0000-0000-0000-000000000001',NULL,'2026-12-02','idem-d4-3');
UPDATE trading.order SET state = 'PENDING_COMPLIANCE' WHERE order_id IN ('d4000000-0000-0000-0000-000000002001','d4000000-0000-0000-0000-000000002002',
                                                                          'd4000000-0000-0000-0000-000000002003');
INSERT INTO trading.compliance_result_ref (tenant_id, order_id, order_version, check_kind, check_result_id, checked_on, outcome)
SELECT '00000000-0000-0000-0000-00000000000a', o, 1, 'PRE_TRADE', gen_random_uuid(), '2026-12-02', 'PASS'
  FROM unnest(ARRAY['d4000000-0000-0000-0000-000000002001','d4000000-0000-0000-0000-000000002002','d4000000-0000-0000-0000-000000002003']::uuid[]) AS o;
UPDATE trading.order SET state = 'PENDING_APPROVAL' WHERE order_id IN ('d4000000-0000-0000-0000-000000002001','d4000000-0000-0000-0000-000000002002',
                                                                        'd4000000-0000-0000-0000-000000002003');
COMMIT;

DO $$
DECLARE n int;
BEGIN
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000001');
  PERFORM pg_temp.expect_fail('T2a PENDING_APPROVAL -> APPROVED needs an approval record for the current version (CAP-D05-003)',
    $q$UPDATE trading.order SET state = 'APPROVED' WHERE order_id = 'd4000000-0000-0000-0000-000000002001'$q$, '23514', 'NO_ORDER_APPROVAL');
  PERFORM pg_temp.expect_fail('T2b only the order''s owner records an approval within their own authority (FR-D05-006)',
    $q$INSERT INTO trading.approval_ref (tenant_id, order_id, order_version, basis, config_version_id, decision, decided_at)
       VALUES ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000002001',1,'WITHIN_AUTHORITY',
               'd4000000-0000-0000-0000-0000000000c9','APPROVED',now())$q$, '42501', 'NOT_ORDER_FUND_MANAGER');
  -- The Workflow module's request for the order version: maker the owner (0002), approver 0001.
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000002');
  INSERT INTO workflow.approval_request (tenant_id, request_id, object_type, object_id, object_version, action, maker_user_id, reason)
  VALUES ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000002101','trading.order','d4000000-0000-0000-0000-000000002001',1,
          'trading.order.approve','10000000-0000-0000-0000-000000000002','above FM authority');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000001');
  INSERT INTO workflow.approval_decision (tenant_id, request_id, approver_user_id, decision)
  VALUES ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000002101','10000000-0000-0000-0000-000000000001','APPROVE');
  UPDATE workflow.approval_request SET status = 'APPROVED' WHERE request_id = 'd4000000-0000-0000-0000-000000002101';
  -- The OMS's event consumer (a service identity) records the copy.
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000009');
  INSERT INTO trading.approval_ref (tenant_id, order_id, order_version, basis, request_id, decision, decided_at)
  VALUES ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000002001',1,'APPROVAL_REQUEST',
          'd4000000-0000-0000-0000-000000002101','APPROVED',now());
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000001');
  UPDATE trading.order SET state = 'APPROVED' WHERE order_id = 'd4000000-0000-0000-0000-000000002001';
  SELECT count(*) INTO n FROM analytics.order_approval_mismatch WHERE order_id = 'd4000000-0000-0000-0000-000000002001';
  IF n <> 0 THEN RAISE EXCEPTION 'T2c FAIL: % mismatch rows for a matching copy', n; END IF;
  PERFORM pg_temp.ok('T2c with an APPROVED copy of an APPROVED request the order is approved; the reconciliation view is empty for it');
  PERFORM pg_temp.expect_fail('T2d the copy is insert-only',
    $q$UPDATE trading.approval_ref SET decision = 'REJECTED' WHERE order_id = 'd4000000-0000-0000-0000-000000002001'$q$, '42501');
END $$;

DO $$
DECLARE n int;
BEGIN
  -- An approval of version 1 never covers version 2.
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000002');
  INSERT INTO trading.approval_ref (tenant_id, order_id, order_version, basis, config_version_id, decision, decided_at)
  VALUES ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000002003',1,'WITHIN_AUTHORITY',
          'd4000000-0000-0000-0000-0000000000c9','APPROVED',now());
  PERFORM set_config('app.transition_cause', 'AMEND', true);
  UPDATE trading.order SET quantity = 350, order_version = 2, state = 'PENDING_COMPLIANCE' WHERE order_id = 'd4000000-0000-0000-0000-000000002003';
  PERFORM set_config('app.transition_cause', '', true);
  INSERT INTO trading.compliance_result_ref (tenant_id, order_id, order_version, check_kind, check_result_id, checked_on, outcome)
  VALUES ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000002003',2,'PRE_TRADE',gen_random_uuid(),'2026-12-02','PASS');
  UPDATE trading.order SET state = 'PENDING_APPROVAL' WHERE order_id = 'd4000000-0000-0000-0000-000000002003';
  PERFORM pg_temp.expect_fail('T2e an approval of version 1 does not cover version 2',
    $q$UPDATE trading.order SET state = 'APPROVED' WHERE order_id = 'd4000000-0000-0000-0000-000000002003'$q$, '23514', 'NO_ORDER_APPROVAL');
  PERFORM pg_temp.expect_fail('T2f PENDING_APPROVAL -> REJECTED needs a REJECTED approval record',
    $q$UPDATE trading.order SET state = 'REJECTED' WHERE order_id = 'd4000000-0000-0000-0000-000000002003'$q$, '23514', 'NO_ORDER_APPROVAL');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000009');
  PERFORM pg_temp.expect_fail('T2f2 a service identity never rejects an order, even with a REJECTED copy (AGENTS.md §2.1)',
    $q$INSERT INTO trading.approval_ref (tenant_id, order_id, order_version, basis, request_id, decision, decided_at)
       VALUES ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000002003',2,'APPROVAL_REQUEST',gen_random_uuid(),'REJECTED',now());
       UPDATE trading.order SET state = 'REJECTED' WHERE order_id = 'd4000000-0000-0000-0000-000000002003'$q$, '42501', 'NOT_ORDER_FUND_MANAGER');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000002');
  PERFORM pg_temp.expect_fail('T2g a WITHIN_AUTHORITY copy is always an approval, never a rejection',
    $q$INSERT INTO trading.approval_ref (tenant_id, order_id, order_version, basis, config_version_id, decision, decided_at)
       VALUES ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000002003',2,'WITHIN_AUTHORITY',
               'd4000000-0000-0000-0000-0000000000c9','REJECTED',now())$q$, '23514', 'new row for relation "approval_ref" violates check constraint');
  -- A forged copy (one insert with no request behind it) passes the gate - the detective control finds it.
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000009');
  INSERT INTO trading.approval_ref (tenant_id, order_id, order_version, basis, request_id, decision, decided_at)
  VALUES ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000002002',1,'APPROVAL_REQUEST',
          'd4000000-0000-0000-0000-00000000ffff','APPROVED',now());
  SELECT count(*) INTO n FROM analytics.order_approval_mismatch
   WHERE (order_id = 'd4000000-0000-0000-0000-000000002002' AND issue = 'REQUEST_NOT_FOUND')
      OR (order_id = 'd4000000-0000-0000-0000-000000002003' AND order_version = 1 AND issue = 'CONFIG_VERSION_NOT_FOUND');
  IF n <> 2 THEN RAISE EXCEPTION 'T2h FAIL: % expected mismatch rows found', n; END IF;
  PERFORM pg_temp.ok('T2h the reconciliation view lists a copy with no request and one naming an unknown configuration version (Q97)');
END $$;

DO $$
DECLARE v_in uuid; v_other uuid; n_in int; n_other int;
BEGIN
  -- The view flags a within-authority copy whose configuration version is not the one in force on
  -- the decision date (D-77), and not one that is (review STEP-16d round 2, finding 3).
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000002');
  v_in := platform.config_version_in_force('00000000-0000-0000-0000-00000000000a', platform.today_ist());
  SELECT config_version_id INTO v_other FROM platform.config_version
   WHERE status IN ('APPROVED','EFFECTIVE','SUPERSEDED') AND config_version_id IS DISTINCT FROM v_in LIMIT 1;
  IF v_in IS NULL OR v_other IS NULL THEN RAISE EXCEPTION 'T2i FAIL: test data has no two approved configuration versions'; END IF;
  INSERT INTO trading.approval_ref (tenant_id, order_id, order_version, basis, config_version_id, decision, decided_at)
  VALUES ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000002003',2,'WITHIN_AUTHORITY',v_other,'APPROVED','2030-01-01');
  SELECT count(*) INTO n_other FROM analytics.order_approval_mismatch
   WHERE order_id = 'd4000000-0000-0000-0000-000000002003' AND order_version = 2 AND issue = 'CONFIG_VERSION_NOT_IN_FORCE';
  IF n_other <> 1 THEN RAISE EXCEPTION 'T2i FAIL: a version not in force is not flagged'; END IF;
  IF NOT EXISTS (SELECT 1 FROM trading.approval_ref WHERE order_id = 'd4000000-0000-0000-0000-000000002003' AND order_version = 2
                    AND decided_at > now() - interval '1 hour' AND decided_at <= clock_timestamp()) THEN
    RAISE EXCEPTION 'T2i FAIL: decided_at typed in';
  END IF;
  PERFORM pg_temp.ok('T2i a within-authority copy naming a version not in force is flagged; its time is set by the database');
  RAISE EXCEPTION 'ROLLBACK_T2J';
EXCEPTION WHEN OTHERS THEN
  IF SQLERRM <> 'ROLLBACK_T2J' THEN RAISE; END IF;
END $$;

DO $$
DECLARE v_in uuid; n int;
BEGIN
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000002');
  v_in := platform.config_version_in_force('00000000-0000-0000-0000-00000000000a', platform.today_ist());
  INSERT INTO trading.approval_ref (tenant_id, order_id, order_version, basis, config_version_id, decision, decided_at)
  VALUES ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000002003',2,'WITHIN_AUTHORITY',v_in,'APPROVED',now());
  SELECT count(*) INTO n FROM analytics.order_approval_mismatch WHERE order_id = 'd4000000-0000-0000-0000-000000002003' AND order_version = 2;
  IF n <> 0 THEN RAISE EXCEPTION 'T2j FAIL: the version in force is flagged'; END IF;
  PERFORM pg_temp.ok('T2j a within-authority copy naming the version in force is not flagged');
END $$;

-- =====================================================================
-- T3  Operations: connections, files, reconciliation, breaks, exceptions, day close (§4.16)
-- =====================================================================
DO $$
DECLARE n int;
BEGIN
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000002');
  PERFORM pg_temp.expect_fail('T3a a connection names its secret by reference only (secret://), never the secret',
    $q$INSERT INTO operations.connection_version (tenant_id, connection_id, valid_period, endpoint_ref, credentials_ref, status, approval_request_id)
       VALUES ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000000c01','[2026-06-01,)','sftp-endpoint-2','p@ssw0rd',
               'ACTIVE','d4000000-0000-0000-0000-0000000000a2')$q$, '23514', 'new row for relation "connection_version" violates check constraint');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000009');
  INSERT INTO operations.inbound_file (tenant_id, file_id, sender, file_type, business_date, object_key, sha256, connection_id)
  VALUES ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000003001','CUSTODIAN_X','CUSTODY_HOLDINGS','2026-12-01',
          's3://raw/hold-1.csv', decode(repeat('ab', 32), 'hex'),'d4000000-0000-0000-0000-000000000c01'),
         ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000003002','CUSTODIAN_X','CUSTODY_HOLDINGS','2026-12-01',
          's3://raw/hold-2.csv', decode(repeat('ac', 32), 'hex'),'d4000000-0000-0000-0000-000000000c01');
  PERFORM pg_temp.expect_fail('T3b a raw file''s identity never changes (BRL-D12-001)',
    $q$UPDATE operations.inbound_file SET object_key = 's3://raw/other.csv' WHERE file_id = 'd4000000-0000-0000-0000-000000003001'$q$,
    '42501', 'IMMUTABLE_RECORD');
  PERFORM pg_temp.expect_fail('T3c QUARANTINED needs a reason',
    $q$UPDATE operations.inbound_file SET parse_status = 'QUARANTINED' WHERE file_id = 'd4000000-0000-0000-0000-000000003001'$q$,
    '23514', 'new row for relation "inbound_file" violates check constraint');
  PERFORM pg_temp.expect_fail('T3d RECEIVED -> DUPLICATE -> PARSED is not a move (a duplicate stays a duplicate)',
    $q$UPDATE operations.inbound_file SET parse_status = 'DUPLICATE', status_reason = 'dup' WHERE file_id = 'd4000000-0000-0000-0000-000000003002';
       UPDATE operations.inbound_file SET parse_status = 'PARSED' WHERE file_id = 'd4000000-0000-0000-0000-000000003002'$q$, '23514', 'ILLEGAL_TRANSITION');
  UPDATE operations.inbound_file SET parse_status = 'PARSED' WHERE file_id = 'd4000000-0000-0000-0000-000000003001';
  PERFORM pg_temp.expect_fail('T3e LOADED needs at least one registered load of the file (§3.3)',
    $q$UPDATE operations.inbound_file SET parse_status = 'LOADED' WHERE file_id = 'd4000000-0000-0000-0000-000000003001'$q$, '23514', 'LOAD_NOT_FINISHED');
  -- Two modules load the file (Settlement D07 and Operations D12) and register through Operations.
  INSERT INTO operations.file_load (tenant_id, file_id, module_code, load_run_ref) VALUES
   ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000003001','D07','d4000000-0000-0000-0000-000000003101'),
   ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000003001','D12','d4000000-0000-0000-0000-000000003102');
  UPDATE operations.file_load SET state = 'FINISHED' WHERE module_code = 'D12' AND file_id = 'd4000000-0000-0000-0000-000000003001';
  PERFORM pg_temp.expect_fail('T3e2 LOADED is refused while any module''s load of the file (here Settlement''s) is still running',
    $q$UPDATE operations.inbound_file SET parse_status = 'LOADED' WHERE file_id = 'd4000000-0000-0000-0000-000000003001'$q$, '23514',
    'LOAD_NOT_FINISHED: file d4000000-0000-0000-0000-000000003001 has 1 running or failed and 1 finished');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000002');
  PERFORM pg_temp.expect_fail('T3e3 only the identity that registered a load ends it',
    $q$UPDATE operations.file_load SET state = 'FAILED' WHERE module_code = 'D07' AND file_id = 'd4000000-0000-0000-0000-000000003001'$q$,
    '42501', 'NOT_THE_LOADER');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000009');
  PERFORM pg_temp.expect_fail('T3e4 a file whose load failed is not LOADED',
    $q$UPDATE operations.file_load SET state = 'FAILED' WHERE module_code = 'D07' AND file_id = 'd4000000-0000-0000-0000-000000003001';
       UPDATE operations.inbound_file SET parse_status = 'LOADED' WHERE file_id = 'd4000000-0000-0000-0000-000000003001'$q$, '23514', 'LOAD_NOT_FINISHED');
  UPDATE operations.file_load SET state = 'FINISHED' WHERE module_code = 'D07' AND file_id = 'd4000000-0000-0000-0000-000000003001';
  UPDATE operations.inbound_file SET parse_status = 'LOADED' WHERE file_id = 'd4000000-0000-0000-0000-000000003001';
  PERFORM pg_temp.ok('T3f once every registered load is finished the file is LOADED, without reading other modules'' tables (EA-003 B2)');
  PERFORM pg_temp.expect_fail('T3f2 no load is registered for a file that is already LOADED',
    $q$INSERT INTO operations.file_load (tenant_id, file_id, module_code, load_run_ref)
       VALUES ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000003001','D11',gen_random_uuid())$q$, '23514', 'PARENT_FROZEN');
  -- Outbound file register: insert-only.
  INSERT INTO operations.outbound_file (tenant_id, outbound_file_id, connection_id, recipient, file_type, business_date, object_key, sha256,
                                        instruction_type, instruction_id)
  VALUES ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000003201','d4000000-0000-0000-0000-000000000c01','CUSTODIAN_X',
          'SETTLEMENT_INSTR','2026-12-01','s3://out/si-1.csv',decode(repeat('ad', 32), 'hex'),'settlement.instruction','d4000000-0000-0000-0000-00000000bb01');
  PERFORM pg_temp.expect_fail('T3g the outbound file register is insert-only',
    $q$UPDATE operations.outbound_file SET recipient = 'X' WHERE outbound_file_id = 'd4000000-0000-0000-0000-000000003201'$q$, '42501');
  -- Expected files and what was observed.
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000002');
  INSERT INTO operations.expected_file (tenant_id, expected_file_id, connection_id, file_type) VALUES
   ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000003301','d4000000-0000-0000-0000-000000000c01','CUSTODY_HOLDINGS'),
   ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000003302','d4000000-0000-0000-0000-000000000c01','BANK_STATEMENT');
  INSERT INTO operations.expected_file_version (tenant_id, expected_file_id, valid_period, calendar_code, window_start, window_end, is_critical,
                                                owner_department, approval_request_id)
  VALUES ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000003301','[2026-01-01,)','NSE_EQ','07:00','09:00',true,'DEP-06',
          'd4000000-0000-0000-0000-0000000000a5');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000009');
  INSERT INTO operations.expected_file_status (tenant_id, business_date, expected_file_id, observation_no, status)
  VALUES ('00000000-0000-0000-0000-00000000000a','2026-12-01','d4000000-0000-0000-0000-000000003301',7,'MISSING');
  INSERT INTO operations.expected_file_status (tenant_id, business_date, expected_file_id, observation_no, status, inbound_file_id)
  VALUES ('00000000-0000-0000-0000-00000000000a','2026-12-01','d4000000-0000-0000-0000-000000003301',7,'LATE','d4000000-0000-0000-0000-000000003001');
  SELECT count(*) INTO n FROM operations.expected_file_status
   WHERE expected_file_id = 'd4000000-0000-0000-0000-000000003301' AND observation_no IN (1, 2);
  IF n <> 2 THEN RAISE EXCEPTION 'T3h FAIL: observation numbers not 1, 2'; END IF;
  PERFORM pg_temp.ok('T3h observations of an expected file are numbered by the database (MISSING, then LATE)');
  PERFORM pg_temp.expect_fail('T3i an observation must name a file of the expected type and date',
    $q$INSERT INTO operations.expected_file_status (tenant_id, business_date, expected_file_id, observation_no, status, inbound_file_id)
       VALUES ('00000000-0000-0000-0000-00000000000a','2026-12-01','d4000000-0000-0000-0000-000000003302',1,'ARRIVED',
               'd4000000-0000-0000-0000-000000003001')$q$, '23514', 'WRONG_FILE');
END $$;

DO $$
DECLARE v_m int; v_b int;
BEGIN
  -- Reconciliation definitions (VR) and runs.
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000002');
  INSERT INTO operations.recon_definition (tenant_id, definition_id, version_no, name, recon_type, owner_department, match_rules, maker_user_id) VALUES
   ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000003401',1,'Custody holdings','HOLDINGS','DEP-06','{"keys":["isin"]}',
    '10000000-0000-0000-0000-000000000001'),
   ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000003402',1,'Bank','BANK','DEP-07','{"keys":["ref"]}',
    '10000000-0000-0000-0000-000000000001');
  UPDATE operations.recon_definition SET status = 'PENDING_APPROVAL' WHERE definition_id = 'd4000000-0000-0000-0000-000000003401';
  PERFORM pg_temp.expect_fail('T3j the maker of a reconciliation definition cannot approve it',
    $q$UPDATE operations.recon_definition SET status = 'APPROVED', approval_request_id = 'd4000000-0000-0000-0000-0000000000a6'
        WHERE definition_id = 'd4000000-0000-0000-0000-000000003401'$q$, '42501', 'MAKER_CHECKER');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000001');
  UPDATE operations.recon_definition SET status = 'APPROVED', approval_request_id = 'd4000000-0000-0000-0000-0000000000a6'
   WHERE definition_id = 'd4000000-0000-0000-0000-000000003401';
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000009');
  PERFORM pg_temp.expect_fail('T3k a run needs an APPROVED definition version (M13, DM-23)',
    $q$INSERT INTO operations.recon_run (tenant_id, recon_type, business_date, definition_id, definition_version)
       VALUES ('00000000-0000-0000-0000-00000000000a','BANK','2026-12-01','d4000000-0000-0000-0000-000000003402',1)$q$, '23514', 'DEFINITION_NOT_APPROVED');
  PERFORM pg_temp.expect_fail('T3l a run is of its definition''s type',
    $q$INSERT INTO operations.recon_run (tenant_id, recon_type, business_date, definition_id, definition_version)
       VALUES ('00000000-0000-0000-0000-00000000000a','CASH','2026-12-01','d4000000-0000-0000-0000-000000003401',1)$q$, '23514', 'DEFINITION_MISMATCH');
  INSERT INTO operations.recon_run (tenant_id, recon_run_id, recon_type, business_date, definition_id, definition_version)
  VALUES ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000003501','HOLDINGS','2026-12-01','d4000000-0000-0000-0000-000000003401',1);
  INSERT INTO operations.recon_match (tenant_id, recon_run_id, business_key, our_item_ref, their_item_ref, our_value, their_value)
  VALUES ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000003501','INE000A01011','pos-1','cust-1',100,100);
  INSERT INTO operations.recon_break (tenant_id, break_id, recon_run_id, break_type, business_key, our_value, their_value) VALUES
   ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000003601','d4000000-0000-0000-0000-000000003501','QTY_MISMATCH','INE000B01011',100,90),
   ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000003602','d4000000-0000-0000-0000-000000003501','MISSING_IN_CUSTODIAN','INE000C01011',50,NULL);
  PERFORM pg_temp.expect_fail('T3m a run''s counts are set by the database, not typed in',
    $q$UPDATE operations.recon_run SET matched_count = 5 WHERE recon_run_id = 'd4000000-0000-0000-0000-000000003501'$q$, '42501', 'IMMUTABLE_RECORD');
  UPDATE operations.recon_run SET status = 'COMPLETE' WHERE recon_run_id = 'd4000000-0000-0000-0000-000000003501';
  SELECT matched_count, break_count INTO v_m, v_b FROM operations.recon_run WHERE recon_run_id = 'd4000000-0000-0000-0000-000000003501';
  IF (v_m, v_b) <> (1, 2) THEN RAISE EXCEPTION 'T3n FAIL: counts % %', v_m, v_b; END IF;
  PERFORM pg_temp.ok('T3n at completion the run counts its matches and breaks');
  PERFORM pg_temp.expect_fail('T3o no match or break after the run has finished',
    $q$INSERT INTO operations.recon_break (tenant_id, recon_run_id, break_type, business_key, our_value, their_value)
       VALUES ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000003501','QTY_MISMATCH','LATE',1,2)$q$, '23514', 'PARENT_FROZEN');
END $$;

DO $$
DECLARE v_by uuid;
BEGIN
  -- Breaks: PRD-012 §4.3, maker-checker on force-match / write-off (BRL-D12-004, -006, D-50).
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000001');
  PERFORM pg_temp.expect_fail('T3p what a break found never changes',
    $q$UPDATE operations.recon_break SET their_value = 100 WHERE break_id = 'd4000000-0000-0000-0000-000000003601'$q$, '42501', 'IMMUTABLE_RECORD');
  UPDATE operations.recon_break SET status = 'ASSIGNED', owner_user_id = '10000000-0000-0000-0000-000000000001' WHERE break_id = 'd4000000-0000-0000-0000-000000003601';
  UPDATE operations.recon_break SET status = 'INVESTIGATING' WHERE break_id = 'd4000000-0000-0000-0000-000000003601';
  UPDATE operations.recon_break SET status = 'PROPOSED_RESOLUTION' WHERE break_id = 'd4000000-0000-0000-0000-000000003601';
  PERFORM pg_temp.expect_fail('T3q the proposer cannot also write the break off (maker <> checker)',
    $q$UPDATE operations.recon_break SET status = 'WRITTEN_OFF', resolution_reason = 'immaterial', resolution_approval_id = 'd4000000-0000-0000-0000-0000000000a7'
        WHERE break_id = 'd4000000-0000-0000-0000-000000003601'$q$, '42501', 'MAKER_CHECKER');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000009');
  PERFORM pg_temp.expect_fail('T3r a service identity cannot decide a break (AI never approves)',
    $q$UPDATE operations.recon_break SET status = 'WRITTEN_OFF', resolution_reason = 'immaterial', resolution_approval_id = 'd4000000-0000-0000-0000-0000000000a7'
        WHERE break_id = 'd4000000-0000-0000-0000-000000003601'$q$, '42501', 'NOT_A_CHECKER');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000002');
  PERFORM pg_temp.expect_fail('T3s a write-off needs its approval request',
    $q$UPDATE operations.recon_break SET status = 'WRITTEN_OFF', resolution_reason = 'immaterial'
        WHERE break_id = 'd4000000-0000-0000-0000-000000003601'$q$, '23514', 'NO_APPROVAL');
  UPDATE operations.recon_break SET status = 'WRITTEN_OFF', resolution_reason = 'immaterial', resolution_approval_id = 'd4000000-0000-0000-0000-0000000000a7'
   WHERE break_id = 'd4000000-0000-0000-0000-000000003601';
  SELECT decided_by INTO v_by FROM operations.recon_break WHERE break_id = 'd4000000-0000-0000-0000-000000003601';
  IF v_by <> '10000000-0000-0000-0000-000000000002' THEN RAISE EXCEPTION 'T3t FAIL: decided_by %', v_by; END IF;
  PERFORM pg_temp.ok('T3t another person writes the break off; decided_by is the acting user');
  PERFORM pg_temp.expect_fail('T3u a closed break never changes',
    $q$UPDATE operations.recon_break SET owner_user_id = NULL WHERE break_id = 'd4000000-0000-0000-0000-000000003601'$q$, '42501', 'IMMUTABLE_RECORD');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000009');
  PERFORM pg_temp.expect_fail('T3v AUTO_CLEARED needs a later run of the same definition that matched the key',
    $q$UPDATE operations.recon_break SET status = 'AUTO_CLEARED', cleared_by_run_id = 'd4000000-0000-0000-0000-000000003501'
        WHERE break_id = 'd4000000-0000-0000-0000-000000003602'$q$, '23514', 'NO_CLEARING_RUN');
  INSERT INTO operations.recon_run (tenant_id, recon_run_id, recon_type, business_date, definition_id, definition_version)
  VALUES ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000003502','HOLDINGS','2026-12-02','d4000000-0000-0000-0000-000000003401',1);
  INSERT INTO operations.recon_match (tenant_id, recon_run_id, business_key, our_item_ref, their_item_ref, our_value, their_value)
  VALUES ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000003502','INE000C01011','pos-3','cust-3',50,50);
  UPDATE operations.recon_break SET status = 'AUTO_CLEARED', cleared_by_run_id = 'd4000000-0000-0000-0000-000000003502'
   WHERE break_id = 'd4000000-0000-0000-0000-000000003602';
  PERFORM pg_temp.ok('T3w a later run that matched the key auto-clears the break');
  INSERT INTO operations.break_action (tenant_id, break_id, action_type, linked_break_id, comment)
  VALUES ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000003602','LINK','d4000000-0000-0000-0000-000000003601','same root');
  PERFORM pg_temp.expect_fail('T3x a comment action needs a comment',
    $q$INSERT INTO operations.break_action (tenant_id, break_id, action_type) VALUES
       ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000003602','COMMENT')$q$, '23514',
    'new row for relation "break_action" violates check constraint');
END $$;

DO $$
DECLARE v_by uuid;
BEGIN
  -- Exceptions and the day close (WF-036, BRL-D12-007, D-48).
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000009');
  INSERT INTO operations.exception (tenant_id, exception_id, business_date, source_module, category, is_critical, description) VALUES
   ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000003701','2026-12-01','D12','FILE_MISSING',true,'custody file late'),
   ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000003702','2026-12-01','D12','MINOR',false,'minor item');
  PERFORM pg_temp.expect_fail('T3y an exception never becomes non-critical once raised',
    $q$UPDATE operations.exception SET is_critical = false WHERE exception_id = 'd4000000-0000-0000-0000-000000003701'$q$, '42501', 'IMMUTABLE_RECORD');
  PERFORM pg_temp.expect_fail('T3z a critical exception cannot be carried to the next day (D-48)',
    $q$UPDATE operations.exception SET state = 'CARRIED_FORWARD', carried_to_date = '2026-12-02' WHERE exception_id = 'd4000000-0000-0000-0000-000000003701'$q$,
    '23514', 'new row for relation "exception" violates check constraint');
  PERFORM pg_temp.expect_fail('T3aa a service identity cannot resolve an exception',
    $q$UPDATE operations.exception SET state = 'RESOLVED', resolution_note = 'ok' WHERE exception_id = 'd4000000-0000-0000-0000-000000003701'$q$,
    '42501', 'NOT_A_CHECKER');
  -- Checklist (VR) with items, approved; the day plan and close record.
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000002');
  INSERT INTO operations.checklist_definition (tenant_id, checklist_id, version_no, name, maker_user_id)
  VALUES ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000003801',1,'Daily close','10000000-0000-0000-0000-000000000002');
  INSERT INTO operations.checklist_item (tenant_id, checklist_id, version_no, item_code, description, owner_department, is_critical) VALUES
   ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000003801',1,'NAV_PUBLISHED','NAV published','DEP-07',true),
   ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000003801',1,'BANK_RECON','Bank reconciliation reviewed','DEP-06',false);
  UPDATE operations.checklist_definition SET status = 'PENDING_APPROVAL' WHERE checklist_id = 'd4000000-0000-0000-0000-000000003801';
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000001');
  UPDATE operations.checklist_definition SET status = 'APPROVED', approval_request_id = 'd4000000-0000-0000-0000-0000000000a8'
   WHERE checklist_id = 'd4000000-0000-0000-0000-000000003801';
  PERFORM pg_temp.expect_fail('T3ab checklist items change only while the version is DRAFT',
    $q$UPDATE operations.checklist_item SET is_critical = true WHERE item_code = 'BANK_RECON'$q$, '23514', 'PARENT_FROZEN');
  INSERT INTO operations.day_plan (tenant_id, business_date, calendar_code, checklist_id, checklist_version_no)
  VALUES ('00000000-0000-0000-0000-00000000000a','2026-12-01','NSE_EQ','d4000000-0000-0000-0000-000000003801',1);
  UPDATE operations.day_plan SET state = 'ACTIVE' WHERE business_date = '2026-12-01';
  INSERT INTO operations.day_close (tenant_id, business_date) VALUES ('00000000-0000-0000-0000-00000000000a','2026-12-01');
  INSERT INTO operations.day_close_item (tenant_id, business_date, item_code, status) VALUES
   ('00000000-0000-0000-0000-00000000000a','2026-12-01','NAV_PUBLISHED','DONE'),
   ('00000000-0000-0000-0000-00000000000a','2026-12-01','BANK_RECON','OPEN');
  SELECT done_by INTO v_by FROM operations.day_close_item WHERE item_code = 'NAV_PUBLISHED';
  IF v_by <> '10000000-0000-0000-0000-000000000001' THEN RAISE EXCEPTION 'T3ac FAIL: done_by %', v_by; END IF;
  PERFORM pg_temp.ok('T3ac a checklist item is marked done by the acting user');
  PERFORM pg_temp.expect_fail('T3ad the day does not close with an item open or a critical exception open',
    $q$UPDATE operations.day_close SET state = 'CLOSED' WHERE business_date = '2026-12-01'$q$, '23514', 'DAY_CLOSE_BLOCKED: 1 item(s) not done, 0 critical item(s) carried, 1 critical');
  PERFORM pg_temp.expect_fail('T3ae an item is carried only with a non-critical exception',
    $q$UPDATE operations.day_close_item SET status = 'CARRIED', exception_id = 'd4000000-0000-0000-0000-000000003701' WHERE item_code = 'BANK_RECON'$q$,
    '23514', 'CRITICAL_ITEM');
  UPDATE operations.day_close_item SET status = 'CARRIED', exception_id = 'd4000000-0000-0000-0000-000000003702' WHERE item_code = 'BANK_RECON';
  PERFORM pg_temp.expect_fail('T3af an open critical exception still blocks the close; there is no override (D-48)',
    $q$UPDATE operations.day_close SET state = 'CLOSED' WHERE business_date = '2026-12-01'$q$, '23514', 'DAY_CLOSE_BLOCKED: 0 item(s) not done, 0 critical item(s) carried, 1 critical');
  UPDATE operations.exception SET state = 'RESOLVED', resolution_note = 'file received at 09:40' WHERE exception_id = 'd4000000-0000-0000-0000-000000003701';
  PERFORM pg_temp.expect_fail('T3ag the day plan closes only after the day-close sign-off',
    $q$UPDATE operations.day_plan SET state = 'CLOSED' WHERE business_date = '2026-12-01'$q$, '23514', 'DAY_NOT_SIGNED_OFF');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000002');
  UPDATE operations.day_close SET state = 'CLOSED', signed_off_by = '10000000-0000-0000-0000-000000000004' WHERE business_date = '2026-12-01';
  SELECT signed_off_by INTO v_by FROM operations.day_close WHERE business_date = '2026-12-01';
  IF v_by <> '10000000-0000-0000-0000-000000000002' THEN RAISE EXCEPTION 'T3ah FAIL: signed off by %', v_by; END IF;
  PERFORM pg_temp.ok('T3ah with every item done or carried and no critical exception open, the day closes; sign-off is the acting user');
  PERFORM pg_temp.expect_fail('T3ai items of a closed day never change',
    $q$UPDATE operations.day_close_item SET status = 'OPEN', exception_id = NULL WHERE item_code = 'BANK_RECON'$q$, '23514', 'PARENT_FROZEN');
  UPDATE operations.day_plan SET state = 'CLOSED' WHERE business_date = '2026-12-01';
  PERFORM pg_temp.expect_fail('T3aj a critical exception is not raised on a day already closed',
    $q$INSERT INTO operations.exception (tenant_id, business_date, source_module, category, is_critical, description)
       VALUES ('00000000-0000-0000-0000-00000000000a','2026-12-01','D12','FILE_MISSING',true,'late find')$q$, '23514', 'DAY_CLOSED');
  PERFORM pg_temp.expect_fail('T3ak nor backdated to an earlier open day once a later day is closed',
    $q$INSERT INTO operations.exception (tenant_id, business_date, source_module, category, is_critical, description)
       VALUES ('00000000-0000-0000-0000-00000000000a','2026-11-30','D12','FILE_MISSING',true,'backdated')$q$, '23514', 'DAY_CLOSED');
END $$;

-- =====================================================================
-- T4  Documents: versions, retention, legal holds, disposal (§4.18, M17)
-- =====================================================================
DO $$
DECLARE v int;
BEGIN
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000002');
  INSERT INTO documents.document (tenant_id, document_id, doc_type, version_no, object_key, sha256, classification, retention_class,
                                  retention_class_version_no, uploaded_by)
  VALUES ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000004001','EVIDENCE_PACK',9,'s3://doc/1a',decode(repeat('01', 32), 'hex'),
          'INTERNAL','TEST_SHORT',1,'10000000-0000-0000-0000-000000000004');
  INSERT INTO documents.document (tenant_id, document_id, doc_type, version_no, object_key, sha256, classification, retention_class,
                                  retention_class_version_no, uploaded_by)
  VALUES ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000004001','EVIDENCE_PACK',1,'s3://doc/1b',decode(repeat('02', 32), 'hex'),
          'INTERNAL','TEST_SHORT',1,'10000000-0000-0000-0000-000000000004');
  SELECT max(version_no) INTO v FROM documents.document WHERE document_id = 'd4000000-0000-0000-0000-000000004001'
     AND uploaded_by = '10000000-0000-0000-0000-000000000002';
  IF v <> 2 THEN RAISE EXCEPTION 'T4a FAIL: versions %', v; END IF;
  PERFORM pg_temp.ok('T4a document versions are numbered 1, 2 by the database; the uploader is the acting user');
  PERFORM pg_temp.expect_fail('T4b a new version keeps the document''s type',
    $q$INSERT INTO documents.document (tenant_id, document_id, doc_type, version_no, object_key, sha256, classification, retention_class,
                                       retention_class_version_no, uploaded_by)
       VALUES ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000004001','SID',1,'s3://doc/1c',decode(repeat('03', 32), 'hex'),
               'INTERNAL','TEST_SHORT',1,'10000000-0000-0000-0000-000000000002')$q$, '23514', 'IMMUTABLE_RECORD');
  PERFORM pg_temp.expect_fail('T4c a document names an APPROVED retention class version',
    $q$INSERT INTO documents.document (tenant_id, document_id, doc_type, version_no, object_key, sha256, classification, retention_class,
                                       retention_class_version_no, uploaded_by)
       VALUES ('00000000-0000-0000-0000-00000000000a',gen_random_uuid(),'SID',1,'s3://doc/x',decode(repeat('04', 32), 'hex'),
               'INTERNAL','DRAFT_CLASS',1,'10000000-0000-0000-0000-000000000002')$q$, '23514', 'CLASS_NOT_APPROVED');
  PERFORM pg_temp.expect_fail('T4d documents are insert-only',
    $q$UPDATE documents.document SET object_key = 's3://doc/z' WHERE document_id = 'd4000000-0000-0000-0000-000000004001'$q$, '42501');
  INSERT INTO documents.document (tenant_id, document_id, doc_type, version_no, object_key, sha256, classification, retention_class,
                                  retention_class_version_no, uploaded_by) VALUES
   ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000004002','CONTRACT_NOTE',1,'s3://doc/2',decode(repeat('05', 32), 'hex'),
    'INTERNAL','NO_PERIOD',1,'10000000-0000-0000-0000-000000000002'),
   ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000004003','CONTRACT_NOTE',1,'s3://doc/3',decode(repeat('06', 32), 'hex'),
    'INTERNAL','LONG',1,'10000000-0000-0000-0000-000000000002');
  PERFORM pg_temp.expect_fail('T4e no disposal while the class has no retention period [VAL REG-001]',
    $q$INSERT INTO documents.disposal_record (tenant_id, document_id, last_version_no, class_code, class_version_no, retention_end, approval_request_id)
       VALUES ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000004002',1,'NO_PERIOD',1,now(),'d4000000-0000-0000-0000-0000000000a9')$q$,
    '23514', 'NO_RETENTION_PERIOD');
  PERFORM pg_temp.expect_fail('T4f no disposal before the retention period has run',
    $q$INSERT INTO documents.disposal_record (tenant_id, document_id, last_version_no, class_code, class_version_no, retention_end, approval_request_id)
       VALUES ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000004003',1,'LONG',1,now(),'d4000000-0000-0000-0000-0000000000a9')$q$,
    '23514', 'RETENTION_NOT_ENDED');
  -- A later version with a shorter class does not shorten an earlier version's retention.
  INSERT INTO documents.document (tenant_id, document_id, doc_type, version_no, object_key, sha256, classification, retention_class,
                                  retention_class_version_no, uploaded_by) VALUES
   ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000004004','CONTRACT_NOTE',1,'s3://doc/4a',decode(repeat('08', 32), 'hex'),
    'INTERNAL','LONG',1,'10000000-0000-0000-0000-000000000002');
  INSERT INTO documents.document (tenant_id, document_id, doc_type, version_no, object_key, sha256, classification, retention_class,
                                  retention_class_version_no, uploaded_by) VALUES
   ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000004004','CONTRACT_NOTE',1,'s3://doc/4b',decode(repeat('09', 32), 'hex'),
    'INTERNAL','TEST_SHORT',1,'10000000-0000-0000-0000-000000000002');
  PERFORM pg_temp.expect_fail('T4f2 every version is kept for its own class''s period (a shorter class on v2 does not free v1)',
    $q$INSERT INTO documents.disposal_record (tenant_id, document_id, last_version_no, class_code, class_version_no, retention_end, approval_request_id)
       VALUES ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000004004',2,'TEST_SHORT',1,now(),'d4000000-0000-0000-0000-0000000000a9')$q$,
    '23514', 'RETENTION_NOT_ENDED');
  INSERT INTO documents.legal_hold (tenant_id, hold_id, document_id, matter_ref, reason)
  VALUES ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000004101','d4000000-0000-0000-0000-000000004001','SEBI-INQ-1','inquiry');
  PERFORM pg_temp.expect_fail('T4g no disposal under an active legal hold',
    $q$INSERT INTO documents.disposal_record (tenant_id, document_id, last_version_no, class_code, class_version_no, retention_end, approval_request_id)
       VALUES ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000004001',1,'TEST_SHORT',1,now(),'d4000000-0000-0000-0000-0000000000a9')$q$,
    '23514', 'LEGAL_HOLD');
  PERFORM pg_temp.expect_fail('T4h the person who placed a hold cannot release it',
    $q$UPDATE documents.legal_hold SET state = 'RELEASED', release_reason = 'closed', release_request_id = 'd4000000-0000-0000-0000-0000000000aa'
        WHERE hold_id = 'd4000000-0000-0000-0000-000000004101'$q$, '42501', 'MAKER_CHECKER');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000004');
  UPDATE documents.legal_hold SET state = 'RELEASED', release_reason = 'inquiry closed', release_request_id = 'd4000000-0000-0000-0000-0000000000aa'
   WHERE hold_id = 'd4000000-0000-0000-0000-000000004101';
  INSERT INTO documents.disposal_record (tenant_id, document_id, last_version_no, class_code, class_version_no, retention_end, approval_request_id)
  VALUES ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000004001',1,'X',1,'2000-01-01','d4000000-0000-0000-0000-0000000000a9');
  SELECT last_version_no INTO v FROM documents.disposal_record WHERE document_id = 'd4000000-0000-0000-0000-000000004001'
     AND class_code = 'TEST_SHORT' AND disposed_by = '10000000-0000-0000-0000-000000000004';
  IF v <> 2 THEN RAISE EXCEPTION 'T4i FAIL: disposal record %', v; END IF;
  PERFORM pg_temp.ok('T4i after release the disposal is recorded with what the database found (last version 2, its class), by the acting user');
  PERFORM pg_temp.expect_fail('T4j a disposed document gets no new version',
    $q$INSERT INTO documents.document (tenant_id, document_id, doc_type, version_no, object_key, sha256, classification, retention_class,
                                       retention_class_version_no, uploaded_by)
       VALUES ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000004001','EVIDENCE_PACK',1,'s3://doc/1d',decode(repeat('07', 32), 'hex'),
               'INTERNAL','TEST_SHORT',1,'10000000-0000-0000-0000-000000000002')$q$, '23514', 'DISPOSED');
END $$;

-- =====================================================================
-- T5  Investor mirror: loaded only, RTA record versions, checks, payouts, servicing, consent (§4.19)
-- =====================================================================
DO $$
DECLARE v_type text; v_status text; v_sup uuid; v_cur uuid; v_chk text;
BEGIN
  -- D-53: a person never writes or changes mirrored data.
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000002');
  PERFORM pg_temp.expect_fail('T5a a mirrored row is never typed in by a person (AMC_OS_MANUAL is refused, D-53)',
    $q$INSERT INTO investor.investor_version (tenant_id, investor_id, valid_period, investor_type, name_ciphertext, tax_status, residency, kyc_status,
                                              source_system, approval_request_id)
       VALUES ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000000201','[2026-06-01,)','INDIVIDUAL','\x09','RESIDENT_INDIVIDUAL',
               'RESIDENT','VALIDATED','AMC_OS_MANUAL','d4000000-0000-0000-0000-0000000000ab')$q$, '23514',
    'new row for relation "investor_version" violates check constraint "investor_version_loaded_ck"');
  PERFORM pg_temp.expect_fail('T5a2 a person cannot open an investor load run (only the RTA adapter''s service identity loads, D-53)',
    $q$INSERT INTO investor.load_run (tenant_id, message_session_ref, adapter_name, adapter_version, canonical_family, business_date)
       VALUES ('00000000-0000-0000-0000-00000000000a','typed-by-hand','cams_feed','1.0.0','INVESTOR_MASTER','2026-12-01')$q$, '42501', 'NOT_A_LOADER');
  PERFORM pg_temp.expect_fail('T5b a person cannot change a mirrored folio by citing an open load run (only its loader may)',
    $q$UPDATE investor.folio SET status = 'FROZEN' WHERE folio_id = 'd4000000-0000-0000-0000-000000000301'$q$, '42501', 'NOT_THE_LOADER');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000009');
  PERFORM pg_temp.expect_fail('T5c the folio number never changes',
    $q$UPDATE investor.folio SET folio_number = 'F-9' WHERE folio_id = 'd4000000-0000-0000-0000-000000000301'$q$, '42501', 'IMMUTABLE_RECORD');
  UPDATE investor.folio SET status = 'FROZEN', source_record_ref = 'FOL-1-v2' WHERE folio_id = 'd4000000-0000-0000-0000-000000000301';
  UPDATE investor.folio SET status = 'ACTIVE', source_record_ref = 'FOL-1-v3' WHERE folio_id = 'd4000000-0000-0000-0000-000000000301';
  PERFORM pg_temp.ok('T5d the loader changes the mirrored folio inside its running load run');
  -- RTA transactions: code map, versions, replays (DM-9, DM-13).
  PERFORM pg_temp.expect_fail('T5e a code with no approved mapping is refused (the load quarantines the row)',
    $q$INSERT INTO investor.investor_txn (tenant_id, txn_date, rta_txn_ref, folio_id, plan_id, txn_type, received_at, rta_code, feed_kind,
                                          rta_record_ref, content_hash, txn_type_raw, rta_status_raw, load_run_id, source_system, source_record_ref)
       VALUES ('00000000-0000-0000-0000-00000000000a','2026-12-01','T-1','d4000000-0000-0000-0000-000000000301','31000000-0000-0000-0000-000000000001',
               'PURCHASE',now(),'CAMS','PROVISIONAL','2026-12-01',decode(repeat('31', 32), 'hex'),'ZZ','OK','d4000000-0000-0000-0000-000000000101','CAMS','r1')$q$,
    '23514', 'UNMAPPED_CODE');
  INSERT INTO investor.investor_txn (tenant_id, txn_date, txn_id, rta_txn_ref, folio_id, plan_id, txn_type, received_at, gross_amount, net_amount,
                                     applicable_nav, units, rta_code, feed_kind, rta_record_ref, content_hash, txn_type_raw, rta_status_raw,
                                     load_run_id, source_system, source_record_ref)
  VALUES ('00000000-0000-0000-0000-00000000000a','2026-12-01','d4000000-0000-0000-0000-000000005001','T-1','d4000000-0000-0000-0000-000000000301',
          '31000000-0000-0000-0000-000000000001','REDEMPTION',now(),10000,9999.5,100.25,99.7456,'CAMS','PROVISIONAL','2026-12-01',
          decode(repeat('31', 32), 'hex'),'P','OK','d4000000-0000-0000-0000-000000000101','CAMS','r1');
  SELECT txn_type, rta_status INTO v_type, v_status FROM investor.investor_txn WHERE txn_id = 'd4000000-0000-0000-0000-000000005001';
  IF (v_type, v_status) <> ('PURCHASE', 'PROCESSED') THEN RAISE EXCEPTION 'T5f FAIL: % %', v_type, v_status; END IF;
  PERFORM pg_temp.ok('T5f the canonical type and status come from the approved code map (a typed-in type is ignored)');
  PERFORM pg_temp.expect_fail('T5g an exact replay of a record is refused (DM-9)',
    $q$INSERT INTO investor.investor_txn (tenant_id, txn_date, rta_txn_ref, folio_id, plan_id, txn_type, received_at, rta_code, feed_kind,
                                          rta_record_ref, content_hash, txn_type_raw, rta_status_raw, load_run_id, source_system, source_record_ref)
       VALUES ('00000000-0000-0000-0000-00000000000a','2026-12-01','T-1','d4000000-0000-0000-0000-000000000301','31000000-0000-0000-0000-000000000001',
               'PURCHASE',now(),'CAMS','FINAL','2026-12-02',decode(repeat('31', 32), 'hex'),'P','OK','d4000000-0000-0000-0000-000000000101','CAMS','r1')$q$,
    '23505', 'REPLAY');
  PERFORM pg_temp.expect_fail('T5h the same record reference with different content needs an approved correction (INT-001 IN6)',
    $q$INSERT INTO investor.investor_txn (tenant_id, txn_date, rta_txn_ref, folio_id, plan_id, txn_type, received_at, rta_code, feed_kind,
                                          rta_record_ref, content_hash, txn_type_raw, rta_status_raw, load_run_id, source_system, source_record_ref)
       VALUES ('00000000-0000-0000-0000-00000000000a','2026-12-01','T-1','d4000000-0000-0000-0000-000000000301','31000000-0000-0000-0000-000000000001',
               'PURCHASE',now(),'CAMS','PROVISIONAL','2026-12-01',decode(repeat('32', 32), 'hex'),'P','OK','d4000000-0000-0000-0000-000000000101','CAMS','r1')$q$,
    '23514', 'RECORD_CONFLICT');
  INSERT INTO investor.investor_txn (tenant_id, txn_date, txn_id, rta_txn_ref, folio_id, plan_id, txn_type, received_at, gross_amount, net_amount,
                                     applicable_nav, units, rta_code, feed_kind, rta_record_ref, content_hash, txn_type_raw, rta_status_raw,
                                     load_run_id, source_system, source_record_ref, supersedes_txn_date, supersedes_txn_id)
  VALUES ('00000000-0000-0000-0000-00000000000a','2026-12-01','d4000000-0000-0000-0000-000000005002','T-1','d4000000-0000-0000-0000-000000000301',
          '31000000-0000-0000-0000-000000000001','PURCHASE',now(),10000,9999.5,100.25,99.7456,'CAMS','FINAL','2026-12-02',
          decode(repeat('33', 32), 'hex'),'P','OK','d4000000-0000-0000-0000-000000000101','CAMS','r2','2026-12-01','d4000000-0000-0000-0000-00000000dead');
  SELECT supersedes_txn_id INTO v_sup FROM investor.investor_txn WHERE txn_id = 'd4000000-0000-0000-0000-000000005002';
  SELECT txn_id INTO v_cur FROM investor.txn_current WHERE rta_code = 'CAMS' AND rta_txn_ref = 'T-1';
  IF v_sup <> 'd4000000-0000-0000-0000-000000005001' OR v_cur <> 'd4000000-0000-0000-0000-000000005002' THEN
    RAISE EXCEPTION 'T5i FAIL: supersedes % current %', v_sup, v_cur;
  END IF;
  PERFORM pg_temp.ok('T5i a newer RTA record is a new row linked by the database to the one it supersedes; the current pointer moves');
  PERFORM pg_temp.expect_fail('T5j an RTA transaction record never changes',
    $q$UPDATE investor.investor_txn SET units = 1 WHERE txn_id = 'd4000000-0000-0000-0000-000000005002'$q$, '42501', 'IMMUTABLE_RECORD');
  PERFORM pg_temp.expect_fail('T5k check_status is set only by a check result',
    $q$UPDATE investor.investor_txn SET check_status = 'MATCHED' WHERE txn_id = 'd4000000-0000-0000-0000-000000005002'$q$, '42501', 'IMMUTABLE_RECORD');
  PERFORM pg_temp.expect_fail('T5l the current pointer is written only by the transaction''s trigger',
    $q$UPDATE investor.txn_current SET txn_id = 'd4000000-0000-0000-0000-000000005001' WHERE rta_txn_ref = 'T-1'$q$, '42501', 'IMMUTABLE_RECORD');
  INSERT INTO investor.txn_check_result (tenant_id, txn_date, txn_id, check_code, outcome, expected_value, actual_value, engine_version, rule_set_ref) VALUES
   ('00000000-0000-0000-0000-00000000000a','2026-12-01','d4000000-0000-0000-0000-000000005002','UNITS','MATCHED',99.7456,99.7456,'FE-07@0.1.0','RS-1'),
   ('00000000-0000-0000-0000-00000000000a','2026-12-01','d4000000-0000-0000-0000-000000005002','AMOUNT','FLAGGED',9999.5,9999.0,'FE-07@0.1.0','RS-1');
  SELECT check_status INTO v_chk FROM investor.investor_txn WHERE txn_id = 'd4000000-0000-0000-0000-000000005002';
  IF v_chk <> 'FLAGGED' THEN RAISE EXCEPTION 'T5m FAIL: check_status %', v_chk; END IF;
  PERFORM pg_temp.ok('T5m a FLAGGED check result flags the transaction (DM-13); the RTA record itself is untouched');
END $$;

DO $$
BEGIN
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000009');
  PERFORM pg_temp.expect_fail('T5n nominees of a folio never share more than 100 % on a date',
    $q$INSERT INTO investor.nominee (tenant_id, folio_id, nominee_seq, valid_period, name_ciphertext, share_pct, load_run_id, source_system, source_record_ref)
       VALUES ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000000301',1,'[2026-01-01,)','\x0a',60,'d4000000-0000-0000-0000-000000000101','CAMS','N1'),
              ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000000301',2,'[2026-06-01,)','\x0b',50,'d4000000-0000-0000-0000-000000000101','CAMS','N2')$q$,
    '23514', 'NOMINEE_SHARES');
  PERFORM pg_temp.expect_fail('T5o a folio has at most one default payout account on a date',
    $q$INSERT INTO investor.bank_account_version (tenant_id, bank_account_id, folio_id, valid_period, account_number_ciphertext, account_hmac, account_last4,
                                                  ifsc, account_type, is_default_payout, verification_status, load_run_id, source_system, source_record_ref)
       VALUES ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000000402','d4000000-0000-0000-0000-000000000301','[2026-03-01,)',
               '\x04', decode(repeat('23', 32), 'hex'),'1111','ICIC0000001','SAVINGS',true,'VERIFIED','d4000000-0000-0000-0000-000000000101','CAMS','BA-2')$q$,
    '23P01');
  PERFORM pg_temp.expect_fail('T5p a payout needs a transaction of its kind and folio',
    $q$INSERT INTO investor.payout (tenant_id, payout_kind, txn_date, txn_id, folio_id, amount, due_date)
       VALUES ('00000000-0000-0000-0000-00000000000a','REDEMPTION','2026-12-01','d4000000-0000-0000-0000-000000005002',
               'd4000000-0000-0000-0000-000000000301',9999.5,'2026-12-04')$q$, '23514', 'WRONG_TRANSACTION');
END $$;

DO $$
BEGIN
  -- A redemption and its payout (FR-D13-020, D-52).
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000009');
  INSERT INTO investor.investor_txn (tenant_id, txn_date, txn_id, rta_txn_ref, folio_id, plan_id, txn_type, received_at, gross_amount, net_amount,
                                     applicable_nav, units, rta_code, feed_kind, rta_record_ref, content_hash, txn_type_raw, rta_status_raw,
                                     load_run_id, source_system, source_record_ref)
  VALUES ('00000000-0000-0000-0000-00000000000a','2026-12-01','d4000000-0000-0000-0000-000000005003','T-2','d4000000-0000-0000-0000-000000000301',
          '31000000-0000-0000-0000-000000000001','REDEMPTION',now(),5000,5000,100.25,-49.8753,'CAMS','FINAL','2026-12-02',
          decode(repeat('34', 32), 'hex'),'R','OK','d4000000-0000-0000-0000-000000000101','CAMS','r3');
  INSERT INTO investor.payout (tenant_id, payout_id, payout_kind, txn_date, txn_id, folio_id, amount, due_date)
  VALUES ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000005101','REDEMPTION','2026-12-01','d4000000-0000-0000-0000-000000005003',
          'd4000000-0000-0000-0000-000000000301',5000,'2026-12-04');
  PERFORM pg_temp.expect_fail('T5q a payout moves only on a bank or RTA status in a load run (D-52)',
    $q$UPDATE investor.payout SET state = 'PAYOUT_INITIATED' WHERE payout_id = 'd4000000-0000-0000-0000-000000005101'$q$, '42501', 'MIRROR_FIELD');
  UPDATE investor.payout SET state = 'PAYOUT_INITIATED', status_load_run_id = 'd4000000-0000-0000-0000-000000000101'
   WHERE payout_id = 'd4000000-0000-0000-0000-000000005101';
  PERFORM pg_temp.ok('T5r with the status from a running load run the payout moves');
  PERFORM pg_temp.expect_fail('T5s the due date never changes',
    $q$UPDATE investor.payout SET due_date = '2026-12-10' WHERE payout_id = 'd4000000-0000-0000-0000-000000005101'$q$, '42501', 'IMMUTABLE_RECORD');
END $$;

DO $$
BEGIN
  -- Service requests (FR-D13-024) and data flags (D-53).
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000004');
  INSERT INTO investor.service_request (tenant_id, request_id, folio_id, request_type, channel, description, due_at)
  VALUES ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000005201','d4000000-0000-0000-0000-000000000301','BANK_CHANGE','EMAIL',
          'change bank account', now() + interval '5 days');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000009');
  PERFORM pg_temp.expect_fail('T5t a service identity cannot move a service request (BRL-D13-008)',
    $q$UPDATE investor.service_request SET state = 'VALIDATED' WHERE request_id = 'd4000000-0000-0000-0000-000000005201'$q$, '42501', 'NOT_A_PERSON');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000004');
  UPDATE investor.service_request SET state = 'VALIDATED' WHERE request_id = 'd4000000-0000-0000-0000-000000005201';
  UPDATE investor.service_request SET state = 'SENT_TO_RTA', rta_request_ref = 'CAMS-SR-77' WHERE request_id = 'd4000000-0000-0000-0000-000000005201';
  PERFORM pg_temp.expect_fail('T5u only the RTA feed confirms completion (its loader, in a running load run)',
    $q$UPDATE investor.service_request SET state = 'COMPLETED', completion_load_run_id = 'd4000000-0000-0000-0000-000000000101'
        WHERE request_id = 'd4000000-0000-0000-0000-000000005201'$q$, '42501', 'NOT_THE_LOADER');
  INSERT INTO investor.data_flag (tenant_id, flag_id, subject_type, folio_id, field_name, reason)
  VALUES ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000005301','FOLIO','d4000000-0000-0000-0000-000000000301','bank_account',
          'investor says the account is closed');
  UPDATE investor.data_flag SET state = 'SENT_TO_RTA', correction_request_id = 'd4000000-0000-0000-0000-000000005201'
   WHERE flag_id = 'd4000000-0000-0000-0000-000000005301';
  PERFORM pg_temp.expect_fail('T5v a flag is cleared only by the RTA feed that corrected the record',
    $q$UPDATE investor.data_flag SET state = 'CLEARED', cleared_by_load_run_id = 'd4000000-0000-0000-0000-000000000101'
        WHERE flag_id = 'd4000000-0000-0000-0000-000000005301'$q$, '42501', 'NOT_THE_LOADER');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000009');
  UPDATE investor.service_request SET state = 'COMPLETED', completion_load_run_id = 'd4000000-0000-0000-0000-000000000101'
   WHERE request_id = 'd4000000-0000-0000-0000-000000005201';
  UPDATE investor.data_flag SET state = 'CLEARED', cleared_by_load_run_id = 'd4000000-0000-0000-0000-000000000101'
   WHERE flag_id = 'd4000000-0000-0000-0000-000000005301';
  PERFORM pg_temp.ok('T5w the RTA feed''s loader completes the request and clears the flag');
END $$;

DO $$
DECLARE v_by uuid;
BEGIN
  -- Complaints (FR-D13-025, BRL-D13-010).
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000004');
  INSERT INTO investor.complaint (tenant_id, complaint_id, folio_id, source, category_code, description, due_at, scores_ref)
  VALUES ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000005401','d4000000-0000-0000-0000-000000000301','SCORES','PAYOUT_DELAY',
          'redemption not received', now() + interval '21 days','SEBIE/2026/0001');
  UPDATE investor.complaint SET state = 'ACKNOWLEDGED' WHERE complaint_id = 'd4000000-0000-0000-0000-000000005401';
  UPDATE investor.complaint SET state = 'UNDER_INVESTIGATION' WHERE complaint_id = 'd4000000-0000-0000-0000-000000005401';
  PERFORM pg_temp.expect_fail('T5x RESOLVED needs a resolution note and the approved reply',
    $q$UPDATE investor.complaint SET state = 'RESOLVED', resolution_note = 'paid on 3 Dec' WHERE complaint_id = 'd4000000-0000-0000-0000-000000005401'$q$,
    '23514', 'new row for relation "complaint" violates check constraint');
  UPDATE investor.complaint SET state = 'RESOLVED', resolution_note = 'paid on 3 Dec', reply_approval_request_id = 'd4000000-0000-0000-0000-0000000000ac'
   WHERE complaint_id = 'd4000000-0000-0000-0000-000000005401';
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000009');
  PERFORM pg_temp.expect_fail('T5y a service identity never closes a complaint (BRL-D13-008)',
    $q$UPDATE investor.complaint SET state = 'CLOSED', root_cause_code = 'BANK_DELAY', scores_closed_on = '2026-12-03'
        WHERE complaint_id = 'd4000000-0000-0000-0000-000000005401'$q$, '42501', 'NOT_A_PERSON');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000004');
  PERFORM pg_temp.expect_fail('T5z a SCORES complaint closes only once SEBI has closed it on SCORES (BRL-D13-010)',
    $q$UPDATE investor.complaint SET state = 'CLOSED', root_cause_code = 'BANK_DELAY' WHERE complaint_id = 'd4000000-0000-0000-0000-000000005401'$q$,
    '23514', 'new row for relation "complaint" violates check constraint');
  UPDATE investor.complaint SET state = 'CLOSED', root_cause_code = 'BANK_DELAY', scores_closed_on = '2026-12-03',
                                closed_by = '10000000-0000-0000-0000-000000000001'
   WHERE complaint_id = 'd4000000-0000-0000-0000-000000005401';
  SELECT closed_by INTO v_by FROM investor.complaint WHERE complaint_id = 'd4000000-0000-0000-0000-000000005401';
  IF v_by <> '10000000-0000-0000-0000-000000000004' THEN RAISE EXCEPTION 'T5aa FAIL: closed_by %', v_by; END IF;
  PERFORM pg_temp.ok('T5aa a person closes the complaint with root cause and SEBI closure; closed_by is the acting user');
  PERFORM pg_temp.expect_fail('T5ab a closed complaint does not change; it is reopened first',
    $q$UPDATE investor.complaint SET resolution_note = 'edited' WHERE complaint_id = 'd4000000-0000-0000-0000-000000005401'$q$, '42501', 'IMMUTABLE_RECORD');
  UPDATE investor.complaint SET state = 'REOPENED' WHERE complaint_id = 'd4000000-0000-0000-0000-000000005401';
  IF EXISTS (SELECT 1 FROM investor.complaint WHERE complaint_id = 'd4000000-0000-0000-0000-000000005401'
                AND (resolution_note IS NOT NULL OR reply_approval_request_id IS NOT NULL OR closed_by IS NOT NULL)) THEN
    RAISE EXCEPTION 'T5ab2 FAIL: a reopened complaint kept its old resolution';
  END IF;
  PERFORM pg_temp.ok('T5ab2 a reopened complaint needs a new resolution and reply approval');
END $$;

DO $$
BEGIN
  -- Consent and communications (D-55, BRL-D13-011).
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000009');
  INSERT INTO investor.communication (tenant_id, communication_id, investor_id, purpose_code, purpose_version_no, channel, sender)
  VALUES ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000005501','d4000000-0000-0000-0000-000000000201','MARKETING',1,'EMAIL','RTA');
  PERFORM pg_temp.expect_fail('T5ac a service identity never hands a message over to the sender (BRL-D13-008)',
    $q$UPDATE investor.communication SET state = 'HANDED_OVER' WHERE communication_id = 'd4000000-0000-0000-0000-000000005501'$q$, '42501', 'NOT_A_CHECKER');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000004');
  PERFORM pg_temp.expect_fail('T5ad no hand-over for a consent-based purpose without consent in force (BRL-D13-011)',
    $q$UPDATE investor.communication SET state = 'HANDED_OVER' WHERE communication_id = 'd4000000-0000-0000-0000-000000005501'$q$, '23514', 'NO_CONSENT');
  INSERT INTO investor.consent (tenant_id, consent_id, investor_id, purpose_code)
  VALUES ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000005601','d4000000-0000-0000-0000-000000000201','MARKETING');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000009');
  PERFORM pg_temp.expect_fail('T5ad2 a service identity records a consent only from a feed it is loading',
    $q$INSERT INTO investor.consent_version (tenant_id, consent_id, valid_period, status, captured_via, notice_version, evidence_ref, source_system)
       VALUES ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000005601','[2026-01-01,)','GRANTED','WEB','N-1','x','AMC_OS_WEB')$q$,
    '42501', 'NOT_A_PERSON');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000004');
  INSERT INTO investor.consent_version (tenant_id, consent_id, valid_period, status, captured_via, notice_version, evidence_ref, source_system)
  VALUES ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000005601','[2026-01-01,)','WITHDRAWN','WEB','N-1','web-log-1','AMC_OS_WEB');
  PERFORM pg_temp.expect_fail('T5ae a withdrawn consent does not count',
    $q$UPDATE investor.communication SET state = 'HANDED_OVER' WHERE communication_id = 'd4000000-0000-0000-0000-000000005601'
        OR communication_id = 'd4000000-0000-0000-0000-000000005501'$q$, '23514', 'NO_CONSENT');
END $$;

DO $$
DECLARE v_by uuid;
BEGIN
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000004');
  INSERT INTO investor.consent_version (tenant_id, consent_id, valid_period, status, captured_via, notice_version, evidence_ref, source_system)
  VALUES ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000005601','[2026-01-01,)','GRANTED','WEB','N-2','web-log-2','AMC_OS_WEB');
  UPDATE investor.communication SET state = 'HANDED_OVER' WHERE communication_id = 'd4000000-0000-0000-0000-000000005501';
  SELECT handed_over_by INTO v_by FROM investor.communication WHERE communication_id = 'd4000000-0000-0000-0000-000000005501';
  IF v_by <> '10000000-0000-0000-0000-000000000004' THEN RAISE EXCEPTION 'T5af FAIL: %', v_by; END IF;
  PERFORM pg_temp.ok('T5af with consent granted a person hands the message over; the sender stays the RTA (D-55)');
  -- Rights requests (FR-D13-030).
  INSERT INTO investor.rights_request (tenant_id, rights_request_id, investor_id, request_type, due_at)
  VALUES ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000005701','d4000000-0000-0000-0000-000000000201','ERASURE',now() + interval '30 days');
  UPDATE investor.rights_request SET state = 'IN_PROGRESS' WHERE rights_request_id = 'd4000000-0000-0000-0000-000000005701';
  PERFORM pg_temp.expect_fail('T5ag a refusal needs its legal reason (NFR-RET-005)',
    $q$UPDATE investor.rights_request SET state = 'REFUSED' WHERE rights_request_id = 'd4000000-0000-0000-0000-000000005701'$q$, '23514',
    'new row for relation "rights_request" violates check constraint');
  UPDATE investor.rights_request SET state = 'REFUSED', refusal_reason = 'investor records must be kept [VAL REG-001]'
   WHERE rights_request_id = 'd4000000-0000-0000-0000-000000005701';
  PERFORM pg_temp.expect_fail('T5ah the deadline of a rights request never changes',
    $q$UPDATE investor.rights_request SET due_at = due_at + interval '1 year' WHERE rights_request_id = 'd4000000-0000-0000-0000-000000005701'$q$,
    '42501', 'IMMUTABLE_RECORD');
END $$;

DO $$
BEGIN
  -- Lots, flows and MF-platform files.
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000009');
  INSERT INTO investor.unit_lot (tenant_id, lot_id, folio_id, plan_id, txn_date, txn_id, lot_date, units, cost_amount, engine_version)
  VALUES ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000005801','d4000000-0000-0000-0000-000000000301',
          '31000000-0000-0000-0000-000000000001','2026-12-01','d4000000-0000-0000-0000-000000005002','2026-12-01',99.7456,9999.5,'FE-07@0.1.0');
  INSERT INTO investor.folio (tenant_id, folio_id, folio_number, primary_investor_id, holding_mode, load_run_id, source_system, source_record_ref)
  VALUES ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000000302','F-1002','d4000000-0000-0000-0000-000000000201','SINGLE',
          'd4000000-0000-0000-0000-000000000101','CAMS','FOL-2');
  INSERT INTO investor.investor_txn (tenant_id, txn_date, txn_id, rta_txn_ref, folio_id, plan_id, txn_type, received_at, units, rta_code, feed_kind,
                                     rta_record_ref, content_hash, txn_type_raw, rta_status_raw, load_run_id, source_system, source_record_ref)
  VALUES ('00000000-0000-0000-0000-00000000000a','2026-12-01','d4000000-0000-0000-0000-000000005004','T-3','d4000000-0000-0000-0000-000000000302',
          '31000000-0000-0000-0000-000000000001','REDEMPTION',now(),-10,'CAMS','FINAL','2026-12-02',decode(repeat('35', 32), 'hex'),'R','OK',
          'd4000000-0000-0000-0000-000000000101','CAMS','r4');
  PERFORM pg_temp.expect_fail('T5ai2 a lot is used only by a transaction of its own folio and plan',
    $q$INSERT INTO investor.unit_lot_use (tenant_id, lot_id, txn_date, txn_id, units_used, engine_version) VALUES
       ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000005801','2026-12-01','d4000000-0000-0000-0000-000000005004',1,'FE-07@0.1.0')$q$,
    '23514', 'WRONG_LOT');
  PERFORM pg_temp.expect_fail('T5ai a lot is never used for more units than it holds (checked at commit)',
    $q$INSERT INTO investor.unit_lot_use (tenant_id, lot_id, txn_date, txn_id, units_used, engine_version) VALUES
       ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000005801','2026-12-01','d4000000-0000-0000-0000-000000005003',60,'FE-07@0.1.0'),
       ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000005801','2026-12-01','d4000000-0000-0000-0000-000000005003',40,'FE-07@0.1.0')$q$,
    '23514', 'LOT_OVERUSED');
  PERFORM pg_temp.expect_fail('T5aj a flow batch''s net flow is inflow minus outflow',
    $q$INSERT INTO investor.flow_batch (tenant_id, scheme_id, plan_id, business_date, flow_kind, load_run_id, gross_inflow_amount, gross_outflow_amount,
                                        net_flow_amount, units_in, units_out)
       VALUES ('00000000-0000-0000-0000-00000000000a','30000000-0000-0000-0000-000000000001','31000000-0000-0000-0000-000000000001','2026-12-01',
               'PROVISIONAL','d4000000-0000-0000-0000-000000000101',10000,5000,4000,99.7456,49.8753)$q$, '23514',
    'new row for relation "flow_batch" violates check constraint');
  PERFORM pg_temp.expect_fail('T5ak an MF-platform file needs its approval request',
    $q$INSERT INTO investor.platform_file (tenant_id, platform_code, file_type, business_date, connection_id, idempotency_key, client_reference)
       VALUES ('00000000-0000-0000-0000-00000000000a','MF_PLATFORM_X','TXN_FEED','2026-12-01','d4000000-0000-0000-0000-000000000c01','wf-1|send|1','PF-1')$q$,
    '23502');
  INSERT INTO investor.platform_file (tenant_id, platform_file_id, platform_code, file_type, business_date, connection_id, idempotency_key,
                                      client_reference, approval_request_id)
  VALUES ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000005901','MF_PLATFORM_X','TXN_FEED','2026-12-01',
          'd4000000-0000-0000-0000-000000000c01','wf-1|send|1','PF-1','d4000000-0000-0000-0000-0000000000ad');
  PERFORM pg_temp.expect_fail('T5al SENT needs sent_at; ACCEPTED needs an acknowledged delivery',
    $q$UPDATE investor.platform_file SET delivery_state = 'SENT' WHERE platform_file_id = 'd4000000-0000-0000-0000-000000005901'$q$, '23514',
    'new row for relation "platform_file" violates check constraint');
  PERFORM pg_temp.expect_fail('T5am the keys of an outbound file never change (OUT2)',
    $q$UPDATE investor.platform_file SET client_reference = 'PF-2' WHERE platform_file_id = 'd4000000-0000-0000-0000-000000005901'$q$, '42501', 'IMMUTABLE_RECORD');
END $$;

-- =====================================================================
-- T6  Cross-tenant isolation on the new tables (M2)
-- =====================================================================
DO $$
DECLARE n int;
BEGIN
  PERFORM set_config('app.tenant_id', '00000000-0000-0000-0000-00000000000b', true);
  SELECT (SELECT count(*) FROM workflow.approval_request) + (SELECT count(*) FROM workflow.task)
       + (SELECT count(*) FROM operations.recon_break) + (SELECT count(*) FROM operations.day_close)
       + (SELECT count(*) FROM documents.document) + (SELECT count(*) FROM investor.investor_version)
       + (SELECT count(*) FROM investor.investor_txn) + (SELECT count(*) FROM investor.complaint)
       + (SELECT count(*) FROM trading.approval_ref) + (SELECT count(*) FROM analytics.order_approval_mismatch)
       + (SELECT count(*) FROM investor.unit_balance) INTO n;
  IF n <> 0 THEN RAISE EXCEPTION 'T6a FAIL: tenant B sees % rows of tenant A', n; END IF;
  PERFORM pg_temp.ok('T6a tenant B sees none of tenant A''s rows in the new tables and views');
  PERFORM pg_temp.expect_fail('T6b tenant B cannot write a row for tenant A',
    $q$INSERT INTO operations.exception (tenant_id, business_date, source_module, category, is_critical, description)
       VALUES ('00000000-0000-0000-0000-00000000000a','2026-12-01','D12','X',false,'x')$q$, '42501');
END $$;

RESET ROLE;
\echo 'All tests passed.'
-- End of DBT-004.
