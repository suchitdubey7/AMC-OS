-- =====================================================================
-- DBT-003  AMC OS - Step 16c database tests (status: Draft, WP4 / GOV-006 Step 16, part c)
-- Run after every file in database/ddl and after DBT-000, DBT-001 and DBT-002 (it reuses their
-- tenants, users, scheme, plan, securities, counterparties, broker, portfolio and orders):
--   psql -v ON_ERROR_STOP=1 -f DBT-003_step16c_tests.sql
-- Every test prints PASS or raises an exception (which stops the run).
-- Rule numbers (M5, M7, M12, M14 ...) are DA-001 §1 modelling rules; BT-n are DDL-001 §00.
-- Users (DBT-000 / DBT-001): ...0001 fund accountant, ...0002 head of fund accounting,
-- ...0004 compliance officer, ...0009 service identity (AI agent).
-- T10 adds the Step 16b tests left open by reviews STEP-16b round 3 Minor 5 / STEP-16bb round 1 Nit 9.
-- =====================================================================
\set QUIET on
CREATE OR REPLACE FUNCTION pg_temp.ok(msg text) RETURNS void LANGUAGE plpgsql AS $$
BEGIN RAISE NOTICE 'PASS  %', msg; END $$;

CREATE OR REPLACE FUNCTION pg_temp.as_a(p_user text DEFAULT '10000000-0000-0000-0000-000000000002') RETURNS void
LANGUAGE plpgsql AS $$
BEGIN
  PERFORM set_config('app.tenant_id', '00000000-0000-0000-0000-00000000000a', true);
  PERFORM set_config('app.user_id', p_user, true);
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

-- A completed pre-trade check of one order version with one result of the given outcome, and the
-- OMS's copy of it (as Compliance and the OMS would write them through their interfaces).
-- Returns the result ID.
CREATE OR REPLACE FUNCTION pg_temp.pretrade_check(p_order uuid, p_version int, p_outcome text, p_copy_outcome text DEFAULT NULL)
RETURNS uuid LANGUAGE plpgsql AS $$
DECLARE v_run uuid := gen_random_uuid(); v_res uuid := gen_random_uuid();
BEGIN
  INSERT INTO compliance.check_run (tenant_id, check_run_id, check_kind, scheme_id, order_id, order_version, checked_on, engine_version, input_manifest)
  VALUES ('00000000-0000-0000-0000-00000000000a', v_run, 'PRE_TRADE', '30000000-0000-0000-0000-000000000001', p_order, p_version,
          '2026-11-24', 'FE-04@0.1.0', '{"snapshot":"s-1"}');
  INSERT INTO compliance.check_result (tenant_id, checked_on, result_id, check_kind, scheme_id, order_id, order_version, rule_id, rule_version,
                                       outcome, measured_value, threshold_value, input_hash, check_run_id)
  VALUES ('00000000-0000-0000-0000-00000000000a', '2026-11-24', v_res, 'PRE_TRADE', '30000000-0000-0000-0000-000000000001', p_order, p_version,
          'c2000000-0000-0000-0000-000000000001', 1, p_outcome, 10.5, 10, decode(repeat('ab', 32), 'hex'), v_run);
  UPDATE compliance.check_run SET state = 'COMPLETED' WHERE check_run_id = v_run;
  INSERT INTO trading.compliance_result_ref (tenant_id, order_id, order_version, check_kind, check_result_id, checked_on, outcome)
  VALUES ('00000000-0000-0000-0000-00000000000a', p_order, p_version, 'PRE_TRADE', v_res, '2026-11-24', coalesce(p_copy_outcome, p_outcome));
  RETURN v_res;
END $$;

-- =====================================================================
-- C  Catalogue checks (run as migration owner)
-- =====================================================================
DO $$
DECLARE n int; v text;
BEGIN
  -- M7 / BT: every version table in part c's schemas has the three bi-temporal triggers and an
  -- insert-only closure table the application cannot update.
  SELECT count(*), string_agg(s.nspname || '.' || k.relname, ', ') INTO n, v
    FROM pg_class k JOIN pg_namespace s ON s.oid = k.relnamespace
   WHERE k.relkind = 'r' AND s.nspname IN ('compliance','risk','accounting','valuation','nav')
     AND EXISTS (SELECT 1 FROM pg_attribute a WHERE a.attrelid = k.oid AND a.attname = 'superseded_at' AND NOT a.attisdropped)
     AND ((SELECT count(*) FROM pg_trigger t WHERE t.tgrelid = k.oid AND t.tgname IN ('bt_stamp','bt_supersede','bt_guard')) <> 3
          OR to_regclass(format('%I.%I', s.nspname, k.relname || '_closure')) IS NULL
          OR has_table_privilege('amc_app', format('%I.%I', s.nspname, k.relname || '_closure'), 'UPDATE'));
  IF n <> 0 THEN RAISE EXCEPTION 'C1 FAIL: version tables without the BT triggers or a closed closure table: %', v; END IF;
  SELECT count(*), string_agg(s.nspname || '.' || k.relname, ', ' ORDER BY 1) INTO n, v
    FROM pg_class k JOIN pg_namespace s ON s.oid = k.relnamespace
   WHERE k.relkind = 'r' AND s.nspname IN ('compliance','risk','accounting','valuation','nav')
     AND EXISTS (SELECT 1 FROM pg_attribute a WHERE a.attrelid = k.oid AND a.attname = 'superseded_at' AND NOT a.attisdropped);
  IF n <> 4 THEN RAISE EXCEPTION 'C1 FAIL: expected 4 version tables in part c, found % (%)', n, v; END IF;
  PERFORM pg_temp.ok('C1 all 4 version tables of part c have the BT triggers and an insert-only closure table');
END $$;

DO $$
DECLARE n int; v text;
BEGIN
  -- M14: every transition table has exactly one (NEW) row and is read-only for the application.
  SELECT count(*), string_agg(s.nspname || '.' || k.relname, ', ') INTO n, v
    FROM pg_class k JOIN pg_namespace s ON s.oid = k.relnamespace
   WHERE k.relkind = 'r' AND s.nspname IN ('compliance','risk','accounting','valuation','nav')
     AND k.relname LIKE '%\_transition'
     AND (has_table_privilege('amc_app', k.oid, 'INSERT') OR has_table_privilege('amc_app', k.oid, 'UPDATE'));
  IF n <> 0 THEN RAISE EXCEPTION 'C2 FAIL: transition tables writable by amc_app: %', v; END IF;
  FOR v IN SELECT format('%I.%I', s.nspname, k.relname) FROM pg_class k JOIN pg_namespace s ON s.oid = k.relnamespace
            WHERE k.relkind = 'r' AND s.nspname IN ('compliance','risk','accounting','valuation','nav') AND k.relname LIKE '%\_transition'
  LOOP
    EXECUTE format('SELECT count(*) FROM %s WHERE from_state = ''(NEW)'' AND cause = ''CREATE''', v) INTO n;
    IF n <> 1 THEN RAISE EXCEPTION 'C2 FAIL: % has % initial-state rows, expected 1', v, n; END IF;
  END LOOP;
  SELECT count(*) INTO n FROM pg_class k JOIN pg_namespace s ON s.oid = k.relnamespace
   WHERE k.relkind = 'r' AND s.nspname IN ('compliance','risk','accounting','valuation','nav') AND k.relname LIKE '%\_transition';
  IF n <> 30 THEN RAISE EXCEPTION 'C2 FAIL: expected 30 transition tables in part c, found %', n; END IF;
  PERFORM pg_temp.ok('C2 all 30 transition tables of part c: one initial state each, read-only for the application');
END $$;

DO $$
DECLARE n int; v text;
BEGIN
  -- M6: no "effective" column left; M5: amounts at least numeric(24,4), units numeric(24,6),
  -- prices numeric(24,8), unrounded NAV numeric(30,12); no float or money type.
  SELECT count(*), string_agg(table_schema || '.' || table_name, ', ') INTO n, v
    FROM information_schema.columns
   WHERE table_schema IN ('compliance','risk','accounting','valuation','nav') AND column_name = 'effective';
  IF n <> 0 THEN RAISE EXCEPTION 'C3 FAIL: effective columns left: %', v; END IF;
  SELECT count(*), string_agg(table_schema || '.' || table_name || '.' || column_name || '=' || numeric_precision || ',' || numeric_scale, ', ')
    INTO n, v
    FROM information_schema.columns
   WHERE table_schema IN ('compliance','risk','accounting','valuation','nav') AND data_type = 'numeric'
     AND ((column_name ~ '(amount|_value$|balance|net_assets|total_)' AND column_name !~ '(metric|result|threshold|shock|measured|param|proposed|decided|observed|per_unit)'
           AND (numeric_scale <> 4 OR numeric_precision < 24))
       OR (column_name ~ '(units|quantity)' AND (numeric_scale <> 6 OR numeric_precision < 24))
       OR (column_name ~ '(^price$|_price$|proposed_value|decided_value)' AND (numeric_scale <> 8 OR numeric_precision < 24))
       OR (column_name = 'nav_unrounded' AND (numeric_scale <> 12 OR numeric_precision < 30)));
  IF n <> 0 THEN RAISE EXCEPTION 'C3 FAIL: columns below the M5 minimum: %', v; END IF;
  SELECT count(*) INTO n FROM information_schema.columns
   WHERE table_schema IN ('compliance','risk','accounting','valuation','nav','analytics')
     AND data_type IN ('real','double precision','money');
  IF n <> 0 THEN RAISE EXCEPTION 'C3 FAIL: % float or money columns', n; END IF;
  PERFORM pg_temp.ok('C3 no "effective" columns (M6); amounts, units, prices and NAV meet the M5 minimum; no float or money');
END $$;

DO $$
DECLARE n int; v text;
BEGIN
  -- M2: every tenant table of part c (partitions included) has forced row-level security.
  SELECT count(*), string_agg(s.nspname || '.' || k.relname, ', ') INTO n, v
    FROM pg_class k JOIN pg_namespace s ON s.oid = k.relnamespace
   WHERE k.relkind IN ('r','p') AND s.nspname IN ('compliance','risk','accounting','valuation','nav')
     AND EXISTS (SELECT 1 FROM pg_attribute a WHERE a.attrelid = k.oid AND a.attname = 'tenant_id' AND NOT a.attisdropped)
     AND NOT (k.relrowsecurity AND k.relforcerowsecurity);
  IF n <> 0 THEN RAISE EXCEPTION 'C4 FAIL: tenant tables without forced RLS: %', v; END IF;
  -- The reconciliation view runs with the reader's rights (security_invoker).
  SELECT count(*) INTO n FROM pg_class WHERE oid = 'analytics.order_compliance_mismatch'::regclass
     AND reloptions @> ARRAY['security_invoker=true'];
  IF n <> 1 THEN RAISE EXCEPTION 'C4 FAIL: analytics.order_compliance_mismatch is not security_invoker'; END IF;
  PERFORM pg_temp.ok('C4 every tenant table of part c has forced RLS; the reconciliation view is security_invoker');
END $$;

-- =====================================================================
-- Fixtures for tenant A (as the application role)
-- =====================================================================
SET ROLE amc_app;
BEGIN;
SELECT pg_temp.as_a('10000000-0000-0000-0000-000000000004');
INSERT INTO compliance.regulation (tenant_id, regulation_id, source, reference) VALUES
 ('00000000-0000-0000-0000-00000000000a','c1000000-0000-0000-0000-000000000001','SEBI','MC-MF-2026');
INSERT INTO compliance.regulation_version (tenant_id, regulation_id, valid_period, document_title, domain, responsible_dept,
                                           verification_status, classification, approval_request_id) VALUES
 ('00000000-0000-0000-0000-00000000000a','c1000000-0000-0000-0000-000000000001','[2026-01-01,)','Master Circular for Mutual Funds',
  'INVESTMENT_LIMITS','DEP-09','DOCUMENT_VERIFIED','REG','f0000000-0000-0000-0000-0000000000c1');
INSERT INTO compliance.rule (tenant_id, rule_id, rule_code, regulation_id, rule_class) VALUES
 ('00000000-0000-0000-0000-00000000000a','c2000000-0000-0000-0000-000000000001','SINGLE_ISSUER_EQ','c1000000-0000-0000-0000-000000000001','REGULATORY'),
 ('00000000-0000-0000-0000-00000000000a','c2000000-0000-0000-0000-000000000002','RISK_DURATION','c1000000-0000-0000-0000-000000000001','INTERNAL_RISK'),
 ('00000000-0000-0000-0000-00000000000a','c2000000-0000-0000-0000-000000000003','HOUSE_ISSUER','c1000000-0000-0000-0000-000000000001','HOUSE_LIMIT');
INSERT INTO compliance.rule_version (tenant_id, rule_id, version_no, definition, severity, timing, valid_period, author_user_id) VALUES
 ('00000000-0000-0000-0000-00000000000a','c2000000-0000-0000-0000-000000000001',1,'{"measure":"issuer_pct"}','BLOCK','BOTH','[2026-01-01,)',
  '10000000-0000-0000-0000-000000000001'),
 ('00000000-0000-0000-0000-00000000000a','c2000000-0000-0000-0000-000000000002',1,'{"measure":"duration"}','WARN','POST','[2026-01-01,)',
  '10000000-0000-0000-0000-000000000004'),
 ('00000000-0000-0000-0000-00000000000a','c2000000-0000-0000-0000-000000000003',1,'{"measure":"issuer_pct"}','BLOCK','PRE','[2026-01-01,)',
  '10000000-0000-0000-0000-000000000004');
INSERT INTO compliance.rule_parameter (tenant_id, rule_id, version_no, param_name, param_value) VALUES
 ('00000000-0000-0000-0000-00000000000a','c2000000-0000-0000-0000-000000000001',1,'max_pct_net_assets',10);
COMMIT;

-- =====================================================================
-- T1  Rule versions: PRD-008 §4.3 lifecycle, tests, maker-checker, D-38 (M11, M14)
-- =====================================================================
DO $$
DECLARE v_author uuid; v_appr uuid; v_tp boolean;
BEGIN
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000004');
  SELECT author_user_id INTO v_author FROM compliance.rule_version WHERE rule_id = 'c2000000-0000-0000-0000-000000000001';
  IF v_author <> '10000000-0000-0000-0000-000000000004' THEN RAISE EXCEPTION 'T1a FAIL: author %', v_author; END IF;
  PERFORM pg_temp.ok('T1a a rule version''s author is the acting user, not a typed-in value');
  PERFORM pg_temp.expect_fail('T1b a rule''s code and class never change',
    $q$UPDATE compliance.rule SET rule_class = 'MANDATE' WHERE rule_id = 'c2000000-0000-0000-0000-000000000003'$q$, '42501', 'IMMUTABLE_RECORD');
  PERFORM pg_temp.expect_fail('T1c DRAFT -> TESTED needs a passed test run covering every test case (WF-034)',
    $q$UPDATE compliance.rule_version SET status = 'TESTED' WHERE rule_id = 'c2000000-0000-0000-0000-000000000001'$q$, '23514', 'TESTS_NOT_PASSED');
  INSERT INTO compliance.rule_test_case (tenant_id, rule_id, version_no, name, input, expected_outcome) VALUES
   ('00000000-0000-0000-0000-00000000000a','c2000000-0000-0000-0000-000000000001',1,'over limit','{"issuer_pct":"10.5"}','BLOCK'),
   ('00000000-0000-0000-0000-00000000000a','c2000000-0000-0000-0000-000000000001',1,'at limit','{"issuer_pct":"10"}','PASS');
  INSERT INTO compliance.rule_test_run (tenant_id, rule_id, version_no, engine_version, cases_total, cases_passed, outcome) VALUES
   ('00000000-0000-0000-0000-00000000000a','c2000000-0000-0000-0000-000000000001',1,'FE-04@0.1.0',1,1,'PASSED');
  PERFORM pg_temp.expect_fail('T1d a passed run that does not cover every test case is not enough',
    $q$UPDATE compliance.rule_version SET status = 'TESTED' WHERE rule_id = 'c2000000-0000-0000-0000-000000000001'$q$, '23514', 'TESTS_NOT_PASSED');
  PERFORM pg_temp.expect_fail('T1e a test run marked PASSED with a failed case is refused',
    $q$INSERT INTO compliance.rule_test_run (tenant_id, rule_id, version_no, engine_version, cases_total, cases_passed, outcome)
       VALUES ('00000000-0000-0000-0000-00000000000a','c2000000-0000-0000-0000-000000000001',1,'FE-04@0.1.0',2,1,'PASSED')$q$,
    '23514', 'new row for relation "rule_test_run" violates check constraint "rule_test_run_outcome_ck"');
  INSERT INTO compliance.rule_test_run (tenant_id, rule_id, version_no, engine_version, cases_total, cases_passed, outcome) VALUES
   ('00000000-0000-0000-0000-00000000000a','c2000000-0000-0000-0000-000000000001',1,'FE-04@0.1.0',2,2,'PASSED');
  UPDATE compliance.rule_version SET status = 'TESTED', tests_passed = false WHERE rule_id = 'c2000000-0000-0000-0000-000000000001';
  SELECT tests_passed INTO v_tp FROM compliance.rule_version WHERE rule_id = 'c2000000-0000-0000-0000-000000000001';
  IF NOT v_tp THEN RAISE EXCEPTION 'T1f FAIL: tests_passed not set by the database'; END IF;
  PERFORM pg_temp.ok('T1f TESTED sets tests_passed from the test run (a typed-in value is ignored)');
  PERFORM pg_temp.expect_fail('T1g a TESTED version''s definition cannot change (BRL-D08-002)',
    $q$UPDATE compliance.rule_version SET definition = '{"measure":"other"}' WHERE rule_id = 'c2000000-0000-0000-0000-000000000001'$q$,
    '42501', 'IMMUTABLE_RECORD');
  PERFORM pg_temp.expect_fail('T1h parameters change only while the version is DRAFT',
    $q$UPDATE compliance.rule_parameter SET param_value = 12 WHERE rule_id = 'c2000000-0000-0000-0000-000000000001'$q$, '23514', 'PARENT_FROZEN');
  PERFORM pg_temp.expect_fail('T1i the author cannot approve the rule version (maker <> checker)',
    $q$UPDATE compliance.rule_version SET status = 'APPROVED', approval_request_id = 'f0000000-0000-0000-0000-0000000000c2'
        WHERE rule_id = 'c2000000-0000-0000-0000-000000000001'$q$, '42501', 'MAKER_CHECKER');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000009');
  PERFORM pg_temp.expect_fail('T1j a service identity cannot approve a rule version (AGENTS.md §2.1)',
    $q$UPDATE compliance.rule_version SET status = 'APPROVED', approval_request_id = 'f0000000-0000-0000-0000-0000000000c2'
        WHERE rule_id = 'c2000000-0000-0000-0000-000000000001'$q$, '42501', 'NOT_A_CHECKER');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000002');
  UPDATE compliance.rule_version SET status = 'APPROVED', approval_request_id = 'f0000000-0000-0000-0000-0000000000c2',
                                     approved_by = '10000000-0000-0000-0000-000000000004'
   WHERE rule_id = 'c2000000-0000-0000-0000-000000000001';
  SELECT approved_by INTO v_appr FROM compliance.rule_version WHERE rule_id = 'c2000000-0000-0000-0000-000000000001';
  IF v_appr <> '10000000-0000-0000-0000-000000000002' THEN RAISE EXCEPTION 'T1k FAIL: approver %', v_appr; END IF;
  PERFORM pg_temp.ok('T1k the approver is the acting user at APPROVED, not a typed-in value');
  -- D-38: an INTERNAL_RISK limit needs the Risk Committee minute reference.
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000004');
  INSERT INTO compliance.rule_test_case (tenant_id, rule_id, version_no, name, input, expected_outcome) VALUES
   ('00000000-0000-0000-0000-00000000000a','c2000000-0000-0000-0000-000000000002',1,'long duration','{"duration":"7"}','WARN');
  INSERT INTO compliance.rule_test_run (tenant_id, rule_id, version_no, engine_version, cases_total, cases_passed, outcome) VALUES
   ('00000000-0000-0000-0000-00000000000a','c2000000-0000-0000-0000-000000000002',1,'FE-04@0.1.0',1,1,'PASSED');
  UPDATE compliance.rule_version SET status = 'TESTED' WHERE rule_id = 'c2000000-0000-0000-0000-000000000002';
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000002');
  PERFORM pg_temp.expect_fail('T1l an INTERNAL_RISK limit is approved only with the Risk Committee minute (D-38)',
    $q$UPDATE compliance.rule_version SET status = 'APPROVED', approval_request_id = 'f0000000-0000-0000-0000-0000000000c3'
        WHERE rule_id = 'c2000000-0000-0000-0000-000000000002'$q$, '23514', 'NO_COMMITTEE_MINUTE');
  UPDATE compliance.rule_version SET status = 'APPROVED', approval_request_id = 'f0000000-0000-0000-0000-0000000000c3',
                                     committee_minute_ref = 'RC/2026/11/04'
   WHERE rule_id = 'c2000000-0000-0000-0000-000000000002';
  PERFORM pg_temp.ok('T1m with the minute reference the CRO''s approval is accepted');
  PERFORM pg_temp.expect_fail('T1n a rule class outside the four is refused; HOUSE_LIMIT is accepted (DM-11)',
    $q$INSERT INTO compliance.rule (tenant_id, rule_code, regulation_id, rule_class)
       VALUES ('00000000-0000-0000-0000-00000000000a','X1','c1000000-0000-0000-0000-000000000001','OTHER')$q$,
    '23514', 'new row for relation "rule" violates check constraint "rule_rule_class_check"');
END $$;

-- =====================================================================
-- T2  Check runs, results and exemptions (BRL-D08-008, BRL-D08-009)
-- =====================================================================
BEGIN;
SELECT pg_temp.as_a();
INSERT INTO trading.order (tenant_id, order_id, scheme_id, security_id, side, order_type, quantity, decision_id, created_by, trade_date, idempotency_key)
VALUES ('00000000-0000-0000-0000-00000000000a','70000000-0000-0000-0000-000000000010','30000000-0000-0000-0000-000000000001',
        '40000000-0000-0000-0000-000000000001','BUY','MARKET',1000,'60000000-0000-0000-0000-000000000001',NULL,'2026-11-24','idem-c-t3');
UPDATE trading.order SET state = 'PENDING_COMPLIANCE' WHERE order_id = '70000000-0000-0000-0000-000000000010';
INSERT INTO compliance.check_run (tenant_id, check_run_id, check_kind, scheme_id, order_id, order_version, checked_on, engine_version, input_manifest)
VALUES ('00000000-0000-0000-0000-00000000000a','c3000000-0000-0000-0000-000000000001','PRE_TRADE','30000000-0000-0000-0000-000000000001',
        '70000000-0000-0000-0000-000000000010',1,'2026-11-24','FE-04@0.1.0','{"snapshot":"s-1"}');
COMMIT;
DO $$
DECLARE v text;
BEGIN
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000009');
  PERFORM pg_temp.expect_fail('T2a a pre-trade check run must name the order version',
    $q$INSERT INTO compliance.check_run (tenant_id, check_kind, scheme_id, checked_on, engine_version, input_manifest)
       VALUES ('00000000-0000-0000-0000-00000000000a','PRE_TRADE','30000000-0000-0000-0000-000000000001','2026-11-24','FE-04@0.1.0','{}')$q$,
    '23514', 'new row for relation "check_run" violates check constraint "check_run_order_ck"');
  PERFORM pg_temp.expect_fail('T2b a result needs a rule version that is APPROVED and valid on the check date',
    $q$INSERT INTO compliance.check_result (tenant_id, checked_on, check_kind, scheme_id, order_id, order_version, rule_id, rule_version,
                                            outcome, input_hash, check_run_id)
       VALUES ('00000000-0000-0000-0000-00000000000a','2026-11-24','PRE_TRADE','30000000-0000-0000-0000-000000000001',
               '70000000-0000-0000-0000-000000000010',1,'c2000000-0000-0000-0000-000000000003',1,'PASS','\x00','c3000000-0000-0000-0000-000000000001')$q$,
    '23514', 'RULE_NOT_IN_FORCE');
  PERFORM pg_temp.expect_fail('T2c a result must carry its run''s order version',
    $q$INSERT INTO compliance.check_result (tenant_id, checked_on, check_kind, scheme_id, order_id, order_version, rule_id, rule_version,
                                            outcome, input_hash, check_run_id)
       VALUES ('00000000-0000-0000-0000-00000000000a','2026-11-24','PRE_TRADE','30000000-0000-0000-0000-000000000001',
               '70000000-0000-0000-0000-000000000010',2,'c2000000-0000-0000-0000-000000000001',1,'PASS','\x00','c3000000-0000-0000-0000-000000000001')$q$,
    '23514', 'RUN_MISMATCH');
  INSERT INTO compliance.check_result (tenant_id, checked_on, result_id, check_kind, scheme_id, order_id, order_version, rule_id, rule_version,
                                       outcome, measured_value, threshold_value, input_hash, check_run_id)
  VALUES ('00000000-0000-0000-0000-00000000000a','2026-11-24','c4000000-0000-0000-0000-000000000001','PRE_TRADE','30000000-0000-0000-0000-000000000001',
          '70000000-0000-0000-0000-000000000010',1,'c2000000-0000-0000-0000-000000000001',1,'BLOCK',10.5,10,'\x01','c3000000-0000-0000-0000-000000000001');
  UPDATE compliance.check_run SET state = 'COMPLETED', overall_outcome = 'PASS' WHERE check_run_id = 'c3000000-0000-0000-0000-000000000001';
  SELECT overall_outcome INTO v FROM compliance.check_run WHERE check_run_id = 'c3000000-0000-0000-0000-000000000001';
  IF v <> 'BLOCK' THEN RAISE EXCEPTION 'T2d FAIL: overall outcome %', v; END IF;
  PERFORM pg_temp.ok('T2d the run''s overall outcome is set by the database from its results (BLOCK), not typed in');
  PERFORM pg_temp.expect_fail('T2e no result is added after the run completed',
    $q$INSERT INTO compliance.check_result (tenant_id, checked_on, check_kind, scheme_id, order_id, order_version, rule_id, rule_version,
                                            outcome, input_hash, check_run_id)
       VALUES ('00000000-0000-0000-0000-00000000000a','2026-11-24','PRE_TRADE','30000000-0000-0000-0000-000000000001',
               '70000000-0000-0000-0000-000000000010',1,'c2000000-0000-0000-0000-000000000001',1,'PASS','\x00','c3000000-0000-0000-0000-000000000001')$q$,
    '23514', 'PARENT_FROZEN');
  PERFORM pg_temp.expect_fail('T2f a completed check run never changes',
    $q$UPDATE compliance.check_run SET overall_outcome = 'PASS' WHERE check_run_id = 'c3000000-0000-0000-0000-000000000001'$q$,
    '42501', 'IMMUTABLE_RECORD');
END $$;

-- Exemptions: requested by one person, granted by another (D-34); a result shows the exemption.
BEGIN;
SELECT pg_temp.as_a('10000000-0000-0000-0000-000000000001');
INSERT INTO compliance.exemption (tenant_id, exemption_id, rule_id, scheme_id, valid_period, reason)
VALUES ('00000000-0000-0000-0000-00000000000a','c5000000-0000-0000-0000-000000000001','c2000000-0000-0000-0000-000000000001',
        '30000000-0000-0000-0000-000000000001','[2026-11-20,2026-12-20)','Index rebalance overlap');
INSERT INTO compliance.check_run (tenant_id, check_run_id, check_kind, scheme_id, checked_on, engine_version, input_manifest)
VALUES ('00000000-0000-0000-0000-00000000000a','c3000000-0000-0000-0000-000000000002','POST_TRADE','30000000-0000-0000-0000-000000000001',
        '2026-11-24','FE-04@0.1.0','{"snapshot":"s-1"}');
COMMIT;
DO $$
BEGIN
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000001');
  PERFORM pg_temp.expect_fail('T2g an exemption needs an end date (BRL-D08-009)',
    $q$INSERT INTO compliance.exemption (tenant_id, rule_id, scheme_id, valid_period, reason)
       VALUES ('00000000-0000-0000-0000-00000000000a','c2000000-0000-0000-0000-000000000001','30000000-0000-0000-0000-000000000001','[2026-11-20,)','x')$q$,
    '23514', 'new row for relation "exemption" violates check constraint "exemption_valid_period_check"');
  PERFORM pg_temp.expect_fail('T2h a result cannot cite an exemption that is not GRANTED',
    $q$INSERT INTO compliance.check_result (tenant_id, checked_on, check_kind, scheme_id, rule_id, rule_version, outcome, input_hash,
                                            check_run_id, exemption_id)
       VALUES ('00000000-0000-0000-0000-00000000000a','2026-11-24','POST_TRADE','30000000-0000-0000-0000-000000000001',
               'c2000000-0000-0000-0000-000000000001',1,'PASS','\x00','c3000000-0000-0000-0000-000000000002','c5000000-0000-0000-0000-000000000001')$q$,
    '23514', 'EXEMPTION_NOT_IN_FORCE');
  PERFORM pg_temp.expect_fail('T2i the requester cannot grant the exemption (D-34; maker <> checker)',
    $q$UPDATE compliance.exemption SET state = 'GRANTED', approval_request_id = 'f0000000-0000-0000-0000-0000000000c4'
        WHERE exemption_id = 'c5000000-0000-0000-0000-000000000001'$q$, '42501', 'MAKER_CHECKER');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000004');
  UPDATE compliance.exemption SET state = 'GRANTED', approval_request_id = 'f0000000-0000-0000-0000-0000000000c4'
   WHERE exemption_id = 'c5000000-0000-0000-0000-000000000001';
  INSERT INTO compliance.check_result (tenant_id, checked_on, check_kind, scheme_id, rule_id, rule_version, outcome, input_hash,
                                       check_run_id, exemption_id)
  VALUES ('00000000-0000-0000-0000-00000000000a','2026-11-24','POST_TRADE','30000000-0000-0000-0000-000000000001',
          'c2000000-0000-0000-0000-000000000001',1,'PASS','\x00','c3000000-0000-0000-0000-000000000002','c5000000-0000-0000-0000-000000000001');
  PERFORM pg_temp.ok('T2j a granted exemption, valid on the date, is shown on the result it covers');
  PERFORM pg_temp.expect_fail('T2k a granted exemption''s terms never change',
    $q$UPDATE compliance.exemption SET valid_period = '[2026-11-20,2027-06-30)' WHERE exemption_id = 'c5000000-0000-0000-0000-000000000001'$q$,
    '42501', 'IMMUTABLE_RECORD');
END $$;

-- =====================================================================
-- T3  Pre-trade override: two approvers, one order version (FR-D08-024, BRL-D05-007), and the
--     OMS gate on its own copy; the reconciliation view finds copies that do not match.
-- =====================================================================
BEGIN;
SELECT pg_temp.as_a();
INSERT INTO trading.compliance_result_ref (tenant_id, order_id, order_version, check_kind, check_result_id, checked_on, outcome)
VALUES ('00000000-0000-0000-0000-00000000000a','70000000-0000-0000-0000-000000000010',1,'PRE_TRADE','c4000000-0000-0000-0000-000000000001',
        '2026-11-24','BLOCK');
UPDATE trading.order SET state = 'COMPLIANCE_BLOCKED' WHERE order_id = '70000000-0000-0000-0000-000000000010';
UPDATE trading.order SET state = 'OVERRIDE_REQUESTED' WHERE order_id = '70000000-0000-0000-0000-000000000010';
COMMIT;
DO $$
BEGIN
  PERFORM pg_temp.as_a();
  PERFORM pg_temp.expect_fail('T3a OVERRIDE_APPROVED needs an approved override for the current version (BRL-D05-007)',
    $q$UPDATE trading.order SET state = 'OVERRIDE_APPROVED' WHERE order_id = '70000000-0000-0000-0000-000000000010'$q$,
    '23514', 'NO_APPROVED_OVERRIDE');
  PERFORM pg_temp.expect_fail('T3b an override needs a completed BLOCK pre-trade run of the same order version',
    $q$INSERT INTO compliance.pretrade_override (tenant_id, order_id, order_version, check_run_id, reason)
       VALUES ('00000000-0000-0000-0000-00000000000a','70000000-0000-0000-0000-000000000010',2,'c3000000-0000-0000-0000-000000000001','x')$q$,
    '23514', 'NOT_A_BLOCK');
  INSERT INTO compliance.pretrade_override (tenant_id, override_id, order_id, order_version, check_run_id, reason)
  VALUES ('00000000-0000-0000-0000-00000000000a','c6000000-0000-0000-0000-000000000001','70000000-0000-0000-0000-000000000010',1,
          'c3000000-0000-0000-0000-000000000001','Index event; breach cured within two days');
  INSERT INTO compliance.pretrade_override_result (tenant_id, override_id, checked_on, result_id)
  VALUES ('00000000-0000-0000-0000-00000000000a','c6000000-0000-0000-0000-000000000001','2026-11-24','c4000000-0000-0000-0000-000000000001');
  PERFORM pg_temp.expect_fail('T3c the requester cannot approve the override (SOD-04)',
    $q$INSERT INTO compliance.pretrade_override_approval (tenant_id, override_id, approver_role, approver_user_id, decision)
       VALUES ('00000000-0000-0000-0000-00000000000a','c6000000-0000-0000-0000-000000000001','CIO','10000000-0000-0000-0000-000000000001','APPROVE')$q$,
    '42501', 'MAKER_CHECKER');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000009');
  PERFORM pg_temp.expect_fail('T3d a service identity cannot approve an override (AGENTS.md §2.1)',
    $q$INSERT INTO compliance.pretrade_override_approval (tenant_id, override_id, approver_role, approver_user_id, decision)
       VALUES ('00000000-0000-0000-0000-00000000000a','c6000000-0000-0000-0000-000000000001','CIO','10000000-0000-0000-0000-000000000009','APPROVE')$q$,
    '42501', 'NOT_A_CHECKER');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000004');
  INSERT INTO compliance.pretrade_override_approval (tenant_id, override_id, approver_role, approver_user_id, decision)
  VALUES ('00000000-0000-0000-0000-00000000000a','c6000000-0000-0000-0000-000000000001','CCO','10000000-0000-0000-0000-000000000001','APPROVE');
  PERFORM pg_temp.expect_fail('T3e one approval is not enough (two distinct people, FR-D08-024)',
    $q$UPDATE compliance.pretrade_override SET state = 'APPROVED', approval_request_id = 'f0000000-0000-0000-0000-0000000000c5'
        WHERE override_id = 'c6000000-0000-0000-0000-000000000001'$q$, '23514', 'TWO_APPROVALS_NEEDED');
  PERFORM pg_temp.expect_fail('T3f the same person cannot give the second approval as well',
    $q$INSERT INTO compliance.pretrade_override_approval (tenant_id, override_id, approver_role, approver_user_id, decision)
       VALUES ('00000000-0000-0000-0000-00000000000a','c6000000-0000-0000-0000-000000000001','CIO','10000000-0000-0000-0000-000000000004','APPROVE')$q$,
    '23505');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000001');
  INSERT INTO compliance.pretrade_override_approval (tenant_id, override_id, approver_role, approver_user_id, decision)
  VALUES ('00000000-0000-0000-0000-00000000000a','c6000000-0000-0000-0000-000000000001','CIO','10000000-0000-0000-0000-000000000001','APPROVE');
  UPDATE compliance.pretrade_override SET state = 'APPROVED', approval_request_id = 'f0000000-0000-0000-0000-0000000000c5'
   WHERE override_id = 'c6000000-0000-0000-0000-000000000001';
  PERFORM pg_temp.ok('T3g CCO and CIO approvals by two people (neither the requester) approve the override');
  PERFORM pg_temp.expect_fail('T3h a decided override takes no more approvals',
    $q$INSERT INTO compliance.pretrade_override_approval (tenant_id, override_id, approver_role, approver_user_id, decision)
       VALUES ('00000000-0000-0000-0000-00000000000a','c6000000-0000-0000-0000-000000000001','CIO','10000000-0000-0000-0000-000000000001','REJECT')$q$,
    '23514', 'PARENT_FROZEN');
  PERFORM pg_temp.expect_fail('T3i a decided override''s order version never changes',
    $q$UPDATE compliance.pretrade_override SET order_version = 2 WHERE override_id = 'c6000000-0000-0000-0000-000000000001'$q$,
    '42501', 'IMMUTABLE_RECORD');
  -- The OMS records Compliance's decision and acts on it.
  PERFORM pg_temp.as_a();
  INSERT INTO trading.override_ref (tenant_id, override_id, order_id, order_version, decision, decided_at, recorded_by)
  VALUES ('00000000-0000-0000-0000-00000000000a','c6000000-0000-0000-0000-000000000001','70000000-0000-0000-0000-000000000010',1,'APPROVED',now(),
          '10000000-0000-0000-0000-000000000004');
  UPDATE trading.order SET state = 'OVERRIDE_APPROVED' WHERE order_id = '70000000-0000-0000-0000-000000000010';
  UPDATE trading.order SET state = 'PENDING_APPROVAL' WHERE order_id = '70000000-0000-0000-0000-000000000010';
  PERFORM pg_temp.ok('T3j with its override recorded, the blocked order goes on to approval');
  -- AC-US-D08-011-1: amend to version 2, still BLOCK -> needs its own override.
  PERFORM set_config('app.transition_cause', 'AMEND', true);
  UPDATE trading.order SET quantity = 1200, order_version = 2, state = 'PENDING_COMPLIANCE' WHERE order_id = '70000000-0000-0000-0000-000000000010';
  PERFORM set_config('app.transition_cause', '', true);
  PERFORM pg_temp.pretrade_check('70000000-0000-0000-0000-000000000010', 2, 'BLOCK');
  UPDATE trading.order SET state = 'COMPLIANCE_BLOCKED' WHERE order_id = '70000000-0000-0000-0000-000000000010';
  UPDATE trading.order SET state = 'OVERRIDE_REQUESTED' WHERE order_id = '70000000-0000-0000-0000-000000000010';
  PERFORM pg_temp.expect_fail('T3k an override of version 1 does not cover version 2 (AC-US-D08-011-1)',
    $q$UPDATE trading.order SET state = 'OVERRIDE_APPROVED' WHERE order_id = '70000000-0000-0000-0000-000000000010'$q$,
    '23514', 'NO_APPROVED_OVERRIDE');
END $$;

-- Review STEP-16c round 1: an override must name every BLOCK result of its run (finding 3); the
-- copy's recorder is the acting user (finding 6).
BEGIN;
SELECT pg_temp.as_a();
INSERT INTO trading.order (tenant_id, order_id, scheme_id, security_id, side, order_type, quantity, decision_id, created_by, trade_date, idempotency_key)
VALUES ('00000000-0000-0000-0000-00000000000a','70000000-0000-0000-0000-000000000013','30000000-0000-0000-0000-000000000001',
        '40000000-0000-0000-0000-000000000001','BUY','MARKET',10,'60000000-0000-0000-0000-000000000001',NULL,'2026-11-24','idem-c-t3o');
UPDATE trading.order SET state = 'PENDING_COMPLIANCE' WHERE order_id = '70000000-0000-0000-0000-000000000013';
INSERT INTO compliance.check_run (tenant_id, check_run_id, check_kind, scheme_id, order_id, order_version, checked_on, engine_version, input_manifest)
VALUES ('00000000-0000-0000-0000-00000000000a','c3000000-0000-0000-0000-000000000013','PRE_TRADE','30000000-0000-0000-0000-000000000001',
        '70000000-0000-0000-0000-000000000013',1,'2026-11-24','FE-04@0.1.0','{"snapshot":"s-1"}');
INSERT INTO compliance.check_result (tenant_id, checked_on, result_id, check_kind, scheme_id, order_id, order_version, rule_id, rule_version,
                                     outcome, input_hash, check_run_id) VALUES
 ('00000000-0000-0000-0000-00000000000a','2026-11-24','c4000000-0000-0000-0000-000000000013','PRE_TRADE','30000000-0000-0000-0000-000000000001',
  '70000000-0000-0000-0000-000000000013',1,'c2000000-0000-0000-0000-000000000001',1,'BLOCK','\x01','c3000000-0000-0000-0000-000000000013'),
 ('00000000-0000-0000-0000-00000000000a','2026-11-24','c4000000-0000-0000-0000-000000000014','PRE_TRADE','30000000-0000-0000-0000-000000000001',
  '70000000-0000-0000-0000-000000000013',1,'c2000000-0000-0000-0000-000000000001',1,'INDETERMINATE','\x02','c3000000-0000-0000-0000-000000000013');
UPDATE compliance.check_run SET state = 'COMPLETED' WHERE check_run_id = 'c3000000-0000-0000-0000-000000000013';
INSERT INTO compliance.pretrade_override (tenant_id, override_id, order_id, order_version, check_run_id, reason)
VALUES ('00000000-0000-0000-0000-00000000000a','c6000000-0000-0000-0000-000000000013','70000000-0000-0000-0000-000000000013',1,
        'c3000000-0000-0000-0000-000000000013','Covers only one of two limits');
INSERT INTO compliance.pretrade_override_result (tenant_id, override_id, checked_on, result_id)
VALUES ('00000000-0000-0000-0000-00000000000a','c6000000-0000-0000-0000-000000000013','2026-11-24','c4000000-0000-0000-0000-000000000013');
SELECT pg_temp.as_a('10000000-0000-0000-0000-000000000004');
INSERT INTO compliance.pretrade_override_approval (tenant_id, override_id, approver_role, approver_user_id, decision)
VALUES ('00000000-0000-0000-0000-00000000000a','c6000000-0000-0000-0000-000000000013','CCO',NULL,'APPROVE');
SELECT pg_temp.as_a('10000000-0000-0000-0000-000000000001');
INSERT INTO compliance.pretrade_override_approval (tenant_id, override_id, approver_role, approver_user_id, decision)
VALUES ('00000000-0000-0000-0000-00000000000a','c6000000-0000-0000-0000-000000000013','CIO',NULL,'APPROVE');
COMMIT;
DO $$
DECLARE v uuid;
BEGIN
  PERFORM pg_temp.as_a();
  PERFORM pg_temp.expect_fail('T3m an override that does not name every BLOCK / INDETERMINATE result of its run is not approved (FR-D08-024)',
    $q$UPDATE compliance.pretrade_override SET state = 'APPROVED', approval_request_id = 'f0000000-0000-0000-0000-0000000000c9'
        WHERE override_id = 'c6000000-0000-0000-0000-000000000013'$q$, '23514', 'RESULT_NOT_NAMED');
  INSERT INTO compliance.pretrade_override_result (tenant_id, override_id, checked_on, result_id)
  VALUES ('00000000-0000-0000-0000-00000000000a','c6000000-0000-0000-0000-000000000013','2026-11-24','c4000000-0000-0000-0000-000000000014');
  UPDATE compliance.pretrade_override SET state = 'APPROVED', approval_request_id = 'f0000000-0000-0000-0000-0000000000c9'
   WHERE override_id = 'c6000000-0000-0000-0000-000000000013';
  PERFORM pg_temp.ok('T3n with the BLOCK and the INDETERMINATE result named the override is approved');
  SELECT recorded_by INTO v FROM trading.override_ref WHERE override_id = 'c6000000-0000-0000-0000-000000000001';
  IF v <> '10000000-0000-0000-0000-000000000002' THEN RAISE EXCEPTION 'T3o FAIL: recorded_by %', v; END IF;
  PERFORM pg_temp.ok('T3o the OMS copy records the acting user as its recorder (a typed-in value is replaced)');
END $$;

-- Copies that do not match Compliance's record (EA-003 B2: found by reconciliation, not prevented).
BEGIN;
SELECT pg_temp.as_a();
INSERT INTO trading.order (tenant_id, order_id, scheme_id, security_id, side, order_type, quantity, decision_id, created_by, trade_date, idempotency_key)
VALUES ('00000000-0000-0000-0000-00000000000a','70000000-0000-0000-0000-000000000011','30000000-0000-0000-0000-000000000001',
        '40000000-0000-0000-0000-000000000001','BUY','MARKET',10,'60000000-0000-0000-0000-000000000001',NULL,'2026-11-24','idem-c-t3m'),
       ('00000000-0000-0000-0000-00000000000a','70000000-0000-0000-0000-000000000012','30000000-0000-0000-0000-000000000001',
        '40000000-0000-0000-0000-000000000001','BUY','MARKET',10,'60000000-0000-0000-0000-000000000001',NULL,'2026-11-24','idem-c-t3n');
UPDATE trading.order SET state = 'PENDING_COMPLIANCE' WHERE order_id IN ('70000000-0000-0000-0000-000000000011','70000000-0000-0000-0000-000000000012');
-- 0011: Compliance says BLOCK, the OMS copy says PASS; and an override decision Compliance never made.
DO $$ BEGIN PERFORM pg_temp.pretrade_check('70000000-0000-0000-0000-000000000011', 1, 'BLOCK', 'PASS'); END $$;
INSERT INTO trading.override_ref (tenant_id, override_id, order_id, order_version, decision, decided_at)
VALUES ('00000000-0000-0000-0000-00000000000a',gen_random_uuid(),'70000000-0000-0000-0000-000000000011',1,'APPROVED',now());
-- 0012: the copy cites another order's result.
INSERT INTO trading.compliance_result_ref (tenant_id, order_id, order_version, check_kind, check_result_id, checked_on, outcome)
VALUES ('00000000-0000-0000-0000-00000000000a','70000000-0000-0000-0000-000000000012',1,'PRE_TRADE','c4000000-0000-0000-0000-000000000001',
        '2026-11-24','PASS');
COMMIT;
RESET ROLE;
SET ROLE amc_readonly;
DO $$
DECLARE n int; v text;
BEGIN
  PERFORM set_config('app.tenant_id', '00000000-0000-0000-0000-00000000000a', true);
  SELECT count(*) INTO n FROM analytics.order_compliance_mismatch WHERE order_id = '70000000-0000-0000-0000-000000000010';
  IF n <> 0 THEN RAISE EXCEPTION 'T3l FAIL: % mismatches for an order whose copies match', n; END IF;
  SELECT string_agg(issue, ',' ORDER BY issue) INTO v FROM analytics.order_compliance_mismatch WHERE order_id = '70000000-0000-0000-0000-000000000011';
  IF v IS DISTINCT FROM 'OUTCOME_DIFFERS,OVERRIDE_NOT_FOUND' THEN RAISE EXCEPTION 'T3l FAIL: issues for 0011: %', v; END IF;
  SELECT string_agg(issue, ',') INTO v FROM analytics.order_compliance_mismatch WHERE order_id = '70000000-0000-0000-0000-000000000012';
  IF v IS DISTINCT FROM 'RESULT_OF_OTHER_ORDER' THEN RAISE EXCEPTION 'T3l FAIL: issues for 0012: %', v; END IF;
  -- DBT-002 wrote copies with made-up result IDs: all of them are found.
  SELECT count(*) INTO n FROM analytics.order_compliance_mismatch WHERE issue = 'RESULT_NOT_FOUND';
  IF n < 5 THEN RAISE EXCEPTION 'T3l FAIL: only % made-up copies found', n; END IF;
  PERFORM pg_temp.ok('T3l the reconciliation view lists copies that differ from Compliance (wrong outcome, other order, unknown result or override) and none that match');
END $$;
RESET ROLE;
SET ROLE amc_app;

-- =====================================================================
-- T4  Breach lifecycle (PRD-008 §4.4), cure plan, report runs
-- =====================================================================
BEGIN;
SELECT pg_temp.as_a('10000000-0000-0000-0000-000000000004');
INSERT INTO compliance.breach (tenant_id, breach_id, scheme_id, rule_id, rule_version, breach_type, detected_on, owner_user_id)
VALUES ('00000000-0000-0000-0000-00000000000a','c7000000-0000-0000-0000-000000000001','30000000-0000-0000-0000-000000000001',
        'c2000000-0000-0000-0000-000000000001',1,'PASSIVE','2026-11-24','10000000-0000-0000-0000-000000000002');
COMMIT;
DO $$
DECLARE n int;
BEGIN
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000004');
  PERFORM pg_temp.expect_fail('T4a a breach cannot be born RESOLVED',
    $q$INSERT INTO compliance.breach (tenant_id, scheme_id, rule_id, rule_version, breach_type, detected_on, status)
       VALUES ('00000000-0000-0000-0000-00000000000a','30000000-0000-0000-0000-000000000001','c2000000-0000-0000-0000-000000000001',1,'ACTIVE','2026-11-24','RESOLVED')$q$,
    '23514', 'ILLEGAL_TRANSITION');
  PERFORM pg_temp.expect_fail('T4b OPEN -> PLAN_APPROVED skips the plan and is refused',
    $q$UPDATE compliance.breach SET status = 'PLAN_APPROVED' WHERE breach_id = 'c7000000-0000-0000-0000-000000000001'$q$, '23514', 'ILLEGAL_TRANSITION');
  UPDATE compliance.breach SET status = 'ACKNOWLEDGED' WHERE breach_id = 'c7000000-0000-0000-0000-000000000001';
  UPDATE compliance.breach SET status = 'PLAN_SUBMITTED' WHERE breach_id = 'c7000000-0000-0000-0000-000000000001';
  PERFORM pg_temp.expect_fail('T4c PLAN_APPROVED needs an APPROVED cure-plan version',
    $q$UPDATE compliance.breach SET status = 'PLAN_APPROVED' WHERE breach_id = 'c7000000-0000-0000-0000-000000000001'$q$, '23514', 'NO_APPROVED_PLAN');
  INSERT INTO compliance.cure_plan (tenant_id, breach_id, version_no, plan_text, target_date)
  VALUES ('00000000-0000-0000-0000-00000000000a','c7000000-0000-0000-0000-000000000001',1,'Sell down within 5 days','2026-11-30');
  UPDATE compliance.cure_plan SET status = 'PENDING_APPROVAL' WHERE breach_id = 'c7000000-0000-0000-0000-000000000001';
  UPDATE compliance.cure_plan SET status = 'APPROVED', approval_request_id = 'f0000000-0000-0000-0000-0000000000c6'
   WHERE breach_id = 'c7000000-0000-0000-0000-000000000001';
  UPDATE compliance.breach SET status = 'PLAN_APPROVED' WHERE breach_id = 'c7000000-0000-0000-0000-000000000001';
  UPDATE compliance.breach SET status = 'ESCALATED' WHERE breach_id = 'c7000000-0000-0000-0000-000000000001';
  PERFORM pg_temp.expect_fail('T4d REGULARISED needs the CCO + CEO approval request',
    $q$UPDATE compliance.breach SET status = 'REGULARISED' WHERE breach_id = 'c7000000-0000-0000-0000-000000000001'$q$,
    '23514', 'new row for relation "breach" violates check constraint "breach_regularised_ck"');
  PERFORM pg_temp.expect_fail('T4e a breach''s rule and scheme never change',
    $q$UPDATE compliance.breach SET rule_id = 'c2000000-0000-0000-0000-000000000003' WHERE breach_id = 'c7000000-0000-0000-0000-000000000001'$q$,
    '42501', 'IMMUTABLE_RECORD');
  SELECT count(*) INTO n FROM compliance.breach_history WHERE breach_id = 'c7000000-0000-0000-0000-000000000001';
  IF n <> 5 THEN RAISE EXCEPTION 'T4f FAIL: % history rows', n; END IF;
  PERFORM pg_temp.ok('T4f each breach move writes one history row (birth + 4 moves)');
END $$;

DO $$
BEGIN
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000004');
  INSERT INTO compliance.report_definition (tenant_id, report_code, version_no, name, recipient, frequency, valid_period)
  VALUES ('00000000-0000-0000-0000-00000000000a','TRUSTEE_MONTHLY',1,'Monthly breaches and overrides','TRUSTEES','MONTHLY','[2026-01-01,)');
  PERFORM pg_temp.expect_fail('T5a a report run needs an APPROVED definition version',
    $q$INSERT INTO compliance.report_run (tenant_id, report_code, version_no, period)
       VALUES ('00000000-0000-0000-0000-00000000000a','TRUSTEE_MONTHLY',1,'[2026-11-01,2026-12-01)')$q$, '23514', 'DEFINITION_NOT_APPROVED');
  UPDATE compliance.report_definition SET status = 'PENDING_APPROVAL' WHERE report_code = 'TRUSTEE_MONTHLY';
  UPDATE compliance.report_definition SET status = 'APPROVED', approval_request_id = 'f0000000-0000-0000-0000-0000000000c7' WHERE report_code = 'TRUSTEE_MONTHLY';
  INSERT INTO compliance.report_run (tenant_id, report_run_id, report_code, version_no, period, content_sha256)
  VALUES ('00000000-0000-0000-0000-00000000000a','c8000000-0000-0000-0000-000000000001','TRUSTEE_MONTHLY',1,'[2026-11-01,2026-12-01)',
          decode(repeat('cd', 32), 'hex'));
  UPDATE compliance.report_run SET state = 'PENDING_APPROVAL' WHERE report_run_id = 'c8000000-0000-0000-0000-000000000001';
  PERFORM pg_temp.expect_fail('T5b the preparer cannot approve the report run',
    $q$UPDATE compliance.report_run SET state = 'APPROVED', approval_request_id = 'f0000000-0000-0000-0000-0000000000c8'
        WHERE report_run_id = 'c8000000-0000-0000-0000-000000000001'$q$, '42501', 'MAKER_CHECKER');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000002');
  UPDATE compliance.report_run SET state = 'APPROVED', approval_request_id = 'f0000000-0000-0000-0000-0000000000c8'
   WHERE report_run_id = 'c8000000-0000-0000-0000-000000000001';
  PERFORM pg_temp.expect_fail('T5c an approved report run''s content cannot change',
    $q$UPDATE compliance.report_run SET content_sha256 = decode(repeat('ee', 32), 'hex') WHERE report_run_id = 'c8000000-0000-0000-0000-000000000001'$q$,
    '42501', 'IMMUTABLE_RECORD');
  UPDATE compliance.report_run SET state = 'FILED', filed_at = now() WHERE report_run_id = 'c8000000-0000-0000-0000-000000000001';
  PERFORM pg_temp.expect_fail('T5d ACKNOWLEDGED needs the filing acknowledgement reference',
    $q$UPDATE compliance.report_run SET state = 'ACKNOWLEDGED' WHERE report_run_id = 'c8000000-0000-0000-0000-000000000001'$q$, '23514');
  UPDATE compliance.report_run SET state = 'ACKNOWLEDGED', filing_ack_ref = 'ACK-123' WHERE report_run_id = 'c8000000-0000-0000-0000-000000000001';
  PERFORM pg_temp.ok('T5e a report run is approved by another person, filed and acknowledged with its reference');
END $$;

-- =====================================================================
-- T6  Risk: independent model validation (D-36), runs, results, alerts, packs
-- =====================================================================
BEGIN;
SELECT pg_temp.as_a('10000000-0000-0000-0000-000000000001');
INSERT INTO risk.risk_model (tenant_id, model_id, model_code, metric_family, name, owner_user_id)
VALUES ('00000000-0000-0000-0000-00000000000a','d1000000-0000-0000-0000-000000000001','MOD_DURATION','DURATION','Modified duration','10000000-0000-0000-0000-000000000001');
INSERT INTO risk.risk_model_version (tenant_id, model_id, version_no, engine_version, parameters, valid_period)
VALUES ('00000000-0000-0000-0000-00000000000a','d1000000-0000-0000-0000-000000000001',1,'FE-05@0.1.0','{"compounding":"annual"}','[2026-01-01,)');
UPDATE risk.risk_model_version SET status = 'PENDING_APPROVAL' WHERE model_id = 'd1000000-0000-0000-0000-000000000001';
INSERT INTO risk.scenario (tenant_id, scenario_id, version_no, scenario_code, name) VALUES
 ('00000000-0000-0000-0000-00000000000a','d2000000-0000-0000-0000-000000000001',1,'RATES_UP_100','Rates up 100 bp');
INSERT INTO risk.scenario_shock (tenant_id, scenario_id, version_no, risk_factor, shock_kind, shock_value) VALUES
 ('00000000-0000-0000-0000-00000000000a','d2000000-0000-0000-0000-000000000001',1,'GSEC_10Y','ABSOLUTE',0.0100000000);
INSERT INTO risk.alert_threshold (tenant_id, threshold_id, version_no, metric_code, direction, threshold_value, escalate_after, valid_period) VALUES
 ('00000000-0000-0000-0000-00000000000a','d3000000-0000-0000-0000-000000000001',1,'MOD_DURATION','ABOVE',5,'4 hours','[2026-01-01,)'),
 ('00000000-0000-0000-0000-00000000000a','d3000000-0000-0000-0000-000000000002',1,'MOD_DURATION','ABOVE',6,'4 hours','[2026-01-01,)');
UPDATE risk.alert_threshold SET status = 'PENDING_APPROVAL' WHERE threshold_id = 'd3000000-0000-0000-0000-000000000001';
UPDATE risk.alert_threshold SET status = 'APPROVED', approval_request_id = 'f0000000-0000-0000-0000-0000000000d1' WHERE threshold_id = 'd3000000-0000-0000-0000-000000000001';
COMMIT;
DO $$
BEGIN
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000002');
  PERFORM pg_temp.expect_fail('T6a a model version is not approved without an independent passed validation (BRL-D09-002)',
    $q$UPDATE risk.risk_model_version SET status = 'APPROVED', approval_request_id = 'f0000000-0000-0000-0000-0000000000d2'
        WHERE model_id = 'd1000000-0000-0000-0000-000000000001'$q$, '23514', 'NOT_VALIDATED');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000001');
  PERFORM pg_temp.expect_fail('T6b the developer cannot record the validation of their own model (D-36)',
    $q$INSERT INTO risk.model_validation (tenant_id, model_id, version_no, validator_kind, validator_user_id, outcome)
       VALUES ('00000000-0000-0000-0000-00000000000a','d1000000-0000-0000-0000-000000000001',1,'INTERNAL','10000000-0000-0000-0000-000000000004','PASSED')$q$,
    '42501', 'MAKER_CHECKER');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000009');
  PERFORM pg_temp.expect_fail('T6c a service identity cannot record a validation',
    $q$INSERT INTO risk.model_validation (tenant_id, model_id, version_no, validator_kind, validator_user_id, outcome)
       VALUES ('00000000-0000-0000-0000-00000000000a','d1000000-0000-0000-0000-000000000001',1,'INTERNAL','10000000-0000-0000-0000-000000000004','PASSED')$q$,
    '42501', 'NOT_A_CHECKER');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000004');
  PERFORM pg_temp.expect_fail('T6d an outside validation needs its report as evidence',
    $q$INSERT INTO risk.model_validation (tenant_id, model_id, version_no, validator_kind, validator_user_id, external_validator_name, outcome)
       VALUES ('00000000-0000-0000-0000-00000000000a','d1000000-0000-0000-0000-000000000001',1,'EXTERNAL','10000000-0000-0000-0000-000000000004','Firm X','PASSED')$q$,
    '23514');
  INSERT INTO risk.model_validation (tenant_id, model_id, version_no, validator_kind, validator_user_id, outcome)
  VALUES ('00000000-0000-0000-0000-00000000000a','d1000000-0000-0000-0000-000000000001',1,'INTERNAL','10000000-0000-0000-0000-000000000004','PASSED');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000001');
  PERFORM pg_temp.expect_fail('T6e the developer cannot approve the model version either',
    $q$UPDATE risk.risk_model_version SET status = 'APPROVED', approval_request_id = 'f0000000-0000-0000-0000-0000000000d2'
        WHERE model_id = 'd1000000-0000-0000-0000-000000000001'$q$, '42501', 'MAKER_CHECKER');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000002');
  UPDATE risk.risk_model_version SET status = 'APPROVED', approval_request_id = 'f0000000-0000-0000-0000-0000000000d2'
   WHERE model_id = 'd1000000-0000-0000-0000-000000000001';
  PERFORM pg_temp.ok('T6f validated by another person and approved by the Risk officer, the model version goes live');
END $$;

BEGIN;
SELECT pg_temp.as_a('10000000-0000-0000-0000-000000000009');
INSERT INTO risk.risk_run (tenant_id, risk_run_id, scheme_id, as_of_date, snapshot_id, input_manifest, engine_version)
VALUES ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000000001','30000000-0000-0000-0000-000000000001','2026-11-24',
        gen_random_uuid(),'{"snapshot":"s-1","curve":"c-1"}','FE-05@0.1.0');
COMMIT;
DO $$
BEGIN
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000009');
  PERFORM pg_temp.expect_fail('T6g no risk result before the run is RUNNING',
    $q$INSERT INTO risk.metric_result (tenant_id, risk_run_id, metric_code, model_id, model_version_no, metric_value)
       VALUES ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000000001','MOD_DURATION','d1000000-0000-0000-0000-000000000001',1,5.2)$q$,
    '23514', 'PARENT_FROZEN');
  UPDATE risk.risk_run SET state = 'RUNNING', started_at = now() WHERE risk_run_id = 'd4000000-0000-0000-0000-000000000001';
  PERFORM pg_temp.expect_fail('T6h a started run''s inputs cannot change (M13)',
    $q$UPDATE risk.risk_run SET input_manifest = '{}' WHERE risk_run_id = 'd4000000-0000-0000-0000-000000000001'$q$, '42501', 'IMMUTABLE_RECORD');
  INSERT INTO risk.metric_result (tenant_id, risk_run_id, metric_code, model_id, model_version_no, metric_value)
  VALUES ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000000001','MOD_DURATION','d1000000-0000-0000-0000-000000000001',1,5.2);
  PERFORM pg_temp.expect_fail('T6i a stress result uses only an APPROVED scenario (BRL-D09-008)',
    $q$INSERT INTO risk.stress_result (tenant_id, risk_run_id, scenario_id, version_no, metric_code, result_value)
       VALUES ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000000001','d2000000-0000-0000-0000-000000000001',1,'NAV_CHANGE',-0.021)$q$,
    '23514', 'SCENARIO_NOT_APPROVED');
  PERFORM pg_temp.expect_fail('T6j scenario shocks change only while the scenario version is DRAFT',
    $q$UPDATE risk.scenario SET status = 'PENDING_APPROVAL' WHERE scenario_id = 'd2000000-0000-0000-0000-000000000001';
       INSERT INTO risk.scenario_shock (tenant_id, scenario_id, version_no, risk_factor, shock_kind, shock_value)
       VALUES ('00000000-0000-0000-0000-00000000000a','d2000000-0000-0000-0000-000000000001',1,'GSEC_5Y','ABSOLUTE',0.01)$q$,
    '23514', 'PARENT_FROZEN');
  PERFORM pg_temp.expect_fail('T6k an alert needs an APPROVED threshold version',
    $q$INSERT INTO risk.risk_alert (tenant_id, risk_run_id, threshold_id, threshold_version_no, scheme_id, metric_code, observed_value, owner_user_id, due_at)
       VALUES ('00000000-0000-0000-0000-00000000000a','d4000000-0000-0000-0000-000000000001','d3000000-0000-0000-0000-000000000002',1,
               '30000000-0000-0000-0000-000000000001','MOD_DURATION',5.2,'10000000-0000-0000-0000-000000000002',now() + interval '4 hours')$q$,
    '23514', 'THRESHOLD_NOT_APPROVED');
  INSERT INTO risk.risk_alert (tenant_id, alert_id, risk_run_id, threshold_id, threshold_version_no, scheme_id, metric_code, observed_value, owner_user_id, due_at)
  VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000000001','d4000000-0000-0000-0000-000000000001',
          'd3000000-0000-0000-0000-000000000001',1,'30000000-0000-0000-0000-000000000001','MOD_DURATION',5.2,'10000000-0000-0000-0000-000000000002',
          now() + interval '4 hours');
  UPDATE risk.risk_run SET state = 'COMPLETED', finished_at = now() WHERE risk_run_id = 'd4000000-0000-0000-0000-000000000001';
  PERFORM set_config('app.transition_cause', 'ESCALATE', true);
  UPDATE risk.risk_alert SET state = 'ESCALATED' WHERE alert_id = 'd5000000-0000-0000-0000-000000000001';
  PERFORM set_config('app.transition_cause', '', true);
  UPDATE risk.risk_alert SET state = 'ACKNOWLEDGED' WHERE alert_id = 'd5000000-0000-0000-0000-000000000001';
  PERFORM pg_temp.expect_fail('T6l an alert is closed by a person, never a service identity',
    $q$UPDATE risk.risk_alert SET state = 'CLOSED', closure_comment = 'auto' WHERE alert_id = 'd5000000-0000-0000-0000-000000000001'$q$,
    '42501', 'NOT_A_CHECKER');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000002');
  PERFORM pg_temp.expect_fail('T6m closing an alert needs the owner''s comment',
    $q$UPDATE risk.risk_alert SET state = 'CLOSED' WHERE alert_id = 'd5000000-0000-0000-0000-000000000001'$q$, '23514');
  UPDATE risk.risk_alert SET state = 'CLOSED', closure_comment = 'Duration reduced by switching to shorter paper'
   WHERE alert_id = 'd5000000-0000-0000-0000-000000000001';
  PERFORM pg_temp.expect_fail('T6n a closed alert never changes',
    $q$UPDATE risk.risk_alert SET closure_comment = 'edited' WHERE alert_id = 'd5000000-0000-0000-0000-000000000001'$q$, '42501', 'IMMUTABLE_RECORD');
  INSERT INTO risk.report_pack (tenant_id, pack_id, pack_kind, period, content_sha256)
  VALUES ('00000000-0000-0000-0000-00000000000a','d6000000-0000-0000-0000-000000000001','BOARD','[2026-10-01,2026-11-01)',decode(repeat('aa', 32), 'hex'));
  UPDATE risk.report_pack SET state = 'PENDING_APPROVAL' WHERE pack_id = 'd6000000-0000-0000-0000-000000000001';
  PERFORM pg_temp.expect_fail('T6o the preparer cannot approve the risk pack (BRL-D09-009)',
    $q$UPDATE risk.report_pack SET state = 'APPROVED', approval_request_id = 'f0000000-0000-0000-0000-0000000000d3'
        WHERE pack_id = 'd6000000-0000-0000-0000-000000000001'$q$, '42501', 'MAKER_CHECKER');
END $$;

-- =====================================================================
-- T7  Accounting: chart of accounts (DM-12), scheme accounts, posting rules, periods (Q82),
--     open items (D-43), suspense, mirror loads
-- =====================================================================
BEGIN;
SELECT pg_temp.as_a('10000000-0000-0000-0000-000000000001');
INSERT INTO accounting.account (tenant_id, account_code) VALUES
 ('00000000-0000-0000-0000-00000000000a','1400'), ('00000000-0000-0000-0000-00000000000a','1500'), ('00000000-0000-0000-0000-00000000000a','9999');
INSERT INTO accounting.account_version (tenant_id, account_code, valid_period, account_name, account_class, normal_balance, approval_request_id) VALUES
 ('00000000-0000-0000-0000-00000000000a','1400','[2026-01-01,)','Other scheme asset','ASSET','D','f0000000-0000-0000-0000-0000000000e1'),
 ('00000000-0000-0000-0000-00000000000a','1500','[2026-01-01,)','Receivable - sale of investments','ASSET','D','f0000000-0000-0000-0000-0000000000e1'),
 ('00000000-0000-0000-0000-00000000000a','9999','[2026-01-01,)','Suspense','ASSET','D','f0000000-0000-0000-0000-0000000000e1');
INSERT INTO accounting.scheme_account (tenant_id, scheme_id, account_code, valid_period, approval_request_id) VALUES
 ('00000000-0000-0000-0000-00000000000a','30000000-0000-0000-0000-000000000001','1500','[2026-01-01,)','f0000000-0000-0000-0000-0000000000e1'),
 ('00000000-0000-0000-0000-00000000000a','30000000-0000-0000-0000-000000000001','9999','[2026-01-01,)','f0000000-0000-0000-0000-0000000000e1');
-- From 1 Dec 2026 account 1500 is a header only (a correction from a date, BT-1 / BT-2).
INSERT INTO accounting.account_version (tenant_id, account_code, valid_period, account_name, account_class, normal_balance, is_postable, approval_request_id) VALUES
 ('00000000-0000-0000-0000-00000000000a','1500','[2026-12-01,)','Receivables (header)','ASSET','D',false,'f0000000-0000-0000-0000-0000000000e2');
INSERT INTO accounting.posting_rule (tenant_id, rule_code, version_no, event_type, template, valid_period) VALUES
 ('00000000-0000-0000-0000-00000000000a','TRADE_SELL_EQ',1,'TRADE_SETTLED','{"dr":"1500","cr":"1100"}','[2026-01-01,)');
INSERT INTO accounting.period (tenant_id, scheme_id, period_type, period_range) VALUES
 ('00000000-0000-0000-0000-00000000000a','30000000-0000-0000-0000-000000000001','MONTH','[2026-12-01,2027-01-01)');
COMMIT;
DO $$
DECLARE n int; v_by uuid;
BEGIN
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000001');
  SELECT count(*) INTO n FROM accounting.account_version WHERE account_code = '1500' AND superseded_at IS NULL;
  IF n <> 2 THEN RAISE EXCEPTION 'T7a FAIL: % current versions of 1500', n; END IF;
  PERFORM pg_temp.ok('T7a a new account version from a date keeps the earlier months (BT-2)');
  PERFORM pg_temp.expect_fail('T7b a line cannot post to an account its scheme does not use (DM-12)',
    $q$INSERT INTO accounting.journal_batch (tenant_id, batch_id, scheme_id, accounting_date, source_type, posted_by, idempotency_key, posting_rule_code, posting_rule_version_no)
       VALUES ('00000000-0000-0000-0000-00000000000a','e1000000-0000-0000-0000-000000000001','30000000-0000-0000-0000-000000000001','2026-11-25','settlement.trade',
               '10000000-0000-0000-0000-000000000001','c-t7b','TRADE_BUY_EQ',1);
       INSERT INTO accounting.journal_line (tenant_id, accounting_date, batch_id, scheme_id, account_code, dr_cr, amount) VALUES
        ('00000000-0000-0000-0000-00000000000a','2026-11-25','e1000000-0000-0000-0000-000000000001','30000000-0000-0000-0000-000000000001','1400','D',10),
        ('00000000-0000-0000-0000-00000000000a','2026-11-25','e1000000-0000-0000-0000-000000000001','30000000-0000-0000-0000-000000000001','1200','C',10)$q$,
    '23514', 'ACCOUNT_NOT_IN_SCHEME');
  PERFORM pg_temp.expect_fail('T7c a line cannot post to an account that is not postable on its date',
    $q$INSERT INTO accounting.journal_batch (tenant_id, batch_id, scheme_id, accounting_date, source_type, posted_by, idempotency_key, posting_rule_code, posting_rule_version_no)
       VALUES ('00000000-0000-0000-0000-00000000000a','e1000000-0000-0000-0000-000000000002','30000000-0000-0000-0000-000000000001','2026-12-02','settlement.trade',
               '10000000-0000-0000-0000-000000000001','c-t7c','TRADE_BUY_EQ',1);
       INSERT INTO accounting.journal_line (tenant_id, accounting_date, batch_id, scheme_id, account_code, dr_cr, amount) VALUES
        ('00000000-0000-0000-0000-00000000000a','2026-12-02','e1000000-0000-0000-0000-000000000002','30000000-0000-0000-0000-000000000001','1500','D',10)$q$,
    '23514', 'ACCOUNT_NOT_POSTABLE');
  PERFORM pg_temp.expect_fail('T7d a back-dated batch needs the NAV-correction request (BRL-D10-002)',
    $q$INSERT INTO accounting.journal_batch (tenant_id, scheme_id, accounting_date, effective_date, source_type, posted_by, idempotency_key, posting_rule_code, posting_rule_version_no)
       VALUES ('00000000-0000-0000-0000-00000000000a','30000000-0000-0000-0000-000000000001','2026-11-25','2026-11-20','settlement.trade',
               '10000000-0000-0000-0000-000000000001','c-t7d','TRADE_BUY_EQ',1)$q$,
    '23514', 'new row for relation "journal_batch" violates check constraint "journal_batch_backdated_ck"');
  PERFORM pg_temp.expect_fail('T7e a rule-made batch needs an APPROVED posting-rule version',
    $q$INSERT INTO accounting.journal_batch (tenant_id, scheme_id, accounting_date, source_type, posted_by, idempotency_key, posting_rule_code, posting_rule_version_no)
       VALUES ('00000000-0000-0000-0000-00000000000a','30000000-0000-0000-0000-000000000001','2026-11-25','settlement.trade',
               '10000000-0000-0000-0000-000000000001','c-t7e','TRADE_SELL_EQ',1)$q$,
    '23514', 'RULE_NOT_IN_FORCE');
  PERFORM pg_temp.expect_fail('T7f a rule-made batch must name its posting-rule version (M13)',
    $q$INSERT INTO accounting.journal_batch (tenant_id, scheme_id, accounting_date, source_type, posted_by, idempotency_key)
       VALUES ('00000000-0000-0000-0000-00000000000a','30000000-0000-0000-0000-000000000001','2026-11-25','settlement.trade',
               '10000000-0000-0000-0000-000000000001','c-t7f')$q$,
    '23514', 'new row for relation "journal_batch" violates check constraint "journal_batch_rule_ck"');
  PERFORM pg_temp.expect_fail('T7g a posting rule goes to approval only with passed tests (BRL-D10-004)',
    $q$UPDATE accounting.posting_rule SET status = 'PENDING_APPROVAL' WHERE rule_code = 'TRADE_SELL_EQ'$q$, '23514', 'TESTS_NOT_PASSED');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000009');
  PERFORM pg_temp.expect_fail('T7h a manual journal is never posted by a service identity (BRL-D10-013)',
    $q$INSERT INTO accounting.journal_batch (tenant_id, scheme_id, accounting_date, source_type, posted_by, idempotency_key, is_manual, approval_request_id)
       VALUES ('00000000-0000-0000-0000-00000000000a','30000000-0000-0000-0000-000000000001','2026-11-25','manual',
               '10000000-0000-0000-0000-000000000002','c-t7h',true,'f0000000-0000-0000-0000-0000000000e3')$q$,
    '42501', 'NOT_A_PERSON');
  -- Periods: SOFT_CLOSED blocks postings like CLOSED [ASSUMPTION — Q82]; reopen needs reason and request (D-42).
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000002');
  UPDATE accounting.period SET status = 'SOFT_CLOSED', closed_by = '10000000-0000-0000-0000-000000000009'
   WHERE scheme_id = '30000000-0000-0000-0000-000000000001' AND period_range = '[2026-12-01,2027-01-01)';
  SELECT closed_by INTO v_by FROM accounting.period WHERE scheme_id = '30000000-0000-0000-0000-000000000001' AND period_range = '[2026-12-01,2027-01-01)';
  IF v_by <> '10000000-0000-0000-0000-000000000002' THEN RAISE EXCEPTION 'T7i FAIL: closed_by %', v_by; END IF;
  PERFORM pg_temp.ok('T7i the period''s closer is the acting user, not a typed-in value');
  PERFORM pg_temp.expect_fail('T7j a SOFT_CLOSED period takes no postings (DM-12, Q82)',
    $q$INSERT INTO accounting.journal_batch (tenant_id, batch_id, scheme_id, accounting_date, source_type, posted_by, idempotency_key, posting_rule_code, posting_rule_version_no)
       VALUES ('00000000-0000-0000-0000-00000000000a','e1000000-0000-0000-0000-000000000003','30000000-0000-0000-0000-000000000001','2026-12-02','settlement.trade',
               '10000000-0000-0000-0000-000000000001','c-t7j','TRADE_BUY_EQ',1);
       INSERT INTO accounting.journal_line (tenant_id, accounting_date, batch_id, scheme_id, account_code, dr_cr, amount) VALUES
        ('00000000-0000-0000-0000-00000000000a','2026-12-02','e1000000-0000-0000-0000-000000000003','30000000-0000-0000-0000-000000000001','1100','D',10),
        ('00000000-0000-0000-0000-00000000000a','2026-12-02','e1000000-0000-0000-0000-000000000003','30000000-0000-0000-0000-000000000001','1200','C',10)$q$,
    '23514', 'PERIOD_CLOSED');
  PERFORM pg_temp.expect_fail('T7k periods of one scheme and type never overlap',
    $q$INSERT INTO accounting.period (tenant_id, scheme_id, period_type, period_range)
       VALUES ('00000000-0000-0000-0000-00000000000a','30000000-0000-0000-0000-000000000001','MONTH','[2026-12-15,2027-01-15)')$q$,
    '23P01');
  UPDATE accounting.period SET status = 'CLOSED' WHERE scheme_id = '30000000-0000-0000-0000-000000000001' AND period_range = '[2026-12-01,2027-01-01)';
  PERFORM set_config('app.transition_cause', 'REOPEN', true);
  PERFORM pg_temp.expect_fail('T7l reopening a closed month needs a reason and the CFO + Head FA request (D-42)',
    $q$UPDATE accounting.period SET status = 'REOPENED' WHERE scheme_id = '30000000-0000-0000-0000-000000000001' AND period_range = '[2026-12-01,2027-01-01)'$q$,
    '23514', 'new row for relation "period" violates check constraint "period_reopen_ck"');
  UPDATE accounting.period SET status = 'REOPENED', reopen_reason = 'Late custodian correction', reopen_request_id = 'f0000000-0000-0000-0000-0000000000e4'
   WHERE scheme_id = '30000000-0000-0000-0000-000000000001' AND period_range = '[2026-12-01,2027-01-01)';
  PERFORM set_config('app.transition_cause', '', true);
  PERFORM pg_temp.ok('T7m a closed month is reopened with a reason and its approval request');
END $$;

-- Open items and suspense.
BEGIN;
SELECT pg_temp.as_a('10000000-0000-0000-0000-000000000002');
INSERT INTO accounting.journal_batch (tenant_id, batch_id, scheme_id, accounting_date, source_type, posted_by, idempotency_key, is_manual, approval_request_id)
VALUES ('00000000-0000-0000-0000-00000000000a','e1000000-0000-0000-0000-000000000010','30000000-0000-0000-0000-000000000001','2026-11-26','manual',
        '10000000-0000-0000-0000-000000000002','c-t7-wo',true,'f0000000-0000-0000-0000-0000000000e5');
INSERT INTO accounting.journal_line (tenant_id, accounting_date, batch_id, scheme_id, account_code, dr_cr, amount) VALUES
 ('00000000-0000-0000-0000-00000000000a','2026-11-26','e1000000-0000-0000-0000-000000000010','30000000-0000-0000-0000-000000000001','1100','D',5),
 ('00000000-0000-0000-0000-00000000000a','2026-11-26','e1000000-0000-0000-0000-000000000010','30000000-0000-0000-0000-000000000001','1500','C',5);
INSERT INTO accounting.journal_batch (tenant_id, batch_id, scheme_id, accounting_date, source_type, posted_by, idempotency_key, posting_rule_code, posting_rule_version_no)
VALUES ('00000000-0000-0000-0000-00000000000a','e1000000-0000-0000-0000-000000000011','30000000-0000-0000-0000-000000000001','2026-11-26','settlement.trade',
        '10000000-0000-0000-0000-000000000002','c-t7-rule','TRADE_BUY_EQ',1);
INSERT INTO accounting.journal_line (tenant_id, accounting_date, batch_id, scheme_id, account_code, dr_cr, amount) VALUES
 ('00000000-0000-0000-0000-00000000000a','2026-11-26','e1000000-0000-0000-0000-000000000011','30000000-0000-0000-0000-000000000001','1100','D',7),
 ('00000000-0000-0000-0000-00000000000a','2026-11-26','e1000000-0000-0000-0000-000000000011','30000000-0000-0000-0000-000000000001','1200','C',7);
INSERT INTO accounting.open_item (tenant_id, open_item_id, scheme_id, item_kind, account_code, counterparty_ref, original_amount, outstanding_amount, due_date, last_batch_id)
VALUES ('00000000-0000-0000-0000-00000000000a','e2000000-0000-0000-0000-000000000001','30000000-0000-0000-0000-000000000001','RECEIVABLE','1500','BRK1',
        1000,1000,'2026-11-21','50000000-0000-0000-0000-000000000002');
COMMIT;
DO $$
BEGIN
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000002');
  PERFORM pg_temp.expect_fail('T7n an open item changes only with the journal batch that explains it (BRL-D10-009)',
    $q$UPDATE accounting.open_item SET outstanding_amount = 400, status = 'PARTLY_SETTLED' WHERE open_item_id = 'e2000000-0000-0000-0000-000000000001'$q$,
    '23514', 'NO_JOURNAL');
  PERFORM pg_temp.expect_fail('T7o the outstanding amount must fit the status',
    $q$UPDATE accounting.open_item SET outstanding_amount = 0, status = 'PARTLY_SETTLED', last_batch_id = 'e1000000-0000-0000-0000-000000000010'
        WHERE open_item_id = 'e2000000-0000-0000-0000-000000000001'$q$,
    '23514', 'new row for relation "open_item" violates check constraint "open_item_status_ck"');
  PERFORM pg_temp.expect_fail('T7p a write-off is a manual journal (D-43)',
    $q$UPDATE accounting.open_item SET outstanding_amount = 0, status = 'WRITTEN_OFF', last_batch_id = 'e1000000-0000-0000-0000-000000000011'
        WHERE open_item_id = 'e2000000-0000-0000-0000-000000000001'$q$,
    '23514', 'NO_JOURNAL: batch e1000000-0000-0000-0000-000000000011 is not a batch of the item''s scheme, or not a manual journal');
  UPDATE accounting.open_item SET outstanding_amount = 0, status = 'WRITTEN_OFF', last_batch_id = 'e1000000-0000-0000-0000-000000000010'
   WHERE open_item_id = 'e2000000-0000-0000-0000-000000000001';
  PERFORM pg_temp.ok('T7q an open item is written off with a maker-checker manual journal');
  INSERT INTO accounting.suspense_item (tenant_id, suspense_item_id, scheme_id, account_code, batch_id, source_event_type, amount, reason)
  VALUES ('00000000-0000-0000-0000-00000000000a','e3000000-0000-0000-0000-000000000001','30000000-0000-0000-0000-000000000001','9999',
          '50000000-0000-0000-0000-000000000002','UNKNOWN_FEE',12.5,'No posting rule for event');
  PERFORM pg_temp.expect_fail('T7r a suspense item is cleared only by a clearing batch',
    $q$UPDATE accounting.suspense_item SET state = 'CLEARED' WHERE suspense_item_id = 'e3000000-0000-0000-0000-000000000001'$q$,
    '23514', 'new row for relation "suspense_item" violates check constraint "suspense_item_cleared_ck"');
  PERFORM pg_temp.expect_fail('T7s custodian ledger lines are loaded data, never typed in (D-40)',
    $q$INSERT INTO accounting.mirror_ledger_line (tenant_id, ledger_date, scheme_id, custodian_account_code, dr_cr, amount, approval_request_id)
       VALUES ('00000000-0000-0000-0000-00000000000a','2026-11-24','30000000-0000-0000-0000-000000000001','C-1100','D',10,gen_random_uuid())$q$,
    '23514', 'new row for relation "mirror_ledger_line" violates check constraint "mirror_ledger_loaded_ck"');
END $$;

-- =====================================================================
-- T8  Valuation: prices, overrides, fair value (WF-035, D-45), price sets (BRL-D11-005), runs
-- =====================================================================
BEGIN;
SELECT pg_temp.as_a('10000000-0000-0000-0000-000000000001');
INSERT INTO valuation.price (tenant_id, price_date, security_id, price_source, price_type, price, approval_request_id) VALUES
 ('00000000-0000-0000-0000-00000000000a','2026-11-20','40000000-0000-0000-0000-000000000001','NSE','CLOSE',1500.25,'f0000000-0000-0000-0000-0000000000a1'),
 ('00000000-0000-0000-0000-00000000000a','2026-11-20','40000000-0000-0000-0000-000000000001','BSE','CLOSE',1500.30,'f0000000-0000-0000-0000-0000000000a1');
INSERT INTO valuation.valuation_policy (tenant_id, policy_id, version_no, asset_class, method_summary, valid_period) VALUES
 ('00000000-0000-0000-0000-00000000000a','a1000000-0000-0000-0000-000000000001',1,'EQUITY','Exchange close; fair value by committee','[2026-01-01,)'),
 ('00000000-0000-0000-0000-00000000000a','a1000000-0000-0000-0000-000000000002',1,'DEBT','Agency average','[2026-01-01,)');
UPDATE valuation.valuation_policy SET status = 'PENDING_APPROVAL' WHERE policy_id = 'a1000000-0000-0000-0000-000000000001';
UPDATE valuation.valuation_policy SET status = 'APPROVED', approval_request_id = 'f0000000-0000-0000-0000-0000000000a2' WHERE policy_id = 'a1000000-0000-0000-0000-000000000001';
COMMIT;
DO $$
BEGIN
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000001');
  PERFORM pg_temp.expect_fail('T8a a price itself never changes',
    $q$UPDATE valuation.price SET price = 1600 WHERE price_source = 'NSE' AND price_date = '2026-11-20'$q$, '42501', 'IMMUTABLE_RECORD');
  UPDATE valuation.price SET is_validated = true WHERE price_source = 'NSE' AND price_date = '2026-11-20';
  PERFORM pg_temp.expect_fail('T8b a validated price never changes again',
    $q$UPDATE valuation.price SET validation_flags = '{STALE}' WHERE price_source = 'NSE' AND price_date = '2026-11-20'$q$, '42501', 'IMMUTABLE_RECORD');
  -- Override: maker-checker.
  INSERT INTO valuation.price_override (tenant_id, override_id, security_id, price_date, price, justification)
  VALUES ('00000000-0000-0000-0000-00000000000a','a2000000-0000-0000-0000-000000000001','40000000-0000-0000-0000-000000000002','2026-11-20',99.5,
          'Exchange feed missing; broker quote');
  UPDATE valuation.price_override SET state = 'PENDING_APPROVAL' WHERE override_id = 'a2000000-0000-0000-0000-000000000001';
  PERFORM pg_temp.expect_fail('T8c an override''s terms are fixed once submitted',
    $q$UPDATE valuation.price_override SET price = 101 WHERE override_id = 'a2000000-0000-0000-0000-000000000001'$q$, '42501', 'IMMUTABLE_RECORD');
  PERFORM pg_temp.expect_fail('T8d the maker cannot approve the override',
    $q$UPDATE valuation.price_override SET state = 'APPROVED', approval_request_id = 'f0000000-0000-0000-0000-0000000000a3'
        WHERE override_id = 'a2000000-0000-0000-0000-000000000001'$q$, '42501', 'MAKER_CHECKER');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000002');
  UPDATE valuation.price_override SET state = 'APPROVED', approval_request_id = 'f0000000-0000-0000-0000-0000000000a3'
   WHERE override_id = 'a2000000-0000-0000-0000-000000000001';
  -- Fair value (WF-035).
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000001');
  PERFORM pg_temp.expect_fail('T8e a fair-value case uses an APPROVED valuation policy version',
    $q$INSERT INTO valuation.fair_value_case (tenant_id, security_id, valid_period, trigger_kind, policy_id, policy_version_no, proposed_value, engine_version)
       VALUES ('00000000-0000-0000-0000-00000000000a','40000000-0000-0000-0000-000000000003','[2026-11-20,2026-11-27)','SUSPENDED',
               'a1000000-0000-0000-0000-000000000002',1,88,'FE-03@0.1.0')$q$, '23514', 'POLICY_NOT_IN_FORCE');
  INSERT INTO valuation.fair_value_case (tenant_id, case_id, security_id, valid_period, trigger_kind, policy_id, policy_version_no, proposed_value, engine_version)
  VALUES ('00000000-0000-0000-0000-00000000000a','a3000000-0000-0000-0000-000000000001','40000000-0000-0000-0000-000000000003','[2026-11-20,2026-11-27)',
          'SUSPENDED','a1000000-0000-0000-0000-000000000001',1,88,'FE-03@0.1.0');
  PERFORM pg_temp.expect_fail('T8f the proposer cannot also confirm the case is complete',
    $q$UPDATE valuation.fair_value_case SET state = 'EVIDENCE_COMPLETE' WHERE case_id = 'a3000000-0000-0000-0000-000000000001'$q$, '42501', 'MAKER_CHECKER');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000002');
  UPDATE valuation.fair_value_case SET state = 'EVIDENCE_COMPLETE' WHERE case_id = 'a3000000-0000-0000-0000-000000000001';
  PERFORM pg_temp.expect_fail('T8g a fair value is APPROVED only with the Valuation Committee decision (BRL-D11-006, D-45)',
    $q$UPDATE valuation.fair_value_case SET state = 'APPROVED', decided_value = 87.5, approval_request_id = 'f0000000-0000-0000-0000-0000000000a4',
              deviation_from_agency = true WHERE case_id = 'a3000000-0000-0000-0000-000000000001'$q$,
    '23514', 'new row for relation "fair_value_case" violates check constraint "fair_value_case_decision_ck"');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000009');
  PERFORM pg_temp.expect_fail('T8g2 a service identity cannot record a fair-value decision (AGENTS.md §2.1)',
    $q$UPDATE valuation.fair_value_case SET state = 'APPROVED', decided_value = 120, approval_request_id = 'f0000000-0000-0000-0000-0000000000a4',
              deviation_from_agency = true, committee_decision_ref = 'VC/X' WHERE case_id = 'a3000000-0000-0000-0000-000000000001'$q$,
    '42501', 'NOT_A_CHECKER');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000001');
  PERFORM pg_temp.expect_fail('T8g3 the proposer cannot record the fair-value decision',
    $q$UPDATE valuation.fair_value_case SET state = 'APPROVED', decided_value = 87.5, approval_request_id = 'f0000000-0000-0000-0000-0000000000a4',
              deviation_from_agency = true, committee_decision_ref = 'VC/2026/11/07' WHERE case_id = 'a3000000-0000-0000-0000-000000000001'$q$,
    '42501', 'MAKER_CHECKER');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000002');
  UPDATE valuation.fair_value_case SET state = 'APPROVED', decided_value = 87.5, approval_request_id = 'f0000000-0000-0000-0000-0000000000a4',
         deviation_from_agency = true, committee_decision_ref = 'VC/2026/11/07'
   WHERE case_id = 'a3000000-0000-0000-0000-000000000001';
  PERFORM pg_temp.expect_fail('T8h a deviation report must match its approved case (same value)',
    $q$INSERT INTO valuation.deviation_report (tenant_id, case_id, security_id, valuation_date, agency_price, used_price, rationale)
       VALUES ('00000000-0000-0000-0000-00000000000a','a3000000-0000-0000-0000-000000000001','40000000-0000-0000-0000-000000000003','2026-11-20',90,88,'x')$q$,
    '23514', 'CASE_MISMATCH');
  INSERT INTO valuation.deviation_report (tenant_id, case_id, security_id, valuation_date, agency_price, used_price, rationale)
  VALUES ('00000000-0000-0000-0000-00000000000a','a3000000-0000-0000-0000-000000000001','40000000-0000-0000-0000-000000000003','2026-11-20',90,87.5,
          'Suspended security; last trade not representative');
  PERFORM pg_temp.ok('T8i an approved deviation is recorded with its rationale');
END $$;

-- Price set and valuation run.
BEGIN;
SELECT pg_temp.as_a('10000000-0000-0000-0000-000000000001');
INSERT INTO valuation.price_set (tenant_id, price_set_id, price_date, scope_kind) VALUES
 ('00000000-0000-0000-0000-00000000000a','a4000000-0000-0000-0000-000000000001','2026-11-20','ALL_SCHEMES'),
 ('00000000-0000-0000-0000-00000000000a','a4000000-0000-0000-0000-000000000002','2026-11-20','ALL_SCHEMES');
COMMIT;
DO $$
BEGIN
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000001');
  PERFORM pg_temp.expect_fail('T8j a price that is not validated cannot enter a price set (BRL-D11-005)',
    $q$INSERT INTO valuation.price_set_member (tenant_id, price_set_id, security_id, basis, price, price_source, fallback_level)
       VALUES ('00000000-0000-0000-0000-00000000000a','a4000000-0000-0000-0000-000000000001','40000000-0000-0000-0000-000000000001','VALIDATED_PRICE',1500.30,'BSE',2)$q$,
    '23514', 'PRICE_NOT_ALLOWED');
  PERFORM pg_temp.expect_fail('T8k a member price must equal the validated price',
    $q$INSERT INTO valuation.price_set_member (tenant_id, price_set_id, security_id, basis, price, price_source, fallback_level)
       VALUES ('00000000-0000-0000-0000-00000000000a','a4000000-0000-0000-0000-000000000001','40000000-0000-0000-0000-000000000001','VALIDATED_PRICE',1499,'NSE',1)$q$,
    '23514', 'PRICE_NOT_ALLOWED');
  INSERT INTO valuation.price_set_member (tenant_id, price_set_id, security_id, basis, price, price_source, fallback_level) VALUES
   ('00000000-0000-0000-0000-00000000000a','a4000000-0000-0000-0000-000000000001','40000000-0000-0000-0000-000000000001','VALIDATED_PRICE',1500.25,'NSE',1);
  INSERT INTO valuation.price_set_member (tenant_id, price_set_id, security_id, basis, price, price_source, fallback_level, override_id) VALUES
   ('00000000-0000-0000-0000-00000000000a','a4000000-0000-0000-0000-000000000001','40000000-0000-0000-0000-000000000002','OVERRIDE',99.5,'OVERRIDE',3,
    'a2000000-0000-0000-0000-000000000001');
  INSERT INTO valuation.price_set_member (tenant_id, price_set_id, security_id, basis, price, price_source, fallback_level, case_id) VALUES
   ('00000000-0000-0000-0000-00000000000a','a4000000-0000-0000-0000-000000000001','40000000-0000-0000-0000-000000000003','FAIR_VALUE',87.5,'FAIR_VALUE',4,
    'a3000000-0000-0000-0000-000000000001');
  PERFORM pg_temp.ok('T8l a price set takes a validated price, an approved override and an approved fair value');
  PERFORM pg_temp.expect_fail('T8m a set is VALIDATED only with its content hash',
    $q$UPDATE valuation.price_set SET state = 'VALIDATED', validated_at = now() WHERE price_set_id = 'a4000000-0000-0000-0000-000000000001'$q$,
    '23514', 'new row for relation "price_set" violates check constraint "price_set_validated_ck"');
  UPDATE valuation.price_set SET state = 'VALIDATED', validated_at = now(), content_hash = decode(repeat('11', 32), 'hex')
   WHERE price_set_id = 'a4000000-0000-0000-0000-000000000001';
  PERFORM pg_temp.expect_fail('T8n a validated price set never changes',
    $q$UPDATE valuation.price_set_member SET fallback_level = 2 WHERE price_set_id = 'a4000000-0000-0000-0000-000000000001'
        AND security_id = '40000000-0000-0000-0000-000000000001'$q$, '23514', 'PARENT_FROZEN');
  PERFORM pg_temp.expect_fail('T8o a valuation run needs a VALIDATED price set of its date',
    $q$INSERT INTO valuation.valuation_run (tenant_id, scheme_id, valuation_date, price_set_id, snapshot_id, input_manifest, engine_version)
       VALUES ('00000000-0000-0000-0000-00000000000a','30000000-0000-0000-0000-000000000001','2026-11-20','a4000000-0000-0000-0000-000000000002',
               gen_random_uuid(),'{}','FE-03@0.1.0')$q$, '23514', 'PRICE_SET_NOT_VALIDATED');
  INSERT INTO valuation.valuation_run (tenant_id, run_id, scheme_id, valuation_date, price_set_id, snapshot_id, input_manifest, engine_version)
  VALUES ('00000000-0000-0000-0000-00000000000a','a5000000-0000-0000-0000-000000000001','30000000-0000-0000-0000-000000000001','2026-11-20',
          'a4000000-0000-0000-0000-000000000001',gen_random_uuid(),'{"price_set":"a4"}','FE-03@0.1.0');
  UPDATE valuation.valuation_run SET state = 'RUNNING', started_at = now() WHERE run_id = 'a5000000-0000-0000-0000-000000000001';
  PERFORM pg_temp.expect_fail('T8p a valuation result uses its price set''s price (M13)',
    $q$INSERT INTO valuation.valuation_result (tenant_id, valuation_date, run_id, security_id, quantity, price, market_value, price_source, fallback_level, basis)
       VALUES ('00000000-0000-0000-0000-00000000000a','2026-11-20','a5000000-0000-0000-0000-000000000001','40000000-0000-0000-0000-000000000001',
               100,1500.30,150030,'BSE',2,'VALIDATED_PRICE')$q$, '23514', 'PRICE_NOT_IN_SET');
  INSERT INTO valuation.valuation_result (tenant_id, valuation_date, run_id, security_id, quantity, price, market_value, price_source, fallback_level, basis)
  VALUES ('00000000-0000-0000-0000-00000000000a','2026-11-20','a5000000-0000-0000-0000-000000000001','40000000-0000-0000-0000-000000000001',
          100,1500.25,150025.0000,'NSE',1,'VALIDATED_PRICE');
  PERFORM pg_temp.ok('T8q a valuation result with the set''s price, source and level is accepted');
END $$;

-- =====================================================================
-- T9  NAV: gates of the run state machine, waivers, publication (§3.5), correction (BRL-D11-002)
-- =====================================================================
BEGIN;
SELECT pg_temp.as_a('10000000-0000-0000-0000-000000000001');
INSERT INTO nav.nav_run (tenant_id, nav_run_id, scheme_id, nav_date, prepared_by)
VALUES ('00000000-0000-0000-0000-00000000000a','90000000-0000-0000-0000-000000000003','30000000-0000-0000-0000-000000000001','2026-11-20',
        '10000000-0000-0000-0000-000000000002');
COMMIT;
DO $$
DECLARE v uuid;
BEGIN
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000001');
  SELECT prepared_by INTO v FROM nav.nav_run WHERE nav_run_id = '90000000-0000-0000-0000-000000000003';
  IF v <> '10000000-0000-0000-0000-000000000001' THEN RAISE EXCEPTION 'T9a FAIL: preparer %', v; END IF;
  PERFORM pg_temp.ok('T9a the NAV preparer is the acting user, not a typed-in value');
  PERFORM pg_temp.expect_fail('T9b results are written only while the run is DATA_COLLECTED',
    $q$INSERT INTO nav.nav_result (tenant_id, nav_run_id, plan_id, nav_date, total_assets, total_liabilities, units_outstanding, nav_unrounded, nav_per_unit)
       VALUES ('00000000-0000-0000-0000-00000000000a','90000000-0000-0000-0000-000000000003','31000000-0000-0000-0000-000000000001','2026-11-20',
               200,0,10,20.000000000000,20)$q$, '23514', 'PARENT_FROZEN');
  UPDATE nav.nav_run SET state = 'DATA_COLLECTED' WHERE nav_run_id = '90000000-0000-0000-0000-000000000003';
  PERFORM pg_temp.expect_fail('T9c CALCULATED needs results',
    $q$UPDATE nav.nav_run SET state = 'CALCULATED', input_manifest = '{}', engine_version = 'FE-01@0.1.0'
        WHERE nav_run_id = '90000000-0000-0000-0000-000000000003'$q$, '23514', 'NAV_GATE');
  PERFORM pg_temp.expect_fail('T9d a result carries its run''s date',
    $q$INSERT INTO nav.nav_result (tenant_id, nav_run_id, plan_id, nav_date, total_assets, total_liabilities, units_outstanding, nav_unrounded, nav_per_unit)
       VALUES ('00000000-0000-0000-0000-00000000000a','90000000-0000-0000-0000-000000000003','31000000-0000-0000-0000-000000000001','2026-11-21',
               200,0,10,20.000000000000,20)$q$, '23514', 'RUN_MISMATCH');
  INSERT INTO nav.nav_result (tenant_id, nav_run_id, plan_id, nav_date, total_assets, total_liabilities, units_outstanding, nav_unrounded, nav_per_unit)
  VALUES ('00000000-0000-0000-0000-00000000000a','90000000-0000-0000-0000-000000000003','31000000-0000-0000-0000-000000000001','2026-11-20',
          1000000000.0000, 2500000.0000, 23456789.123456, round((1000000000.0000 - 2500000.0000) / 23456789.123456, 12),
          round((1000000000.0000 - 2500000.0000) / 23456789.123456, 4));
  INSERT INTO nav.nav_component (tenant_id, nav_run_id, component_code, plan_id, amount, input_hash, source_ref)
  VALUES ('00000000-0000-0000-0000-00000000000a','90000000-0000-0000-0000-000000000003','INVESTMENTS','31000000-0000-0000-0000-000000000001',
          1000000000.0000, decode(repeat('22', 32), 'hex'), 'valuation_run a5000000');
  PERFORM pg_temp.expect_fail('T9e CALCULATED needs the input manifest and engine version (M13)',
    $q$UPDATE nav.nav_run SET state = 'CALCULATED' WHERE nav_run_id = '90000000-0000-0000-0000-000000000003'$q$,
    '23514', 'new row for relation "nav_run" violates check constraint "nav_run_manifest_ck"');
  UPDATE nav.nav_run SET state = 'CALCULATED', input_manifest = '{"valuation_run":"a5000000"}', engine_version = 'FE-01@0.1.0'
   WHERE nav_run_id = '90000000-0000-0000-0000-000000000003';
  PERFORM pg_temp.expect_fail('T9f a calculated run''s inputs cannot change',
    $q$UPDATE nav.nav_run SET input_manifest = '{}' WHERE nav_run_id = '90000000-0000-0000-0000-000000000003'$q$, '42501', 'IMMUTABLE_RECORD');
  INSERT INTO nav.nav_validation (tenant_id, nav_run_id, check_code, outcome) VALUES
   ('00000000-0000-0000-0000-00000000000a','90000000-0000-0000-0000-000000000003','TB_BALANCED','PASS'),
   ('00000000-0000-0000-0000-00000000000a','90000000-0000-0000-0000-000000000003','DOD_VS_BENCHMARK','FAIL');
  PERFORM pg_temp.expect_fail('T9g a run with a failed check cannot be VALIDATED',
    $q$UPDATE nav.nav_run SET state = 'VALIDATED' WHERE nav_run_id = '90000000-0000-0000-0000-000000000003'$q$, '23514', 'NAV_GATE');
  UPDATE nav.nav_run SET state = 'VALIDATION_FAILED' WHERE nav_run_id = '90000000-0000-0000-0000-000000000003';
  PERFORM pg_temp.expect_fail('T9h0 the preparer cannot waive the run''s failed check (SOD-02)',
    $q$UPDATE nav.nav_validation SET outcome = 'WAIVED', waiver_approval_id = 'f0000000-0000-0000-0000-0000000000b1'
        WHERE nav_run_id = '90000000-0000-0000-0000-000000000003' AND check_code = 'DOD_VS_BENCHMARK'$q$, '42501', 'MAKER_CHECKER');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000009');
  PERFORM pg_temp.expect_fail('T9h1 a service identity cannot waive a NAV check (BRL-D11-004)',
    $q$UPDATE nav.nav_validation SET outcome = 'WAIVED', waiver_approval_id = 'f0000000-0000-0000-0000-0000000000b1'
        WHERE nav_run_id = '90000000-0000-0000-0000-000000000003' AND check_code = 'DOD_VS_BENCHMARK'$q$, '42501', 'NOT_A_CHECKER');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000002');
  PERFORM pg_temp.expect_fail('T9h a waiver needs its approval',
    $q$UPDATE nav.nav_validation SET outcome = 'WAIVED' WHERE nav_run_id = '90000000-0000-0000-0000-000000000003' AND check_code = 'DOD_VS_BENCHMARK'$q$, '23514');
  PERFORM pg_temp.expect_fail('T9i a PASS check never changes',
    $q$UPDATE nav.nav_validation SET outcome = 'WAIVED', waiver_approval_id = gen_random_uuid()
        WHERE nav_run_id = '90000000-0000-0000-0000-000000000003' AND check_code = 'TB_BALANCED'$q$, '42501', 'IMMUTABLE_RECORD');
  UPDATE nav.nav_validation SET outcome = 'WAIVED', waiver_approval_id = 'f0000000-0000-0000-0000-0000000000b1'
   WHERE nav_run_id = '90000000-0000-0000-0000-000000000003' AND check_code = 'DOD_VS_BENCHMARK';
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000001');
  UPDATE nav.nav_run SET state = 'VALIDATED' WHERE nav_run_id = '90000000-0000-0000-0000-000000000003';
  UPDATE nav.nav_run SET state = 'PENDING_APPROVAL' WHERE nav_run_id = '90000000-0000-0000-0000-000000000003';
  PERFORM pg_temp.ok('T9j a failed check waived with its approval (by another person) lets the run be VALIDATED');
  PERFORM pg_temp.expect_fail('T9j2 a rejected NAV does not go back to VALIDATION_FAILED; it is CANCELLED and re-run',
    $q$UPDATE nav.nav_run SET state = 'VALIDATION_FAILED' WHERE nav_run_id = '90000000-0000-0000-0000-000000000003'$q$, '23514', 'ILLEGAL_TRANSITION');
  PERFORM pg_temp.expect_fail('T9k a publication is created only after approval',
    $q$INSERT INTO nav.nav_publication (tenant_id, nav_run_id, channel, connection_id, idempotency_key, client_reference)
       VALUES ('00000000-0000-0000-0000-00000000000a','90000000-0000-0000-0000-000000000003','AMFI',gen_random_uuid(),'wf-n3:amfi','N3-AMFI')$q$,
    '23514', 'PARENT_FROZEN');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000009');
  PERFORM pg_temp.expect_fail('T9l a service identity cannot approve a NAV (BRL-D11-004)',
    $q$UPDATE nav.nav_run SET state = 'APPROVED' WHERE nav_run_id = '90000000-0000-0000-0000-000000000003'$q$, '42501', 'NOT_A_CHECKER');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000002');
  UPDATE nav.nav_run SET state = 'APPROVED' WHERE nav_run_id = '90000000-0000-0000-0000-000000000003';
  UPDATE nav.nav_run SET state = 'PUBLISHING' WHERE nav_run_id = '90000000-0000-0000-0000-000000000003';
  INSERT INTO nav.nav_publication (tenant_id, publication_id, nav_run_id, channel, connection_id, idempotency_key, client_reference)
  VALUES ('00000000-0000-0000-0000-00000000000a','b0000000-0000-0000-0000-000000000001','90000000-0000-0000-0000-000000000003','AMFI',
          gen_random_uuid(),'wf-n3:amfi','N3-AMFI');
  PERFORM pg_temp.expect_fail('T9m PUBLISHED needs every channel acknowledged and accepted',
    $q$UPDATE nav.nav_run SET state = 'PUBLISHED' WHERE nav_run_id = '90000000-0000-0000-0000-000000000003'$q$, '23514', 'NAV_GATE');
  PERFORM pg_temp.expect_fail('T9n a publication''s client reference never changes (a resend uses the same key)',
    $q$UPDATE nav.nav_publication SET client_reference = 'N3-AMFI-2' WHERE publication_id = 'b0000000-0000-0000-0000-000000000001'$q$,
    '42501', 'IMMUTABLE_RECORD');
  PERFORM pg_temp.expect_fail('T9o SENT needs sent_at',
    $q$UPDATE nav.nav_publication SET delivery_state = 'SENT' WHERE publication_id = 'b0000000-0000-0000-0000-000000000001'$q$,
    '23514', 'new row for relation "nav_publication" violates check constraint "nav_publication_sent_ck"');
  UPDATE nav.nav_publication SET delivery_state = 'SENT', sent_at = now() WHERE publication_id = 'b0000000-0000-0000-0000-000000000001';
  INSERT INTO nav.nav_publication_attempt (tenant_id, publication_id, action, outcome, idempotency_key, client_reference, provider_reference)
  VALUES ('00000000-0000-0000-0000-00000000000a','b0000000-0000-0000-0000-000000000001','ACK','ACKNOWLEDGED','wf-n3:amfi','N3-AMFI','AMFI-ACK-1');
  UPDATE nav.nav_publication SET delivery_state = 'ACKNOWLEDGED' WHERE publication_id = 'b0000000-0000-0000-0000-000000000001';
  -- The channel rejects the file; after the cause is fixed it is sent again under the same keys.
  UPDATE nav.nav_publication SET business_status = 'REJECTED', status_reason = 'Format error' WHERE publication_id = 'b0000000-0000-0000-0000-000000000001';
  PERFORM pg_temp.expect_fail('T9o2 a rejected channel blocks PUBLISHED',
    $q$UPDATE nav.nav_run SET state = 'PUBLISHED' WHERE nav_run_id = '90000000-0000-0000-0000-000000000003'$q$, '23514', 'NAV_GATE');
  PERFORM set_config('app.transition_cause', 'RESEND', true);
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000009');
  PERFORM pg_temp.expect_fail('T9o4 a service identity cannot re-send a rejected channel (AGENTS.md §2.1)',
    $q$UPDATE nav.nav_publication SET business_status = 'PENDING', delivery_state = 'READY' WHERE publication_id = 'b0000000-0000-0000-0000-000000000001'$q$,
    '42501', 'NOT_A_CHECKER');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000002');
  UPDATE nav.nav_publication SET business_status = 'PENDING', delivery_state = 'READY' WHERE publication_id = 'b0000000-0000-0000-0000-000000000001';
  PERFORM set_config('app.transition_cause', '', true);
  -- A second channel that was never sent; the re-queued AMFI channel (sent before) cannot be cancelled.
  INSERT INTO nav.nav_publication (tenant_id, publication_id, nav_run_id, channel, connection_id, idempotency_key, client_reference)
  VALUES ('00000000-0000-0000-0000-00000000000a','b0000000-0000-0000-0000-000000000002','90000000-0000-0000-0000-000000000003','WEBSITE',
          gen_random_uuid(),'wf-n3:web','N3-WEB');
  PERFORM pg_temp.expect_fail('T9o5 a channel that was sent (and rejected) cannot be cancelled to let the NAV through',
    $q$UPDATE nav.nav_publication SET business_status = 'CANCELLED', status_reason = 'skip' WHERE publication_id = 'b0000000-0000-0000-0000-000000000001'$q$,
    '23514', 'ALREADY_SENT');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000009');
  PERFORM pg_temp.expect_fail('T9o6 a service identity cannot cancel a channel',
    $q$UPDATE nav.nav_publication SET business_status = 'CANCELLED', status_reason = 'skip' WHERE publication_id = 'b0000000-0000-0000-0000-000000000002'$q$,
    '42501', 'NOT_A_CHECKER');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000002');
  PERFORM pg_temp.expect_fail('T9o7 a cancellation needs a reason',
    $q$UPDATE nav.nav_publication SET business_status = 'CANCELLED' WHERE publication_id = 'b0000000-0000-0000-0000-000000000002'$q$,
    '23514', 'NO_REASON');
  UPDATE nav.nav_publication SET business_status = 'CANCELLED', status_reason = 'Website upload done by hand (FR-D11-023)'
   WHERE publication_id = 'b0000000-0000-0000-0000-000000000002';
  PERFORM pg_temp.ok('T9o8 a channel never sent is cancelled by a person with a reason');
  PERFORM pg_temp.expect_fail('T9o10 the reason of a cancelled channel never changes',
    $q$UPDATE nav.nav_publication SET status_reason = NULL WHERE publication_id = 'b0000000-0000-0000-0000-000000000002'$q$,
    '42501', 'IMMUTABLE_RECORD');
  PERFORM set_config('app.transition_cause', '', true);
  UPDATE nav.nav_publication SET delivery_state = 'SENT' WHERE publication_id = 'b0000000-0000-0000-0000-000000000001';
  UPDATE nav.nav_publication SET delivery_state = 'ACKNOWLEDGED' WHERE publication_id = 'b0000000-0000-0000-0000-000000000001';
  PERFORM pg_temp.ok('T9o3 a rejected channel is re-sent (RESEND) under the same keys');
  PERFORM set_config('app.transition_cause', 'RESEND', true);
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000009');
  PERFORM pg_temp.expect_fail('T9o9 a service identity cannot re-send an acknowledged channel either (any RESEND needs a person)',
    $q$UPDATE nav.nav_publication SET delivery_state = 'READY' WHERE publication_id = 'b0000000-0000-0000-0000-000000000001'$q$,
    '42501', 'NOT_A_CHECKER');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000002');
  PERFORM set_config('app.transition_cause', '', true);
  UPDATE nav.nav_publication SET business_status = 'ACCEPTED' WHERE publication_id = 'b0000000-0000-0000-0000-000000000001';
  UPDATE nav.nav_run SET state = 'PUBLISHED' WHERE nav_run_id = '90000000-0000-0000-0000-000000000003';
  PERFORM pg_temp.ok('T9p with every channel acknowledged and accepted the NAV is PUBLISHED');
  PERFORM pg_temp.expect_fail('T9q a published NAV is SUPERSEDED only by an approved correction run (BRL-D11-002)',
    $q$UPDATE nav.nav_run SET state = 'SUPERSEDED' WHERE nav_run_id = '90000000-0000-0000-0000-000000000003'$q$, '23514', 'NAV_GATE');
END $$;

-- A correction run replaces the published run in one transaction (WF-017).
DO $$
BEGIN
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000001');
  INSERT INTO nav.nav_run (tenant_id, nav_run_id, scheme_id, nav_date, run_no, run_kind, corrects_run_id, prepared_by)
  VALUES ('00000000-0000-0000-0000-00000000000a','90000000-0000-0000-0000-000000000004','30000000-0000-0000-0000-000000000001','2026-11-20',2,
          'CORRECTION','90000000-0000-0000-0000-000000000003','10000000-0000-0000-0000-000000000001');
  UPDATE nav.nav_run SET state = 'DATA_COLLECTED' WHERE nav_run_id = '90000000-0000-0000-0000-000000000004';
  INSERT INTO nav.nav_result (tenant_id, nav_run_id, plan_id, nav_date, total_assets, total_liabilities, units_outstanding, nav_unrounded, nav_per_unit)
  VALUES ('00000000-0000-0000-0000-00000000000a','90000000-0000-0000-0000-000000000004','31000000-0000-0000-0000-000000000001','2026-11-20',
          1000100000.0000, 2500000.0000, 23456789.123456, round((1000100000.0000 - 2500000.0000) / 23456789.123456, 12),
          round((1000100000.0000 - 2500000.0000) / 23456789.123456, 4));
  UPDATE nav.nav_run SET state = 'CALCULATED', input_manifest = '{"corrects":"90000000-...-03"}', engine_version = 'FE-01@0.1.0'
   WHERE nav_run_id = '90000000-0000-0000-0000-000000000004';
  INSERT INTO nav.nav_validation (tenant_id, nav_run_id, check_code, outcome)
  VALUES ('00000000-0000-0000-0000-00000000000a','90000000-0000-0000-0000-000000000004','TB_BALANCED','PASS');
  UPDATE nav.nav_run SET state = 'VALIDATED' WHERE nav_run_id = '90000000-0000-0000-0000-000000000004';
  UPDATE nav.nav_run SET state = 'PENDING_APPROVAL' WHERE nav_run_id = '90000000-0000-0000-0000-000000000004';
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000002');
  UPDATE nav.nav_run SET state = 'SUPERSEDED' WHERE nav_run_id = '90000000-0000-0000-0000-000000000003';
  UPDATE nav.nav_run SET state = 'APPROVED' WHERE nav_run_id = '90000000-0000-0000-0000-000000000004';
  SET CONSTRAINTS ALL IMMEDIATE;
  SET CONSTRAINTS ALL DEFERRED;
  PERFORM pg_temp.ok('T9r an approved correction run supersedes the published run in the same transaction');
  INSERT INTO nav.nav_publication (tenant_id, publication_id, nav_run_id, channel, connection_id, idempotency_key, client_reference)
  VALUES ('00000000-0000-0000-0000-00000000000a','b0000000-0000-0000-0000-000000000004','90000000-0000-0000-0000-000000000004','RTA',
          gen_random_uuid(),'wf-n4:rta','N4-RTA');
  PERFORM pg_temp.expect_fail('T9r2 the run''s last channel cannot be cancelled (the run would be stuck)',
    $q$UPDATE nav.nav_publication SET business_status = 'CANCELLED', status_reason = 'not needed' WHERE publication_id = 'b0000000-0000-0000-0000-000000000004'$q$,
    '23514', 'LAST_CHANNEL');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000001');
  PERFORM pg_temp.expect_fail('T9s a shadow NAV''s arithmetic must hold',
    $q$INSERT INTO nav.shadow_nav (tenant_id, nav_date, plan_id, shadow_run_id, nav_unrounded, net_assets, units_outstanding, engine_version, input_manifest)
       VALUES ('00000000-0000-0000-0000-00000000000a','2026-11-20','31000000-0000-0000-0000-000000000001',gen_random_uuid(),42.6,997500000,23456789.123456,'FE-01@0.1.0','{}')$q$,
    '23514', 'new row for relation "shadow_nav" violates check constraint "shadow_nav_arithmetic_ck"');
  INSERT INTO nav.shadow_nav (tenant_id, nav_date, plan_id, shadow_run_id, nav_unrounded, net_assets, units_outstanding, engine_version, input_manifest)
  VALUES ('00000000-0000-0000-0000-00000000000a','2026-11-20','31000000-0000-0000-0000-000000000001',gen_random_uuid(),42.525001812909,
          997500000.0000,23456789.123456,'FE-01@0.1.0','{}');
  PERFORM pg_temp.ok('T9s2 a shadow NAV of 997,500,000.0000 / 23,456,789.123456 = 42.525001812909 is accepted');
  PERFORM pg_temp.expect_fail('T9t a custodian NAV is loaded data, never typed in (D-44)',
    $q$INSERT INTO nav.custodian_nav (tenant_id, nav_date, scheme_id, plan_id, nav_per_unit, net_assets, units_outstanding, approval_request_id)
       VALUES ('00000000-0000-0000-0000-00000000000a','2026-11-20','30000000-0000-0000-0000-000000000001','31000000-0000-0000-0000-000000000001',
               42.5, 997500000, 23456789.123456, gen_random_uuid())$q$, '23502');
END $$;

-- =====================================================================
-- T10  Step 16b tables left open by reviews (END / RETRACT on other BT tables, crosswalk, NFO,
--      rebalance lines)
-- =====================================================================
BEGIN;
SELECT pg_temp.as_a();
INSERT INTO execution.broker_limit (tenant_id, broker_id, limit_type, valid_period, limit_amount, approval_request_id)
VALUES ('00000000-0000-0000-0000-00000000000a','43000000-0000-0000-0000-000000000001','DAILY_GROSS','[2026-01-01,)',50000000,'f0000000-0000-0000-0000-0000000000f1');
INSERT INTO product.benchmark_mapping (tenant_id, scheme_id, benchmark_role, valid_period, benchmark_id, approval_request_id)
VALUES ('00000000-0000-0000-0000-00000000000a','30000000-0000-0000-0000-000000000001','ADDITIONAL','[2026-01-01,)',
        '20000000-0000-0000-0000-000000000001','f0000000-0000-0000-0000-0000000000f2');
COMMIT;
BEGIN;
SELECT pg_temp.as_a();
INSERT INTO execution.broker_limit_closure (tenant_id, broker_id, limit_type, closure_kind, end_date, request_id, reason)
VALUES ('00000000-0000-0000-0000-00000000000a','43000000-0000-0000-0000-000000000001','DAILY_GROSS','END','2026-12-31',
        'f0000000-0000-0000-0000-0000000000f3','Broker empanelment ends with the year');
INSERT INTO product.benchmark_mapping_closure (tenant_id, scheme_id, benchmark_role, closure_kind, target_valid_period, target_recorded_at, request_id, reason)
SELECT tenant_id, scheme_id, benchmark_role, 'RETRACT', valid_period, recorded_at, 'f0000000-0000-0000-0000-0000000000f4', 'Entered by mistake'
  FROM product.benchmark_mapping WHERE scheme_id = '30000000-0000-0000-0000-000000000001' AND benchmark_role = 'ADDITIONAL' AND superseded_at IS NULL;
COMMIT;
DO $$
DECLARE p daterange; n int;
BEGIN
  PERFORM pg_temp.as_a();
  SELECT valid_period INTO p FROM execution.broker_limit
   WHERE broker_id = '43000000-0000-0000-0000-000000000001' AND limit_type = 'DAILY_GROSS' AND superseded_at IS NULL;
  IF p <> '[2026-01-01,2026-12-31)'::daterange THEN RAISE EXCEPTION 'T10a FAIL: current limit period %', p; END IF;
  PERFORM pg_temp.ok('T10a an END row ends a broker limit from its date and keeps the part before (BT-3)');
  SELECT count(*) INTO n FROM product.benchmark_mapping
   WHERE scheme_id = '30000000-0000-0000-0000-000000000001' AND benchmark_role = 'ADDITIONAL' AND superseded_at IS NULL;
  IF n <> 0 THEN RAISE EXCEPTION 'T10b FAIL: % current mappings after RETRACT', n; END IF;
  SELECT count(*) INTO n FROM product.benchmark_mapping
   WHERE scheme_id = '30000000-0000-0000-0000-000000000001' AND benchmark_role = 'ADDITIONAL';
  IF n <> 1 THEN RAISE EXCEPTION 'T10b FAIL: the retracted row is gone (% rows)', n; END IF;
  PERFORM pg_temp.ok('T10b a RETRACT row withdraws a benchmark mapping and keeps it as history (BT-4)');
  PERFORM pg_temp.expect_fail('T10c a closure row cannot be changed',
    $q$UPDATE execution.broker_limit_closure SET reason = 'x'$q$, '42501');
END $$;

-- Crosswalk (product.external_identifier, M10).
BEGIN;
SELECT pg_temp.as_a();
INSERT INTO master.identifier_scheme (tenant_id, scheme_code, description, issuing_body, format_regex, entity_types)
VALUES ('00000000-0000-0000-0000-00000000000a','AMFI_CODE','AMFI scheme code','AMFI','^[0-9]{6}$','{SCHEME,PLAN}');
INSERT INTO product.external_identifier (tenant_id, valid_period, entity_type, entity_id, scheme_code, value, approval_request_id)
VALUES ('00000000-0000-0000-0000-00000000000a','[2026-01-01,)','PLAN','31000000-0000-0000-0000-000000000001','AMFI_CODE','123456',
        'f0000000-0000-0000-0000-0000000000f5');
COMMIT;
DO $$
BEGIN
  PERFORM pg_temp.as_a();
  PERFORM pg_temp.expect_fail('T10d one outside code points at one entity on any date (M10)',
    $q$INSERT INTO product.external_identifier (tenant_id, valid_period, entity_type, entity_id, scheme_code, value, approval_request_id)
       VALUES ('00000000-0000-0000-0000-00000000000a','[2026-06-01,)','SCHEME','30000000-0000-0000-0000-000000000001','AMFI_CODE','123456',
               'f0000000-0000-0000-0000-0000000000f5')$q$, '23P01');
  PERFORM pg_temp.expect_fail('T10e a code that fails the scheme''s format is refused',
    $q$INSERT INTO product.external_identifier (tenant_id, valid_period, entity_type, entity_id, scheme_code, value, approval_request_id)
       VALUES ('00000000-0000-0000-0000-00000000000a','[2026-01-01,)','SCHEME','30000000-0000-0000-0000-000000000001','AMFI_CODE','12AB',
               'f0000000-0000-0000-0000-0000000000f5')$q$, '23514', 'BAD_IDENTIFIER_FORMAT');
  PERFORM pg_temp.expect_fail('T10f a typed-in code needs its approval reference (M9)',
    $q$INSERT INTO product.external_identifier (tenant_id, valid_period, entity_type, entity_id, scheme_code, value)
       VALUES ('00000000-0000-0000-0000-00000000000a','[2026-01-01,)','SCHEME','30000000-0000-0000-0000-000000000001','AMFI_CODE','654321')$q$,
    '23514', 'new row for relation "external_identifier" violates check constraint "provenance_ck"');
END $$;

-- NFO state machine (Q90 states).
BEGIN;
SELECT pg_temp.as_a();
INSERT INTO product.nfo (tenant_id, nfo_id, scheme_id, open_date, close_date)
VALUES ('00000000-0000-0000-0000-00000000000a','b1000000-0000-0000-0000-000000000001','30000000-0000-0000-0000-000000000001','2026-12-10','2026-12-24');
COMMIT;
DO $$
BEGIN
  PERFORM pg_temp.as_a();
  PERFORM pg_temp.expect_fail('T10g PLANNED -> ALLOTTED skips the offer and is refused',
    $q$UPDATE product.nfo SET state = 'ALLOTTED', allotment_date = '2026-12-28', approval_request_id = gen_random_uuid()
        WHERE nfo_id = 'b1000000-0000-0000-0000-000000000001'$q$, '23514', 'ILLEGAL_TRANSITION');
  PERFORM pg_temp.expect_fail('T10h an NFO opens only with its approval reference',
    $q$UPDATE product.nfo SET state = 'OPEN' WHERE nfo_id = 'b1000000-0000-0000-0000-000000000001'$q$, '23514', 'new row for relation "nfo" violates check constraint');
  UPDATE product.nfo SET state = 'OPEN', approval_request_id = 'f0000000-0000-0000-0000-0000000000f6' WHERE nfo_id = 'b1000000-0000-0000-0000-000000000001';
  UPDATE product.nfo SET state = 'CLOSED' WHERE nfo_id = 'b1000000-0000-0000-0000-000000000001';
  PERFORM pg_temp.expect_fail('T10i ALLOTTED needs the allotment date',
    $q$UPDATE product.nfo SET state = 'ALLOTTED' WHERE nfo_id = 'b1000000-0000-0000-0000-000000000001'$q$, '23514', 'new row for relation "nfo" violates check constraint');
  UPDATE product.nfo SET state = 'ALLOTTED', allotment_date = '2026-12-28' WHERE nfo_id = 'b1000000-0000-0000-0000-000000000001';
  PERFORM pg_temp.ok('T10j an NFO goes PLANNED -> OPEN -> CLOSED -> ALLOTTED');
END $$;

-- Rebalance proposal lines (PRD-004 §10).
BEGIN;
SELECT pg_temp.as_a();
INSERT INTO portfolio.model_portfolio (tenant_id, model_id, version_no, name, valid_period)
VALUES ('00000000-0000-0000-0000-00000000000a','b2000000-0000-0000-0000-000000000001',1,'Large cap model','[2026-01-01,)');
INSERT INTO portfolio.model_portfolio_line (tenant_id, model_id, version_no, security_id, target_weight_pct)
VALUES ('00000000-0000-0000-0000-00000000000a','b2000000-0000-0000-0000-000000000001',1,'40000000-0000-0000-0000-000000000001',5);
UPDATE portfolio.model_portfolio SET status = 'PENDING_APPROVAL' WHERE model_id = 'b2000000-0000-0000-0000-000000000001';
UPDATE portfolio.model_portfolio SET status = 'APPROVED', approval_request_id = 'f0000000-0000-0000-0000-0000000000f7' WHERE model_id = 'b2000000-0000-0000-0000-000000000001';
INSERT INTO portfolio.rebalance_proposal (tenant_id, proposal_id, portfolio_id, model_id, model_version_no)
VALUES ('00000000-0000-0000-0000-00000000000a','b3000000-0000-0000-0000-000000000001','45000000-0000-0000-0000-000000000001',
        'b2000000-0000-0000-0000-000000000001',1);
INSERT INTO portfolio.rebalance_proposal_line (tenant_id, proposal_id, line_no, security_id, side, quantity)
VALUES ('00000000-0000-0000-0000-00000000000a','b3000000-0000-0000-0000-000000000001',1,'40000000-0000-0000-0000-000000000001','BUY',100);
UPDATE portfolio.rebalance_proposal SET state = 'SUBMITTED' WHERE proposal_id = 'b3000000-0000-0000-0000-000000000001';
COMMIT;
DO $$
BEGIN
  PERFORM pg_temp.as_a();
  PERFORM pg_temp.expect_fail('T10k lines of a submitted proposal cannot be added',
    $q$INSERT INTO portfolio.rebalance_proposal_line (tenant_id, proposal_id, line_no, security_id, side, quantity)
       VALUES ('00000000-0000-0000-0000-00000000000a','b3000000-0000-0000-0000-000000000001',2,'40000000-0000-0000-0000-000000000001','SELL',10)$q$,
    '23514', 'PARENT_FROZEN');
  UPDATE portfolio.rebalance_proposal SET state = 'ACCEPTED', approval_request_id = 'f0000000-0000-0000-0000-0000000000f8'
   WHERE proposal_id = 'b3000000-0000-0000-0000-000000000001';
  PERFORM pg_temp.expect_fail('T10l an accepted proposal''s line quantity cannot change',
    $q$UPDATE portfolio.rebalance_proposal_line SET quantity = 200 WHERE proposal_id = 'b3000000-0000-0000-0000-000000000001'$q$, '23514', 'PARENT_FROZEN');
  UPDATE portfolio.rebalance_proposal_line SET order_id = '70000000-0000-0000-0000-000000000010' WHERE proposal_id = 'b3000000-0000-0000-0000-000000000001';
  PERFORM pg_temp.expect_fail('T10m the raised order is linked once',
    $q$UPDATE portfolio.rebalance_proposal_line SET order_id = '70000000-0000-0000-0000-000000000011' WHERE proposal_id = 'b3000000-0000-0000-0000-000000000001'$q$,
    '23514', 'PARENT_FROZEN');
END $$;

-- =====================================================================
-- T11  Cross-tenant isolation on the new tables (M2)
-- =====================================================================
DO $$
DECLARE n int;
BEGIN
  PERFORM set_config('app.tenant_id', '00000000-0000-0000-0000-00000000000b', true);
  SELECT (SELECT count(*) FROM compliance.rule_version) + (SELECT count(*) FROM compliance.pretrade_override)
       + (SELECT count(*) FROM risk.risk_run) + (SELECT count(*) FROM accounting.account_version)
       + (SELECT count(*) FROM valuation.price_set) + (SELECT count(*) FROM nav.nav_publication)
       + (SELECT count(*) FROM trading.override_ref) + (SELECT count(*) FROM compliance.check_result) INTO n;
  IF n <> 0 THEN RAISE EXCEPTION 'T11a FAIL: tenant B sees % rows of tenant A', n; END IF;
  PERFORM pg_temp.ok('T11a tenant B sees none of tenant A''s rows in the new tables');
  PERFORM pg_temp.expect_fail('T11b tenant B cannot write a row for tenant A',
    $q$INSERT INTO risk.risk_model (tenant_id, model_code, metric_family, name, owner_user_id)
       VALUES ('00000000-0000-0000-0000-00000000000a','X_MODEL','VAR','x','10000000-0000-0000-0000-000000000001')$q$, '42501');
END $$;

RESET ROLE;
\echo 'All tests passed.'
-- End of DBT-003.
