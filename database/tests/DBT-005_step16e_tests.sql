-- =====================================================================
-- DBT-005  AMC OS - Step 16e database tests (status: Draft, WP4 / GOV-006 Step 16, part e)
-- Run after every file in database/ddl and after DBT-000 ... DBT-004 (it reuses their tenants,
-- users, scheme, plan and currency):
--   psql -v ON_ERROR_STOP=1 -f DBT-005_step16e_tests.sql
-- Every test prints PASS or raises an exception (which stops the run).
-- Rule numbers (M5, M7, M12, M14 ...) are DA-001 §1 modelling rules; BT-n are DDL-001 §00.
-- Users (DBT-000 ... DBT-004): ...0001 fund accountant, ...0002 head of fund accounting,
-- ...0004 compliance officer, ...0005 operations manager (all people), ...0009 service identity
-- (AI agent / worker); added here: ...0006 head of sales, ...0007 CFO (people).  ...0003 is
-- DISABLED by DBT-001.  IDs of this file start with d5.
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
  -- M7 / BT: every version table of part e has the three bi-temporal triggers and an insert-only
  -- closure table the application cannot update.
  SELECT count(*), string_agg(s.nspname || '.' || k.relname, ', ') INTO n, v
    FROM pg_class k JOIN pg_namespace s ON s.oid = k.relnamespace
   WHERE k.relkind = 'r' AND s.nspname IN ('distribution','finance','analytics','ai')
     AND EXISTS (SELECT 1 FROM pg_attribute a WHERE a.attrelid = k.oid AND a.attname = 'superseded_at' AND NOT a.attisdropped)
     AND ((SELECT count(*) FROM pg_trigger t WHERE t.tgrelid = k.oid AND t.tgname IN ('bt_stamp','bt_supersede','bt_guard')) <> 3
          OR to_regclass(format('%I.%I', s.nspname, k.relname || '_closure')) IS NULL
          OR has_table_privilege('amc_app', format('%I.%I', s.nspname, k.relname || '_closure'), 'UPDATE'));
  IF n <> 0 THEN RAISE EXCEPTION 'C1 FAIL: version tables without the BT triggers or a closed closure table: %', v; END IF;
  SELECT count(*), string_agg(k.relname, ', ' ORDER BY 1) INTO n, v
    FROM pg_class k JOIN pg_namespace s ON s.oid = k.relnamespace
   WHERE k.relkind = 'r' AND s.nspname IN ('distribution','finance','analytics','ai')
     AND EXISTS (SELECT 1 FROM pg_attribute a WHERE a.attrelid = k.oid AND a.attname = 'superseded_at' AND NOT a.attisdropped);
  IF n <> 9 THEN RAISE EXCEPTION 'C1 FAIL: expected 9 version tables in part e, found % (%)', n, v; END IF;
  PERFORM pg_temp.ok('C1 all 9 version tables of part e have the BT triggers and an insert-only closure table');
END $$;

DO $$
DECLARE n int; v text;
BEGIN
  -- M14: every transition table has exactly one (NEW) row and is read-only for the application.
  SELECT count(*), string_agg(s.nspname || '.' || k.relname, ', ') INTO n, v
    FROM pg_class k JOIN pg_namespace s ON s.oid = k.relnamespace
   WHERE k.relkind = 'r' AND s.nspname IN ('distribution','finance','analytics','ai') AND k.relname LIKE '%\_transition'
     AND (has_table_privilege('amc_app', k.oid, 'INSERT') OR has_table_privilege('amc_app', k.oid, 'UPDATE'));
  IF n <> 0 THEN RAISE EXCEPTION 'C2 FAIL: transition tables writable by amc_app: %', v; END IF;
  FOR v IN SELECT format('%I.%I', s.nspname, k.relname) FROM pg_class k JOIN pg_namespace s ON s.oid = k.relnamespace
            WHERE k.relkind = 'r' AND s.nspname IN ('distribution','finance','analytics','ai') AND k.relname LIKE '%\_transition'
  LOOP
    EXECUTE format('SELECT count(*) FROM %s WHERE from_state = ''(NEW)'' AND cause = ''CREATE''', v) INTO n;
    IF n <> 1 THEN RAISE EXCEPTION 'C2 FAIL: % has % initial-state rows, expected 1', v, n; END IF;
  END LOOP;
  SELECT count(*) INTO n FROM pg_class k JOIN pg_namespace s ON s.oid = k.relnamespace
   WHERE k.relkind = 'r' AND s.nspname IN ('distribution','finance','analytics','ai') AND k.relname LIKE '%\_transition';
  IF n <> 36 THEN RAISE EXCEPTION 'C2 FAIL: expected 36 transition tables in part e, found %', n; END IF;
  PERFORM pg_temp.ok('C2 all 36 transition tables of part e: one initial state each, read-only for the application');
END $$;

DO $$
DECLARE n int; v text;
BEGIN
  -- M6: no "effective" column; M5: amounts at least numeric(24,4); no float or money.
  SELECT count(*), string_agg(table_schema || '.' || table_name, ', ') INTO n, v
    FROM information_schema.columns
   WHERE table_schema IN ('distribution','finance','analytics','ai') AND column_name = 'effective';
  IF n <> 0 THEN RAISE EXCEPTION 'C3 FAIL: effective columns left: %', v; END IF;
  SELECT count(*), string_agg(table_schema || '.' || table_name || '.' || column_name || '=' || numeric_precision || ',' || numeric_scale, ', ')
    INTO n, v
    FROM information_schema.columns
   WHERE table_schema IN ('distribution','finance','analytics','ai') AND data_type = 'numeric'
     AND column_name ~ '(amount|commission|^gst$|^tds$|clawback|net_payable|_aum$|^net_flows$|_movements?$|_total$|^difference$)'
     AND (numeric_scale <> 4 OR numeric_precision < 24);
  IF n <> 0 THEN RAISE EXCEPTION 'C3 FAIL: amount columns below the M5 minimum: %', v; END IF;
  SELECT count(*) INTO n FROM information_schema.columns
   WHERE table_schema IN ('distribution','finance','analytics','ai') AND data_type IN ('real','double precision','money');
  IF n <> 0 THEN RAISE EXCEPTION 'C3 FAIL: % float or money columns', n; END IF;
  PERFORM pg_temp.ok('C3 no "effective" columns (M6); amounts meet the M5 minimum numeric(24,4); no float or money');
END $$;

DO $$
DECLARE n int; v text;
BEGIN
  -- M2: every tenant table of part e (partitions included) has forced row-level security; the two
  -- new views run with the reader's rights.
  SELECT count(*), string_agg(s.nspname || '.' || k.relname, ', ') INTO n, v
    FROM pg_class k JOIN pg_namespace s ON s.oid = k.relnamespace
   WHERE k.relkind IN ('r','p') AND s.nspname IN ('distribution','finance','analytics','ai')
     AND EXISTS (SELECT 1 FROM pg_attribute a WHERE a.attrelid = k.oid AND a.attname = 'tenant_id' AND NOT a.attisdropped)
     AND NOT (k.relrowsecurity AND k.relforcerowsecurity);
  IF n <> 0 THEN RAISE EXCEPTION 'C4 FAIL: tenant tables without forced RLS: %', v; END IF;
  SELECT count(*) INTO n FROM pg_class
   WHERE oid IN ('finance.erp_export_check'::regclass, 'analytics.commission_break_open'::regclass)
     AND reloptions @> ARRAY['security_invoker=true'];
  IF n <> 2 THEN RAISE EXCEPTION 'C4 FAIL: the new views are not security_invoker'; END IF;
  PERFORM pg_temp.ok('C4 every tenant table of part e has forced RLS; the new views are security_invoker');
END $$;

DO $$
DECLARE n int; v text;
BEGIN
  -- M12: insert-only facts, logs and their partitions are not updatable by the application.
  SELECT count(*), string_agg(t, ', ') INTO n, v
    FROM unnest(ARRAY['distribution.commission_line','distribution.statement','distribution.carry_forward_balance',
                      'distribution.rta_brokerage_line','distribution.brokerage_comparison','distribution.distributor_flow',
                      'distribution.segment_member','distribution.due_diligence_review','distribution.payment_file_attempt',
                      'finance.erp_export','finance.expense_actual','finance.scheme_expense_borne','finance.allocation_result',
                      'finance.revenue_result','finance.aum_bridge_result','finance.period_check','finance.forecast_accuracy',
                      'analytics.dq_result','analytics.dq_result_2026','analytics.pipeline_run','analytics.lineage_pointer',
                      'ai.tool_call_log','ai.tool_call_log_2026_12','ai.retrieval_log','ai.retrieval_log_2027_01','ai.session',
                      'ai.message','ai.feedback','ai.evaluation_result','ai.usage_counter','ai.inventory_snapshot']) AS t
   WHERE has_table_privilege('amc_app', t, 'UPDATE');
  IF n <> 0 THEN RAISE EXCEPTION 'C5 FAIL: insert-only tables updatable by amc_app: %', v; END IF;
  -- The AI role reads only the gate tables of its own schema and writes only its logs and proposals.
  IF has_table_privilege('amc_ai_agent', 'ai.agent', 'UPDATE') OR has_table_privilege('amc_ai_agent', 'ai.kill_switch', 'INSERT')
     OR has_table_privilege('amc_ai_agent', 'identity.app_user', 'SELECT')
     OR has_table_privilege('amc_ai_agent', 'distribution.commission_run', 'SELECT') THEN
    RAISE EXCEPTION 'C5 FAIL: amc_ai_agent has more rights than its gate tables and logs';
  END IF;
  PERFORM pg_temp.ok('C5 insert-only facts and logs (and partitions) are not updatable; the AI role has no write on agents or kill switches');
END $$;

-- =====================================================================
-- Fixtures for tenant A (as the application role)
-- =====================================================================
SET ROLE amc_app;
BEGIN;
SELECT pg_temp.as_a('10000000-0000-0000-0000-000000000002');
INSERT INTO identity.app_user (user_id, tenant_id, external_subject, email, display_name) VALUES
 ('10000000-0000-0000-0000-000000000006','00000000-0000-0000-0000-00000000000a','sub-hos','hos@alpha.in','Head of Sales A'),
 ('10000000-0000-0000-0000-000000000007','00000000-0000-0000-0000-00000000000a','sub-cfo','cfo@alpha.in','CFO A');
INSERT INTO master.identifier_scheme (tenant_id, scheme_code, description, issuing_body, format_regex, entity_types) VALUES
 ('00000000-0000-0000-0000-00000000000a','RTA_BROKER_CODE','RTA broker code','RTA','^[A-Z0-9]+$',ARRAY['DISTRIBUTOR']),
 ('00000000-0000-0000-0000-00000000000a','LEI_TEST5','LEI (test)','GLEIF',NULL,ARRAY['ISSUER']);
-- A distributor load run by the AMFI adapter worker (service identity 0009).
SELECT pg_temp.as_a('10000000-0000-0000-0000-000000000009');
INSERT INTO distribution.load_run (tenant_id, load_run_id, inbound_file_id, adapter_name, adapter_version, canonical_family, business_date)
VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000000101','d5000000-0000-0000-0000-000000000f01',
        'rta_brokerage','1.0.0','DISTRIBUTION','2026-12-01');
-- Distributor D1 (to be activated) and D2, D3 (for hierarchy).
SELECT pg_temp.as_a('10000000-0000-0000-0000-000000000005');
INSERT INTO distribution.distributor (tenant_id, distributor_id, arn, name, entity_type) VALUES
 ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000000d01','ARN-50001','Alpha Distributors','CORPORATE'),
 ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000000d02','ARN-50002','Beta Advisors','INDIVIDUAL'),
 ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000000d03','ARN-50003','Gamma Wealth','INDIVIDUAL');
-- Channel and rate (future-dated: needs no reason), an approved incentive rule.
INSERT INTO distribution.channel (tenant_id, channel_code) VALUES ('00000000-0000-0000-0000-00000000000a','IFA');
INSERT INTO distribution.channel_version (tenant_id, channel_code, valid_period, name, owner_user_id, approval_request_id)
VALUES ('00000000-0000-0000-0000-00000000000a','IFA','[2026-01-01,)','Independent advisers','10000000-0000-0000-0000-000000000006',
        'd5000000-0000-0000-0000-0000000000a1');
INSERT INTO distribution.commission_rate (tenant_id, structure_code, plan_id, distributor_category, trail_pct_pa, valid_period,
                                          approval_request_id, backdate_reason)
VALUES ('00000000-0000-0000-0000-00000000000a','TRAIL5','31000000-0000-0000-0000-000000000001','*',0.50,'[2026-01-01,)',
        'd5000000-0000-0000-0000-0000000000a2','rates for 2026 loaded at go-live');
INSERT INTO distribution.commission_rate (tenant_id, structure_code, plan_id, distributor_category, trail_pct_pa, valid_period,
                                          approval_request_id, backdate_reason)
VALUES ('00000000-0000-0000-0000-00000000000a','PB','31000000-0000-0000-0000-000000000001','*',0.90,'[2026-01-01,)',
        'd5000000-0000-0000-0000-0000000000a5','go-live rate');
INSERT INTO distribution.commission_rate (tenant_id, structure_code, plan_id, distributor_category, trail_pct_pa, valid_period,
                                          approval_request_id, backdate_reason)
VALUES ('00000000-0000-0000-0000-00000000000a','PB','31000000-0000-0000-0000-000000000001','*',0.30,'[2026-01-01,)',
        'd5000000-0000-0000-0000-0000000000a6','correction: 0.90 was a typing error');
INSERT INTO distribution.incentive_rule (tenant_id, rule_id, version_no, rule_code, definition, funding_source, is_regulatory, valid_period, maker_user_id)
VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000000e01',1,'B30_NEW_INVESTOR','{"rate_pct":1}','INVESTOR_EDUCATION_2BP',true,
        '[2026-03-01,)','10000000-0000-0000-0000-000000000005'),
       ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000000e02',1,'DRAFT_RULE','{}','AMC',false,'[2026-03-01,)',
        '10000000-0000-0000-0000-000000000005');
UPDATE distribution.incentive_rule SET status = 'PENDING_APPROVAL' WHERE rule_code = 'B30_NEW_INVESTOR';
SELECT pg_temp.as_a('10000000-0000-0000-0000-000000000004');
UPDATE distribution.incentive_rule SET status = 'APPROVED', approval_request_id = 'd5000000-0000-0000-0000-0000000000a3'
 WHERE rule_code = 'B30_NEW_INVESTOR';
COMMIT;

-- =====================================================================
-- T1  Distributors: empanelment, registrations, hierarchy, mappings, rates (DA-001 §4.20, DM-14)
-- =====================================================================
DO $$
DECLARE v uuid; v_state text;
BEGIN
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000005');
  SELECT created_by, empanelment_state INTO v, v_state FROM distribution.distributor WHERE distributor_id = 'd5000000-0000-0000-0000-000000000d01';
  IF v <> '10000000-0000-0000-0000-000000000005' OR v_state <> 'APPLIED' THEN RAISE EXCEPTION 'T1a FAIL: % %', v, v_state; END IF;
  PERFORM pg_temp.ok('T1a a distributor is born APPLIED (FR-D14-017) and its author is the acting user');
  PERFORM pg_temp.expect_fail('T1b a distributor cannot be created already ACTIVE (M14)',
    $q$INSERT INTO distribution.distributor (tenant_id, arn, name, entity_type, empanelment_state)
       VALUES ('00000000-0000-0000-0000-00000000000a','ARN-59999','X','CORPORATE','ACTIVE')$q$, '23514', 'ILLEGAL_TRANSITION');
  PERFORM pg_temp.expect_fail('T1c a state change needs an effective date',
    $q$UPDATE distribution.distributor SET empanelment_state = 'UNDER_REVIEW' WHERE distributor_id = 'd5000000-0000-0000-0000-000000000d01'$q$,
    '23514');
  UPDATE distribution.distributor SET empanelment_state = 'UNDER_REVIEW', state_effective_date = '2026-12-01'
   WHERE distributor_id IN ('d5000000-0000-0000-0000-000000000d01','d5000000-0000-0000-0000-000000000d02');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000009');
  PERFORM pg_temp.expect_fail('T1d empanelment is a person''s act, never a service identity''s (WF-039)',
    $q$UPDATE distribution.distributor SET empanelment_state = 'ACTIVE', state_effective_date = '2026-12-02', state_request_id = 'd5000000-0000-0000-0000-0000000000b1'
       WHERE distributor_id = 'd5000000-0000-0000-0000-000000000d01'$q$, '42501', 'NOT_A_PERSON');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000006');
  PERFORM pg_temp.expect_fail('T1e empanelment needs an approval request',
    $q$UPDATE distribution.distributor SET empanelment_state = 'ACTIVE', state_effective_date = '2026-12-02'
       WHERE distributor_id = 'd5000000-0000-0000-0000-000000000d01'$q$, '23514', 'NO_APPROVAL');
  PERFORM pg_temp.expect_fail('T1f empanelment needs a current ARN registration on the effective date',
    $q$UPDATE distribution.distributor SET empanelment_state = 'ACTIVE', state_effective_date = '2026-12-02', state_request_id = 'd5000000-0000-0000-0000-0000000000b1'
       WHERE distributor_id = 'd5000000-0000-0000-0000-000000000d01'$q$, '23514', 'NO_VALID_ARN');
  PERFORM pg_temp.expect_fail('T1g an ARN registration carries the distributor''s own ARN',
    $q$INSERT INTO distribution.certification (tenant_id, distributor_id, cert_kind, valid_period, cert_number, approval_request_id)
       VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000000d01','ARN','[2026-01-01,2027-12-31)','ARN-50002',
               'd5000000-0000-0000-0000-0000000000b2')$q$, '23514', 'ARN_MISMATCH');
  INSERT INTO distribution.certification (tenant_id, distributor_id, cert_kind, valid_period, cert_number, approval_request_id)
  VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000000d01','ARN','[2026-01-01,2027-12-31)','ARN-50001',
          'd5000000-0000-0000-0000-0000000000b2');
  PERFORM pg_temp.expect_fail('T1h empanelment needs a satisfactory due-diligence review in force',
    $q$UPDATE distribution.distributor SET empanelment_state = 'ACTIVE', state_effective_date = '2026-12-02', state_request_id = 'd5000000-0000-0000-0000-0000000000b1'
       WHERE distributor_id = 'd5000000-0000-0000-0000-000000000d01'$q$, '23514', 'NO_DUE_DILIGENCE');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000009');
  PERFORM pg_temp.expect_fail('T1i a due-diligence review is recorded by a person',
    $q$INSERT INTO distribution.due_diligence_review (tenant_id, distributor_id, category, outcome, reviewed_on, next_review_date)
       VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000000d01','STANDARD','SATISFACTORY','2026-12-01','2027-12-01')$q$,
    '42501', 'NOT_A_PERSON');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000004');
  INSERT INTO distribution.due_diligence_review (tenant_id, distributor_id, category, outcome, reviewed_on, next_review_date)
  VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000000d01','STANDARD','SATISFACTORY','2026-12-01','2027-12-01');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000006');
  PERFORM pg_temp.expect_fail('T1j empanelment needs an approved agreement in force',
    $q$UPDATE distribution.distributor SET empanelment_state = 'ACTIVE', state_effective_date = '2026-12-02', state_request_id = 'd5000000-0000-0000-0000-0000000000b1'
       WHERE distributor_id = 'd5000000-0000-0000-0000-000000000d01'$q$, '23514', 'NO_AGREEMENT');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000005');
  INSERT INTO distribution.agreement (tenant_id, distributor_id, version_no, document_id, valid_period, terms_summary, maker_user_id)
  VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000000d01',1,'d5000000-0000-0000-0000-0000000000c1',
          '[2026-12-01,2029-12-01)','Standard empanelment terms','10000000-0000-0000-0000-000000000005');
  UPDATE distribution.agreement SET status = 'PENDING_APPROVAL' WHERE distributor_id = 'd5000000-0000-0000-0000-000000000d01';
  PERFORM pg_temp.expect_fail('T1k the maker of an agreement cannot approve it (SOD-01)',
    $q$UPDATE distribution.agreement SET status = 'APPROVED', approval_request_id = 'd5000000-0000-0000-0000-0000000000b3'
       WHERE distributor_id = 'd5000000-0000-0000-0000-000000000d01'$q$, '42501', 'MAKER_CHECKER');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000006');
  UPDATE distribution.agreement SET status = 'APPROVED', approval_request_id = 'd5000000-0000-0000-0000-0000000000b3'
   WHERE distributor_id = 'd5000000-0000-0000-0000-000000000d01';
  UPDATE distribution.distributor SET empanelment_state = 'ACTIVE', state_effective_date = '2026-12-02',
         state_request_id = 'd5000000-0000-0000-0000-0000000000b1'
   WHERE distributor_id = 'd5000000-0000-0000-0000-000000000d01';
  SELECT empanelment_state INTO v_state FROM distribution.distributor WHERE distributor_id = 'd5000000-0000-0000-0000-000000000d01';
  IF v_state <> 'ACTIVE' THEN RAISE EXCEPTION 'T1l FAIL: %', v_state; END IF;
  PERFORM pg_temp.ok('T1l with ARN, due diligence and an approved agreement a person activates the distributor under a request');
END $$;

DO $$
DECLARE v_state text; n int;
BEGIN
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000009');
  PERFORM set_config('app.transition_cause', 'REGISTRATION_LAPSED', true);
  PERFORM pg_temp.expect_fail('T1m the automatic suspension is refused while the ARN is valid',
    $q$UPDATE distribution.distributor SET empanelment_state = 'SUSPENDED', state_effective_date = '2026-12-10', state_reason = 'ARN lapsed'
       WHERE distributor_id = 'd5000000-0000-0000-0000-000000000d01'$q$, '23514', 'REGISTRATION_VALID');
  -- The ARN is cancelled from 10 Dec 2026 (END row, BT-3), then the worker suspends the distributor.
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000006');
  INSERT INTO distribution.certification_closure (tenant_id, distributor_id, cert_kind, closure_kind, end_date, request_id, reason)
  VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000000d01','ARN','END','2026-12-10',
          'd5000000-0000-0000-0000-0000000000b4','ARN cancelled by AMFI');
  SELECT count(*) INTO n FROM distribution.certification
   WHERE distributor_id = 'd5000000-0000-0000-0000-000000000d01' AND superseded_at IS NULL AND valid_period = '[2026-01-01,2026-12-10)';
  IF n <> 1 THEN RAISE EXCEPTION 'T1n FAIL: % current ARN rows ending on 10 Dec', n; END IF;
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000009');
  PERFORM set_config('app.transition_cause', 'REGISTRATION_LAPSED', true);
  UPDATE distribution.distributor SET empanelment_state = 'SUSPENDED', state_effective_date = '2026-12-10', state_reason = 'ARN lapsed'
   WHERE distributor_id = 'd5000000-0000-0000-0000-000000000d01';
  SELECT empanelment_state INTO v_state FROM distribution.distributor WHERE distributor_id = 'd5000000-0000-0000-0000-000000000d01';
  IF v_state <> 'SUSPENDED' THEN RAISE EXCEPTION 'T1n FAIL: %', v_state; END IF;
  PERFORM pg_temp.ok('T1n an END row cancels the ARN from a date; then the worker suspends the distributor (cause REGISTRATION_LAPSED)');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000006');
  PERFORM pg_temp.expect_fail('T1o a state change is never dated before the previous one',
    $q$UPDATE distribution.distributor SET empanelment_state = 'TERMINATED', state_effective_date = '2026-12-05', state_reason = 'x',
              state_request_id = 'd5000000-0000-0000-0000-0000000000b5' WHERE distributor_id = 'd5000000-0000-0000-0000-000000000d01'$q$,
    '23514', 'BAD_EFFECTIVE_DATE');
  PERFORM pg_temp.expect_fail('T1p the reason and date of a state change never change on their own',
    $q$UPDATE distribution.distributor SET state_reason = 'other' WHERE distributor_id = 'd5000000-0000-0000-0000-000000000d01'$q$,
    '42501', 'IMMUTABLE_RECORD');
  UPDATE distribution.distributor SET pan_ciphertext = '\x01', pan_hmac = decode(repeat('ab', 32), 'hex'), pan_last4 = '123F'
   WHERE distributor_id = 'd5000000-0000-0000-0000-000000000d02';
  PERFORM pg_temp.expect_fail('T1q a distributor''s PAN (keyed hash) is set once (M22)',
    $q$UPDATE distribution.distributor SET pan_hmac = decode(repeat('cd', 32), 'hex') WHERE distributor_id = 'd5000000-0000-0000-0000-000000000d02'$q$,
    '42501', 'IMMUTABLE_RECORD');
  PERFORM pg_temp.expect_fail('T1r a distributor''s ARN never changes',
    $q$UPDATE distribution.distributor SET arn = 'ARN-50009' WHERE distributor_id = 'd5000000-0000-0000-0000-000000000d02'$q$,
    '42501', 'IMMUTABLE_RECORD');
END $$;

DO $$
DECLARE n int; m int;
BEGIN
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000005');
  INSERT INTO distribution.euin (tenant_id, distributor_id, euin, valid_period, approval_request_id)
  VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000000d01','E123456','[2026-01-01,)','d5000000-0000-0000-0000-0000000000b6');
  PERFORM pg_temp.expect_fail('T1s one EUIN belongs to one distributor at a time',
    $q$INSERT INTO distribution.euin (tenant_id, distributor_id, euin, valid_period, approval_request_id)
       VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000000d02','E123456','[2026-06-01,)','d5000000-0000-0000-0000-0000000000b6')$q$,
    '23P01', 'conflicting key value violates exclusion constraint "euin_one_distributor_excl"');
  PERFORM pg_temp.expect_fail('T1t a distributor is never its own parent',
    $q$INSERT INTO distribution.hierarchy_link (tenant_id, parent_id, child_id, valid_period, approval_request_id)
       VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000000d02','d5000000-0000-0000-0000-000000000d02','[2026-01-01,)',
               'd5000000-0000-0000-0000-0000000000b7')$q$, '23514');
  INSERT INTO distribution.hierarchy_link (tenant_id, parent_id, child_id, valid_period, approval_request_id) VALUES
   ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000000d01','d5000000-0000-0000-0000-000000000d02','[2026-01-01,)','d5000000-0000-0000-0000-0000000000b7'),
   ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000000d02','d5000000-0000-0000-0000-000000000d03','[2026-01-01,)','d5000000-0000-0000-0000-0000000000b7');
  PERFORM pg_temp.expect_fail('T1u the hierarchy never has a cycle',
    $q$INSERT INTO distribution.hierarchy_link (tenant_id, parent_id, child_id, valid_period, approval_request_id)
       VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000000d03','d5000000-0000-0000-0000-000000000d01','[2026-06-01,)',
               'd5000000-0000-0000-0000-0000000000b7')$q$, '23514', 'HIERARCHY_CYCLE');
  PERFORM pg_temp.expect_fail('T1v a sub-distributor has one parent at a time',
    $q$INSERT INTO distribution.hierarchy_link (tenant_id, parent_id, child_id, valid_period, approval_request_id)
       VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000000d01','d5000000-0000-0000-0000-000000000d03','[2026-06-01,)',
               'd5000000-0000-0000-0000-0000000000b7')$q$, '23P01', 'conflicting key value violates exclusion constraint "hierarchy_link_one_parent_excl"');
  -- RM mapping is bi-temporal: a new version from 1 Jun closes the old one and keeps its earlier part.
  INSERT INTO distribution.rm_mapping (tenant_id, distributor_id, rm_user_id, branch_code, region_code, zone_code, valid_period, approval_request_id)
  VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000000d01','10000000-0000-0000-0000-000000000006','MUM1','WEST','W',
          '[2026-01-01,)','d5000000-0000-0000-0000-0000000000b8');
  INSERT INTO distribution.rm_mapping (tenant_id, distributor_id, rm_user_id, branch_code, region_code, zone_code, valid_period, approval_request_id)
  VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000000d01','10000000-0000-0000-0000-000000000005','PUN1','WEST','W',
          '[2026-06-01,)','d5000000-0000-0000-0000-0000000000b9');
  SELECT count(*) FILTER (WHERE superseded_at IS NULL), count(*) FILTER (WHERE superseded_at IS NOT NULL) INTO n, m
    FROM distribution.rm_mapping WHERE distributor_id = 'd5000000-0000-0000-0000-000000000d01';
  IF (n, m) <> (2, 1) THEN RAISE EXCEPTION 'T1w FAIL: % current, % superseded', n, m; END IF;
  SELECT count(*) INTO n FROM distribution.rm_mapping WHERE distributor_id = 'd5000000-0000-0000-0000-000000000d01'
     AND superseded_at IS NULL AND branch_code = 'MUM1' AND valid_period = '[2026-01-01,2026-06-01)';
  IF n <> 1 THEN RAISE EXCEPTION 'T1w FAIL: the earlier part of the old mapping is not kept'; END IF;
  PERFORM pg_temp.ok('T1w an RM mapping change keeps the old mapping for past dates (BRL-D14-003, BT-1/BT-2)');
  PERFORM pg_temp.expect_fail('T1x a rate starting today or earlier needs a reason (BRL-D14-005)',
    $q$INSERT INTO distribution.commission_rate (tenant_id, structure_code, plan_id, distributor_category, trail_pct_pa, valid_period, approval_request_id)
       VALUES ('00000000-0000-0000-0000-00000000000a','TRAIL6','31000000-0000-0000-0000-000000000001','*',0.40,'[2026-11-01,)',
               'd5000000-0000-0000-0000-0000000000ba')$q$, '23514', 'BACKDATED_RATE');
  INSERT INTO distribution.commission_rate (tenant_id, structure_code, plan_id, distributor_category, trail_pct_pa, valid_period, approval_request_id)
  VALUES ('00000000-0000-0000-0000-00000000000a','TRAIL6','31000000-0000-0000-0000-000000000001','*',0.40,'[2030-01-01,)',
          'd5000000-0000-0000-0000-0000000000ba');
  PERFORM pg_temp.ok('T1y a rate approved before its effective date needs no reason');
  PERFORM pg_temp.expect_fail('T1z a channel assignment names a known channel',
    $q$INSERT INTO distribution.channel_assignment (tenant_id, distributor_id, valid_period, channel_code, approval_request_id)
       VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000000d01','[2026-01-01,)','NO_SUCH','d5000000-0000-0000-0000-0000000000bb')$q$,
    '23503', 'insert or update on table "channel_assignment" violates foreign key constraint "channel_assignment_tenant_id_channel_code_fkey"');
  PERFORM pg_temp.expect_fail('T1aa an RTA broker code has the scheme''s format',
    $q$INSERT INTO distribution.external_identifier (tenant_id, valid_period, entity_type, entity_id, scheme_code, value, approval_request_id)
       VALUES ('00000000-0000-0000-0000-00000000000a','[2026-01-01,)','DISTRIBUTOR','d5000000-0000-0000-0000-000000000d01','RTA_BROKER_CODE','bad-code',
               'd5000000-0000-0000-0000-0000000000bc')$q$, '23514', 'BAD_IDENTIFIER_FORMAT');
  PERFORM pg_temp.expect_fail('T1ab a code type that does not identify distributors is refused',
    $q$INSERT INTO distribution.external_identifier (tenant_id, valid_period, entity_type, entity_id, scheme_code, value, approval_request_id)
       VALUES ('00000000-0000-0000-0000-00000000000a','[2026-01-01,)','DISTRIBUTOR','d5000000-0000-0000-0000-000000000d01','LEI_TEST5','X1',
               'd5000000-0000-0000-0000-0000000000bc')$q$, '23514', 'SCHEME_NOT_ALLOWED');
  INSERT INTO distribution.external_identifier (tenant_id, valid_period, entity_type, entity_id, scheme_code, value, approval_request_id)
  VALUES ('00000000-0000-0000-0000-00000000000a','[2026-01-01,)','DISTRIBUTOR','d5000000-0000-0000-0000-000000000d01','RTA_BROKER_CODE','B1001',
          'd5000000-0000-0000-0000-0000000000bc');
  PERFORM pg_temp.ok('T1ac a well-formed RTA broker code is stored in the distributor crosswalk (§3.4)');
END $$;

-- =====================================================================
-- T2  Commission runs, lines, statements, payment files, comparisons, disputes (FR-D14-021 ...)
-- =====================================================================
DO $$
DECLARE v uuid; v_vp daterange; v_ra timestamptz; v_status text;
BEGIN
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000005');
  SELECT valid_period, recorded_at INTO v_vp, v_ra FROM distribution.commission_rate WHERE structure_code = 'TRAIL5';
  INSERT INTO distribution.commission_run (tenant_id, run_id, period_month, prepared_by)
  VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000002001','2026-10-01','10000000-0000-0000-0000-000000000007');
  SELECT prepared_by INTO v FROM distribution.commission_run WHERE run_id = 'd5000000-0000-0000-0000-000000002001';
  IF v <> '10000000-0000-0000-0000-000000000005' THEN RAISE EXCEPTION 'T2a FAIL: preparer %', v; END IF;
  PERFORM pg_temp.ok('T2a the preparer of a commission run is the acting user, not a typed-in value');
  -- 20,00,000 AUM for 31 days at 0.50% p.a. on 365 days = 6,20,00,000 x 0.50 / 100 / 365 = 849.3151
  EXECUTE format($q$INSERT INTO distribution.commission_line (tenant_id, line_id, run_id, distributor_id, plan_id, line_type, aum_days, trail_pct_pa,
                     gross_commission, net_payable, structure_code, distributor_category, rate_valid_period, rate_recorded_at)
                  VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000002101','d5000000-0000-0000-0000-000000002001',
                          'd5000000-0000-0000-0000-000000000d01','31000000-0000-0000-0000-000000000001','TRAIL',62000000,0.50,849.3151,849.3151,
                          'TRAIL5','*',%L,%L)$q$, v_vp, v_ra);
  PERFORM pg_temp.ok('T2b a TRAIL line of AUM-days 6,20,00,000 at 0.50% / 365 = 849.3151 citing its rate version is accepted');
  PERFORM pg_temp.expect_fail('T2c a TRAIL line carries the cited rate version''s rate (BRL-D14-004)',
    format($q$INSERT INTO distribution.commission_line (tenant_id, run_id, distributor_id, plan_id, line_type, aum_days, trail_pct_pa,
              gross_commission, net_payable, structure_code, distributor_category, rate_valid_period, rate_recorded_at)
              VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000002001','d5000000-0000-0000-0000-000000000d02',
                      '31000000-0000-0000-0000-000000000001','TRAIL',62000000,0.60,1019.1781,1019.1781,'TRAIL5','*',%L,%L)$q$, v_vp, v_ra),
    '23514', 'RATE_MISMATCH');
  -- 6,20,00,000 x 0.90 / 100 / 365 = 1,528.7671 (arithmetic right, but the version was corrected)
  PERFORM pg_temp.expect_fail('T2c2 a TRAIL line never cites a corrected (superseded) rate version (BRL-D14-005)',
    $q$INSERT INTO distribution.commission_line (tenant_id, run_id, distributor_id, plan_id, line_type, aum_days, trail_pct_pa,
              gross_commission, net_payable, structure_code, distributor_category, rate_valid_period, rate_recorded_at)
       SELECT '00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000002001','d5000000-0000-0000-0000-000000000d02',
              '31000000-0000-0000-0000-000000000001','TRAIL',62000000,0.90,1528.7671,1528.7671,'PB','*',valid_period,recorded_at
         FROM distribution.commission_rate WHERE structure_code = 'PB' AND superseded_at IS NOT NULL$q$, '23514', 'RATE_NOT_IN_FORCE');
  -- 6,20,00,000 x 0.40 / 100 / 365 = 679.4521
  PERFORM pg_temp.expect_fail('T2c3 a TRAIL line cites a rate version in force during the run''s month (FR-D14-021)',
    $q$INSERT INTO distribution.commission_line (tenant_id, run_id, distributor_id, plan_id, line_type, aum_days, trail_pct_pa,
              gross_commission, net_payable, structure_code, distributor_category, rate_valid_period, rate_recorded_at)
       SELECT '00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000002001','d5000000-0000-0000-0000-000000000d02',
              '31000000-0000-0000-0000-000000000001','TRAIL',62000000,0.40,679.4521,679.4521,'TRAIL6','*',valid_period,recorded_at
         FROM distribution.commission_rate WHERE structure_code = 'TRAIL6'$q$, '23514', 'RATE_NOT_IN_FORCE');
  PERFORM pg_temp.expect_fail('T2d the DDL-000 arithmetic CHECK still holds on TRAIL lines',
    format($q$INSERT INTO distribution.commission_line (tenant_id, run_id, distributor_id, plan_id, line_type, aum_days, trail_pct_pa,
              gross_commission, net_payable, structure_code, distributor_category, rate_valid_period, rate_recorded_at)
              VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000002001','d5000000-0000-0000-0000-000000000d02',
                      '31000000-0000-0000-0000-000000000001','TRAIL',62000000,0.50,850.0000,850.0000,'TRAIL5','*',%L,%L)$q$, v_vp, v_ra),
    '23514', 'new row for relation "commission_line" violates check constraint');
  PERFORM pg_temp.expect_fail('T2e an INCENTIVE line cites an approved incentive rule version',
    $q$INSERT INTO distribution.commission_line (tenant_id, run_id, distributor_id, plan_id, line_type, gross_commission, net_payable,
              incentive_rule_id, incentive_rule_version_no, eligible_txn_ref)
       VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000002001','d5000000-0000-0000-0000-000000000d01',
               '31000000-0000-0000-0000-000000000001','INCENTIVE',100,100,'d5000000-0000-0000-0000-000000000e02',1,'d5000000-0000-0000-0000-00000000aa01')$q$,
    '23514', 'RULE_NOT_APPROVED');
  INSERT INTO distribution.commission_line (tenant_id, run_id, distributor_id, plan_id, line_type, gross_commission, net_payable,
                                            incentive_rule_id, incentive_rule_version_no, eligible_txn_ref)
  VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000002001','d5000000-0000-0000-0000-000000000d01',
          '31000000-0000-0000-0000-000000000001','INCENTIVE',100,100,'d5000000-0000-0000-0000-000000000e01',1,'d5000000-0000-0000-0000-00000000aa01');
  PERFORM pg_temp.expect_fail('T2f one incentive per eligible transaction in a run (BRL-D14-011)',
    $q$INSERT INTO distribution.commission_line (tenant_id, run_id, distributor_id, plan_id, line_type, gross_commission, net_payable,
              incentive_rule_id, incentive_rule_version_no, eligible_txn_ref)
       VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000002001','d5000000-0000-0000-0000-000000000d01',
               '31000000-0000-0000-0000-000000000001','INCENTIVE',100,100,'d5000000-0000-0000-0000-000000000e01',1,'d5000000-0000-0000-0000-00000000aa01')$q$,
    '23505', 'duplicate key value violates unique constraint "commission_line_incentive_ux"');
  PERFORM pg_temp.expect_fail('T2g a claw-back adjusts a line of an earlier PAID run only',
    $q$INSERT INTO distribution.commission_line (tenant_id, run_id, distributor_id, plan_id, line_type, gross_commission, clawback, net_payable, adjusts_line_id, reason)
       VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000002001','d5000000-0000-0000-0000-000000000d01',
               '31000000-0000-0000-0000-000000000001','CLAWBACK',0,10,-10,'d5000000-0000-0000-0000-000000002101','retention not met')$q$,
    '23514', 'BAD_ADJUSTMENT');
  PERFORM pg_temp.expect_fail('T2h CALCULATED needs the engine version and input manifest (M13)',
    $q$UPDATE distribution.commission_run SET status = 'CALCULATED' WHERE run_id = 'd5000000-0000-0000-0000-000000002001'$q$, '23514', 'new row for relation "commission_run" violates check constraint "commission_run_inputs_ck"');
  UPDATE distribution.commission_run SET status = 'CALCULATED', engine_version = 'FE-09@0.1.0', input_manifest = '{"aum":"m-2026-10"}'
   WHERE run_id = 'd5000000-0000-0000-0000-000000002001';
  PERFORM pg_temp.expect_fail('T2i lines are written only while the run is DRAFT',
    $q$INSERT INTO distribution.commission_line (tenant_id, run_id, distributor_id, plan_id, line_type, gross_commission, net_payable,
              incentive_rule_id, incentive_rule_version_no, eligible_txn_ref)
       VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000002001','d5000000-0000-0000-0000-000000000d01',
               '31000000-0000-0000-0000-000000000001','INCENTIVE',5,5,'d5000000-0000-0000-0000-000000000e01',1,'d5000000-0000-0000-0000-00000000aa02')$q$,
    '23514', 'PARENT_FROZEN');
  PERFORM pg_temp.expect_fail('T2j a calculated run''s inputs never change',
    $q$UPDATE distribution.commission_run SET input_manifest = '{"aum":"other"}' WHERE run_id = 'd5000000-0000-0000-0000-000000002001'$q$,
    '42501', 'IMMUTABLE_RECORD');
  PERFORM pg_temp.expect_fail('T2k the preparer cannot approve the run (BRL-D14-006)',
    $q$UPDATE distribution.commission_run SET status = 'APPROVED', approval_request_id = 'd5000000-0000-0000-0000-0000000000c2'
       WHERE run_id = 'd5000000-0000-0000-0000-000000002001'$q$, '42501', 'MAKER_CHECKER');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000007');
  PERFORM pg_temp.expect_fail('T2l approval needs an approval request',
    $q$UPDATE distribution.commission_run SET status = 'APPROVED' WHERE run_id = 'd5000000-0000-0000-0000-000000002001'$q$, '23514', 'new row for relation "commission_run" violates check constraint "commission_run_approval_ck"');
  UPDATE distribution.commission_run SET status = 'APPROVED', approval_request_id = 'd5000000-0000-0000-0000-0000000000c2'
   WHERE run_id = 'd5000000-0000-0000-0000-000000002001';
  SELECT approved_by INTO v FROM distribution.commission_run WHERE run_id = 'd5000000-0000-0000-0000-000000002001';
  IF v <> '10000000-0000-0000-0000-000000000007' THEN RAISE EXCEPTION 'T2m FAIL: approver %', v; END IF;
  PERFORM pg_temp.ok('T2m a Finance checker approves the run; approved_by is set by the database');
END $$;

DO $$
DECLARE v_status text;
BEGIN
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000005');
  PERFORM pg_temp.expect_fail('T2n a second current run for the same month is refused (DM-14)',
    $q$INSERT INTO distribution.commission_run (tenant_id, run_id, period_month, prepared_by, status, engine_version, input_manifest)
       VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000002009','2026-10-01','10000000-0000-0000-0000-000000000005','DRAFT',NULL,NULL);
       UPDATE distribution.commission_run SET status = 'CALCULATED', engine_version = 'FE-09@0.1.0', input_manifest = '{}' WHERE run_id = 'd5000000-0000-0000-0000-000000002009';
       SELECT set_config('app.user_id','10000000-0000-0000-0000-000000000007',true);
       UPDATE distribution.commission_run SET status = 'APPROVED', approval_request_id = 'd5000000-0000-0000-0000-0000000000c9' WHERE run_id = 'd5000000-0000-0000-0000-000000002009'$q$,
    '23P01', 'conflicting key value violates exclusion constraint "commission_run_one_current"');
  -- A superseding run for October replaces the approved, unpaid run when it is approved.
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000005');
  INSERT INTO distribution.commission_run (tenant_id, run_id, period_month, prepared_by, supersedes_run_id)
  VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000002002','2026-10-01','10000000-0000-0000-0000-000000000005',
          'd5000000-0000-0000-0000-000000002001');
  PERFORM pg_temp.expect_fail('T2o a run becomes SUPERSEDED only through its superseding run''s approval',
    $q$UPDATE distribution.commission_run SET status = 'SUPERSEDED' WHERE run_id = 'd5000000-0000-0000-0000-000000002001'$q$, '23514', 'ILLEGAL_TRANSITION');
  UPDATE distribution.commission_run SET status = 'CALCULATED', engine_version = 'FE-09@0.1.0', input_manifest = '{"aum":"m-2026-10-r2"}'
   WHERE run_id = 'd5000000-0000-0000-0000-000000002002';
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000007');
  UPDATE distribution.commission_run SET status = 'APPROVED', approval_request_id = 'd5000000-0000-0000-0000-0000000000c3'
   WHERE run_id = 'd5000000-0000-0000-0000-000000002002';
  SELECT status INTO v_status FROM distribution.commission_run WHERE run_id = 'd5000000-0000-0000-0000-000000002001';
  IF v_status <> 'SUPERSEDED' THEN RAISE EXCEPTION 'T2p FAIL: old run is %', v_status; END IF;
  PERFORM pg_temp.ok('T2p approving the superseding run moves the old run to SUPERSEDED in the same transaction');
END $$;

DO $$
DECLARE v_vp daterange; v_ra timestamptz; n int;
BEGIN
  -- November run with a TRAIL line for D1, approved, statement, payment file, paid.
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000005');
  SELECT valid_period, recorded_at INTO v_vp, v_ra FROM distribution.commission_rate WHERE structure_code = 'TRAIL5';
  INSERT INTO distribution.commission_run (tenant_id, run_id, period_month, prepared_by)
  VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000002003','2026-11-01','10000000-0000-0000-0000-000000000005');
  EXECUTE format($q$INSERT INTO distribution.commission_line (tenant_id, line_id, run_id, distributor_id, plan_id, line_type, aum_days, trail_pct_pa,
                     gross_commission, gst, tds, net_payable, structure_code, distributor_category, rate_valid_period, rate_recorded_at)
                  VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000002301','d5000000-0000-0000-0000-000000002003',
                          'd5000000-0000-0000-0000-000000000d01','31000000-0000-0000-0000-000000000001','TRAIL',73000000,0.50,1000.0000,180.0000,20.0000,
                          1160.0000,'TRAIL5','*',%L,%L)$q$, v_vp, v_ra);
  PERFORM pg_temp.expect_fail('T2q a statement is published only for an approved or paid run',
    $q$INSERT INTO distribution.statement (tenant_id, run_id, distributor_id, gross_amount, gst_amount, tds_amount, clawback_amount, net_amount, document_id)
       VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000002003','d5000000-0000-0000-0000-000000000d01',
               1000,180,20,0,1160,'d5000000-0000-0000-0000-0000000000c4')$q$, '23514', 'PARENT_FROZEN');
  UPDATE distribution.commission_run SET status = 'CALCULATED', engine_version = 'FE-09@0.1.0', input_manifest = '{"aum":"m-2026-11"}'
   WHERE run_id = 'd5000000-0000-0000-0000-000000002003';
  PERFORM pg_temp.expect_fail('T2r a comparison''s difference is our figure minus the RTA''s',
    $q$INSERT INTO distribution.brokerage_comparison (tenant_id, run_id, distributor_id, plan_id, our_amount, rta_amount, difference, tolerance_amount, exceeds_tolerance)
       VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000002003','d5000000-0000-0000-0000-000000000d01',
               '31000000-0000-0000-0000-000000000001',1000,990,9,5,true)$q$, '23514', 'new row for relation "brokerage_comparison" violates check constraint "brokerage_comparison_check"');
  PERFORM pg_temp.expect_fail('T2s a difference above the tolerance names its commission break',
    $q$INSERT INTO distribution.brokerage_comparison (tenant_id, run_id, distributor_id, plan_id, our_amount, rta_amount, difference, tolerance_amount, exceeds_tolerance)
       VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000002003','d5000000-0000-0000-0000-000000000d01',
               '31000000-0000-0000-0000-000000000001',1000,990,10,5,true)$q$, '23514', 'new row for relation "brokerage_comparison" violates check constraint "brokerage_comparison_check2"');
  INSERT INTO distribution.brokerage_comparison (tenant_id, run_id, distributor_id, plan_id, our_amount, rta_amount, difference, tolerance_amount,
                                                 exceeds_tolerance, break_id)
  VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000002003','d5000000-0000-0000-0000-000000000d01',
          '31000000-0000-0000-0000-000000000001',1000,990,10,5,true,'d5000000-0000-0000-0000-0000000000c5');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000007');
  UPDATE distribution.commission_run SET status = 'APPROVED', approval_request_id = 'd5000000-0000-0000-0000-0000000000c6'
   WHERE run_id = 'd5000000-0000-0000-0000-000000002003';
  SELECT count(*) INTO n FROM analytics.commission_break_open WHERE run_id = 'd5000000-0000-0000-0000-000000002003' AND issue = 'BREAK_NOT_FOUND';
  IF n <> 1 THEN RAISE EXCEPTION 'T2t FAIL: % rows', n; END IF;
  PERFORM pg_temp.ok('T2t the reconciliation view lists an approved run whose commission break is not closed in Operations (FR-D14-022)');
  PERFORM pg_temp.expect_fail('T2u statement totals are the sums of the run''s lines for the distributor',
    $q$INSERT INTO distribution.statement (tenant_id, run_id, distributor_id, gross_amount, gst_amount, tds_amount, clawback_amount, net_amount, document_id)
       VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000002003','d5000000-0000-0000-0000-000000000d01',
               1000,180,10,0,1170,'d5000000-0000-0000-0000-0000000000c4')$q$, '23514', 'STATEMENT_MISMATCH');
  INSERT INTO distribution.statement (tenant_id, run_id, distributor_id, gross_amount, gst_amount, tds_amount, clawback_amount, net_amount, document_id)
  VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000002003','d5000000-0000-0000-0000-000000000d01',
          1000,180,20,0,1160,'d5000000-0000-0000-0000-0000000000c4');
  PERFORM pg_temp.ok('T2v a statement of 1,000 + 180 GST - 20 TDS = 1,160 matching the run''s lines is published');
  INSERT INTO distribution.payment_file (tenant_id, payment_file_id, run_id, connection_id, idempotency_key, client_reference, total_amount,
                                         line_count, approval_request_id)
  VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000002401','d5000000-0000-0000-0000-000000002003',
          'd5000000-0000-0000-0000-0000000000c7','wf-comm|pay|1','COMM-2026-11',1160,1,'d5000000-0000-0000-0000-0000000000c8');
  PERFORM pg_temp.expect_fail('T2v2 a run has at most one live payment file',
    $q$INSERT INTO distribution.payment_file (tenant_id, run_id, connection_id, idempotency_key, client_reference, total_amount, line_count, approval_request_id)
       VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000002003','d5000000-0000-0000-0000-0000000000c7',
               'wf-comm|pay|2','COMM-2026-11-B',1160,1,'d5000000-0000-0000-0000-0000000000c8')$q$, '23505', 'duplicate key value violates unique constraint "payment_file_one_live_ux"');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000005');
  PERFORM pg_temp.expect_fail('T2v3 a run in payment is never superseded (it may already be paid by the bank)',
    $q$INSERT INTO distribution.commission_run (tenant_id, run_id, period_month, prepared_by, supersedes_run_id)
       VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000002007','2026-11-01','10000000-0000-0000-0000-000000000005',
               'd5000000-0000-0000-0000-000000002003')$q$, '23514', 'RUN_IN_PAYMENT');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000009');
  PERFORM pg_temp.expect_fail('T2v4 a payment file is created by a person, never a service identity',
    $q$INSERT INTO distribution.payment_file (tenant_id, run_id, connection_id, idempotency_key, client_reference, total_amount, line_count, approval_request_id)
       VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000002003','d5000000-0000-0000-0000-0000000000c7',
               'wf-comm|pay|3','COMM-2026-11-C',99999999,1,'d5000000-0000-0000-0000-0000000000c8')$q$, '42501', 'NOT_A_PERSON');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000007');
  SELECT count(*) INTO n FROM analytics.commission_payment_mismatch WHERE payment_file_id = 'd5000000-0000-0000-0000-000000002401' AND issue = 'REQUEST_NOT_FOUND';
  IF n <> 1 THEN RAISE EXCEPTION 'T2v5 FAIL: % rows', n; END IF;
  PERFORM pg_temp.ok('T2v5 the reconciliation view lists a payment file whose two-signatory approval is not in Workflow (SOD-07)');
  PERFORM pg_temp.expect_fail('T2w the bank''s PAID status needs an acknowledged file',
    $q$UPDATE distribution.payment_file SET business_status = 'PAID' WHERE payment_file_id = 'd5000000-0000-0000-0000-000000002401'$q$, '23514', 'new row for relation "payment_file" violates check constraint "payment_file_status_ck"');
  PERFORM pg_temp.expect_fail('T2x the keys and amount of a payment file never change (OUT2)',
    $q$UPDATE distribution.payment_file SET total_amount = 2000 WHERE payment_file_id = 'd5000000-0000-0000-0000-000000002401'$q$, '42501', 'IMMUTABLE_RECORD');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000009');
  PERFORM pg_temp.expect_fail('T2y cancelling a payment file is a person''s decision',
    $q$UPDATE distribution.payment_file SET business_status = 'CANCELLED', status_reason = 'x' WHERE payment_file_id = 'd5000000-0000-0000-0000-000000002401'$q$,
    '42501', 'NOT_A_PERSON');
  UPDATE distribution.payment_file SET delivery_state = 'SENT', sent_at = now() WHERE payment_file_id = 'd5000000-0000-0000-0000-000000002401';
  UPDATE distribution.payment_file SET delivery_state = 'ACKNOWLEDGED' WHERE payment_file_id = 'd5000000-0000-0000-0000-000000002401';
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000007');
  PERFORM pg_temp.expect_fail('T2z a file that was sent is never cancelled',
    $q$UPDATE distribution.payment_file SET business_status = 'CANCELLED', status_reason = 'x' WHERE payment_file_id = 'd5000000-0000-0000-0000-000000002401'$q$,
    '23514', 'new row for relation "payment_file" violates check constraint "payment_file_cancel_ck"');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000009');
  UPDATE distribution.payment_file SET business_status = 'PAID' WHERE payment_file_id = 'd5000000-0000-0000-0000-000000002401';
  PERFORM pg_temp.expect_fail('T2aa a run is marked PAID by a person, never a service identity',
    $q$UPDATE distribution.commission_run SET status = 'PAID', paid_reference = 'BANK-1' WHERE run_id = 'd5000000-0000-0000-0000-000000002003'$q$,
    '42501', 'NOT_A_PERSON');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000007');
  PERFORM pg_temp.expect_fail('T2ab PAID records the payment reference',
    $q$UPDATE distribution.commission_run SET status = 'PAID' WHERE run_id = 'd5000000-0000-0000-0000-000000002003'$q$, '23514', 'new row for relation "commission_run" violates check constraint "commission_run_paid_ck"');
  UPDATE distribution.commission_run SET status = 'PAID', paid_reference = 'BANK-1' WHERE run_id = 'd5000000-0000-0000-0000-000000002003';
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000005');
  PERFORM pg_temp.expect_fail('T2ac a PAID run is never superseded (corrections go to a later month)',
    $q$INSERT INTO distribution.commission_run (tenant_id, run_id, period_month, prepared_by, supersedes_run_id)
       VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000002008','2026-11-01','10000000-0000-0000-0000-000000000005',
               'd5000000-0000-0000-0000-000000002003')$q$, '23514', 'NOTHING_TO_SUPERSEDE');
END $$;

DO $$
DECLARE n int;
BEGIN
  -- December run: a claw-back of a November (PAID) line and a carried-forward negative balance.
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000005');
  INSERT INTO distribution.commission_run (tenant_id, run_id, period_month, prepared_by)
  VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000002004','2026-12-01','10000000-0000-0000-0000-000000000005');
  PERFORM pg_temp.expect_fail('T2ad a claw-back is carried only in the clawback column (gross 0), so it is never counted twice',
    $q$INSERT INTO distribution.commission_line (tenant_id, run_id, distributor_id, plan_id, line_type, gross_commission, net_payable, adjusts_line_id, reason)
       VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000002004','d5000000-0000-0000-0000-000000000d01',
               '31000000-0000-0000-0000-000000000001','CLAWBACK',-1200,-1200,'d5000000-0000-0000-0000-000000002301','SIP stopped early')$q$, '23514', 'new row for relation "commission_line" violates check constraint "commission_line_clawback_ck"');
  PERFORM pg_temp.expect_fail('T2ae a claw-back gives a reason',
    $q$INSERT INTO distribution.commission_line (tenant_id, run_id, distributor_id, plan_id, line_type, gross_commission, clawback, net_payable, adjusts_line_id)
       VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000002004','d5000000-0000-0000-0000-000000000d01',
               '31000000-0000-0000-0000-000000000001','CLAWBACK',0,1200,-1200,'d5000000-0000-0000-0000-000000002301')$q$, '23514', 'new row for relation "commission_line" violates check constraint "commission_line_reason_ck"');
  INSERT INTO distribution.commission_line (tenant_id, run_id, distributor_id, plan_id, line_type, gross_commission, clawback, net_payable, adjusts_line_id, reason)
  VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000002004','d5000000-0000-0000-0000-000000000d01',
          '31000000-0000-0000-0000-000000000001','CLAWBACK',0,1200,-1200,'d5000000-0000-0000-0000-000000002301','SIP stopped early');
  -- 7,30,00,000 x 0.40 / 100 / 365 = 800.0000; then the 0.40 rate is corrected to 0.45.
  PERFORM pg_temp.expect_fail('T2af2 a run is not calculated on a rate version corrected after its line was written (BRL-D14-005)',
    $q$INSERT INTO distribution.commission_rate (tenant_id, structure_code, plan_id, distributor_category, trail_pct_pa, valid_period, approval_request_id, backdate_reason)
       VALUES ('00000000-0000-0000-0000-00000000000a','RC','31000000-0000-0000-0000-000000000001','C',0.40,'[2026-01-01,)','d5000000-0000-0000-0000-0000000000a7','go-live');
       INSERT INTO distribution.commission_line (tenant_id, run_id, distributor_id, plan_id, line_type, aum_days, trail_pct_pa, gross_commission, net_payable,
              structure_code, distributor_category, rate_valid_period, rate_recorded_at)
       SELECT '00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000002004','d5000000-0000-0000-0000-000000000d02',
              '31000000-0000-0000-0000-000000000001','TRAIL',73000000,0.40,800.0000,800.0000,'RC','C',valid_period,recorded_at
         FROM distribution.commission_rate WHERE structure_code = 'RC';
       INSERT INTO distribution.commission_rate (tenant_id, structure_code, plan_id, distributor_category, trail_pct_pa, valid_period, approval_request_id, backdate_reason)
       VALUES ('00000000-0000-0000-0000-00000000000a','RC','31000000-0000-0000-0000-000000000001','C',0.45,'[2026-01-01,)','d5000000-0000-0000-0000-0000000000a8','correction');
       UPDATE distribution.commission_run SET status = 'CALCULATED', engine_version = 'FE-09@0.1.0', input_manifest = '{}'
        WHERE run_id = 'd5000000-0000-0000-0000-000000002004'$q$, '23514', 'RATE_CORRECTED');
  -- Review STEP-16e round 3, finding 1: a version approved in advance for a later date splits the
  -- cited row (BT-2) but leaves 0.40 in force for December, so the run still moves.  The statement
  -- ends with MOVED_OK on purpose, so everything is rolled back.
  PERFORM pg_temp.expect_fail('T2af3 a rate version approved in advance for a later month does not block the run (BRL-D14-005)',
    $q$       INSERT INTO distribution.commission_rate (tenant_id, structure_code, plan_id, distributor_category, trail_pct_pa, valid_period, approval_request_id, backdate_reason)
       VALUES ('00000000-0000-0000-0000-00000000000a','RD','31000000-0000-0000-0000-000000000001','C',0.4,'[2026-01-01,)','d5000000-0000-0000-0000-0000000000a7','go-live');
       INSERT INTO distribution.commission_line (tenant_id, run_id, distributor_id, plan_id, line_type, aum_days, trail_pct_pa, gross_commission, net_payable,
              structure_code, distributor_category, rate_valid_period, rate_recorded_at)
       SELECT '00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000002004','d5000000-0000-0000-0000-000000000d02',
              '31000000-0000-0000-0000-000000000001','TRAIL',73000000,0.4,800.0000,800.0000,'RD','C',valid_period,recorded_at
         FROM distribution.commission_rate WHERE structure_code = 'RD';
       INSERT INTO distribution.commission_rate (tenant_id, structure_code, plan_id, distributor_category, trail_pct_pa, valid_period, approval_request_id, backdate_reason)
       VALUES ('00000000-0000-0000-0000-00000000000a','RD','31000000-0000-0000-0000-000000000001','C',0.5,'[2027-01-01,)','d5000000-0000-0000-0000-0000000000a8','approved in advance for 2027');
       UPDATE distribution.commission_run SET status = 'CALCULATED', engine_version = 'FE-09@0.1.0', input_manifest = '{}'
        WHERE run_id = 'd5000000-0000-0000-0000-000000002004';
       DO $d$ BEGIN
         IF (SELECT status FROM distribution.commission_run WHERE run_id = 'd5000000-0000-0000-0000-000000002004') = 'CALCULATED'
            AND (SELECT count(*) FROM distribution.commission_rate WHERE structure_code = 'RD' AND superseded_at IS NOT NULL) = 1 THEN
           RAISE EXCEPTION 'MOVED_OK';
         END IF;
       END $d$ $q$, 'P0001', 'MOVED_OK');
  -- A change that starts inside the month (15 December) is a change for days the line already
  -- priced at 0.40, so the run is refused.
  PERFORM pg_temp.expect_fail('T2af4 a rate change starting inside the run''s month blocks the run',
    $q$       INSERT INTO distribution.commission_rate (tenant_id, structure_code, plan_id, distributor_category, trail_pct_pa, valid_period, approval_request_id, backdate_reason)
       VALUES ('00000000-0000-0000-0000-00000000000a','RE','31000000-0000-0000-0000-000000000001','C',0.4,'[2026-01-01,)','d5000000-0000-0000-0000-0000000000a7','go-live');
       INSERT INTO distribution.commission_line (tenant_id, run_id, distributor_id, plan_id, line_type, aum_days, trail_pct_pa, gross_commission, net_payable,
              structure_code, distributor_category, rate_valid_period, rate_recorded_at)
       SELECT '00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000002004','d5000000-0000-0000-0000-000000000d02',
              '31000000-0000-0000-0000-000000000001','TRAIL',73000000,0.4,800.0000,800.0000,'RE','C',valid_period,recorded_at
         FROM distribution.commission_rate WHERE structure_code = 'RE';
       INSERT INTO distribution.commission_rate (tenant_id, structure_code, plan_id, distributor_category, trail_pct_pa, valid_period, approval_request_id, backdate_reason)
       VALUES ('00000000-0000-0000-0000-00000000000a','RE','31000000-0000-0000-0000-000000000001','C',0.5,'[2026-12-15,)','d5000000-0000-0000-0000-0000000000a8','mid-month change');
       UPDATE distribution.commission_run SET status = 'CALCULATED', engine_version = 'FE-09@0.1.0', input_manifest = '{}'
        WHERE run_id = 'd5000000-0000-0000-0000-000000002004'$q$, '23514', 'RATE_CORRECTED');
  -- Review STEP-16e round 3, finding 2: a correction between CALCULATED and APPROVED.
  PERFORM pg_temp.expect_fail('T2af5 a rate corrected after the run was calculated blocks its approval',
    $q$       INSERT INTO distribution.commission_rate (tenant_id, structure_code, plan_id, distributor_category, trail_pct_pa, valid_period, approval_request_id, backdate_reason)
       VALUES ('00000000-0000-0000-0000-00000000000a','RF','31000000-0000-0000-0000-000000000001','C',0.4,'[2026-01-01,)','d5000000-0000-0000-0000-0000000000a7','go-live');
       INSERT INTO distribution.commission_line (tenant_id, run_id, distributor_id, plan_id, line_type, aum_days, trail_pct_pa, gross_commission, net_payable,
              structure_code, distributor_category, rate_valid_period, rate_recorded_at)
       SELECT '00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000002004','d5000000-0000-0000-0000-000000000d02',
              '31000000-0000-0000-0000-000000000001','TRAIL',73000000,0.4,800.0000,800.0000,'RF','C',valid_period,recorded_at
         FROM distribution.commission_rate WHERE structure_code = 'RF';
       UPDATE distribution.commission_run SET status = 'CALCULATED', engine_version = 'FE-09@0.1.0', input_manifest = '{}'
        WHERE run_id = 'd5000000-0000-0000-0000-000000002004';
       INSERT INTO distribution.commission_rate (tenant_id, structure_code, plan_id, distributor_category, trail_pct_pa, valid_period, approval_request_id, backdate_reason)
       VALUES ('00000000-0000-0000-0000-00000000000a','RF','31000000-0000-0000-0000-000000000001','C',0.45,'[2026-01-01,)','d5000000-0000-0000-0000-0000000000a8','correction');
       SELECT set_config('app.user_id','10000000-0000-0000-0000-000000000007',true);
       UPDATE distribution.commission_run SET status = 'APPROVED', approval_request_id = 'd5000000-0000-0000-0000-0000000000c9'
        WHERE run_id = 'd5000000-0000-0000-0000-000000002004'$q$, '23514', 'RATE_CORRECTED');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000005');
  PERFORM pg_temp.ok('T2af a claw-back of 1,200 in December (net 0 - 1,200 = -1,200) points at the November (PAID) line it recovers (FR-D14-024)');
  PERFORM pg_temp.expect_fail('T2ag a carried-forward balance is negative (never paid as a negative)',
    $q$INSERT INTO distribution.carry_forward_balance (tenant_id, run_id, distributor_id, period_month, amount)
       VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000002004','d5000000-0000-0000-0000-000000000d01','2026-12-01',40)$q$, '23514', 'new row for relation "carry_forward_balance" violates check constraint "carry_forward_balance_amount_check"');
  INSERT INTO distribution.carry_forward_balance (tenant_id, run_id, distributor_id, period_month, amount)
  VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000002004','d5000000-0000-0000-0000-000000000d01','2026-12-01',-1200);
  -- Disputes.
  PERFORM pg_temp.expect_fail('T2ah a disputed line belongs to the run and distributor',
    $q$INSERT INTO distribution.dispute (tenant_id, distributor_id, run_id, line_id, description)
       VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000000d01','d5000000-0000-0000-0000-000000002004',
               'd5000000-0000-0000-0000-000000002301','wrong AUM')$q$, '23514', 'WRONG_LINE');
  INSERT INTO distribution.dispute (tenant_id, dispute_id, distributor_id, run_id, line_id, description)
  VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000002501','d5000000-0000-0000-0000-000000000d01',
          'd5000000-0000-0000-0000-000000002003','d5000000-0000-0000-0000-000000002301','AUM-days look low');
  UPDATE distribution.dispute SET state = 'UNDER_REVIEW' WHERE dispute_id = 'd5000000-0000-0000-0000-000000002501';
  PERFORM pg_temp.expect_fail('T2ai a resolved dispute records its resolution',
    $q$UPDATE distribution.dispute SET state = 'RESOLVED' WHERE dispute_id = 'd5000000-0000-0000-0000-000000002501'$q$, '23514', 'new row for relation "dispute" violates check constraint "dispute_check"');
  UPDATE distribution.dispute SET state = 'RESOLVED', resolution = 'AUM confirmed by RTA' WHERE dispute_id = 'd5000000-0000-0000-0000-000000002501';
  PERFORM pg_temp.expect_fail('T2aj a dispute''s resolution never changes',
    $q$UPDATE distribution.dispute SET resolution = 'changed' WHERE dispute_id = 'd5000000-0000-0000-0000-000000002501'$q$, '42501', 'IMMUTABLE_RECORD');
  -- Flows: the database numbers versions; net = in - out.
  INSERT INTO distribution.distributor_flow (tenant_id, flow_date, distributor_id, plan_id, version_no, gross_inflow_amount, gross_outflow_amount,
                                             net_flow_amount, source_event_ref)
  VALUES ('00000000-0000-0000-0000-00000000000a','2026-12-01','d5000000-0000-0000-0000-000000000d01','31000000-0000-0000-0000-000000000001',
          99,5000,2000,3000,'evt-1'),
         ('00000000-0000-0000-0000-00000000000a','2026-12-01','d5000000-0000-0000-0000-000000000d01','31000000-0000-0000-0000-000000000001',
          99,5000,2500,2500,'evt-2');
  SELECT max(version_no) INTO n FROM distribution.distributor_flow WHERE distributor_id = 'd5000000-0000-0000-0000-000000000d01';
  IF n <> 2 THEN RAISE EXCEPTION 'T2ak FAIL: versions up to %', n; END IF;
  PERFORM pg_temp.ok('T2ak a restated day''s flow is the next version, numbered by the database');
  PERFORM pg_temp.expect_fail('T2al net flow = inflow - outflow',
    $q$INSERT INTO distribution.distributor_flow (tenant_id, flow_date, distributor_id, plan_id, version_no, gross_inflow_amount, gross_outflow_amount,
              net_flow_amount, source_event_ref)
       VALUES ('00000000-0000-0000-0000-00000000000a','2026-12-02','d5000000-0000-0000-0000-000000000d01','31000000-0000-0000-0000-000000000001',
               1,5000,2000,2000,'evt-3')$q$, '23514', 'new row for relation "distributor_flow" violates check constraint "distributor_flow_check"');
  PERFORM pg_temp.expect_fail('T2am RTA brokerage lines are loaded, never typed in',
    $q$INSERT INTO distribution.rta_brokerage_line (tenant_id, period_month, distributor_id, plan_id, brokerage_type, amount, approval_request_id)
       VALUES ('00000000-0000-0000-0000-00000000000a','2026-11-01','d5000000-0000-0000-0000-000000000d01','31000000-0000-0000-0000-000000000001',
               'TRAIL',990,'d5000000-0000-0000-0000-0000000000ca')$q$, '23514', 'new row for relation "rta_brokerage_line" violates check constraint "rta_brokerage_line_loaded_ck"');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000009');
  INSERT INTO distribution.rta_brokerage_line (tenant_id, period_month, distributor_id, plan_id, brokerage_type, amount, load_run_id, source_system, source_record_ref)
  VALUES ('00000000-0000-0000-0000-00000000000a','2026-11-01','d5000000-0000-0000-0000-000000000d01','31000000-0000-0000-0000-000000000001',
          'TRAIL',990,'d5000000-0000-0000-0000-000000000101','CAMS','BRK-1');
  PERFORM pg_temp.ok('T2an an RTA brokerage line is loaded with its provenance (§3.3)');
END $$;

-- Review STEP-16eb round 2, finding 2: a commission run is calculated or approved only under READ
-- COMMITTED (the rate key lock and the re-check need a fresh snapshot).  The two-session lock
-- behaviour (KEY_BUSY on either side, two runs on one key not blocking each other) needs two
-- sessions and was checked by hand in the Step 16eb run and its reviews.
BEGIN ISOLATION LEVEL REPEATABLE READ;
DO $$
BEGIN
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000005');
  PERFORM pg_temp.expect_fail('T2af6 a commission run is not calculated under REPEATABLE READ',
    $q$INSERT INTO distribution.commission_run (tenant_id, run_id, period_month, prepared_by)
       VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000002098','2028-01-01','10000000-0000-0000-0000-000000000005');
       UPDATE distribution.commission_run SET status = 'CALCULATED', engine_version = 'FE-09@0.1.0', input_manifest = '{}'
        WHERE run_id = 'd5000000-0000-0000-0000-000000002098'$q$, '0A000', 'ISOLATION_NOT_SUPPORTED');
END $$;
ROLLBACK;

-- Review STEP-16eb round 3, finding 1: the run side builds the rate key lock by hand, so check in
-- one session that it is the very lock platform.bt_lock_key takes for the cited rate row, using the
-- key list the rate table's bt_supersede trigger is given.  Same-backend locks never conflict, so
-- both show in pg_locks; they must be on the same advisory key.  Everything is rolled back.
BEGIN;
DO $$
DECLARE v_keys text[]; n int;
BEGIN
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000005');
  INSERT INTO distribution.commission_rate (tenant_id, structure_code, plan_id, distributor_category, trail_pct_pa, valid_period, approval_request_id, backdate_reason)
  VALUES ('00000000-0000-0000-0000-00000000000a','RG','31000000-0000-0000-0000-000000000001','C',0.40,'[2026-01-01,)','d5000000-0000-0000-0000-0000000000a7','go-live');
  INSERT INTO distribution.commission_run (tenant_id, run_id, period_month, prepared_by)
  VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000002097','2028-02-01','10000000-0000-0000-0000-000000000005');
  INSERT INTO distribution.commission_line (tenant_id, run_id, distributor_id, plan_id, line_type, aum_days, trail_pct_pa, gross_commission, net_payable,
         structure_code, distributor_category, rate_valid_period, rate_recorded_at)
  SELECT '00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000002097','d5000000-0000-0000-0000-000000000d02',
         '31000000-0000-0000-0000-000000000001','TRAIL',73000000,0.40,800.0000,800.0000,'RG','C',valid_period,recorded_at
    FROM distribution.commission_rate WHERE structure_code = 'RG';
  UPDATE distribution.commission_run SET status = 'CALCULATED', engine_version = 'FE-09@0.1.0', input_manifest = '{}'
   WHERE run_id = 'd5000000-0000-0000-0000-000000002097';
  SELECT string_to_array(rtrim(encode(t.tgargs, 'escape'), '\000'), '\000') INTO v_keys
    FROM pg_trigger t WHERE t.tgrelid = 'distribution.commission_rate'::regclass AND t.tgname = 'bt_supersede';
  PERFORM platform.bt_lock_key('distribution.commission_rate', v_keys, to_jsonb(r))
     FROM distribution.commission_rate r WHERE r.structure_code = 'RG';
  SELECT count(*) INTO n
    FROM pg_locks s JOIN pg_locks x ON x.locktype = 'advisory' AND x.pid = s.pid AND x.mode = 'ExclusiveLock'
                                   AND x.classid = s.classid AND x.objid = s.objid AND x.objsubid = s.objsubid
   WHERE s.locktype = 'advisory' AND s.pid = pg_backend_pid() AND s.mode = 'ShareLock';
  IF n <> 1 THEN RAISE EXCEPTION 'T2af7 FAIL: % shared run lock(s) on bt_lock_key''s key (keys %)', n, v_keys; END IF;
  PERFORM pg_temp.ok('T2af7 the run''s shared rate lock is on the same key as platform.bt_lock_key (review STEP-16eb round 3, finding 1)');
END $$;
ROLLBACK;

DO $$
BEGIN
  -- Staff incentives, segments, forecasts, opportunities.
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000006');
  INSERT INTO distribution.staff_incentive_scheme (tenant_id, scheme_id, version_no, name, definition, measure_codes, valid_period, maker_user_id)
  VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000002601',1,'RM incentive FY27','{"slabs":[]}',ARRAY['net_sales'],
          '[2026-04-01,2027-04-01)','10000000-0000-0000-0000-000000000006');
  PERFORM pg_temp.expect_fail('T2ao an incentive result is calculated only from an approved scheme version',
    $q$INSERT INTO distribution.staff_incentive_result (tenant_id, scheme_id, scheme_version_no, period_start, period_end, employee_user_id, amount,
              engine_version, input_manifest)
       VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000002601',1,'2026-10-01','2026-12-31',
               '10000000-0000-0000-0000-000000000005',25000,'FE-09@0.1.0','{}')$q$, '23514', 'VERSION_NOT_USABLE');
  UPDATE distribution.staff_incentive_scheme SET status = 'PENDING_APPROVAL' WHERE scheme_id = 'd5000000-0000-0000-0000-000000002601';
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000007');
  UPDATE distribution.staff_incentive_scheme SET status = 'APPROVED', approval_request_id = 'd5000000-0000-0000-0000-0000000000cb'
   WHERE scheme_id = 'd5000000-0000-0000-0000-000000002601';
  INSERT INTO distribution.staff_incentive_result (tenant_id, result_id, scheme_id, scheme_version_no, period_start, period_end, employee_user_id, amount,
                                                   engine_version, input_manifest)
  VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000002611','d5000000-0000-0000-0000-000000002601',1,'2026-10-01',
          '2026-12-31','10000000-0000-0000-0000-000000000005',25000,'FE-09@0.1.0','{}');
  PERFORM pg_temp.expect_fail('T2ap whoever calculated an incentive result does not approve it',
    $q$UPDATE distribution.staff_incentive_result SET state = 'APPROVED', approval_request_id = 'd5000000-0000-0000-0000-0000000000cc'
       WHERE result_id = 'd5000000-0000-0000-0000-000000002611'$q$, '42501', 'MAKER_CHECKER');
  PERFORM pg_temp.expect_fail('T2aq an incentive amount never changes',
    $q$UPDATE distribution.staff_incentive_result SET amount = 30000 WHERE result_id = 'd5000000-0000-0000-0000-000000002611'$q$, '42501', 'IMMUTABLE_RECORD');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000005');
  INSERT INTO distribution.sales_forecast (tenant_id, forecast_id, version_no, name, method, assumptions, horizon_start, horizon_end, maker_user_id)
  VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000002701',1,'FY27 Q4','DRIVER_BASED','flat flows','2027-01-01','2027-03-01',
          '10000000-0000-0000-0000-000000000005');
  INSERT INTO distribution.sales_forecast_line (tenant_id, forecast_id, version_no, period_month, channel_code, scheme_id, measure_code, amount)
  VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000002701',1,'2027-01-01','IFA','30000000-0000-0000-0000-000000000001',
          'GROSS_SALES',1000000);
  UPDATE distribution.sales_forecast SET status = 'PENDING_APPROVAL' WHERE forecast_id = 'd5000000-0000-0000-0000-000000002701';
  PERFORM pg_temp.expect_fail('T2ar forecast lines change only while the forecast is a draft',
    $q$UPDATE distribution.sales_forecast_line SET amount = 2000000 WHERE forecast_id = 'd5000000-0000-0000-0000-000000002701'$q$, '23514', 'PARENT_FROZEN');
  INSERT INTO distribution.opportunity (tenant_id, opportunity_id, distributor_id, owner_user_id, description)
  VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000002801','d5000000-0000-0000-0000-000000000d02',
          '10000000-0000-0000-0000-000000000006','Activate for SIP push');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000009');
  PERFORM pg_temp.expect_fail('T2as an opportunity is moved by a person (BRL-D14-008)',
    $q$UPDATE distribution.opportunity SET state = 'IN_PROGRESS' WHERE opportunity_id = 'd5000000-0000-0000-0000-000000002801'$q$, '42501', 'NOT_A_PERSON');
END $$;

DO $$
DECLARE v text;
BEGIN
  -- The payment-approval view, one case per issue (review STEP-16e round 2, finding 4).  Runs for
  -- Jan-Apr 2027 (no lines needed), each approved, each with one payment file.
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000005');
  INSERT INTO distribution.commission_run (tenant_id, run_id, period_month, prepared_by)
  SELECT '00000000-0000-0000-0000-00000000000a', ('d5000000-0000-0000-0000-00000000201' || g)::uuid, make_date(2027, g, 1),
         '10000000-0000-0000-0000-000000000005' FROM generate_series(1, 4) g;
  UPDATE distribution.commission_run SET status = 'CALCULATED', engine_version = 'FE-09@0.1.0', input_manifest = '{}'
   WHERE period_month >= '2027-01-01';
  -- Workflow requests (maker 0005): R1 pending; R2 approved for another object; R3 approved, wrong
  -- action; R4 approved with one approver; R5 approved correctly with two.
  INSERT INTO workflow.approval_request (tenant_id, request_id, object_type, object_id, action, maker_user_id, reason, required_approvals) VALUES
   ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000002901','distribution.payment_file','d5000000-0000-0000-0000-000000002911',
    'distribution.payment_file.release','10000000-0000-0000-0000-000000000005','release Jan',2),
   ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000002902','distribution.commission_run','d5000000-0000-0000-0000-000000002012',
    'distribution.payment_file.release','10000000-0000-0000-0000-000000000005','release Feb',2),
   ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000002903','distribution.payment_file','d5000000-0000-0000-0000-000000002913',
    'distribution.payment_file.cancel','10000000-0000-0000-0000-000000000005','cancel Mar',2),
   ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000002904','distribution.payment_file','d5000000-0000-0000-0000-000000002914',
    'distribution.payment_file.release','10000000-0000-0000-0000-000000000005','release Apr',1),
   ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000002905','distribution.payment_file','d5000000-0000-0000-0000-000000002915',
    'distribution.payment_file.release','10000000-0000-0000-0000-000000000005','release Oct',2);
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000006');
  INSERT INTO workflow.approval_decision (tenant_id, request_id, approver_user_id, decision)
  SELECT '00000000-0000-0000-0000-00000000000a', r, '10000000-0000-0000-0000-000000000006', 'APPROVE'
    FROM unnest(ARRAY['d5000000-0000-0000-0000-000000002902','d5000000-0000-0000-0000-000000002903','d5000000-0000-0000-0000-000000002904',
                      'd5000000-0000-0000-0000-000000002905']::uuid[]) r;
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000007');
  INSERT INTO workflow.approval_decision (tenant_id, request_id, approver_user_id, decision)
  SELECT '00000000-0000-0000-0000-00000000000a', r, '10000000-0000-0000-0000-000000000007', 'APPROVE'
    FROM unnest(ARRAY['d5000000-0000-0000-0000-000000002902','d5000000-0000-0000-0000-000000002903','d5000000-0000-0000-0000-000000002905']::uuid[]) r;
  UPDATE workflow.approval_request SET status = 'APPROVED'
   WHERE request_id IN ('d5000000-0000-0000-0000-000000002902','d5000000-0000-0000-0000-000000002903','d5000000-0000-0000-0000-000000002904',
                        'd5000000-0000-0000-0000-000000002905');
  UPDATE distribution.commission_run SET status = 'APPROVED', approval_request_id = 'd5000000-0000-0000-0000-0000000000cd'
   WHERE period_month >= '2027-01-01';
  INSERT INTO distribution.payment_file (tenant_id, payment_file_id, run_id, connection_id, idempotency_key, client_reference, total_amount, line_count,
                                         approval_request_id)
  SELECT '00000000-0000-0000-0000-00000000000a', ('d5000000-0000-0000-0000-00000000291' || g)::uuid, ('d5000000-0000-0000-0000-00000000201' || g)::uuid,
         'd5000000-0000-0000-0000-0000000000c7', 'wf-comm|pay|2027-' || g, 'COMM-2027-' || g, 100, 1,
         ('d5000000-0000-0000-0000-00000000290' || g)::uuid FROM generate_series(1, 4) g;
  INSERT INTO distribution.payment_file (tenant_id, payment_file_id, run_id, connection_id, idempotency_key, client_reference, total_amount, line_count,
                                         approval_request_id)
  VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000002915','d5000000-0000-0000-0000-000000002002',
          'd5000000-0000-0000-0000-0000000000c7','wf-comm|pay|oct','COMM-2026-10',100,1,'d5000000-0000-0000-0000-000000002905');
  SELECT string_agg(right(payment_file_id::text, 1) || ':' || issue, ',' ORDER BY payment_file_id) INTO v
    FROM analytics.commission_payment_mismatch WHERE payment_file_id::text LIKE 'd5000000-0000-0000-0000-00000000291%';
  IF v IS DISTINCT FROM '1:REQUEST_NOT_APPROVED,2:REQUEST_OF_OTHER_OBJECT,3:WRONG_ACTION,4:FEWER_THAN_TWO_APPROVERS' THEN
    RAISE EXCEPTION 'T2at FAIL: %', v;
  END IF;
  PERFORM pg_temp.ok('T2at the payment-approval view lists a pending request, another object, a wrong action and a single approver; a correct two-signatory release is not listed (SOD-07)');
END $$;

-- =====================================================================
-- T3  Finance: ERP loads, keys, FE-08 runs, management close, board packs (DA-001 §4.21)
-- =====================================================================
DO $$
DECLARE n int; v numeric;
BEGIN
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000009');
  INSERT INTO finance.load_run (tenant_id, load_run_id, inbound_file_id, adapter_name, adapter_version, canonical_family, business_date)
  VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000003101','d5000000-0000-0000-0000-000000003f01',
          'erp_opex','1.0.0','CORPORATE_ERP','2026-12-01');
  PERFORM pg_temp.expect_fail('T3a ERP exports are loaded, never typed in',
    $q$INSERT INTO finance.erp_export (tenant_id, period_month, export_seq, is_final, control_amount, control_record_count, approval_request_id)
       VALUES ('00000000-0000-0000-0000-00000000000a','2026-11-01',1,true,100,1,'d5000000-0000-0000-0000-0000000000d1')$q$, '23514', 'new row for relation "erp_export" violates check constraint "erp_export_loaded_ck"');
  INSERT INTO finance.erp_export (tenant_id, export_id, period_month, export_seq, is_final, control_amount, control_record_count,
                                  load_run_id, source_system, source_record_ref)
  VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000003201','2026-11-01',7,false,150000,2,
          'd5000000-0000-0000-0000-000000003101','ERP','EXP-1'),
         ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000003202','2026-11-01',7,true,150000,2,
          'd5000000-0000-0000-0000-000000003101','ERP','EXP-2');
  SELECT export_seq INTO n FROM finance.erp_export WHERE export_id = 'd5000000-0000-0000-0000-000000003202';
  IF n <> 2 THEN RAISE EXCEPTION 'T3b FAIL: seq %', n; END IF;
  PERFORM pg_temp.ok('T3b a corrected ERP export of the same month is the next export, numbered by the database');
  PERFORM pg_temp.expect_fail('T3c an expense actual is of its export''s own month',
    $q$INSERT INTO finance.expense_actual (tenant_id, period_month, export_id, account_code, cost_centre_code, amount, load_run_id, source_system, source_record_ref)
       VALUES ('00000000-0000-0000-0000-00000000000a','2026-10-01','d5000000-0000-0000-0000-000000003202','6100','CC-OPS',100000,
               'd5000000-0000-0000-0000-000000003101','ERP','L1')$q$, '23503', 'insert or update on table "expense_actual" violates foreign key constraint "expense_actual_tenant_id_export_id_period_month_fkey"');
  INSERT INTO finance.expense_actual (tenant_id, period_month, export_id, account_code, cost_centre_code, amount, load_run_id, source_system, source_record_ref)
  VALUES ('00000000-0000-0000-0000-00000000000a','2026-11-01','d5000000-0000-0000-0000-000000003202','6100','CC-OPS',100000,
          'd5000000-0000-0000-0000-000000003101','ERP','L1'),
         ('00000000-0000-0000-0000-00000000000a','2026-11-01','d5000000-0000-0000-0000-000000003202','6200','CC-SALES',40000,
          'd5000000-0000-0000-0000-000000003101','ERP','L2');
  SELECT difference INTO v FROM finance.erp_export_check WHERE export_id = 'd5000000-0000-0000-0000-000000003202';
  IF v <> 10000 THEN RAISE EXCEPTION 'T3d FAIL: difference %', v; END IF;
  PERFORM pg_temp.ok('T3d the control-total view shows 1,50,000 - (1,00,000 + 40,000) = 10,000 still to be explained (FR-D15-012)');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000007');
  INSERT INTO finance.scheme_expense_borne (tenant_id, period_month, scheme_id, expense_code, version_no, amount, reason, source_module, source_ref, approval_request_id)
  VALUES ('00000000-0000-0000-0000-00000000000a','2026-11-01','30000000-0000-0000-0000-000000000001','TER_EXCESS',1,5000,'above TER cap','D10','acc-1',
          'd5000000-0000-0000-0000-0000000000d2'),
         ('00000000-0000-0000-0000-00000000000a','2026-11-01','30000000-0000-0000-0000-000000000001','TER_EXCESS',1,5200,'corrected','D10','acc-2',
          'd5000000-0000-0000-0000-0000000000d3');
  SELECT max(version_no) INTO n FROM finance.scheme_expense_borne WHERE expense_code = 'TER_EXCESS';
  IF n <> 2 THEN RAISE EXCEPTION 'T3e FAIL: %', n; END IF;
  PERFORM pg_temp.ok('T3e a corrected scheme expense borne by the AMC is the next version (M12)');
END $$;

DO $$
DECLARE n int;
BEGIN
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000001');
  INSERT INTO finance.allocation_key (tenant_id, key_code, version_no, basis, description, valid_period, maker_user_id)
  VALUES ('00000000-0000-0000-0000-00000000000a','OPS_SPLIT',1,'FIXED_WEIGHTS','Ops cost split','[2026-01-01,)','10000000-0000-0000-0000-000000000001');
  INSERT INTO finance.allocation_key_weight (tenant_id, key_code, version_no, target_code, weight) VALUES
   ('00000000-0000-0000-0000-00000000000a','OPS_SPLIT',1,'ALPHA_LC',0.6),
   ('00000000-0000-0000-0000-00000000000a','OPS_SPLIT',1,'BETA',0.3);
  PERFORM pg_temp.expect_fail('T3f fixed weights add up to exactly 1 before approval',
    $q$UPDATE finance.allocation_key SET status = 'PENDING_APPROVAL' WHERE key_code = 'OPS_SPLIT'$q$, '23514', 'WEIGHTS_NOT_ONE');
  INSERT INTO finance.allocation_key_weight (tenant_id, key_code, version_no, target_code, weight)
  VALUES ('00000000-0000-0000-0000-00000000000a','OPS_SPLIT',1,'GAMMA',0.1);
  UPDATE finance.allocation_key SET status = 'PENDING_APPROVAL' WHERE key_code = 'OPS_SPLIT';
  PERFORM pg_temp.expect_fail('T3g weights change only while the key is a draft',
    $q$UPDATE finance.allocation_key_weight SET weight = 0.2 WHERE target_code = 'GAMMA'$q$, '23514', 'PARENT_FROZEN');
  PERFORM pg_temp.expect_fail('T3h an FE-08 allocation run needs an approved key in force',
    $q$INSERT INTO finance.calc_run (tenant_id, run_kind, period_month, key_code, key_version_no, input_manifest, engine_version, requested_by)
       VALUES ('00000000-0000-0000-0000-00000000000a','ALLOCATION','2026-11-01','OPS_SPLIT',1,'{}','FE-08@0.1.0','10000000-0000-0000-0000-000000000001')$q$,
    '23514', 'KEY_NOT_IN_FORCE');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000007');
  UPDATE finance.allocation_key SET status = 'APPROVED', approval_request_id = 'd5000000-0000-0000-0000-0000000000d4' WHERE key_code = 'OPS_SPLIT';
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000001');
  INSERT INTO finance.calc_run (tenant_id, calc_run_id, run_kind, period_month, key_code, key_version_no, input_manifest, engine_version, requested_by)
  VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000003301','ALLOCATION','2026-11-01','OPS_SPLIT',1,'{"opex":"EXP-2"}',
          'FE-08@0.1.0','10000000-0000-0000-0000-000000000001'),
         ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000003302','AUM_BRIDGE','2026-11-01',NULL,NULL,'{"nav":"n-11"}',
          'FE-08@0.1.0','10000000-0000-0000-0000-000000000001'),
         ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000003303','REVENUE','2026-11-01',NULL,NULL,'{"accrual":"a-11"}',
          'FE-08@0.1.0','10000000-0000-0000-0000-000000000001');
  PERFORM pg_temp.expect_fail('T3i results are written only while their run is RUNNING',
    $q$INSERT INTO finance.allocation_result (tenant_id, calc_run_id, source_cost_centre_code, target_kind, target_code, scheme_id, amount)
       VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000003301','CC-OPS','SCHEME','ALPHA_LC',
               '30000000-0000-0000-0000-000000000001',60000)$q$, '23514', 'RUN_NOT_OPEN');
  UPDATE finance.calc_run SET state = 'RUNNING', started_at = now() WHERE calc_run_id IN ('d5000000-0000-0000-0000-000000003301',
         'd5000000-0000-0000-0000-000000003302','d5000000-0000-0000-0000-000000003303');
  PERFORM pg_temp.expect_fail('T3j a run''s inputs never change once it started (M13)',
    $q$UPDATE finance.calc_run SET input_manifest = '{"opex":"EXP-1"}' WHERE calc_run_id = 'd5000000-0000-0000-0000-000000003301'$q$, '42501', 'IMMUTABLE_RECORD');
  PERFORM pg_temp.expect_fail('T3k a result is written only by a run of its own kind',
    $q$INSERT INTO finance.allocation_result (tenant_id, calc_run_id, source_cost_centre_code, target_kind, target_code, scheme_id, amount)
       VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000003302','CC-OPS','SCHEME','ALPHA_LC',
               '30000000-0000-0000-0000-000000000001',60000)$q$, '23514', 'RUN_NOT_OPEN');
  INSERT INTO finance.allocation_result (tenant_id, calc_run_id, source_cost_centre_code, target_kind, target_code, scheme_id, amount)
  VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000003301','CC-OPS','SCHEME','ALPHA_LC',
          '30000000-0000-0000-0000-000000000001',60000);
  PERFORM pg_temp.expect_fail('T3l the AUM bridge sums exactly (FR-D15-018)',
    $q$INSERT INTO finance.aum_bridge_result (tenant_id, period_month, scheme_id, plan_id, calc_run_id, opening_aum, net_flows, other_movements,
              market_movement, closing_aum)
       VALUES ('00000000-0000-0000-0000-00000000000a','2026-11-01','30000000-0000-0000-0000-000000000001','31000000-0000-0000-0000-000000000001',
               'd5000000-0000-0000-0000-000000003302',1000000000,25000000,-1000000,12000000,1036500000)$q$, '23514', 'new row for relation "aum_bridge_result" violates check constraint "aum_bridge_result_check"');
  INSERT INTO finance.aum_bridge_result (tenant_id, period_month, scheme_id, plan_id, calc_run_id, opening_aum, net_flows, other_movements,
                                         market_movement, closing_aum)
  VALUES ('00000000-0000-0000-0000-00000000000a','2026-11-01','30000000-0000-0000-0000-000000000001','31000000-0000-0000-0000-000000000001',
          'd5000000-0000-0000-0000-000000003302',1000000000,25000000,-1000000,11500000,1035500000);
  PERFORM pg_temp.ok('T3m AUM bridge 100,00,00,000 + 2,50,00,000 - 10,00,000 + 1,15,00,000 = 103,55,00,000 is accepted');
  PERFORM pg_temp.expect_fail('T3n revenue total = management fee + other revenue',
    $q$INSERT INTO finance.revenue_result (tenant_id, period_month, scheme_id, plan_id, calc_run_id, management_fee_amount, other_revenue_amount,
              total_revenue_amount, source_accrual_ref, source_version)
       VALUES ('00000000-0000-0000-0000-00000000000a','2026-11-01','30000000-0000-0000-0000-000000000001','31000000-0000-0000-0000-000000000001',
               'd5000000-0000-0000-0000-000000003303',800000,5000,800500,'acc-run-11','FE-02@0.1.0')$q$, '23514', 'new row for relation "revenue_result" violates check constraint "revenue_result_check"');
  PERFORM pg_temp.expect_fail('T3o a result is of its run''s month',
    $q$INSERT INTO finance.revenue_result (tenant_id, period_month, scheme_id, plan_id, calc_run_id, management_fee_amount, other_revenue_amount,
              total_revenue_amount, source_accrual_ref, source_version)
       VALUES ('00000000-0000-0000-0000-00000000000a','2026-10-01','30000000-0000-0000-0000-000000000001','31000000-0000-0000-0000-000000000001',
               'd5000000-0000-0000-0000-000000003303',800000,5000,805000,'acc-run-10','FE-02@0.1.0')$q$, '23514', 'WRONG_PERIOD');
  UPDATE finance.calc_run SET state = 'COMPLETED', finished_at = now() WHERE calc_run_id = 'd5000000-0000-0000-0000-000000003301';
  PERFORM pg_temp.expect_fail('T3o2 a re-run supersedes only a completed run of the same kind and month',
    $q$INSERT INTO finance.calc_run (tenant_id, run_kind, period_month, run_no, supersedes_run_id, input_manifest, engine_version, requested_by)
       VALUES ('00000000-0000-0000-0000-00000000000a','REVENUE','2026-11-01',2,'d5000000-0000-0000-0000-000000003303','{}','FE-08@0.1.0',
               '10000000-0000-0000-0000-000000000001')$q$, '23514', 'NOTHING_TO_SUPERSEDE');
  INSERT INTO finance.calc_run (tenant_id, calc_run_id, run_kind, period_month, run_no, supersedes_run_id, key_code, key_version_no, input_manifest,
                                engine_version, requested_by)
  VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000003304','ALLOCATION','2026-11-01',2,
          'd5000000-0000-0000-0000-000000003301','OPS_SPLIT',1,'{"opex":"EXP-2b"}','FE-08@0.1.0','10000000-0000-0000-0000-000000000001');
  UPDATE finance.calc_run SET state = 'RUNNING', started_at = now() WHERE calc_run_id = 'd5000000-0000-0000-0000-000000003304';
  PERFORM pg_temp.expect_fail('T3o3 a run becomes SUPERSEDED only when its re-run completes',
    $q$UPDATE finance.calc_run SET state = 'SUPERSEDED' WHERE calc_run_id = 'd5000000-0000-0000-0000-000000003301'$q$, '23514', 'ILLEGAL_TRANSITION');
  UPDATE finance.calc_run SET state = 'COMPLETED', finished_at = now() WHERE calc_run_id = 'd5000000-0000-0000-0000-000000003304';
  SELECT count(*) INTO n FROM finance.calc_run WHERE calc_run_id = 'd5000000-0000-0000-0000-000000003301' AND state = 'SUPERSEDED';
  IF n <> 1 THEN RAISE EXCEPTION 'T3o4 FAIL'; END IF;
  PERFORM pg_temp.ok('T3o4 when the re-run completes the old run becomes SUPERSEDED; one completed run per kind and month');
END $$;

DO $$
DECLARE v_state text; v uuid;
BEGIN
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000001');
  INSERT INTO finance.management_period (tenant_id, period_month, version_no) VALUES ('00000000-0000-0000-0000-00000000000a','2026-11-01',5);
  SELECT state INTO v_state FROM finance.management_period WHERE period_month = '2026-11-01' AND version_no = 1;
  IF v_state IS DISTINCT FROM 'OPEN' THEN RAISE EXCEPTION 'T3p FAIL: %', v_state; END IF;
  PERFORM pg_temp.ok('T3p a management month starts OPEN as version 1 (numbered by the database)');
  PERFORM pg_temp.expect_fail('T3q only a closed month is restated',
    $q$INSERT INTO finance.management_period (tenant_id, period_month, version_no, restatement_reason)
       VALUES ('00000000-0000-0000-0000-00000000000a','2026-11-01',2,'late accrual')$q$, '23514', 'NOT_CLOSED');
  PERFORM pg_temp.expect_fail('T3r IN_REVIEW records the input versions (M13)',
    $q$UPDATE finance.management_period SET state = 'IN_REVIEW' WHERE period_month = '2026-11-01' AND version_no = 1$q$, '23514', 'new row for relation "management_period" violates check constraint "management_period_check2"');
  PERFORM pg_temp.expect_fail('T3s a reconciliation difference needs an explanation (BRL-D15-007)',
    $q$INSERT INTO finance.period_check (tenant_id, period_month, version_no, check_code, our_total, source_total, difference, source_ref)
       VALUES ('00000000-0000-0000-0000-00000000000a','2026-11-01',1,'OPEX_VS_ERP',140000,150000,-10000,'EXP-2')$q$, '23514', 'new row for relation "period_check" violates check constraint "period_check_check1"');
  INSERT INTO finance.period_check (tenant_id, period_month, version_no, check_code, our_total, source_total, difference, source_ref, explanation) VALUES
   ('00000000-0000-0000-0000-00000000000a','2026-11-01',1,'OPEX_VS_ERP',140000,150000,-10000,'EXP-2','10,000 accrual posted in the ERP after export'),
   ('00000000-0000-0000-0000-00000000000a','2026-11-01',1,'REVENUE_VS_D10',800000,800000,0,'acc-run-11',NULL);
  UPDATE finance.management_period SET state = 'IN_REVIEW', input_manifest = '{"d10":"acc-run-11","d14":"run-2003","erp":"EXP-2"}'
   WHERE period_month = '2026-11-01' AND version_no = 1;
  SELECT submitted_by INTO v FROM finance.management_period WHERE period_month = '2026-11-01' AND version_no = 1;
  IF v <> '10000000-0000-0000-0000-000000000001' THEN RAISE EXCEPTION 'T3t FAIL: submitter %', v; END IF;
  PERFORM pg_temp.ok('T3t the Finance Officer submitting the close is recorded by the database');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000007');
  PERFORM pg_temp.expect_fail('T3u the close needs all three FR-D15-020 reconciliations',
    $q$UPDATE finance.management_period SET state = 'CLOSED', approval_request_id = 'd5000000-0000-0000-0000-0000000000d5'
       WHERE period_month = '2026-11-01' AND version_no = 1$q$, '23514', 'CHECKS_MISSING');
  INSERT INTO finance.period_check (tenant_id, period_month, version_no, check_code, our_total, source_total, difference, source_ref)
  VALUES ('00000000-0000-0000-0000-00000000000a','2026-11-01',1,'COMMISSION_VS_D14',1160,1160,0,'run-2003');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000001');
  PERFORM pg_temp.expect_fail('T3v the submitter cannot close the month (maker <> checker)',
    $q$UPDATE finance.management_period SET state = 'CLOSED', approval_request_id = 'd5000000-0000-0000-0000-0000000000d5'
       WHERE period_month = '2026-11-01' AND version_no = 1$q$, '42501', 'MAKER_CHECKER');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000007');
  UPDATE finance.management_period SET state = 'CLOSED', approval_request_id = 'd5000000-0000-0000-0000-0000000000d5'
   WHERE period_month = '2026-11-01' AND version_no = 1;
  PERFORM pg_temp.ok('T3w the CFO closes the month with the three reconciliations explained');
  PERFORM pg_temp.expect_fail('T3x a closed month is frozen (BRL-D15-002)',
    $q$UPDATE finance.management_period SET is_provisional = true, provisional_reason = 'x' WHERE period_month = '2026-11-01' AND version_no = 1$q$,
    '42501', 'IMMUTABLE_RECORD');
  PERFORM pg_temp.expect_fail('T3y a period version becomes RESTATED only when its restatement closes',
    $q$UPDATE finance.management_period SET state = 'RESTATED' WHERE period_month = '2026-11-01' AND version_no = 1$q$, '23514', 'ILLEGAL_TRANSITION');
  PERFORM pg_temp.expect_fail('T3z a restatement gives its reason',
    $q$INSERT INTO finance.management_period (tenant_id, period_month, version_no) VALUES ('00000000-0000-0000-0000-00000000000a','2026-11-01',2)$q$, '23514', 'new row for relation "management_period" violates check constraint "management_period_check"');
  INSERT INTO finance.board_pack (tenant_id, pack_id, version_no, period_month, period_version_no, document_id, maker_user_id)
  VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000003401',1,'2026-11-01',1,'d5000000-0000-0000-0000-0000000000d6',
          '10000000-0000-0000-0000-000000000007');
  PERFORM pg_temp.ok('T3aa a board pack is made from the closed month');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000009');
  PERFORM pg_temp.expect_fail('T3ab board commentary is written by a person (an AI draft is flagged, BRL-D15-006)',
    $q$INSERT INTO finance.board_pack_commentary (tenant_id, pack_id, version_no, section_code, commentary, ai_drafted)
       VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000003401',1,'PNL','Revenue up',true)$q$, '42501', 'NOT_A_PERSON');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000007');
  INSERT INTO finance.board_pack_commentary (tenant_id, pack_id, version_no, section_code, commentary, ai_drafted)
  VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000003401',1,'PNL','Revenue up on higher AUM',true);
  -- Restatement: version 2 opens with a reason, closes, and version 1 becomes RESTATED.
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000001');
  INSERT INTO finance.management_period (tenant_id, period_month, version_no, restatement_reason)
  VALUES ('00000000-0000-0000-0000-00000000000a','2026-11-01',2,'D10 reopened November for a late accrual');
  PERFORM pg_temp.expect_fail('T3ac a board pack is never made from an open month version',
    $q$INSERT INTO finance.board_pack (tenant_id, pack_id, version_no, period_month, period_version_no, document_id, maker_user_id)
       VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000003402',1,'2026-11-01',2,'d5000000-0000-0000-0000-0000000000d6',
               '10000000-0000-0000-0000-000000000001')$q$, '23514', 'PERIOD_NOT_CLOSED');
  INSERT INTO finance.period_check (tenant_id, period_month, version_no, check_code, our_total, source_total, difference, source_ref) VALUES
   ('00000000-0000-0000-0000-00000000000a','2026-11-01',2,'OPEX_VS_ERP',150000,150000,0,'EXP-2'),
   ('00000000-0000-0000-0000-00000000000a','2026-11-01',2,'REVENUE_VS_D10',805000,805000,0,'acc-run-11b'),
   ('00000000-0000-0000-0000-00000000000a','2026-11-01',2,'COMMISSION_VS_D14',1160,1160,0,'run-2003');
  UPDATE finance.management_period SET state = 'IN_REVIEW', input_manifest = '{"d10":"acc-run-11b"}' WHERE period_month = '2026-11-01' AND version_no = 2;
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000007');
  UPDATE finance.management_period SET state = 'CLOSED', approval_request_id = 'd5000000-0000-0000-0000-0000000000d7'
   WHERE period_month = '2026-11-01' AND version_no = 2;
  SELECT state INTO v_state FROM finance.management_period WHERE period_month = '2026-11-01' AND version_no = 1;
  IF v_state <> 'RESTATED' THEN RAISE EXCEPTION 'T3ad FAIL: %', v_state; END IF;
  PERFORM pg_temp.ok('T3ad closing the restatement moves version 1 to RESTATED; both versions stay visible (FR-D15-017)');
  PERFORM pg_temp.expect_fail('T3ae board commentary changes only while the pack is a draft',
    $q$UPDATE finance.board_pack SET status = 'PENDING_APPROVAL' WHERE pack_id = 'd5000000-0000-0000-0000-000000003401';
       UPDATE finance.board_pack_commentary SET commentary = 'edited' WHERE pack_id = 'd5000000-0000-0000-0000-000000003401'$q$, '23514', 'PARENT_FROZEN');
END $$;

DO $$
BEGIN
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000001');
  INSERT INTO finance.budget_version (tenant_id, budget_id, version_no, fiscal_year, name, maker_user_id)
  VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000003501',1,2027,'FY27 budget','10000000-0000-0000-0000-000000000001');
  INSERT INTO finance.budget_line (tenant_id, budget_id, version_no, line_no, cost_centre_code, account_code, period_month, amount)
  VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000003501',1,1,'CC-OPS','6100','2027-04-01',120000);
  UPDATE finance.budget_version SET status = 'PENDING_APPROVAL' WHERE budget_id = 'd5000000-0000-0000-0000-000000003501';
  PERFORM pg_temp.expect_fail('T3af the maker of a budget cannot approve it (BRL-D15-005)',
    $q$UPDATE finance.budget_version SET status = 'APPROVED', approval_request_id = 'd5000000-0000-0000-0000-0000000000d8'
       WHERE budget_id = 'd5000000-0000-0000-0000-000000003501'$q$, '42501', 'MAKER_CHECKER');
  PERFORM pg_temp.expect_fail('T3ag budget lines change only while the budget is a draft',
    $q$INSERT INTO finance.budget_line (tenant_id, budget_id, version_no, line_no, cost_centre_code, account_code, period_month, amount)
       VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000003501',1,2,'CC-OPS','6200','2027-04-01',1000)$q$, '23514', 'PARENT_FROZEN');
  INSERT INTO finance.forecast_version (tenant_id, forecast_id, version_no, name, forecast_kind, method, maker_user_id)
  VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000003601',1,'AUM forecast','AUM','DRIVER_BASED','10000000-0000-0000-0000-000000000001');
  PERFORM pg_temp.expect_fail('T3ah accuracy is recorded only for an approved forecast',
    $q$INSERT INTO finance.forecast_accuracy (tenant_id, forecast_id, version_no, period_month, driver_code, forecast_value, actual_value, error_value)
       VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000003601',1,'2026-11-01','AUM',100,98,-2)$q$, '23514', 'VERSION_NOT_USABLE');
  UPDATE finance.forecast_version SET status = 'PENDING_APPROVAL' WHERE forecast_id = 'd5000000-0000-0000-0000-000000003601';
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000007');
  UPDATE finance.forecast_version SET status = 'APPROVED', approval_request_id = 'd5000000-0000-0000-0000-0000000000d9'
   WHERE forecast_id = 'd5000000-0000-0000-0000-000000003601';
  PERFORM pg_temp.expect_fail('T3ai forecast error = actual - forecast (FR-D15-023)',
    $q$INSERT INTO finance.forecast_accuracy (tenant_id, forecast_id, version_no, period_month, driver_code, forecast_value, actual_value, error_value)
       VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000003601',1,'2026-11-01','AUM',100,98,2)$q$, '23514', 'new row for relation "forecast_accuracy" violates check constraint "forecast_accuracy_check"');
  INSERT INTO finance.forecast_accuracy (tenant_id, forecast_id, version_no, period_month, driver_code, forecast_value, actual_value, error_value)
  VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000003601',1,'2026-11-01','AUM',100,98,-2);
  PERFORM pg_temp.ok('T3aj forecast accuracy 98 - 100 = -2 is recorded for the approved forecast');
END $$;

-- =====================================================================
-- T4  Analytics: metrics, datasets, data quality, certification, access (DA-001 §4.22)
-- =====================================================================
DO $$
BEGIN
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000001');
  INSERT INTO analytics.metric_definition (tenant_id, metric_code, version_no, plain_definition, formula_sql, grain, owner_user_id, valid_period, maker_user_id)
  VALUES ('00000000-0000-0000-0000-00000000000a','net_sales',1,'Gross sales minus redemptions','select ...','day,scheme',
          '10000000-0000-0000-0000-000000000006','[2026-01-01,)','10000000-0000-0000-0000-000000000001');
  UPDATE analytics.metric_definition SET status = 'PENDING_APPROVAL' WHERE metric_code = 'net_sales';
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000007');
  PERFORM pg_temp.expect_fail('T4a a metric is certified by its business owner only (BRL-D16-007)',
    $q$UPDATE analytics.metric_definition SET status = 'APPROVED', approval_request_id = 'd5000000-0000-0000-0000-0000000000e1' WHERE metric_code = 'net_sales'$q$,
    '42501', 'NOT_THE_OWNER');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000006');
  UPDATE analytics.metric_definition SET status = 'APPROVED', approval_request_id = 'd5000000-0000-0000-0000-0000000000e1' WHERE metric_code = 'net_sales';
  PERFORM pg_temp.ok('T4b the business owner certifies the metric version (WF-042)');
  PERFORM pg_temp.expect_fail('T4c a certified metric version is never edited (BRL-D16-006)',
    $q$UPDATE analytics.metric_definition SET formula_sql = 'select 1' WHERE metric_code = 'net_sales'$q$, '42501', 'IMMUTABLE_RECORD');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000001');
  INSERT INTO analytics.metric_definition (tenant_id, metric_code, version_no, plain_definition, formula_sql, grain, owner_user_id, valid_period, maker_user_id)
  VALUES ('00000000-0000-0000-0000-00000000000a','net_sales',2,'Gross sales minus redemptions incl. switch-out','select ...','day,scheme',
          '10000000-0000-0000-0000-000000000006','[2026-06-01,)','10000000-0000-0000-0000-000000000001');
  UPDATE analytics.metric_definition SET status = 'PENDING_APPROVAL' WHERE metric_code = 'net_sales' AND version_no = 2;
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000006');
  PERFORM pg_temp.expect_fail('T4d two certified versions of a metric never overlap in time',
    $q$UPDATE analytics.metric_definition SET status = 'APPROVED', approval_request_id = 'd5000000-0000-0000-0000-0000000000e2'
       WHERE metric_code = 'net_sales' AND version_no = 2$q$, '23P01', 'conflicting key value violates exclusion constraint "metric_definition_certified_excl"');
  -- Dataset, rules, results.
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000001');
  INSERT INTO analytics.dataset (tenant_id, dataset_code, version_no, description, owner_user_id, classification, retention_class_code, maker_user_id)
  VALUES ('00000000-0000-0000-0000-00000000000a','curated.daily_flows',1,'Daily flows','10000000-0000-0000-0000-000000000006','INTERNAL','LONG',
          '10000000-0000-0000-0000-000000000001'),
         ('00000000-0000-0000-0000-00000000000a','curated.other',1,'Other','10000000-0000-0000-0000-000000000006','INTERNAL','LONG',
          '10000000-0000-0000-0000-000000000001');
  INSERT INTO analytics.dq_rule (tenant_id, rule_code, version_no, dataset_code, severity, rule_definition, description, maker_user_id)
  VALUES ('00000000-0000-0000-0000-00000000000a','FLOWS_COMPLETE',1,'curated.daily_flows','BLOCKING','{"check":"row_count>0"}','rows present',
          '10000000-0000-0000-0000-000000000001');
  PERFORM pg_temp.expect_fail('T4e a DQ result cites an approved rule version',
    $q$INSERT INTO analytics.dq_result (tenant_id, business_date, rule_code, rule_version_no, dataset_code, outcome, checked_count, failed_count)
       VALUES ('00000000-0000-0000-0000-00000000000a','2026-12-01','FLOWS_COMPLETE',1,'curated.daily_flows','PASS',10,0)$q$, '23514', 'VERSION_NOT_USABLE');
  UPDATE analytics.dq_rule SET status = 'PENDING_APPROVAL';
  UPDATE analytics.dataset SET status = 'PENDING_APPROVAL' WHERE dataset_code = 'curated.daily_flows';
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000006');
  UPDATE analytics.dq_rule SET status = 'APPROVED', approval_request_id = 'd5000000-0000-0000-0000-0000000000e3';
  PERFORM pg_temp.expect_fail('T4f a DQ result is for the rule''s own dataset',
    $q$INSERT INTO analytics.dq_result (tenant_id, business_date, rule_code, rule_version_no, dataset_code, outcome, checked_count, failed_count)
       VALUES ('00000000-0000-0000-0000-00000000000a','2026-12-01','FLOWS_COMPLETE',1,'curated.other','PASS',10,0)$q$, '23503', 'insert or update on table "dq_result_2026" violates foreign key constraint "dq_result_tenant_id_rule_code_rule_version_no_dataset_code_fkey"');
  PERFORM pg_temp.expect_fail('T4g a PASS has no failed rows',
    $q$INSERT INTO analytics.dq_result (tenant_id, business_date, rule_code, rule_version_no, dataset_code, outcome, checked_count, failed_count)
       VALUES ('00000000-0000-0000-0000-00000000000a','2026-12-01','FLOWS_COMPLETE',1,'curated.daily_flows','PASS',10,1)$q$, '23514', 'new row for relation "dq_result_2026" violates check constraint "dq_result_check1"');
  INSERT INTO analytics.dq_result (tenant_id, business_date, result_id, rule_code, rule_version_no, dataset_code, outcome, checked_count, failed_count)
  VALUES ('00000000-0000-0000-0000-00000000000a','2026-12-01','d5000000-0000-0000-0000-000000004001','FLOWS_COMPLETE',1,'curated.daily_flows','FAIL',0,0);
  INSERT INTO analytics.dataset_certification (tenant_id, dataset_code, business_date)
  VALUES ('00000000-0000-0000-0000-00000000000a','curated.daily_flows','2026-12-01');
  PERFORM pg_temp.expect_fail('T4h a dataset is certified only with an approved register entry',
    $q$UPDATE analytics.dataset_certification SET state = 'CERTIFIED' WHERE dataset_code = 'curated.daily_flows'$q$, '23514', 'DATASET_NOT_APPROVED');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000007');
  UPDATE analytics.dataset SET status = 'APPROVED', approval_request_id = 'd5000000-0000-0000-0000-0000000000e4' WHERE dataset_code = 'curated.daily_flows';
  PERFORM pg_temp.expect_fail('T4i a blocking DQ failure without an accepted exception keeps the dataset uncertified (BRL-D16-008)',
    $q$UPDATE analytics.dataset_certification SET state = 'CERTIFIED' WHERE dataset_code = 'curated.daily_flows'$q$, '23514', 'DQ_BLOCKING');
END $$;

DO $$
DECLARE n int;
BEGIN
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000009');
  INSERT INTO analytics.dq_result (tenant_id, business_date, result_id, rule_code, rule_version_no, dataset_code, outcome, checked_count, failed_count)
  VALUES ('00000000-0000-0000-0000-00000000000a','2026-11-30','d5000000-0000-0000-0000-000000004002','FLOWS_COMPLETE',1,'curated.daily_flows','PASS',5,0);
  PERFORM pg_temp.expect_fail('T4j an exception is raised only for a failed result',
    $q$INSERT INTO analytics.dq_exception (tenant_id, business_date, result_id, owner_user_id)
       VALUES ('00000000-0000-0000-0000-00000000000a','2026-11-30','d5000000-0000-0000-0000-000000004002','10000000-0000-0000-0000-000000000006')$q$,
    '23514', 'NOT_A_FAILURE');
  INSERT INTO analytics.dq_exception (tenant_id, exception_id, business_date, result_id, owner_user_id)
  VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000004101','2026-12-01','d5000000-0000-0000-0000-000000004001',
          '10000000-0000-0000-0000-000000000006');
  PERFORM pg_temp.expect_fail('T4k a steward''s acceptance of an exception is a person''s decision',
    $q$UPDATE analytics.dq_exception SET state = 'ACCEPTED', decision_note = 'holiday: no flows' WHERE exception_id = 'd5000000-0000-0000-0000-000000004101'$q$,
    '42501', 'NOT_A_CHECKER');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000006');
  UPDATE analytics.dq_exception SET state = 'ACCEPTED', decision_note = 'market holiday: no flows expected' WHERE exception_id = 'd5000000-0000-0000-0000-000000004101';
  UPDATE analytics.dataset_certification SET state = 'CERTIFIED', state_reason = 'blocking failure accepted' WHERE dataset_code = 'curated.daily_flows';
  PERFORM pg_temp.ok('T4l with the exception accepted by a steward, the dataset is certified for the date');
  PERFORM set_config('app.transition_cause', 'CREATE', true);   -- the caller's own cause
  INSERT INTO analytics.dq_result (tenant_id, business_date, rule_code, rule_version_no, dataset_code, outcome, checked_count, failed_count)
  VALUES ('00000000-0000-0000-0000-00000000000a','2026-12-01','FLOWS_COMPLETE',1,'curated.daily_flows','FAIL',10,3);
  SELECT count(*) INTO n FROM analytics.dataset_certification WHERE dataset_code = 'curated.daily_flows' AND business_date = '2026-12-01' AND state = 'UNCERTIFIED';
  IF n <> 1 THEN RAISE EXCEPTION 'T4l2 FAIL'; END IF;
  PERFORM pg_temp.ok('T4l2 a later failure of a blocking rule withdraws the day''s certification at once (FR-D16-024)');
  IF current_setting('app.transition_cause', true) IS DISTINCT FROM 'CREATE' THEN
    RAISE EXCEPTION 'T4l3 FAIL: transition cause is now %', current_setting('app.transition_cause', true);
  END IF;
  PERFORM set_config('app.transition_cause', '', true);
  PERFORM pg_temp.ok('T4l3 the withdrawal leaves the caller''s transition cause as it was (review STEP-16e round 3, finding 3)');
  SELECT count(*) INTO n FROM ONLY analytics.dq_result_2026 WHERE result_id IN ('d5000000-0000-0000-0000-000000004001','d5000000-0000-0000-0000-000000004002');
  IF n <> 2 THEN RAISE EXCEPTION 'T4m FAIL: % rows in the 2026 partition', n; END IF;
  PERFORM pg_temp.ok('T4m DQ results land in their yearly partition (DA-001 §6.1)');
  -- Access requests.
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000001');
  INSERT INTO analytics.access_request (tenant_id, request_id, dataset_code, purpose, expires_on)
  VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000004201','curated.daily_flows','month-end analysis','2027-03-31');
  PERFORM pg_temp.expect_fail('T4n the requester cannot approve their own access',
    $q$UPDATE analytics.access_request SET state = 'APPROVED', approval_request_id = 'd5000000-0000-0000-0000-0000000000e5'
       WHERE request_id = 'd5000000-0000-0000-0000-000000004201'$q$, '42501', 'MAKER_CHECKER');
  PERFORM pg_temp.expect_fail('T4o what is asked never changes',
    $q$UPDATE analytics.access_request SET expires_on = '2030-01-01' WHERE request_id = 'd5000000-0000-0000-0000-000000004201'$q$, '42501', 'IMMUTABLE_RECORD');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000006');
  PERFORM pg_temp.expect_fail('T4p only the requester withdraws a request',
    $q$UPDATE analytics.access_request SET state = 'WITHDRAWN' WHERE request_id = 'd5000000-0000-0000-0000-000000004201'$q$, '42501', 'NOT_THE_REQUESTER');
  UPDATE analytics.access_request SET state = 'APPROVED', approval_request_id = 'd5000000-0000-0000-0000-0000000000e5'
   WHERE request_id = 'd5000000-0000-0000-0000-000000004201';
  PERFORM pg_temp.expect_fail('T4q a grant expires only from its expiry date',
    $q$UPDATE analytics.access_request SET state = 'EXPIRED' WHERE request_id = 'd5000000-0000-0000-0000-000000004201'$q$, '23514', 'NOT_EXPIRED');
  INSERT INTO analytics.pipeline_run (tenant_id, run_id, pipeline_code, business_date, started_at, finished_at, outcome)
  VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000004301','flows_daily','2026-12-01',now() - interval '5 minutes',now(),'SUCCEEDED');
  PERFORM pg_temp.expect_fail('T4r the pipeline run log is insert-only',
    $q$UPDATE analytics.pipeline_run SET outcome = 'FAILED', error_summary = 'x' WHERE run_id = 'd5000000-0000-0000-0000-000000004301'$q$, '42501', 'permission denied for table pipeline_run');
END $$;

-- =====================================================================
-- T5  AI: delivered definitions, agents, kill switch, tool calls, proposals (DA-001 §4.23)
-- =====================================================================
DO $$
BEGIN
  -- Suite, model, prompt and tools (approved), assistant delivered.
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000005');
  PERFORM pg_temp.expect_fail('T5a evaluation suites use synthetic data only (GOV-003 §5)',
    $q$INSERT INTO ai.evaluation_suite (tenant_id, suite_id, version_no, name, golden_set_ref, gate_definition, gate_codes, synthetic_only, maker_user_id)
       VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000005001',1,'x','gs','{}',ARRAY['GOLDEN_SET'],false,'10000000-0000-0000-0000-000000000005')$q$,
    '23514', 'new row for relation "evaluation_suite" violates check constraint "evaluation_suite_synthetic_only_check"');
  INSERT INTO ai.evaluation_suite (tenant_id, suite_id, version_no, name, golden_set_ref, gate_definition, gate_codes, maker_user_id)
  VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000005001',1,'Recon assistant gates','gs-recon-1',
          '{"gates":["GOLDEN_SET","LEAKAGE"]}',ARRAY['GOLDEN_SET','LEAKAGE'],'10000000-0000-0000-0000-000000000005');
  INSERT INTO ai.model_registry (tenant_id, model_ref, version_no, model_kind, provider_ref, purpose, maker_user_id)
  VALUES ('00000000-0000-0000-0000-00000000000a','llm-main',1,'LLM','Confirm with provider','Assistant answers','10000000-0000-0000-0000-000000000005');
  PERFORM pg_temp.expect_fail('T5b an ML model needs training-data and feature documentation (FR-D17-013)',
    $q$INSERT INTO ai.model_registry (tenant_id, model_ref, version_no, model_kind, provider_ref, purpose, maker_user_id)
       VALUES ('00000000-0000-0000-0000-00000000000a','churn',1,'ML','in-house','churn score','10000000-0000-0000-0000-000000000005')$q$, '23514', 'new row for relation "model_registry" violates check constraint "model_registry_check"');
  UPDATE ai.evaluation_suite SET status = 'PENDING_APPROVAL';
  UPDATE ai.model_registry SET status = 'PENDING_APPROVAL';
  PERFORM pg_temp.expect_fail('T5c a model is validated by someone other than its developer (BRL-D17-010)',
    $q$UPDATE ai.model_registry SET status = 'APPROVED', validation_report_ref = 'val-1', approval_request_id = 'd5000000-0000-0000-0000-0000000000f1'$q$,
    '42501', 'MAKER_CHECKER');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000004');
  PERFORM pg_temp.expect_fail('T5d an approved model has its validation report',
    $q$UPDATE ai.model_registry SET status = 'APPROVED', approval_request_id = 'd5000000-0000-0000-0000-0000000000f1'$q$, '23514', 'new row for relation "model_registry" violates check constraint "model_registry_check1"');
END $$;

DO $$
BEGIN
  -- (The validation report is part of the version; a new version carries it.)
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000005');
  INSERT INTO ai.model_registry (tenant_id, model_ref, version_no, model_kind, provider_ref, purpose, validation_report_ref,
                                 training_data_doc_ref, feature_doc_ref, maker_user_id)
  VALUES ('00000000-0000-0000-0000-00000000000a','llm-main',2,'LLM','Confirm with provider','Assistant answers','val-2',NULL,NULL,
          '10000000-0000-0000-0000-000000000005'),
         ('00000000-0000-0000-0000-00000000000a','anomaly-flows',1,'ML','in-house','Flow anomalies','val-3','td-1','fd-1',
          '10000000-0000-0000-0000-000000000005');
  UPDATE ai.model_registry SET status = 'PENDING_APPROVAL' WHERE (model_ref, version_no) = ('llm-main', 2);
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000004');
  UPDATE ai.model_registry SET status = 'APPROVED', approval_request_id = 'd5000000-0000-0000-0000-0000000000f1' WHERE (model_ref, version_no) = ('llm-main', 2);
  UPDATE ai.evaluation_suite SET status = 'APPROVED', approval_request_id = 'd5000000-0000-0000-0000-0000000000f2';
  -- Delivered with a release by the release worker (service identity), approved by people.
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000009');
  INSERT INTO ai.prompt_version (tenant_id, prompt_code, version_no, template, release_ref, content_hash)
  VALUES ('00000000-0000-0000-0000-00000000000a','RECON_PROMPT',1,'You explain breaks...','R-2026.12',decode(repeat('a1', 32), 'hex'));
  PERFORM pg_temp.expect_fail('T5e a tool may only read, draft or propose (BRL-D17-001)',
    $q$INSERT INTO ai.tool (tenant_id, tool_name, version_no, owning_module, access_kind, description, input_schema_ref, output_schema_ref, release_ref, content_hash)
       VALUES ('00000000-0000-0000-0000-00000000000a','post_journal',1,'D10','EXECUTE','posts','in','out','R-2026.12',decode(repeat('a2', 32), 'hex'))$q$, '23514', 'new row for relation "tool" violates check constraint "tool_access_kind_check"');
  INSERT INTO ai.tool (tenant_id, tool_name, version_no, owning_module, access_kind, description, input_schema_ref, output_schema_ref, release_ref, content_hash)
  VALUES ('00000000-0000-0000-0000-00000000000a','get_breaks',1,'D12','READ','List breaks','in','out','R-2026.12',decode(repeat('a3', 32), 'hex')),
         ('00000000-0000-0000-0000-00000000000a','propose_match',1,'D12','PROPOSE','Propose a match','in','out','R-2026.12',decode(repeat('a4', 32), 'hex')),
         ('00000000-0000-0000-0000-00000000000a','get_secret_stuff',1,'D12','READ','Not approved','in','out','R-2026.12',decode(repeat('a5', 32), 'hex'));
  INSERT INTO ai.assistant_version (tenant_id, assistant_code, version_no, purpose, business_owner_department, model_ref, model_version_no, prompt_code,
                                    prompt_version_no, allowed_tools, risk_tier, output_schema_ref, data_access_policy, failure_strategy,
                                    human_approval_policy, suite_id, suite_version_no, release_ref, content_hash)
  VALUES ('00000000-0000-0000-0000-00000000000a','RECON_ASSISTANT',1,'Explain breaks','DEP-06','llm-main',2,'RECON_PROMPT',1,
          ARRAY['get_breaks','propose_match'],'MEDIUM','out-1','own scope','refuse','analyst accepts',
          'd5000000-0000-0000-0000-000000005001',1,'R-2026.12',decode(repeat('a6', 32), 'hex')),
         ('00000000-0000-0000-0000-00000000000a','OTHER_ASSISTANT',1,'Uses an unapproved tool','DEP-06','llm-main',2,'RECON_PROMPT',1,
          ARRAY['get_secret_stuff'],'LOW','out-1','own scope','refuse','none',
          'd5000000-0000-0000-0000-000000005001',1,'R-2026.12',decode(repeat('a7', 32), 'hex'));
  PERFORM pg_temp.expect_fail('T5f delivered content never changes (DM-15)',
    $q$UPDATE ai.assistant_version SET allowed_tools = ARRAY['get_breaks','post_journal'] WHERE assistant_code = 'RECON_ASSISTANT'$q$, '42501', 'IMMUTABLE_RECORD');
  UPDATE ai.prompt_version SET status = 'PENDING_APPROVAL';
  UPDATE ai.tool SET status = 'PENDING_APPROVAL' WHERE tool_name IN ('get_breaks','propose_match');
  UPDATE ai.assistant_version SET status = 'PENDING_APPROVAL';
  PERFORM pg_temp.expect_fail('T5g a delivered version is approved by a person, never a service identity',
    $q$UPDATE ai.prompt_version SET status = 'APPROVED', approval_request_id = 'd5000000-0000-0000-0000-0000000000f3'$q$, '42501', 'NOT_A_CHECKER');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000004');
  UPDATE ai.prompt_version SET status = 'APPROVED', approval_request_id = 'd5000000-0000-0000-0000-0000000000f3';
  UPDATE ai.tool SET status = 'APPROVED', approval_request_id = 'd5000000-0000-0000-0000-0000000000f4' WHERE tool_name IN ('get_breaks','propose_match');
  PERFORM pg_temp.expect_fail('T5h an assistant is approved only after an evaluation run with every gate passed (FR-D17-020)',
    $q$UPDATE ai.assistant_version SET status = 'APPROVED', approval_request_id = 'd5000000-0000-0000-0000-0000000000f5' WHERE assistant_code = 'RECON_ASSISTANT'$q$,
    '23514', 'GATES_NOT_PASSED');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000009');
  INSERT INTO ai.evaluation_result (tenant_id, eval_run_id, suite_id, suite_version_no, subject_kind, assistant_code, assistant_version_no, gate_code, passed, evidence_ref)
  VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000005101','d5000000-0000-0000-0000-000000005001',1,'ASSISTANT','RECON_ASSISTANT',1,'GOLDEN_SET',true,'ev-1'),
         ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000005101','d5000000-0000-0000-0000-000000005001',1,'ASSISTANT','RECON_ASSISTANT',1,'LEAKAGE',false,'ev-2');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000004');
  PERFORM pg_temp.expect_fail('T5i an evaluation run with a failed gate does not count',
    $q$UPDATE ai.assistant_version SET status = 'APPROVED', approval_request_id = 'd5000000-0000-0000-0000-0000000000f5' WHERE assistant_code = 'RECON_ASSISTANT'$q$,
    '23514', 'GATES_NOT_PASSED');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000009');
  INSERT INTO ai.evaluation_result (tenant_id, eval_run_id, suite_id, suite_version_no, subject_kind, assistant_code, assistant_version_no, gate_code, passed, evidence_ref)
  VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000005104','d5000000-0000-0000-0000-000000005001',1,'ASSISTANT','RECON_ASSISTANT',1,'GOLDEN_SET',true,'ev-0');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000004');
  PERFORM pg_temp.expect_fail('T5i2 an evaluation run must cover every gate of the suite, not only pass the gates it recorded',
    $q$UPDATE ai.assistant_version SET status = 'APPROVED', approval_request_id = 'd5000000-0000-0000-0000-0000000000f5' WHERE assistant_code = 'RECON_ASSISTANT'$q$,
    '23514', 'GATES_NOT_PASSED');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000009');
  INSERT INTO ai.evaluation_result (tenant_id, eval_run_id, suite_id, suite_version_no, subject_kind, assistant_code, assistant_version_no, gate_code, passed, evidence_ref)
  VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000005102','d5000000-0000-0000-0000-000000005001',1,'ASSISTANT','RECON_ASSISTANT',1,'GOLDEN_SET',true,'ev-3'),
         ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000005102','d5000000-0000-0000-0000-000000005001',1,'ASSISTANT','RECON_ASSISTANT',1,'LEAKAGE',true,'ev-4'),
         ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000005103','d5000000-0000-0000-0000-000000005001',1,'ASSISTANT','OTHER_ASSISTANT',1,'GOLDEN_SET',true,'ev-5');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000004');
  UPDATE ai.assistant_version SET status = 'APPROVED', approval_request_id = 'd5000000-0000-0000-0000-0000000000f5' WHERE assistant_code = 'RECON_ASSISTANT';
  PERFORM pg_temp.ok('T5j with prompt, tools and model approved and every gate passed, the assistant version is approved (WF-043)');
  PERFORM pg_temp.expect_fail('T5k an assistant whose tool has no approved version is not approved',
    $q$UPDATE ai.assistant_version SET status = 'APPROVED', approval_request_id = 'd5000000-0000-0000-0000-0000000000f6' WHERE assistant_code = 'OTHER_ASSISTANT'$q$,
    '23514', 'TOOL_NOT_APPROVED');
END $$;

DO $$
DECLARE n int;
BEGIN
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000005');
  PERFORM pg_temp.expect_fail('T5l an agent runs under a service identity, never a person''s (FR-D17-024)',
    $q$INSERT INTO ai.agent (tenant_id, agent_code, service_user_id, assistant_code, assistant_version_no)
       VALUES ('00000000-0000-0000-0000-00000000000a','RECON_AGENT','10000000-0000-0000-0000-000000000001','RECON_ASSISTANT',1)$q$, '23514', 'NOT_A_SERVICE_IDENTITY');
  INSERT INTO ai.agent (tenant_id, agent_code, service_user_id, assistant_code, assistant_version_no)
  VALUES ('00000000-0000-0000-0000-00000000000a','RECON_AGENT','10000000-0000-0000-0000-000000000009','RECON_ASSISTANT',1);
  PERFORM pg_temp.expect_fail('T5m switching on an agent needs an approval request (WF-043)',
    $q$UPDATE ai.agent SET status = 'APPROVED' WHERE agent_code = 'RECON_AGENT'$q$, '23514', 'NO_APPROVAL');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000009');
  PERFORM pg_temp.expect_fail('T5n an agent never switches itself on',
    $q$UPDATE ai.agent SET status = 'APPROVED', approval_request_id = 'd5000000-0000-0000-0000-0000000000f7' WHERE agent_code = 'RECON_AGENT'$q$,
    '42501', 'NOT_A_PERSON');
  PERFORM pg_temp.expect_fail('T5o a session needs an ACTIVE agent (BRL-D17-005)',
    $q$INSERT INTO ai.session (tenant_id, agent_code, assistant_version_no, user_id, channel)
       VALUES ('00000000-0000-0000-0000-00000000000a','RECON_AGENT',1,'10000000-0000-0000-0000-000000000005','WORKSPACE')$q$, '23514', 'AGENT_NOT_ACTIVE');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000005');
  UPDATE ai.agent SET status = 'APPROVED', approval_request_id = 'd5000000-0000-0000-0000-0000000000f7' WHERE agent_code = 'RECON_AGENT';
  UPDATE ai.agent SET status = 'ACTIVE' WHERE agent_code = 'RECON_AGENT';
  PERFORM pg_temp.expect_fail('T5p an active agent keeps its assistant version',
    $q$UPDATE ai.agent SET assistant_version_no = 2 WHERE agent_code = 'RECON_AGENT'$q$, '42501', 'IMMUTABLE_RECORD');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000002');
  PERFORM pg_temp.expect_fail('T5p2 a session is opened only by the agent''s own service identity',
    $q$INSERT INTO ai.session (tenant_id, agent_code, assistant_version_no, user_id, channel)
       VALUES ('00000000-0000-0000-0000-00000000000a','RECON_AGENT',1,'10000000-0000-0000-0000-000000000002','WORKSPACE')$q$, '42501', 'NOT_THE_AGENT');
  -- The AI role opens a session, writes messages and records tool calls.
  SET LOCAL ROLE amc_ai_agent;          -- session user is the migration owner, so this is allowed
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000009');
  PERFORM pg_temp.expect_fail('T5p3 a session runs on behalf of an active human user (user 0003 is disabled)',
    $q$INSERT INTO ai.session (tenant_id, agent_code, assistant_version_no, user_id, channel)
       VALUES ('00000000-0000-0000-0000-00000000000a','RECON_AGENT',1,'10000000-0000-0000-0000-000000000003','WORKSPACE')$q$, '42501', 'NOT_A_PERSON');
  INSERT INTO ai.session (tenant_id, session_id, agent_code, assistant_version_no, user_id, channel)
  VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000005201','RECON_AGENT',99,'10000000-0000-0000-0000-000000000005','WORKSPACE');
  INSERT INTO ai.message (tenant_id, session_id, message_seq, role, content, content_hash, pii_masked) VALUES
   ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000005201',7,'USER','Why is break 12 open?',decode(repeat('b1', 32), 'hex'),true),
   ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000005201',7,'ASSISTANT','Custodian holds 10 more units.',decode(repeat('b2', 32), 'hex'),true);
  SELECT count(*) INTO n FROM ai.message WHERE session_id = 'd5000000-0000-0000-0000-000000005201' AND message_seq IN (1, 2);
  IF n <> 2 THEN RAISE EXCEPTION 'T5q FAIL: % messages numbered 1 and 2', n; END IF;
  SELECT assistant_version_no INTO n FROM ai.session WHERE session_id = 'd5000000-0000-0000-0000-000000005201';
  IF n <> 1 THEN RAISE EXCEPTION 'T5q FAIL: session runs version %', n; END IF;
  PERFORM pg_temp.ok('T5q the AI role records a session (version set by the database) and messages numbered 1, 2 by the database');
  INSERT INTO ai.tool_call_log (tenant_id, session_id, agent_code, on_behalf_of_user_id, tool_name, tool_version_no, input_payload, outcome)
  VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000005201','RECON_AGENT','10000000-0000-0000-0000-000000000005',
          'get_breaks',1,'{"recon_run":"r1"}','OK');
  PERFORM pg_temp.ok('T5r an allowed, approved tool of an active agent is called and logged');
  PERFORM pg_temp.expect_fail('T5s a tool not on the assistant''s list is refused as OK (record it as DENIED)',
    $q$INSERT INTO ai.tool_call_log (tenant_id, session_id, agent_code, on_behalf_of_user_id, tool_name, tool_version_no, input_payload, outcome)
       VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000005201','RECON_AGENT','10000000-0000-0000-0000-000000000005',
               'get_secret_stuff',1,'{}','OK')$q$, '42501', 'TOOL_NOT_ALLOWED');
  INSERT INTO ai.tool_call_log (tenant_id, session_id, agent_code, on_behalf_of_user_id, tool_name, input_payload, outcome)
  VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000005201','RECON_AGENT','10000000-0000-0000-0000-000000000005',
          'get_secret_stuff','{}','DENIED');
  PERFORM pg_temp.ok('T5t a denied call is always recorded');
  PERFORM pg_temp.expect_fail('T5u a tool call carries its session''s user',
    $q$INSERT INTO ai.tool_call_log (tenant_id, session_id, agent_code, on_behalf_of_user_id, tool_name, tool_version_no, input_payload, outcome)
       VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000005201','RECON_AGENT','10000000-0000-0000-0000-000000000002',
               'get_breaks',1,'{}','OK')$q$, '23514', 'WRONG_SESSION');
  PERFORM pg_temp.expect_fail('T5v the AI role cannot change an agent',
    $q$UPDATE ai.agent SET status = 'SUSPENDED', status_reason = 'x' WHERE agent_code = 'RECON_AGENT'$q$, '42501', 'permission denied for table agent');
  INSERT INTO ai.proposal (tenant_id, proposal_id, agent_code, proposal_type, target_module, payload, session_id, target_workflow, evidence_refs, expires_at)
  VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000005301','RECON_AGENT','MATCH','D12','{"break":"12"}',
          'd5000000-0000-0000-0000-000000005201','WF-015',ARRAY['tool_call:get_breaks'],now() + interval '1 day'),
         ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000005302','RECON_AGENT','MATCH','D12','{"break":"13"}',
          'd5000000-0000-0000-0000-000000005201','WF-015',ARRAY['tool_call:get_breaks'],now() + interval '1 day');
  PERFORM pg_temp.ok('T5w the agent''s own service identity raises proposals with target workflow, evidence and expiry (FR-D17-016)');
  SET LOCAL ROLE amc_app;
  SELECT count(*) INTO n FROM ONLY ai.tool_call_log_2026_12 WHERE session_id = 'd5000000-0000-0000-0000-000000005201';
  IF n <> 2 THEN RAISE EXCEPTION 'T5x FAIL: % calls in the December partition', n; END IF;
  PERFORM pg_temp.ok('T5x tool calls land in their monthly partition (DA-001 §6.1)');
END $$;

DO $$
BEGIN
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000005');
  PERFORM pg_temp.expect_fail('T5y a proposal is raised only by the agent''s own service identity',
    $q$INSERT INTO ai.proposal (tenant_id, agent_code, proposal_type, target_module, payload, target_workflow, evidence_refs, expires_at)
       VALUES ('00000000-0000-0000-0000-00000000000a','RECON_AGENT','MATCH','D12','{}','WF-015',ARRAY['x'],now() + interval '1 day')$q$, '42501', 'NOT_THE_AGENT');
  PERFORM pg_temp.expect_fail('T5z an edited acceptance names what the person changed (FR-D17-027)',
    $q$UPDATE ai.proposal SET status = 'ACCEPTED', edited = true WHERE proposal_id = 'd5000000-0000-0000-0000-000000005301'$q$, '23514', 'new row for relation "proposal" violates check constraint "proposal_edited_ck"');
  PERFORM pg_temp.expect_fail('T5aa a rejection gives a note',
    $q$UPDATE ai.proposal SET status = 'REJECTED' WHERE proposal_id = 'd5000000-0000-0000-0000-000000005301'$q$, '23514', 'new row for relation "proposal" violates check constraint "proposal_reject_note_ck"');
  PERFORM pg_temp.expect_fail('T5ab a proposal expires only after its expiry time',
    $q$UPDATE ai.proposal SET status = 'EXPIRED' WHERE proposal_id = 'd5000000-0000-0000-0000-000000005301'$q$, '23514', 'NOT_EXPIRED');
  UPDATE ai.proposal SET status = 'ACCEPTED', edited = true, changed_fields = ARRAY['payload.break'], decision_note = 'matched to break 12a'
   WHERE proposal_id = 'd5000000-0000-0000-0000-000000005301';
  PERFORM pg_temp.ok('T5ac a person accepts an edited proposal; the record shows what changed (FR-D17-016, -027)');
  PERFORM pg_temp.expect_fail('T5ad what the AI proposed never changes',
    $q$UPDATE ai.proposal SET payload = '{"break":"99"}' WHERE proposal_id = 'd5000000-0000-0000-0000-000000005302'$q$, '42501', 'IMMUTABLE_RECORD');
  -- Kill switch.
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000009');
  PERFORM pg_temp.expect_fail('T5ae the kill switch is engaged by a person',
    $q$INSERT INTO ai.kill_switch (tenant_id, scope, reason) VALUES ('00000000-0000-0000-0000-00000000000a','ALL','drift')$q$, '42501', 'NOT_A_PERSON');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000004');
  INSERT INTO ai.kill_switch (tenant_id, kill_switch_id, scope, reason)
  VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000005401','ALL','suspected prompt injection');
  PERFORM pg_temp.expect_fail('T5af one engaged switch per scope',
    $q$INSERT INTO ai.kill_switch (tenant_id, scope, reason) VALUES ('00000000-0000-0000-0000-00000000000a','ALL','again')$q$, '23505', 'duplicate key value violates unique constraint "kill_switch_one_engaged_ux"');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000009');
  PERFORM pg_temp.expect_fail('T5ag with the kill switch engaged no tool call is recorded as OK (FR-D17-017)',
    $q$INSERT INTO ai.tool_call_log (tenant_id, session_id, agent_code, on_behalf_of_user_id, tool_name, tool_version_no, input_payload, outcome)
       VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000005201','RECON_AGENT','10000000-0000-0000-0000-000000000005',
               'get_breaks',1,'{}','OK')$q$, '42501', 'KILL_SWITCH_ENGAGED');
  PERFORM pg_temp.expect_fail('T5ag2 with the kill switch engaged no session is opened (FR-D17-017)',
    $q$INSERT INTO ai.session (tenant_id, agent_code, assistant_version_no, user_id, channel)
       VALUES ('00000000-0000-0000-0000-00000000000a','RECON_AGENT',1,'10000000-0000-0000-0000-000000000005','WORKSPACE')$q$, '42501', 'KILL_SWITCH_ENGAGED');
  PERFORM pg_temp.expect_fail('T5ag3 with the kill switch engaged no message is recorded',
    $q$INSERT INTO ai.message (tenant_id, session_id, message_seq, role, content, content_hash, pii_masked)
       VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000005201',1,'ASSISTANT','x',decode(repeat('b3', 32), 'hex'),true)$q$,
    '42501', 'KILL_SWITCH_ENGAGED');
  PERFORM pg_temp.expect_fail('T5ag4 with the kill switch engaged no proposal is raised',
    $q$INSERT INTO ai.proposal (tenant_id, agent_code, proposal_type, target_module, payload, session_id, target_workflow, evidence_refs, expires_at)
       VALUES ('00000000-0000-0000-0000-00000000000a','RECON_AGENT','MATCH','D12','{}','d5000000-0000-0000-0000-000000005201','WF-015',ARRAY['x'],
               now() + interval '1 day')$q$, '42501', 'KILL_SWITCH_ENGAGED');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000004');
  PERFORM pg_temp.expect_fail('T5ah the person who engaged the switch cannot release it (D-75)',
    $q$UPDATE ai.kill_switch SET state = 'RELEASED', release_request_id = 'd5000000-0000-0000-0000-0000000000f8'
       WHERE kill_switch_id = 'd5000000-0000-0000-0000-000000005401'$q$, '42501', 'MAKER_CHECKER');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000005');
  PERFORM pg_temp.expect_fail('T5ai release goes through WF-043 (an approval request)',
    $q$UPDATE ai.kill_switch SET state = 'RELEASED' WHERE kill_switch_id = 'd5000000-0000-0000-0000-000000005401'$q$, '23514', 'new row for relation "kill_switch" violates check constraint "kill_switch_check2"');
  UPDATE ai.kill_switch SET state = 'RELEASED', release_request_id = 'd5000000-0000-0000-0000-0000000000f8'
   WHERE kill_switch_id = 'd5000000-0000-0000-0000-000000005401';
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000009');
  INSERT INTO ai.tool_call_log (tenant_id, session_id, agent_code, on_behalf_of_user_id, tool_name, tool_version_no, input_payload, outcome)
  VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000005201','RECON_AGENT','10000000-0000-0000-0000-000000000005',
          'get_breaks',1,'{}','OK');
  PERFORM pg_temp.ok('T5aj after a second person released the switch, tool calls are recorded as OK again');
  PERFORM pg_temp.expect_fail('T5aj2 an agent whose assistant version is no longer approved does not run (BRL-D17-005)',
    $q$UPDATE ai.assistant_version SET status = 'RETIRED' WHERE assistant_code = 'RECON_ASSISTANT';
       INSERT INTO ai.tool_call_log (tenant_id, session_id, agent_code, on_behalf_of_user_id, tool_name, tool_version_no, input_payload, outcome)
       VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000005201','RECON_AGENT','10000000-0000-0000-0000-000000000005',
               'get_breaks',1,'{}','OK')$q$, '23514', 'VERSION_NOT_APPROVED');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000005');
  INSERT INTO ai.corpus_document (tenant_id, corpus_document_id, version_no, title, source, source_url, extracted_at, is_public_regulatory, content_hash, maker_user_id)
  VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000005501',1,'Master circular','SEBI','https://www.sebi.gov.in/x',
          now(),true,decode(repeat('c1', 32), 'hex'),'10000000-0000-0000-0000-000000000005');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000009');
  PERFORM pg_temp.expect_fail('T5ao only approved corpus documents are retrieved (FR-D17-012)',
    $q$INSERT INTO ai.retrieval_log (tenant_id, session_id, message_seq, corpus_document_id, corpus_version_no, chunk_ref, score)
       VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000005201',2,'d5000000-0000-0000-0000-000000005501',1,'c-1',0.91)$q$,
    '23514', 'CORPUS_NOT_APPROVED');
  -- Suspension of the agent.
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000004');
  PERFORM pg_temp.expect_fail('T5ak a suspension gives a reason',
    $q$UPDATE ai.agent SET status = 'SUSPENDED' WHERE agent_code = 'RECON_AGENT'$q$, '23514', 'new row for relation "agent" violates check constraint "agent_reason_ck"');
  UPDATE ai.agent SET status = 'SUSPENDED', status_reason = 'drift on golden set' WHERE agent_code = 'RECON_AGENT';
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000009');
  PERFORM pg_temp.expect_fail('T5al a suspended agent''s tool calls are refused as OK',
    $q$INSERT INTO ai.tool_call_log (tenant_id, session_id, agent_code, on_behalf_of_user_id, tool_name, tool_version_no, input_payload, outcome)
       VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000005201','RECON_AGENT','10000000-0000-0000-0000-000000000005',
               'get_breaks',1,'{}','OK')$q$, '23514', 'AGENT_NOT_ACTIVE');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000004');
  PERFORM pg_temp.expect_fail('T5am re-enabling a suspended agent needs a new approval request (D-75)',
    $q$UPDATE ai.agent SET status = 'ACTIVE', status_reason = 'ok' WHERE agent_code = 'RECON_AGENT'$q$, '23514', 'NO_APPROVAL');
  PERFORM pg_temp.expect_fail('T5an a tool-call row is never changed',
    $q$UPDATE ai.tool_call_log SET outcome = 'ERROR' WHERE session_id = 'd5000000-0000-0000-0000-000000005201'$q$, '42501', 'permission denied for table tool_call_log');
END $$;

DO $$
DECLARE n int;
BEGIN
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000009');
  PERFORM pg_temp.expect_fail('T5ap feedback is given by a person',
    $q$INSERT INTO ai.feedback (tenant_id, session_id, message_seq, rating) VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000005201',2,4)$q$,
    '42501', 'NOT_A_PERSON');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000005');
  PERFORM pg_temp.expect_fail('T5aq feedback has a rating or an error flag',
    $q$INSERT INTO ai.feedback (tenant_id, session_id, message_seq) VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000005201',2)$q$, '23514', 'new row for relation "feedback" violates check constraint "feedback_check"');
  INSERT INTO ai.feedback (tenant_id, session_id, message_seq, flags_error, correct_source)
  VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000005201',2,true,'custodian statement 1 Dec');
  PERFORM pg_temp.ok('T5ar a person flags an answer as wrong and names the correct source (FR-D17-022)');
  PERFORM pg_temp.as_a('10000000-0000-0000-0000-000000000009');
  PERFORM pg_temp.expect_fail('T5as an anomaly is flagged only by an approved model version',
    $q$INSERT INTO ai.anomaly (tenant_id, model_ref, model_version_no, domain_code, object_type, object_ref, score, reason)
       VALUES ('00000000-0000-0000-0000-00000000000a','anomaly-flows',1,'D13','investor.flow_batch','fb-1',0.97,'flow 8 sigma above mean')$q$,
    '23514', 'VERSION_NOT_USABLE');
  INSERT INTO ai.anomaly (tenant_id, anomaly_id, model_ref, model_version_no, domain_code, object_type, object_ref, score, reason)
  VALUES ('00000000-0000-0000-0000-00000000000a','d5000000-0000-0000-0000-000000005601','llm-main',2,'D13','investor.flow_batch','fb-1',0.97,'unusual flow');
  UPDATE ai.anomaly SET state = 'ROUTED', routed_to_queue = 'D13_EXCEPTIONS' WHERE anomaly_id = 'd5000000-0000-0000-0000-000000005601';
  PERFORM pg_temp.expect_fail('T5at confirming an anomaly is a person''s review (BRL-D17-007)',
    $q$UPDATE ai.anomaly SET state = 'CONFIRMED', review_note = 'x' WHERE anomaly_id = 'd5000000-0000-0000-0000-000000005601'$q$, '42501', 'NOT_A_CHECKER');
  INSERT INTO ai.usage_counter (tenant_id, usage_date, agent_code, version_no, request_count, tokens_in, tokens_out, cost_amount, currency_code, counted_through)
  VALUES ('00000000-0000-0000-0000-00000000000a','2026-12-03','RECON_AGENT',9,10,1000,500,12.5,'INR',now()),
         ('00000000-0000-0000-0000-00000000000a','2026-12-03','RECON_AGENT',9,14,1400,700,17.5,'INR',now());
  SELECT max(version_no) INTO n FROM ai.usage_counter WHERE agent_code = 'RECON_AGENT';
  IF n <> 2 THEN RAISE EXCEPTION 'T5au FAIL: %', n; END IF;
  PERFORM pg_temp.ok('T5au a later usage count for the same day is the next version, numbered by the database');
END $$;

-- =====================================================================
-- T6  Cross-tenant isolation on the new tables (M2)
-- =====================================================================
DO $$
DECLARE n int;
BEGIN
  PERFORM set_config('app.tenant_id', '00000000-0000-0000-0000-00000000000b', true);
  SELECT (SELECT count(*) FROM distribution.distributor) + (SELECT count(*) FROM distribution.commission_run)
       + (SELECT count(*) FROM distribution.commission_line) + (SELECT count(*) FROM distribution.certification)
       + (SELECT count(*) FROM finance.management_period) + (SELECT count(*) FROM finance.erp_export_check)
       + (SELECT count(*) FROM analytics.metric_definition) + (SELECT count(*) FROM analytics.dq_result)
       + (SELECT count(*) FROM analytics.commission_break_open) + (SELECT count(*) FROM ai.agent)
       + (SELECT count(*) FROM ai.tool_call_log) + (SELECT count(*) FROM ai.proposal) + (SELECT count(*) FROM ai.kill_switch) INTO n;
  IF n <> 0 THEN RAISE EXCEPTION 'T6a FAIL: tenant B sees % rows of tenant A', n; END IF;
  PERFORM pg_temp.ok('T6a tenant B sees none of tenant A''s rows in the new tables and views');
  PERFORM pg_temp.expect_fail('T6b tenant B cannot write a row for tenant A',
    $q$INSERT INTO analytics.lineage_pointer (tenant_id, object_type, object_ref, lineage_namespace, lineage_run_ref)
       VALUES ('00000000-0000-0000-0000-00000000000a','DATASET','x','ns','r')$q$, '42501', 'new row violates row-level security policy for table "lineage_pointer"');
END $$;

RESET ROLE;
\echo 'All tests passed.'
-- End of DBT-005.
