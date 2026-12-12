-- =====================================================================
-- DDL-003  AMC OS - Step 16c DDL additions (status: Draft, WP4 / GOV-006 Step 16, part c)
-- Target: PostgreSQL 16+.  Applied after DDL-000 v0.9, DDL-001 and DDL-002.  Tested on PostgreSQL 16.15.
-- Run as a superuser / migration owner:  psql -v ON_ERROR_STOP=1 -f <this file>
--
-- What this file builds (DA-001 v0.7, Draft):
--   00  helpers: copies of the session-local helpers of DDL-001 / DDL-002 that this part uses, and
--       two new shared triggers (platform.tg_set_checker, platform.tg_run_fixed)
--   01  compliance  (DA-001 §4.11), including the pre-trade override record with two approvers
--   02  trading     additions for Step 16c: the OMS copy of an override decision and the gate that
--                   ties OVERRIDE_APPROVED to it (BRL-D05-007, FR-D08-024)
--   03  risk        (DA-001 §4.12)
--   04  accounting  (DA-001 §4.13)
--   05  valuation   (DA-001 §4.14)
--   06  nav         (DA-001 §4.15)
--   07  analytics   one reconciliation view: the OMS copies of compliance outcomes and override
--                   decisions against Compliance's own records (EA-003 B2 allows only Reporting
--                   pipelines to read across module schemas)
--   08  row-level security and grants for every new table
--
-- What this file does NOT build, and why:
--   * per-schema outbox / inbox / dead-letter / idempotency tables (DM-4, ADR-0020 not accepted).
--   * a database check across module schemas (trading reading compliance): EA-003 B2 forbids
--     direct reads of another module's tables.  The OMS gates on its own copies; the view in 07
--     finds any copy that does not match Compliance's record.  Owner question Q97.
--   The remaining schemas follow in Steps 16d-16e (see LOOP_STATE.md).
--
-- Bi-temporal tables follow rules BT-1..BT-5 of DDL-001 §00 (DA-001 §11) through the shared
-- functions platform.tg_bt_stamp, tg_bt_supersede, tg_bt_guard, tg_bt_closure_stamp, tg_bt_close.
-- No trigger in this file inserts into a version table or sets superseded_at.
--
-- Data: this file reshapes DDL-000 tables (splits anchors from versions, renames columns, drops
-- and re-creates nav.nav_publication) without copying rows.  It is for the empty reference
-- database and refuses to run if those tables hold rows.  The data move for a real database is
-- the Alembic migration of Step 18.  The whole file runs in one transaction.
--
-- Every decision here is [DES] unless labelled.  No business rule, rate, threshold, tolerance or
-- cut-off is set as code: values are rows.  State lists that no source document fixes are
-- [ASSUMPTION — owner Q96] and live in transition tables, so the owner can change them by
-- migration without touching code.
-- =====================================================================

BEGIN;

DO $$
DECLARE t text; n bigint;
BEGIN
  FOREACH t IN ARRAY ARRAY['compliance.regulation','compliance.rule','compliance.rule_version','compliance.check_result',
                           'compliance.breach','valuation.price','accounting.account','accounting.period',
                           'accounting.journal_batch','nav.nav_run','nav.nav_validation','nav.nav_publication']
  LOOP
    EXECUTE format('SELECT count(*) FROM %s', t) INTO n;
    IF n > 0 THEN
      RAISE EXCEPTION 'DDL-003 reshapes % but it holds % rows; use the Step 18 migration that moves the data', t, n;
    END IF;
  END LOOP;
END $$;

-- ---------------------------------------------------------------------
-- 00  Helpers
-- ---------------------------------------------------------------------

-- The checker of a maker-checker step is the acting user at the move into one of the listed
-- states; a typed-in value is ignored and the value never changes afterwards.  The checker must
-- be an active human user of the tenant (never a service identity: AI never approves, AGENTS.md
-- §2.1) and must not be the maker.  BEFORE INSERT OR UPDATE.
-- Arguments: [0] checker column, [1] state column, [2] states that need the checker
-- (comma-separated), [3] maker column (or '' if none), [4] optional time column set with it.
CREATE OR REPLACE FUNCTION platform.tg_set_checker() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE
  v_new   jsonb := to_jsonb(NEW);
  v_state text  := v_new ->> TG_ARGV[1];
  v_user  uuid;
  v_set   jsonb;
BEGIN
  IF TG_OP = 'INSERT' THEN
    v_set := jsonb_build_object(TG_ARGV[0], NULL);
    IF TG_NARGS > 4 THEN v_set := v_set || jsonb_build_object(TG_ARGV[4], NULL); END IF;
    NEW := jsonb_populate_record(NEW, v_set);
    RETURN NEW;
  END IF;
  IF v_state = ANY (string_to_array(TG_ARGV[2], ',')) AND v_state IS DISTINCT FROM (to_jsonb(OLD) ->> TG_ARGV[1]) THEN
    v_user := platform.current_user_id();
    IF v_user IS NULL OR NOT EXISTS (SELECT 1 FROM identity.app_user u
                                      WHERE u.tenant_id = NEW.tenant_id AND u.user_id = v_user
                                        AND u.status = 'ACTIVE' AND NOT u.is_service_identity) THEN
      RAISE EXCEPTION 'NOT_A_CHECKER: the move of %.% to % needs an active human user of the tenant as the acting user',
        TG_TABLE_SCHEMA, TG_TABLE_NAME, v_state USING ERRCODE = '42501';
    END IF;
    IF TG_ARGV[3] <> '' AND (v_new ->> TG_ARGV[3])::uuid = v_user THEN
      RAISE EXCEPTION 'MAKER_CHECKER: the maker of %.% cannot also move it to % (maker <> checker)',
        TG_TABLE_SCHEMA, TG_TABLE_NAME, v_state USING ERRCODE = '42501';
    END IF;
    v_set := jsonb_build_object(TG_ARGV[0], v_user);
    IF TG_NARGS > 4 THEN v_set := v_set || jsonb_build_object(TG_ARGV[4], clock_timestamp()); END IF;
  ELSE
    v_set := jsonb_build_object(TG_ARGV[0], to_jsonb(OLD) -> TG_ARGV[0]);
    IF TG_NARGS > 4 THEN v_set := v_set || jsonb_build_object(TG_ARGV[4], to_jsonb(OLD) -> TG_ARGV[4]); END IF;
  END IF;
  NEW := jsonb_populate_record(NEW, v_set);
  RETURN NEW;
END $$;

-- Engine runs (risk, accrual, valuation; M13): once a run has left REQUESTED, its inputs
-- (manifest, engine version, scope, dates) never change; only the state, finished_at (set once)
-- and the row-version columns move.  BEFORE UPDATE.
CREATE OR REPLACE FUNCTION platform.tg_run_fixed() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE v_free text[] := ARRAY['state','status_reason','finished_at','started_at','updated_at','row_version'];
BEGIN
  IF OLD.state <> 'REQUESTED' AND (to_jsonb(NEW) - v_free) IS DISTINCT FROM (to_jsonb(OLD) - v_free) THEN
    RAISE EXCEPTION 'IMMUTABLE_RECORD: %.% run has started; its inputs cannot change', TG_TABLE_SCHEMA, TG_TABLE_NAME
      USING ERRCODE = '42501';
  END IF;
  IF (to_jsonb(OLD) ->> 'started_at') IS NOT NULL
     AND (to_jsonb(NEW) ->> 'started_at') IS DISTINCT FROM (to_jsonb(OLD) ->> 'started_at') THEN
    RAISE EXCEPTION 'IMMUTABLE_RECORD: started_at of %.% is set once', TG_TABLE_SCHEMA, TG_TABLE_NAME USING ERRCODE = '42501';
  END IF;
  IF (to_jsonb(OLD) ->> 'finished_at') IS NOT NULL
     AND (to_jsonb(NEW) ->> 'finished_at') IS DISTINCT FROM (to_jsonb(OLD) ->> 'finished_at') THEN
    RAISE EXCEPTION 'IMMUTABLE_RECORD: finished_at of %.% is set once', TG_TABLE_SCHEMA, TG_TABLE_NAME USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END $$;

-- Session-local migration helpers (copies of DDL-002's; they disappear when this script ends).
CREATE FUNCTION pg_temp.make_bitemporal(p_table regclass, p_keys text[]) RETURNS void
LANGUAGE plpgsql AS $$
DECLARE
  v_args   text;
  v_cols   text;
  v_schema text;
  v_name   text;
  v_period boolean;
BEGIN
  SELECT string_agg(quote_literal(k), ', ') INTO v_args FROM unnest(p_keys) AS k;
  EXECUTE format('CREATE TRIGGER bt_stamp BEFORE INSERT ON %s FOR EACH ROW EXECUTE FUNCTION platform.tg_bt_stamp()', p_table);
  EXECUTE format('CREATE TRIGGER bt_supersede AFTER INSERT ON %s FOR EACH ROW EXECUTE FUNCTION platform.tg_bt_supersede(%s)', p_table, v_args);
  EXECUTE format('CREATE TRIGGER bt_guard BEFORE UPDATE OR DELETE ON %s FOR EACH ROW EXECUTE FUNCTION platform.tg_bt_guard(%s)', p_table, v_args);

  SELECT n.nspname, c.relname INTO v_schema, v_name
    FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace WHERE c.oid = p_table;
  SELECT string_agg(format('%I %s NOT NULL', a.attname, format_type(a.atttypid, a.atttypmod)), ', ' ORDER BY k.ord)
    INTO v_cols
    FROM unnest(p_keys) WITH ORDINALITY AS k(name, ord)
    JOIN pg_attribute a ON a.attrelid = p_table AND a.attname = k.name AND NOT a.attisdropped;
  v_period := EXISTS (SELECT 1 FROM pg_attribute WHERE attrelid = p_table AND attname = 'valid_period' AND NOT attisdropped);
  EXECUTE format('CREATE TABLE %I.%I (
      %s,
      closure_id          uuid NOT NULL DEFAULT gen_random_uuid(),
      closure_kind        text NOT NULL CHECK (closure_kind IN (''END'',''RETRACT'')),
      end_date            date,
      target_valid_period daterange,
      target_recorded_at  timestamptz,
      recorded_at         timestamptz NOT NULL DEFAULT clock_timestamp(),
      closing_xact        xid8 NOT NULL DEFAULT pg_current_xact_id(),
      closed_by           uuid NOT NULL,
      request_id          uuid NOT NULL,
      reason              text NOT NULL CHECK (length(btrim(reason)) > 0),
      PRIMARY KEY (tenant_id, closure_id),
      CHECK ((closure_kind = ''END'') = (end_date IS NOT NULL)),
      CHECK ((closure_kind = ''RETRACT'') = (target_recorded_at IS NOT NULL)),
      CHECK (%s)
    )', v_schema, v_name || '_closure', v_cols,
    CASE WHEN v_period
         THEN '(closure_kind = ''RETRACT'') = (target_valid_period IS NOT NULL)'
         ELSE 'closure_kind = ''RETRACT'' AND target_valid_period IS NULL' END);
  EXECUTE format('CREATE INDEX ON %I.%I (%s, recorded_at)', v_schema, v_name || '_closure',
                 (SELECT string_agg(format('%I', k), ', ') FROM unnest(p_keys) AS k));
  EXECUTE format('COMMENT ON TABLE %I.%I IS %L', v_schema, v_name || '_closure',
    format('Ends (END) or retracts (RETRACT) versions of %s.%s, with who, when, why and under which request (DA-001 §11, BT-3, BT-4, D-76). Insert-only.', v_schema, v_name));
  EXECUTE format('CREATE TRIGGER bt_closure_stamp BEFORE INSERT ON %I.%I FOR EACH ROW EXECUTE FUNCTION platform.tg_bt_closure_stamp()',
                 v_schema, v_name || '_closure');
  EXECUTE format('CREATE TRIGGER bt_close AFTER INSERT ON %I.%I FOR EACH ROW EXECUTE FUNCTION platform.tg_bt_close(%L, %s)',
                 v_schema, v_name || '_closure', format('%I.%I', v_schema, v_name), v_args);
  EXECUTE format('CREATE TRIGGER bt_closure_immutable BEFORE UPDATE OR DELETE ON %I.%I FOR EACH ROW EXECUTE FUNCTION platform.tg_immutable()',
                 v_schema, v_name || '_closure');
END $$;

CREATE FUNCTION pg_temp.make_state_machine(p_schema text, p_table text, p_state_col text,
                                           p_keys text[], p_key_types text[], p_name text DEFAULT NULL) RETURNS void
LANGUAGE plpgsql AS $$
DECLARE
  v_name text := coalesce(p_name, p_table);
  v_cols text := '';
  v_keylist text;
  v_args text;
  i int;
BEGIN
  EXECUTE format('CREATE TABLE %I.%I (
      from_state text NOT NULL,
      to_state   text NOT NULL CHECK (to_state <> ''(NEW)''),
      cause      text NOT NULL CHECK (cause ~ ''^[A-Z_]+$''),
      PRIMARY KEY (from_state, to_state, cause),
      CHECK (from_state <> to_state),
      CHECK ((from_state = ''(NEW)'') = (cause = ''CREATE''))
    )', p_schema, v_name || '_transition');
  EXECUTE format('COMMENT ON TABLE %I.%I IS %L', p_schema, v_name || '_transition',
    format('Product-level list of allowed moves of %s.%s.%s (DA-001 M3, M14). No tenant column; read-only for application roles; changed only by migration.',
           p_schema, p_table, p_state_col));
  FOR i IN 1 .. array_length(p_keys, 1) LOOP
    v_cols := v_cols || format('%I %s NOT NULL, ', p_keys[i], p_key_types[i]);
  END LOOP;
  SELECT string_agg(format('%I', k), ', ') INTO v_keylist FROM unnest(p_keys) AS k;
  EXECUTE format('CREATE TABLE %I.%I (
      tenant_id   uuid NOT NULL,
      %s
      changed_at  timestamptz NOT NULL DEFAULT clock_timestamp(),
      from_state  text NOT NULL,
      to_state    text NOT NULL,
      cause       text NOT NULL,
      changed_by  uuid,
      PRIMARY KEY (tenant_id, %s, changed_at),
      FOREIGN KEY (tenant_id, %s) REFERENCES %I.%I (tenant_id, %s)
    )', p_schema, v_name || '_history', v_cols, v_keylist, v_keylist, p_schema, p_table, v_keylist);
  EXECUTE format('CREATE TRIGGER history_immutable BEFORE UPDATE OR DELETE ON %I.%I FOR EACH ROW EXECUTE FUNCTION platform.tg_immutable()',
                 p_schema, v_name || '_history');
  EXECUTE format('CREATE TRIGGER history_via_trigger_only BEFORE INSERT ON %I.%I FOR EACH ROW EXECUTE FUNCTION platform.tg_history_via_trigger_only()',
                 p_schema, v_name || '_history');
  EXECUTE format('CREATE TRIGGER %I BEFORE INSERT OR UPDATE ON %I.%I FOR EACH ROW EXECUTE FUNCTION platform.tg_state_machine(%L, %L)',
                 'state_machine_' || p_state_col, p_schema, p_table, p_schema || '.' || v_name || '_transition', p_state_col);
  SELECT string_agg(quote_literal(k), ', ') INTO v_args FROM unnest(p_keys) AS k;
  EXECUTE format('CREATE TRIGGER %I AFTER INSERT OR UPDATE ON %I.%I FOR EACH ROW EXECUTE FUNCTION platform.tg_state_history(%L, %L, %s)',
                 'state_history_' || p_state_col, p_schema, p_table, p_schema || '.' || v_name || '_history', p_state_col, v_args);
END $$;

CREATE FUNCTION pg_temp.add_provenance(p_table regclass, p_load_run regclass) RETURNS void
LANGUAGE plpgsql AS $$
BEGIN
  EXECUTE format('ALTER TABLE %s
      ADD COLUMN load_run_id         uuid,
      ADD COLUMN source_system       text NOT NULL DEFAULT ''AMC_OS_MANUAL'',
      ADD COLUMN source_record_ref   text,
      ADD COLUMN source_as_of        timestamptz,
      ADD COLUMN licence_tag         text,
      ADD COLUMN data_classification text NOT NULL DEFAULT ''INTERNAL''
                 CHECK (data_classification IN (''PUBLIC'',''INTERNAL'',''CONFIDENTIAL'',''RESTRICTED_PII'')),
      ADD COLUMN approval_request_id uuid,
      ADD CONSTRAINT provenance_ck CHECK (
            (source_system = ''AMC_OS_MANUAL'' AND load_run_id IS NULL AND approval_request_id IS NOT NULL)
         OR (source_system <> ''AMC_OS_MANUAL'' AND load_run_id IS NOT NULL AND source_record_ref IS NOT NULL)),
      ADD CONSTRAINT provenance_load_run_fk FOREIGN KEY (tenant_id, load_run_id) REFERENCES %s (tenant_id, load_run_id)',
    p_table, p_load_run);
  EXECUTE format('CREATE TRIGGER load_run_open BEFORE INSERT ON %s FOR EACH ROW EXECUTE FUNCTION platform.tg_load_run_open(%L)',
    p_table, p_load_run::text);
END $$;

-- Approved versions (M11, VR): frozen once APPROVED, VR lifecycle as a state machine, maker is the
-- acting user.  The table must have: status, the maker column, approval_request_id.
CREATE FUNCTION pg_temp.make_vr(p_schema text, p_table text, p_keys text[], p_key_types text[],
                                p_maker_col text DEFAULT 'maker_user_id') RETURNS void
LANGUAGE plpgsql AS $$
BEGIN
  EXECUTE format('CREATE TRIGGER vr_frozen BEFORE UPDATE OR DELETE ON %I.%I FOR EACH ROW EXECUTE FUNCTION platform.tg_vr_frozen()',
                 p_schema, p_table);
  EXECUTE format('CREATE TRIGGER vr_maker BEFORE INSERT OR UPDATE ON %I.%I FOR EACH ROW EXECUTE FUNCTION platform.tg_set_actor(%L)',
                 p_schema, p_table, p_maker_col);
  PERFORM pg_temp.make_state_machine(p_schema, p_table, 'status', p_keys, p_key_types);
  EXECUTE format('INSERT INTO %I.%I (from_state, to_state, cause) VALUES
      (''(NEW)'',''DRAFT'',''CREATE''),
      (''DRAFT'',''PENDING_APPROVAL'',''STATE_CHANGE''),
      (''PENDING_APPROVAL'',''APPROVED'',''STATE_CHANGE''),
      (''PENDING_APPROVAL'',''REJECTED'',''STATE_CHANGE''),
      (''PENDING_APPROVAL'',''DRAFT'',''REJECT''),
      (''APPROVED'',''SUPERSEDED'',''STATE_CHANGE'')', p_schema, p_table || '_transition');
END $$;

CREATE FUNCTION pg_temp.make_load_run(p_schema text) RETURNS void
LANGUAGE plpgsql AS $$
BEGIN
  EXECUTE format('CREATE TABLE %I.load_run (
      tenant_id        uuid NOT NULL REFERENCES platform.tenant,
      load_run_id      uuid NOT NULL DEFAULT gen_random_uuid(),
      inbound_file_id  uuid,                  -- ID reference to operations.inbound_file (M4)
      message_session_ref text,
      adapter_name     text NOT NULL,
      adapter_version  text NOT NULL,
      canonical_family text NOT NULL,         -- INT-001 §3
      business_date    date NOT NULL,
      started_at       timestamptz NOT NULL DEFAULT now(),
      finished_at      timestamptz,
      rows_loaded      integer CHECK (rows_loaded >= 0),
      rows_quarantined integer CHECK (rows_quarantined >= 0),
      status           text NOT NULL DEFAULT ''RUNNING'' CHECK (status IN (''RUNNING'',''COMPLETED'',''FAILED'')),
      PRIMARY KEY (tenant_id, load_run_id),
      CHECK (inbound_file_id IS NOT NULL OR message_session_ref IS NOT NULL),
      CHECK ((status = ''RUNNING'') = (finished_at IS NULL))
    )', p_schema);
  EXECUTE format('CREATE TRIGGER load_run_guard BEFORE UPDATE OR DELETE ON %I.load_run
                  FOR EACH ROW EXECUTE FUNCTION platform.tg_load_run_guard()', p_schema);
END $$;

CREATE FUNCTION pg_temp.make_insert_only(p_table regclass) RETURNS void
LANGUAGE plpgsql AS $$
BEGIN
  EXECUTE format('CREATE TRIGGER insert_only BEFORE UPDATE OR DELETE ON %s FOR EACH ROW EXECUTE FUNCTION platform.tg_immutable()', p_table);
END $$;

-- Engine runs (M13): REQUESTED -> RUNNING -> COMPLETED / FAILED, COMPLETED -> SUPERSEDED (a re-run
-- is a new run that names the one it replaces).  Inputs fixed once started (platform.tg_run_fixed);
-- requested_by is the acting user.  [ASSUMPTION — owner Q96: run states, as DDL-002's performance run]
CREATE FUNCTION pg_temp.make_engine_run(p_schema text, p_table text, p_key text) RETURNS void
LANGUAGE plpgsql AS $$
BEGIN
  EXECUTE format('CREATE TRIGGER run_version BEFORE UPDATE ON %I.%I FOR EACH ROW EXECUTE FUNCTION platform.tg_bump_version()', p_schema, p_table);
  EXECUTE format('CREATE TRIGGER run_actor BEFORE INSERT OR UPDATE ON %I.%I FOR EACH ROW EXECUTE FUNCTION platform.tg_set_actor(''requested_by'')', p_schema, p_table);
  EXECUTE format('CREATE TRIGGER run_fixed BEFORE UPDATE ON %I.%I FOR EACH ROW EXECUTE FUNCTION platform.tg_run_fixed()', p_schema, p_table);
  PERFORM pg_temp.make_state_machine(p_schema, p_table, 'state', ARRAY[p_key], ARRAY['uuid']);
  EXECUTE format('INSERT INTO %I.%I (from_state, to_state, cause) VALUES
      (''(NEW)'',''REQUESTED'',''CREATE''),
      (''REQUESTED'',''RUNNING'',''STATE_CHANGE''),
      (''RUNNING'',''COMPLETED'',''STATE_CHANGE''),
      (''RUNNING'',''FAILED'',''STATE_CHANGE''),
      (''COMPLETED'',''SUPERSEDED'',''STATE_CHANGE'')', p_schema, p_table || '_transition');
  EXECUTE format('ALTER TABLE %I.%I ADD CONSTRAINT %I CHECK (state = ''REQUESTED'' OR started_at IS NOT NULL),
                                    ADD CONSTRAINT %I CHECK (state NOT IN (''COMPLETED'',''FAILED'',''SUPERSEDED'') OR finished_at IS NOT NULL)',
                 p_schema, p_table, p_table || '_started_ck', p_table || '_finished_ck');
END $$;

-- ---------------------------------------------------------------------
-- 01  compliance  (Compliance module, D08; DA-001 §4.11)
-- ---------------------------------------------------------------------
SELECT pg_temp.make_load_run('compliance');

-- Regulation register -> anchor plus bi-temporal versions (M7, §3.1 rule 1: compliance.rule points
-- at it by foreign key).  The anchor keeps what never changes: the issuing source and its
-- reference (circular number); every other field is versioned.  REG-001 (Step 25) adds fields.
ALTER TABLE compliance.regulation
  DROP COLUMN document_title, DROP COLUMN published_on, DROP COLUMN effective_on, DROP COLUMN domain,
  DROP COLUMN system_control, DROP COLUMN responsible_dept, DROP COLUMN validation_requirement,
  DROP COLUMN verification_status, DROP COLUMN classification, DROP COLUMN source_url,
  ADD COLUMN created_at timestamptz NOT NULL DEFAULT now(),
  ADD COLUMN created_by uuid DEFAULT platform.current_user_id(),
  ADD CONSTRAINT regulation_reference_uq UNIQUE (tenant_id, source, reference);
SELECT pg_temp.make_insert_only('compliance.regulation');
CREATE TABLE compliance.regulation_version (
  tenant_id       uuid NOT NULL,
  regulation_id   uuid NOT NULL,
  valid_period    daterange NOT NULL CHECK (NOT isempty(valid_period) AND lower(valid_period) IS NOT NULL),
  recorded_at     timestamptz NOT NULL DEFAULT clock_timestamp(),
  superseded_at   timestamptz,
  document_title  text NOT NULL,
  published_on    date,
  effective_on    date,
  domain          text NOT NULL,
  system_control  text,
  responsible_dept text NOT NULL,
  validation_requirement text,
  verification_status text NOT NULL CHECK (verification_status IN
                  ('UNVERIFIED','DOCUMENT_VERIFIED','CLAUSES_MAPPED','LEGAL_VALIDATED','SUPERSEDED')),
  classification  text NOT NULL CHECK (classification IN ('REG','IND','DES','VAL')),
  source_url      text,
  PRIMARY KEY (tenant_id, regulation_id, valid_period, recorded_at),
  FOREIGN KEY (tenant_id, regulation_id) REFERENCES compliance.regulation (tenant_id, regulation_id),
  EXCLUDE USING gist (tenant_id WITH =, regulation_id WITH =, valid_period WITH &&)
    WHERE (superseded_at IS NULL) DEFERRABLE INITIALLY DEFERRED
);
SELECT pg_temp.add_provenance('compliance.regulation_version', 'compliance.load_run');
SELECT pg_temp.make_bitemporal('compliance.regulation_version', ARRAY['tenant_id','regulation_id']);

-- Rule header: class HOUSE_LIMIT added (DM-11).  Code, class and regulation never change (a new
-- class is a new rule).  created_at / created_by added (M21).
ALTER TABLE compliance.rule
  DROP CONSTRAINT rule_rule_class_check,
  ADD CONSTRAINT rule_rule_class_check CHECK (rule_class IN ('REGULATORY','MANDATE','INTERNAL_RISK','HOUSE_LIMIT')),
  ADD COLUMN name       text,
  ADD COLUMN created_at timestamptz NOT NULL DEFAULT now(),
  ADD COLUMN created_by uuid DEFAULT platform.current_user_id();
CREATE OR REPLACE FUNCTION compliance.tg_rule_fixed() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  IF TG_OP = 'DELETE' OR (NEW.rule_code, NEW.rule_class, NEW.regulation_id, NEW.created_at, NEW.created_by)
       IS DISTINCT FROM (OLD.rule_code, OLD.rule_class, OLD.regulation_id, OLD.created_at, OLD.created_by) THEN
    RAISE EXCEPTION 'IMMUTABLE_RECORD: a rule''s code, class and regulation never change; a new class is a new rule'
      USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER rule_fixed BEFORE UPDATE OR DELETE ON compliance.rule FOR EACH ROW EXECUTE FUNCTION compliance.tg_rule_fixed();

-- Rule versions: PRD-008 §4.3 lifecycle as a state machine (DRAFT -> TESTED -> APPROVED -> RETIRED;
-- TESTED -> DRAFT; TESTED -> REJECTED).  effective -> valid_period (M6).
--   * the author is the acting user; the approver (approved_by) is the acting user at the move to
--     APPROVED, an active human who is not the author (PRD-008 §4.3; who may approve - only the CCO,
--     D-32; the CRO for INTERNAL_RISK, D-33 - is checked by the application);
--   * content (definition, severity, timing, period) changes only while DRAFT (BRL-D08-002);
--   * tests_passed is set by the database at the move to TESTED, from a PASSED test run of this
--     version that covers at least one test case (WF-034); a typed-in value is ignored;
--   * an INTERNAL_RISK version is approved only with the Risk Committee minute reference attached
--     (owner decision D-38, PRD-009 BRL-D09-005).
ALTER TABLE compliance.rule_version RENAME COLUMN effective TO valid_period;
ALTER TABLE compliance.rule_version
  ADD COLUMN approved_by uuid,
  ADD COLUMN approved_at timestamptz,
  ADD COLUMN committee_minute_ref text,
  ADD COLUMN created_at timestamptz NOT NULL DEFAULT now(),
  ADD CONSTRAINT rule_version_period_ck CHECK (NOT isempty(valid_period) AND lower(valid_period) IS NOT NULL),
  ADD CONSTRAINT rule_version_approver_ck CHECK (status NOT IN ('APPROVED','RETIRED') OR approved_by IS NOT NULL);
SELECT pg_temp.make_state_machine('compliance', 'rule_version', 'status', ARRAY['rule_id','version_no'], ARRAY['uuid','integer']);
INSERT INTO compliance.rule_version_transition (from_state, to_state, cause) VALUES
  ('(NEW)','DRAFT','CREATE'),
  ('DRAFT','TESTED','STATE_CHANGE'),
  ('TESTED','DRAFT','STATE_CHANGE'),
  ('TESTED','APPROVED','STATE_CHANGE'),
  ('TESTED','REJECTED','STATE_CHANGE'),
  ('APPROVED','RETIRED','STATE_CHANGE');
CREATE TRIGGER rule_version_author BEFORE INSERT OR UPDATE ON compliance.rule_version
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_actor('author_user_id');
CREATE TRIGGER rule_version_checker BEFORE INSERT OR UPDATE ON compliance.rule_version
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_checker('approved_by', 'status', 'APPROVED', 'author_user_id', 'approved_at');
CREATE OR REPLACE FUNCTION compliance.tg_rule_version_rules() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE v_class text;
BEGIN
  IF TG_OP = 'DELETE' THEN
    RAISE EXCEPTION 'IMMUTABLE_RECORD: rule versions are never deleted' USING ERRCODE = '42501';
  END IF;
  IF TG_OP = 'INSERT' THEN
    NEW.tests_passed := false;
    RETURN NEW;
  END IF;
  IF OLD.status <> 'DRAFT' AND (to_jsonb(NEW) - ARRAY['status','tests_passed','approved_by','approved_at','approval_request_id','committee_minute_ref'])
                               IS DISTINCT FROM
                               (to_jsonb(OLD) - ARRAY['status','tests_passed','approved_by','approved_at','approval_request_id','committee_minute_ref']) THEN
    RAISE EXCEPTION 'IMMUTABLE_RECORD: rule version %/% is %; a change is a new version (BRL-D08-002)', OLD.rule_id, OLD.version_no, OLD.status
      USING ERRCODE = '42501';
  END IF;
  IF OLD.status IN ('APPROVED','RETIRED','REJECTED')
     AND (NEW.approval_request_id, NEW.committee_minute_ref) IS DISTINCT FROM (OLD.approval_request_id, OLD.committee_minute_ref) THEN
    RAISE EXCEPTION 'IMMUTABLE_RECORD: the approval of rule version %/% cannot change', OLD.rule_id, OLD.version_no USING ERRCODE = '42501';
  END IF;
  IF NEW.status = 'TESTED' AND OLD.status = 'DRAFT' THEN
    IF NOT EXISTS (SELECT 1 FROM compliance.rule_test_run r
                    WHERE r.tenant_id = NEW.tenant_id AND r.rule_id = NEW.rule_id AND r.version_no = NEW.version_no
                      AND r.outcome = 'PASSED'
                      AND r.cases_total = (SELECT count(*) FROM compliance.rule_test_case c
                                            WHERE c.tenant_id = NEW.tenant_id AND c.rule_id = NEW.rule_id
                                              AND c.version_no = NEW.version_no)
                      AND r.cases_total > 0) THEN
      RAISE EXCEPTION 'TESTS_NOT_PASSED: rule version %/% needs a PASSED test run covering all its test cases (WF-034)',
        NEW.rule_id, NEW.version_no USING ERRCODE = '23514';
    END IF;
    NEW.tests_passed := true;
  ELSIF NEW.status = 'DRAFT' THEN
    NEW.tests_passed := false;
  ELSE
    NEW.tests_passed := OLD.tests_passed;
  END IF;
  IF NEW.status = 'APPROVED' AND OLD.status <> 'APPROVED' THEN
    SELECT rule_class INTO v_class FROM compliance.rule WHERE tenant_id = NEW.tenant_id AND rule_id = NEW.rule_id;
    IF v_class = 'INTERNAL_RISK' AND (NEW.committee_minute_ref IS NULL OR btrim(NEW.committee_minute_ref) = '') THEN
      RAISE EXCEPTION 'NO_COMMITTEE_MINUTE: an INTERNAL_RISK limit is approved only with the Risk Committee minute reference (D-38)'
        USING ERRCODE = '23514';
    END IF;
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER rule_version_rules BEFORE INSERT OR UPDATE OR DELETE ON compliance.rule_version
  FOR EACH ROW EXECUTE FUNCTION compliance.tg_rule_version_rules();

-- Parameters belong to their rule version and change only while it is DRAFT (BRL-D08-002).
CREATE TRIGGER rule_parameter_draft_only BEFORE INSERT OR UPDATE OR DELETE ON compliance.rule_parameter
  FOR EACH ROW EXECUTE FUNCTION platform.tg_parent_state_guard('compliance.rule_version', 'status', 'DRAFT',
                                                               'tenant_id', 'rule_id', 'version_no');

-- Golden test cases of a rule version (WF-034) and each run of them.  Cases are added only while the
-- version is DRAFT; runs are insert-only facts.  FE-04 (Step 21) fixes the input shape (M20).
CREATE TABLE compliance.rule_test_case (
  tenant_id        uuid NOT NULL,
  test_case_id     uuid NOT NULL DEFAULT gen_random_uuid(),
  rule_id          uuid NOT NULL,
  version_no       integer NOT NULL,
  name             text NOT NULL,
  input            jsonb NOT NULL,
  expected_outcome text NOT NULL CHECK (expected_outcome IN ('PASS','WARN','BLOCK','INDETERMINATE')),
  created_at       timestamptz NOT NULL DEFAULT now(),
  created_by       uuid DEFAULT platform.current_user_id(),
  PRIMARY KEY (tenant_id, test_case_id),
  FOREIGN KEY (tenant_id, rule_id, version_no) REFERENCES compliance.rule_version (tenant_id, rule_id, version_no)
);
SELECT pg_temp.make_insert_only('compliance.rule_test_case');
CREATE TRIGGER rule_test_case_draft_only BEFORE INSERT ON compliance.rule_test_case
  FOR EACH ROW EXECUTE FUNCTION platform.tg_parent_state_guard('compliance.rule_version', 'status', 'DRAFT',
                                                               'tenant_id', 'rule_id', 'version_no');
CREATE TABLE compliance.rule_test_run (
  tenant_id      uuid NOT NULL,
  test_run_id    uuid NOT NULL DEFAULT gen_random_uuid(),
  rule_id        uuid NOT NULL,
  version_no     integer NOT NULL,
  engine_version text NOT NULL CHECK (engine_version ~ '^FE-04@'),
  cases_total    integer NOT NULL CHECK (cases_total >= 0),
  cases_passed   integer NOT NULL CHECK (cases_passed >= 0),
  outcome        text NOT NULL CHECK (outcome IN ('PASSED','FAILED')),
  run_at         timestamptz NOT NULL DEFAULT clock_timestamp(),
  run_by         uuid DEFAULT platform.current_user_id(),
  PRIMARY KEY (tenant_id, test_run_id),
  FOREIGN KEY (tenant_id, rule_id, version_no) REFERENCES compliance.rule_version (tenant_id, rule_id, version_no),
  CHECK (cases_passed <= cases_total),
  CONSTRAINT rule_test_run_outcome_ck CHECK ((outcome = 'PASSED') = (cases_passed = cases_total AND cases_total > 0))
);
SELECT pg_temp.make_insert_only('compliance.rule_test_run');

-- Back-test of a rule version on past data (WF-034).  Insert-only.
CREATE TABLE compliance.backtest_result (
  tenant_id      uuid NOT NULL,
  backtest_id    uuid NOT NULL DEFAULT gen_random_uuid(),
  rule_id        uuid NOT NULL,
  version_no     integer NOT NULL,
  period         daterange NOT NULL CHECK (NOT isempty(period) AND NOT lower_inf(period) AND NOT upper_inf(period)),
  engine_version text NOT NULL CHECK (engine_version ~ '^FE-04@'),
  input_manifest jsonb NOT NULL,
  results_pass   integer NOT NULL CHECK (results_pass >= 0),
  results_warn   integer NOT NULL CHECK (results_warn >= 0),
  results_block  integer NOT NULL CHECK (results_block >= 0),
  results_indeterminate integer NOT NULL CHECK (results_indeterminate >= 0),
  run_at         timestamptz NOT NULL DEFAULT clock_timestamp(),
  run_by         uuid DEFAULT platform.current_user_id(),
  PRIMARY KEY (tenant_id, backtest_id),
  FOREIGN KEY (tenant_id, rule_id, version_no) REFERENCES compliance.rule_version (tenant_id, rule_id, version_no)
);
SELECT pg_temp.make_insert_only('compliance.backtest_result');

-- Impact assessment of a regulatory change (VR), linked to one or more register entries.
CREATE TABLE compliance.impact_assessment (
  tenant_id      uuid NOT NULL REFERENCES platform.tenant,
  assessment_id  uuid NOT NULL,
  version_no     integer NOT NULL CHECK (version_no > 0),
  title          text NOT NULL,
  summary        text NOT NULL,
  affected_domains text[] NOT NULL CHECK (cardinality(affected_domains) > 0),
  status         text NOT NULL DEFAULT 'DRAFT',
  maker_user_id  uuid NOT NULL,
  approval_request_id uuid,
  created_at     timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (tenant_id, assessment_id, version_no),
  CHECK (status NOT IN ('APPROVED','SUPERSEDED') OR approval_request_id IS NOT NULL)
);
SELECT pg_temp.make_vr('compliance', 'impact_assessment', ARRAY['assessment_id','version_no'], ARRAY['uuid','integer']);
CREATE TABLE compliance.impact_assessment_link (
  tenant_id      uuid NOT NULL,
  assessment_id  uuid NOT NULL,
  version_no     integer NOT NULL,
  regulation_id  uuid NOT NULL,
  PRIMARY KEY (tenant_id, assessment_id, version_no, regulation_id),
  FOREIGN KEY (tenant_id, assessment_id, version_no) REFERENCES compliance.impact_assessment (tenant_id, assessment_id, version_no),
  FOREIGN KEY (tenant_id, regulation_id) REFERENCES compliance.regulation (tenant_id, regulation_id)
);
CREATE TRIGGER impact_assessment_link_draft_only BEFORE INSERT OR UPDATE OR DELETE ON compliance.impact_assessment_link
  FOR EACH ROW EXECUTE FUNCTION platform.tg_parent_state_guard('compliance.impact_assessment', 'status', 'DRAFT',
                                                               'tenant_id', 'assessment_id', 'version_no');

-- One run of checks (pre-trade for an order version, end-of-day for a scheme, what-if), grouping
-- its results (event COMPLIANCE_CHECK_COMPLETED).  order_id / order_version are ID references to
-- trading (M4).  The overall outcome is set by the database at completion from the run's own
-- results: BLOCK if any result is BLOCK, else INDETERMINATE if any is INDETERMINATE (treated as
-- BLOCK pre-trade, BRL-D08-008), else WARN if any is WARN, else PASS [DES].  A run with no
-- applicable rule completes as PASS; FE-04 (Step 21) confirms.  States [ASSUMPTION — Q96].
CREATE TABLE compliance.check_run (
  tenant_id      uuid NOT NULL REFERENCES platform.tenant,
  check_run_id   uuid NOT NULL DEFAULT gen_random_uuid(),
  check_kind     text NOT NULL CHECK (check_kind IN ('PRE_TRADE','POST_TRADE','WHAT_IF')),
  scheme_id      uuid NOT NULL,
  order_id       uuid,
  order_version  integer,
  checked_on     date NOT NULL,
  engine_version text NOT NULL CHECK (engine_version ~ '^FE-04@'),
  input_manifest jsonb NOT NULL,
  state          text NOT NULL DEFAULT 'RUNNING',
  overall_outcome text CHECK (overall_outcome IN ('PASS','WARN','BLOCK','INDETERMINATE')),
  started_at     timestamptz NOT NULL DEFAULT clock_timestamp(),
  completed_at   timestamptz,
  requested_by   uuid,
  PRIMARY KEY (tenant_id, check_run_id),
  FOREIGN KEY (tenant_id, scheme_id) REFERENCES product.scheme (tenant_id, scheme_id),
  CONSTRAINT check_run_order_ck CHECK ((check_kind = 'PRE_TRADE') = (order_id IS NOT NULL AND order_version IS NOT NULL)),
  CHECK ((order_id IS NULL) = (order_version IS NULL)),
  CHECK ((state = 'COMPLETED') = (overall_outcome IS NOT NULL)),
  CHECK ((state = 'RUNNING') = (completed_at IS NULL))
);
CREATE INDEX check_run_order_ix ON compliance.check_run (tenant_id, order_id, order_version) WHERE order_id IS NOT NULL;
SELECT pg_temp.make_state_machine('compliance', 'check_run', 'state', ARRAY['check_run_id'], ARRAY['uuid']);
INSERT INTO compliance.check_run_transition (from_state, to_state, cause) VALUES
  ('(NEW)','RUNNING','CREATE'),
  ('RUNNING','COMPLETED','STATE_CHANGE'),
  ('RUNNING','FAILED','STATE_CHANGE');
CREATE OR REPLACE FUNCTION compliance.tg_check_run_rules() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  IF TG_OP = 'INSERT' THEN
    NEW.requested_by := platform.current_user_id();
    NEW.overall_outcome := NULL;
    RETURN NEW;
  END IF;
  IF (to_jsonb(NEW) - ARRAY['state','overall_outcome','completed_at']) IS DISTINCT FROM
     (to_jsonb(OLD) - ARRAY['state','overall_outcome','completed_at']) OR OLD.state <> 'RUNNING' THEN
    RAISE EXCEPTION 'IMMUTABLE_RECORD: a check run changes only once, from RUNNING to its end state' USING ERRCODE = '42501';
  END IF;
  NEW.completed_at := clock_timestamp();
  IF NEW.state = 'COMPLETED' THEN
    SELECT CASE WHEN bool_or(outcome = 'BLOCK') THEN 'BLOCK'
                WHEN bool_or(outcome = 'INDETERMINATE') THEN 'INDETERMINATE'
                WHEN bool_or(outcome = 'WARN') THEN 'WARN'
                ELSE 'PASS' END
      INTO NEW.overall_outcome
      FROM compliance.check_result r
     WHERE r.tenant_id = NEW.tenant_id AND r.check_run_id = NEW.check_run_id;
  ELSE
    NEW.overall_outcome := NULL;
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER check_run_rules BEFORE INSERT OR UPDATE ON compliance.check_run
  FOR EACH ROW EXECUTE FUNCTION compliance.tg_check_run_rules();
CREATE TRIGGER check_run_no_delete BEFORE DELETE ON compliance.check_run
  FOR EACH ROW EXECUTE FUNCTION platform.tg_immutable();

-- Temporary exemptions (FR-D08-011, BRL-D08-009, owner decision D-34): granted only by the CCO
-- (the application checks the role; the database checks that the grantor is the acting user, a
-- human other than the requester); valid for a closed date range that ends on its own date.  The
-- longest allowed length is a tenant setting (WF-021) checked by the application [DES].
-- States [ASSUMPTION — Q96].
CREATE TABLE compliance.exemption (
  tenant_id     uuid NOT NULL,
  exemption_id  uuid NOT NULL DEFAULT gen_random_uuid(),
  rule_id       uuid NOT NULL,
  scheme_id     uuid NOT NULL,
  valid_period  daterange NOT NULL CHECK (NOT isempty(valid_period) AND NOT lower_inf(valid_period) AND NOT upper_inf(valid_period)),
  reason        text NOT NULL CHECK (length(btrim(reason)) > 0),
  state         text NOT NULL DEFAULT 'REQUESTED',
  requested_by  uuid NOT NULL,
  granted_by    uuid,
  granted_at    timestamptz,
  approval_request_id uuid,
  created_at    timestamptz NOT NULL DEFAULT now(),
  updated_at    timestamptz NOT NULL DEFAULT now(),
  row_version   integer NOT NULL DEFAULT 1,
  PRIMARY KEY (tenant_id, exemption_id),
  FOREIGN KEY (tenant_id, rule_id)   REFERENCES compliance.rule (tenant_id, rule_id),
  FOREIGN KEY (tenant_id, scheme_id) REFERENCES product.scheme (tenant_id, scheme_id),
  CHECK (state NOT IN ('GRANTED','EXPIRED','REVOKED') OR (granted_by IS NOT NULL AND approval_request_id IS NOT NULL))
);
CREATE TRIGGER exemption_version BEFORE UPDATE ON compliance.exemption FOR EACH ROW EXECUTE FUNCTION platform.tg_bump_version();
CREATE TRIGGER exemption_a_requester BEFORE INSERT OR UPDATE ON compliance.exemption
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_actor('requested_by');
CREATE TRIGGER exemption_b_grantor BEFORE INSERT OR UPDATE ON compliance.exemption
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_checker('granted_by', 'state', 'GRANTED', 'requested_by', 'granted_at');
CREATE OR REPLACE FUNCTION compliance.tg_exemption_fixed() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  IF OLD.state <> 'REQUESTED' AND (to_jsonb(NEW) - ARRAY['state','updated_at','row_version'])
                                  IS DISTINCT FROM (to_jsonb(OLD) - ARRAY['state','updated_at','row_version']) THEN
    RAISE EXCEPTION 'IMMUTABLE_RECORD: exemption % is %; its terms cannot change', OLD.exemption_id, OLD.state USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER exemption_c_fixed BEFORE UPDATE ON compliance.exemption FOR EACH ROW EXECUTE FUNCTION compliance.tg_exemption_fixed();
SELECT pg_temp.make_state_machine('compliance', 'exemption', 'state', ARRAY['exemption_id'], ARRAY['uuid']);
INSERT INTO compliance.exemption_transition (from_state, to_state, cause) VALUES
  ('(NEW)','REQUESTED','CREATE'),
  ('REQUESTED','GRANTED','STATE_CHANGE'),
  ('REQUESTED','REJECTED','STATE_CHANGE'),
  ('REQUESTED','CANCELLED','STATE_CHANGE'),
  ('GRANTED','EXPIRED','STATE_CHANGE'),
  ('GRANTED','REVOKED','STATE_CHANGE');

-- Check results: each belongs to a check run (new check_run_id) of the same kind, scheme and
-- order version, is added only while that run is RUNNING, and uses a rule version that is APPROVED
-- and valid on the check date.  A result covered by a temporary exemption names it
-- (BRL-D08-009: "every check result it affects shows it"); the exemption must be GRANTED, for the
-- same rule and scheme, and valid on the check date.
ALTER TABLE compliance.check_result
  ADD COLUMN check_run_id uuid NOT NULL,
  ADD COLUMN exemption_id uuid,
  ADD CONSTRAINT check_result_run_fk FOREIGN KEY (tenant_id, check_run_id) REFERENCES compliance.check_run (tenant_id, check_run_id),
  ADD CONSTRAINT check_result_exemption_fk FOREIGN KEY (tenant_id, exemption_id) REFERENCES compliance.exemption (tenant_id, exemption_id),
  ADD CONSTRAINT check_result_rule_version_fk FOREIGN KEY (tenant_id, rule_id, rule_version)
      REFERENCES compliance.rule_version (tenant_id, rule_id, version_no);
CREATE INDEX check_result_run_ix ON compliance.check_result (tenant_id, check_run_id);
CREATE OR REPLACE FUNCTION compliance.tg_check_result_rules() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE r compliance.check_run;
BEGIN
  SELECT * INTO r FROM compliance.check_run
   WHERE tenant_id = NEW.tenant_id AND check_run_id = NEW.check_run_id FOR SHARE;
  IF r.state IS DISTINCT FROM 'RUNNING' THEN
    RAISE EXCEPTION 'PARENT_FROZEN: results are added only while check run % is RUNNING', NEW.check_run_id USING ERRCODE = '23514';
  END IF;
  IF (NEW.check_kind, NEW.scheme_id, NEW.checked_on) IS DISTINCT FROM (r.check_kind, r.scheme_id, r.checked_on)
     OR (NEW.order_id, NEW.order_version) IS DISTINCT FROM (r.order_id, r.order_version) THEN
    RAISE EXCEPTION 'RUN_MISMATCH: a result must carry its run''s kind, scheme, date and order version' USING ERRCODE = '23514';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM compliance.rule_version v
                  WHERE v.tenant_id = NEW.tenant_id AND v.rule_id = NEW.rule_id AND v.version_no = NEW.rule_version
                    AND v.status = 'APPROVED' AND v.valid_period @> NEW.checked_on) THEN
    RAISE EXCEPTION 'RULE_NOT_IN_FORCE: rule version %/% is not APPROVED and valid on %', NEW.rule_id, NEW.rule_version, NEW.checked_on
      USING ERRCODE = '23514';
  END IF;
  IF NEW.exemption_id IS NOT NULL AND NOT EXISTS (
       SELECT 1 FROM compliance.exemption e
        WHERE e.tenant_id = NEW.tenant_id AND e.exemption_id = NEW.exemption_id AND e.state = 'GRANTED'
          AND e.rule_id = NEW.rule_id AND e.scheme_id = NEW.scheme_id AND e.valid_period @> NEW.checked_on) THEN
    RAISE EXCEPTION 'EXEMPTION_NOT_IN_FORCE: exemption % does not cover rule %, scheme % on %',
      NEW.exemption_id, NEW.rule_id, NEW.scheme_id, NEW.checked_on USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER check_result_rules BEFORE INSERT ON compliance.check_result
  FOR EACH ROW EXECUTE FUNCTION compliance.tg_check_result_rules();

-- Pre-trade override (EA-003 T7; PRD-008 FR-D08-024; PRD-005 BRL-D05-007): covers one order version
-- and the named BLOCK / INDETERMINATE results of one completed pre-trade check run of that version;
-- a mandatory reason; two approvals by distinct people - one as CCO, one as CIO, or their delegates
-- (SOD-04).  The database checks: the requester is the acting human user; each approval is by the
-- acting user, an active human who is neither the requester nor the other approver; the move to
-- APPROVED needs one APPROVE row for each of the two roles and no REJECT row; a REJECT row is needed
-- for REJECTED.  APPROVED also needs every BLOCK / INDETERMINATE result of the run to be named,
-- because the OMS then releases the whole order version.  Whether the approver really holds the CCO / CIO role or a delegation is checked by
-- the application (role scope, Q87).  At most one open or approved override per order version.
-- States [ASSUMPTION — Q96].
CREATE TABLE compliance.pretrade_override (
  tenant_id     uuid NOT NULL,
  override_id   uuid NOT NULL DEFAULT gen_random_uuid(),
  order_id      uuid NOT NULL,                 -- ID reference to trading."order" (M4)
  order_version integer NOT NULL,
  check_run_id  uuid NOT NULL,
  reason        text NOT NULL CHECK (length(btrim(reason)) > 0),
  state         text NOT NULL DEFAULT 'REQUESTED',
  requested_by  uuid NOT NULL,
  approval_request_id uuid,
  decided_at    timestamptz,
  created_at    timestamptz NOT NULL DEFAULT now(),
  updated_at    timestamptz NOT NULL DEFAULT now(),
  row_version   integer NOT NULL DEFAULT 1,
  PRIMARY KEY (tenant_id, override_id),
  FOREIGN KEY (tenant_id, check_run_id) REFERENCES compliance.check_run (tenant_id, check_run_id),
  CHECK ((state IN ('APPROVED','REJECTED')) = (decided_at IS NOT NULL)),
  CHECK (state <> 'APPROVED' OR approval_request_id IS NOT NULL)
);
CREATE UNIQUE INDEX pretrade_override_live_ux ON compliance.pretrade_override (tenant_id, order_id, order_version)
  WHERE state IN ('REQUESTED','APPROVED');
CREATE TRIGGER pretrade_override_version BEFORE UPDATE ON compliance.pretrade_override FOR EACH ROW EXECUTE FUNCTION platform.tg_bump_version();
CREATE TRIGGER pretrade_override_a_requester BEFORE INSERT OR UPDATE ON compliance.pretrade_override
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_actor('requested_by');
SELECT pg_temp.make_state_machine('compliance', 'pretrade_override', 'state', ARRAY['override_id'], ARRAY['uuid']);
INSERT INTO compliance.pretrade_override_transition (from_state, to_state, cause) VALUES
  ('(NEW)','REQUESTED','CREATE'),
  ('REQUESTED','APPROVED','STATE_CHANGE'),
  ('REQUESTED','REJECTED','STATE_CHANGE'),
  ('REQUESTED','CANCELLED','STATE_CHANGE');

CREATE TABLE compliance.pretrade_override_result (
  tenant_id     uuid NOT NULL,
  override_id   uuid NOT NULL,
  checked_on    date NOT NULL,
  result_id     uuid NOT NULL,
  PRIMARY KEY (tenant_id, override_id, checked_on, result_id),
  FOREIGN KEY (tenant_id, override_id) REFERENCES compliance.pretrade_override (tenant_id, override_id),
  FOREIGN KEY (tenant_id, checked_on, result_id) REFERENCES compliance.check_result (tenant_id, checked_on, result_id)
);
SELECT pg_temp.make_insert_only('compliance.pretrade_override_result');

CREATE TABLE compliance.pretrade_override_approval (
  tenant_id     uuid NOT NULL,
  override_id   uuid NOT NULL,
  approver_role text NOT NULL CHECK (approver_role IN ('CCO','CIO')),   -- role acted in (or delegate of)
  approver_user_id uuid NOT NULL,
  decision      text NOT NULL CHECK (decision IN ('APPROVE','REJECT')),
  comment       text,
  decided_at    timestamptz NOT NULL DEFAULT clock_timestamp(),
  PRIMARY KEY (tenant_id, override_id, approver_role),
  UNIQUE (tenant_id, override_id, approver_user_id),
  FOREIGN KEY (tenant_id, override_id) REFERENCES compliance.pretrade_override (tenant_id, override_id),
  CHECK (decision = 'APPROVE' OR length(btrim(coalesce(comment, ''))) > 0)
);
SELECT pg_temp.make_insert_only('compliance.pretrade_override_approval');
CREATE TRIGGER pretrade_override_approval_a_actor BEFORE INSERT ON compliance.pretrade_override_approval
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_actor('approver_user_id');

CREATE OR REPLACE FUNCTION compliance.tg_override_children() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE o compliance.pretrade_override;
BEGIN
  SELECT * INTO o FROM compliance.pretrade_override
   WHERE tenant_id = NEW.tenant_id AND override_id = NEW.override_id FOR SHARE;
  IF o.state IS DISTINCT FROM 'REQUESTED' THEN
    RAISE EXCEPTION 'PARENT_FROZEN: override % is %; its results and approvals are fixed', NEW.override_id, coalesce(o.state, 'missing')
      USING ERRCODE = '23514';
  END IF;
  IF TG_TABLE_NAME = 'pretrade_override_result' THEN
    IF NOT EXISTS (SELECT 1 FROM compliance.check_result r
                    WHERE r.tenant_id = NEW.tenant_id AND r.checked_on = NEW.checked_on AND r.result_id = NEW.result_id
                      AND r.check_run_id = o.check_run_id AND r.outcome IN ('BLOCK','INDETERMINATE')) THEN
      RAISE EXCEPTION 'NOT_A_BLOCK: an override covers only BLOCK or INDETERMINATE results of its own check run (FR-D08-024)'
        USING ERRCODE = '23514';
    END IF;
  ELSE
    IF NOT EXISTS (SELECT 1 FROM identity.app_user u
                    WHERE u.tenant_id = NEW.tenant_id AND u.user_id = NEW.approver_user_id
                      AND u.status = 'ACTIVE' AND NOT u.is_service_identity) THEN
      RAISE EXCEPTION 'NOT_A_CHECKER: an override is approved only by an active human user (AGENTS.md §2.1)' USING ERRCODE = '42501';
    END IF;
    IF NEW.approver_user_id = o.requested_by THEN
      RAISE EXCEPTION 'MAKER_CHECKER: the requester of override % cannot approve it (SOD-04)', NEW.override_id USING ERRCODE = '42501';
    END IF;
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER pretrade_override_result_b_check BEFORE INSERT ON compliance.pretrade_override_result
  FOR EACH ROW EXECUTE FUNCTION compliance.tg_override_children();
CREATE TRIGGER pretrade_override_approval_b_check BEFORE INSERT ON compliance.pretrade_override_approval
  FOR EACH ROW EXECUTE FUNCTION compliance.tg_override_children();

CREATE OR REPLACE FUNCTION compliance.tg_override_rules() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE r compliance.check_run; v_appr int; v_rej int;
BEGIN
  IF TG_OP = 'INSERT' THEN
    SELECT * INTO r FROM compliance.check_run WHERE tenant_id = NEW.tenant_id AND check_run_id = NEW.check_run_id;
    IF r.check_kind IS DISTINCT FROM 'PRE_TRADE' OR r.state IS DISTINCT FROM 'COMPLETED'
       OR r.overall_outcome NOT IN ('BLOCK','INDETERMINATE')
       OR (r.order_id, r.order_version) IS DISTINCT FROM (NEW.order_id, NEW.order_version) THEN
      RAISE EXCEPTION 'NOT_A_BLOCK: an override needs a completed BLOCK / INDETERMINATE pre-trade check run of the same order version'
        USING ERRCODE = '23514';
    END IF;
    NEW.decided_at := NULL;
    RETURN NEW;
  END IF;
  IF (to_jsonb(NEW) - ARRAY['state','decided_at','approval_request_id','updated_at','row_version'])
     IS DISTINCT FROM (to_jsonb(OLD) - ARRAY['state','decided_at','approval_request_id','updated_at','row_version'])
     OR (OLD.state <> 'REQUESTED' AND (NEW.approval_request_id, NEW.decided_at) IS DISTINCT FROM (OLD.approval_request_id, OLD.decided_at)) THEN
    RAISE EXCEPTION 'IMMUTABLE_RECORD: the order version, check run, reason and requester of override % never change', OLD.override_id
      USING ERRCODE = '42501';
  END IF;
  IF NEW.state IS DISTINCT FROM OLD.state THEN
    SELECT count(*) FILTER (WHERE decision = 'APPROVE'), count(*) FILTER (WHERE decision = 'REJECT')
      INTO v_appr, v_rej FROM compliance.pretrade_override_approval
     WHERE tenant_id = NEW.tenant_id AND override_id = NEW.override_id;
    IF NEW.state = 'APPROVED' THEN
      IF v_appr < 2 OR v_rej > 0 THEN
        RAISE EXCEPTION 'TWO_APPROVALS_NEEDED: override % has % approval(s) and % rejection(s); it needs CCO and CIO approvals by two people (FR-D08-024)',
          NEW.override_id, v_appr, v_rej USING ERRCODE = '23514';
      END IF;
      IF EXISTS (SELECT 1 FROM compliance.check_result cr
                  WHERE cr.tenant_id = NEW.tenant_id AND cr.check_run_id = NEW.check_run_id AND cr.outcome IN ('BLOCK','INDETERMINATE')
                    AND NOT EXISTS (SELECT 1 FROM compliance.pretrade_override_result x
                                     WHERE x.tenant_id = cr.tenant_id AND x.override_id = NEW.override_id
                                       AND x.checked_on = cr.checked_on AND x.result_id = cr.result_id)) THEN
        RAISE EXCEPTION 'RESULT_NOT_NAMED: override % does not name every BLOCK / INDETERMINATE result of its check run; the OMS releases the whole order version, so each must be named (FR-D08-024)',
          NEW.override_id USING ERRCODE = '23514';
      END IF;
    ELSIF NEW.state = 'REJECTED' AND v_rej = 0 THEN
      RAISE EXCEPTION 'NO_REJECTION: override % is rejected only by a recorded REJECT decision', NEW.override_id USING ERRCODE = '23514';
    END IF;
    NEW.decided_at := CASE WHEN NEW.state IN ('APPROVED','REJECTED') THEN clock_timestamp() END;
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER pretrade_override_b_rules BEFORE INSERT OR UPDATE ON compliance.pretrade_override
  FOR EACH ROW EXECUTE FUNCTION compliance.tg_override_rules();

-- Breach lifecycle: PRD-008 §4.4 diagram as a state machine (the DDL-000 CHECK keeps the same 8
-- states).  PLAN_APPROVED needs an APPROVED cure-plan version (checked after the state machine); REGULARISED needs the approval
-- request of the CCO + CEO decision (CAP-D08-011); created_at / created_by added.
ALTER TABLE compliance.breach
  ADD COLUMN regularisation_request_id uuid,
  ADD COLUMN created_at timestamptz NOT NULL DEFAULT now(),
  ADD COLUMN created_by uuid DEFAULT platform.current_user_id(),
  ADD CONSTRAINT breach_regularised_ck CHECK (status NOT IN ('REGULARISED') OR regularisation_request_id IS NOT NULL);
CREATE TRIGGER breach_version BEFORE UPDATE ON compliance.breach FOR EACH ROW EXECUTE FUNCTION platform.tg_bump_version();
SELECT pg_temp.make_state_machine('compliance', 'breach', 'status', ARRAY['breach_id'], ARRAY['uuid']);
INSERT INTO compliance.breach_transition (from_state, to_state, cause) VALUES
  ('(NEW)','OPEN','CREATE'),
  ('OPEN','ACKNOWLEDGED','STATE_CHANGE'),
  ('ACKNOWLEDGED','PLAN_SUBMITTED','STATE_CHANGE'),
  ('PLAN_SUBMITTED','PLAN_APPROVED','STATE_CHANGE'),
  ('PLAN_SUBMITTED','ACKNOWLEDGED','REJECT'),
  ('PLAN_APPROVED','CURED','STATE_CHANGE'),
  ('OPEN','CURED','STATE_CHANGE'),
  ('PLAN_APPROVED','ESCALATED','STATE_CHANGE'),
  ('ESCALATED','REGULARISED','STATE_CHANGE'),
  ('CURED','RESOLVED','STATE_CHANGE'),
  ('REGULARISED','RESOLVED','STATE_CHANGE');

-- Investigation notes and cure-plan versions of a breach (VR).
CREATE TABLE compliance.breach_investigation (
  tenant_id     uuid NOT NULL,
  breach_id     uuid NOT NULL,
  version_no    integer NOT NULL CHECK (version_no > 0),
  findings      text NOT NULL,
  root_cause    text,
  status        text NOT NULL DEFAULT 'DRAFT',
  maker_user_id uuid NOT NULL,
  approval_request_id uuid,
  created_at    timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (tenant_id, breach_id, version_no),
  FOREIGN KEY (tenant_id, breach_id) REFERENCES compliance.breach (tenant_id, breach_id),
  CHECK (status NOT IN ('APPROVED','SUPERSEDED') OR approval_request_id IS NOT NULL)
);
SELECT pg_temp.make_vr('compliance', 'breach_investigation', ARRAY['breach_id','version_no'], ARRAY['uuid','integer']);
CREATE TABLE compliance.cure_plan (
  tenant_id     uuid NOT NULL,
  breach_id     uuid NOT NULL,
  version_no    integer NOT NULL CHECK (version_no > 0),
  plan_text     text NOT NULL,
  target_date   date NOT NULL,
  status        text NOT NULL DEFAULT 'DRAFT',
  maker_user_id uuid NOT NULL,
  approval_request_id uuid,
  created_at    timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (tenant_id, breach_id, version_no),
  FOREIGN KEY (tenant_id, breach_id) REFERENCES compliance.breach (tenant_id, breach_id),
  CHECK (status NOT IN ('APPROVED','SUPERSEDED') OR approval_request_id IS NOT NULL)
);
SELECT pg_temp.make_vr('compliance', 'cure_plan', ARRAY['breach_id','version_no'], ARRAY['uuid','integer']);
CREATE OR REPLACE FUNCTION compliance.tg_breach_plan_gate() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  IF NEW.status = 'PLAN_APPROVED' AND OLD.status <> 'PLAN_APPROVED'
     AND NOT EXISTS (SELECT 1 FROM compliance.cure_plan p
                      WHERE p.tenant_id = NEW.tenant_id AND p.breach_id = NEW.breach_id AND p.status = 'APPROVED') THEN
    RAISE EXCEPTION 'NO_APPROVED_PLAN: breach % needs an APPROVED cure-plan version before PLAN_APPROVED', NEW.breach_id
      USING ERRCODE = '23514';
  END IF;
  IF (NEW.scheme_id, NEW.rule_id, NEW.rule_version, NEW.breach_type, NEW.detected_on, NEW.created_at)
     IS DISTINCT FROM (OLD.scheme_id, OLD.rule_id, OLD.rule_version, OLD.breach_type, OLD.detected_on, OLD.created_at) THEN
    RAISE EXCEPTION 'IMMUTABLE_RECORD: a breach''s scheme, rule, type and detection date never change' USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER x_breach_plan_gate BEFORE UPDATE ON compliance.breach FOR EACH ROW EXECUTE FUNCTION compliance.tg_breach_plan_gate();

-- Regulatory report definitions (VR) and runs (SM) with filing acknowledgement.  A run cites an
-- APPROVED definition version; it is approved by an active human other than its preparer before it
-- is filed; the acknowledgement reference is required for ACKNOWLEDGED.  States [ASSUMPTION — Q96].
CREATE TABLE compliance.report_definition (
  tenant_id     uuid NOT NULL REFERENCES platform.tenant,
  report_code   text NOT NULL CHECK (report_code ~ '^[A-Z][A-Z0-9_]{1,60}$'),
  version_no    integer NOT NULL CHECK (version_no > 0),
  name          text NOT NULL,
  recipient     text NOT NULL,                 -- SEBI, AMFI, TRUSTEES, BOARD ... (data)
  frequency     text NOT NULL,                 -- from approved parameters (BRL-D08-010) [REG — VAL]
  template_document_id uuid,                   -- ID reference to documents.document (M4)
  valid_period  daterange NOT NULL CHECK (NOT isempty(valid_period) AND lower(valid_period) IS NOT NULL),
  status        text NOT NULL DEFAULT 'DRAFT',
  maker_user_id uuid NOT NULL,
  approval_request_id uuid,
  created_at    timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (tenant_id, report_code, version_no),
  CHECK (status NOT IN ('APPROVED','SUPERSEDED') OR approval_request_id IS NOT NULL),
  EXCLUDE USING gist (tenant_id WITH =, report_code WITH =, valid_period WITH &&) WHERE (status = 'APPROVED')
);
SELECT pg_temp.make_vr('compliance', 'report_definition', ARRAY['report_code','version_no'], ARRAY['text','integer']);
CREATE TABLE compliance.report_run (
  tenant_id     uuid NOT NULL,
  report_run_id uuid NOT NULL DEFAULT gen_random_uuid(),
  report_code   text NOT NULL,
  version_no    integer NOT NULL,
  period        daterange NOT NULL CHECK (NOT isempty(period) AND NOT lower_inf(period) AND NOT upper_inf(period)),
  content_document_id uuid,                    -- ID reference to documents.document (M4)
  content_sha256 bytea CHECK (content_sha256 IS NULL OR length(content_sha256) = 32),
  state         text NOT NULL DEFAULT 'DRAFT',
  prepared_by   uuid NOT NULL,
  approved_by   uuid,
  approved_at   timestamptz,
  filed_at      timestamptz,
  filing_ack_ref text,
  approval_request_id uuid,
  created_at    timestamptz NOT NULL DEFAULT now(),
  updated_at    timestamptz NOT NULL DEFAULT now(),
  row_version   integer NOT NULL DEFAULT 1,
  PRIMARY KEY (tenant_id, report_run_id),
  FOREIGN KEY (tenant_id, report_code, version_no) REFERENCES compliance.report_definition (tenant_id, report_code, version_no),
  CHECK (state NOT IN ('APPROVED','FILED','ACKNOWLEDGED') OR (approved_by IS NOT NULL AND approval_request_id IS NOT NULL
                                                             AND content_sha256 IS NOT NULL)),
  CHECK (state NOT IN ('FILED','ACKNOWLEDGED') OR filed_at IS NOT NULL),
  CHECK (state <> 'ACKNOWLEDGED' OR filing_ack_ref IS NOT NULL)
);
CREATE TRIGGER report_run_version BEFORE UPDATE ON compliance.report_run FOR EACH ROW EXECUTE FUNCTION platform.tg_bump_version();
CREATE TRIGGER report_run_a_preparer BEFORE INSERT OR UPDATE ON compliance.report_run
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_actor('prepared_by');
CREATE TRIGGER report_run_b_approver BEFORE INSERT OR UPDATE ON compliance.report_run
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_checker('approved_by', 'state', 'APPROVED', 'prepared_by', 'approved_at');
CREATE OR REPLACE FUNCTION compliance.tg_report_run_rules() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  IF TG_OP = 'INSERT' OR NEW.version_no <> OLD.version_no THEN
    IF NOT EXISTS (SELECT 1 FROM compliance.report_definition d
                    WHERE d.tenant_id = NEW.tenant_id AND d.report_code = NEW.report_code AND d.version_no = NEW.version_no
                      AND d.status = 'APPROVED') THEN
      RAISE EXCEPTION 'DEFINITION_NOT_APPROVED: report % version % is not APPROVED', NEW.report_code, NEW.version_no USING ERRCODE = '23514';
    END IF;
  END IF;
  IF TG_OP = 'UPDATE' AND OLD.state NOT IN ('DRAFT')
     AND (to_jsonb(NEW) - ARRAY['state','approved_by','approved_at','approval_request_id','filed_at','filing_ack_ref','updated_at','row_version'])
         IS DISTINCT FROM
         (to_jsonb(OLD) - ARRAY['state','approved_by','approved_at','approval_request_id','filed_at','filing_ack_ref','updated_at','row_version']) THEN
    RAISE EXCEPTION 'IMMUTABLE_RECORD: report run % is %; its content cannot change', OLD.report_run_id, OLD.state USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER report_run_c_rules BEFORE INSERT OR UPDATE ON compliance.report_run
  FOR EACH ROW EXECUTE FUNCTION compliance.tg_report_run_rules();
SELECT pg_temp.make_state_machine('compliance', 'report_run', 'state', ARRAY['report_run_id'], ARRAY['uuid']);
INSERT INTO compliance.report_run_transition (from_state, to_state, cause) VALUES
  ('(NEW)','DRAFT','CREATE'),
  ('DRAFT','PENDING_APPROVAL','STATE_CHANGE'),
  ('PENDING_APPROVAL','APPROVED','STATE_CHANGE'),
  ('PENDING_APPROVAL','DRAFT','REJECT'),
  ('APPROVED','FILED','STATE_CHANGE'),
  ('FILED','ACKNOWLEDGED','STATE_CHANGE'),
  ('DRAFT','CANCELLED','STATE_CHANGE');

-- Evidence packs (CAP-D08-013): a list of what a pack contains, with the content kept in Documents.
CREATE TABLE compliance.evidence_pack (
  tenant_id     uuid NOT NULL,
  pack_id       uuid NOT NULL DEFAULT gen_random_uuid(),
  subject_type  text NOT NULL CHECK (subject_type IN ('CHECK_RUN','BREACH','OVERRIDE','EXEMPTION','REPORT_RUN','RULE_VERSION')),
  subject_id    uuid NOT NULL,
  document_id   uuid NOT NULL,                 -- ID reference to documents.document (M4)
  content_sha256 bytea NOT NULL CHECK (length(content_sha256) = 32),
  created_at    timestamptz NOT NULL DEFAULT clock_timestamp(),
  created_by    uuid DEFAULT platform.current_user_id(),
  PRIMARY KEY (tenant_id, pack_id),
  FOREIGN KEY (tenant_id) REFERENCES platform.tenant
);
SELECT pg_temp.make_insert_only('compliance.evidence_pack');

-- ---------------------------------------------------------------------
-- 02  trading - additions of Step 16c (OMS module, D05)
-- ---------------------------------------------------------------------
-- The OMS's own copy of Compliance's decision on a pre-trade override (EA-003 T7: Compliance owns
-- the record; the OMS acts on the outcome).  Written by the OMS from Compliance's interface
-- (ID references, M4).  Insert-only; at most one APPROVED decision per order version.
CREATE TABLE trading.override_ref (
  tenant_id     uuid NOT NULL,
  override_id   uuid NOT NULL,
  order_id      uuid NOT NULL,
  order_version integer NOT NULL,
  decision      text NOT NULL CHECK (decision IN ('APPROVED','REJECTED')),
  decided_at    timestamptz NOT NULL,
  recorded_at   timestamptz NOT NULL DEFAULT clock_timestamp(),
  recorded_by   uuid DEFAULT platform.current_user_id(),
  PRIMARY KEY (tenant_id, override_id),
  FOREIGN KEY (tenant_id, order_id, order_version) REFERENCES trading.order_version (tenant_id, order_id, order_version)
);
CREATE UNIQUE INDEX override_ref_approved_ux ON trading.override_ref (tenant_id, order_id, order_version) WHERE decision = 'APPROVED';
SELECT pg_temp.make_insert_only('trading.override_ref');
-- The person or worker that recorded the copy is the acting user, never a typed-in value.  The
-- copy may be written by the OMS's event consumer (a service identity), so service identities are
-- not refused here; a copy without a matching Compliance record is found by the reconciliation
-- view in 07 (owner question Q97).
CREATE TRIGGER override_ref_actor BEFORE INSERT ON trading.override_ref
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_actor('recorded_by');

-- BRL-D05-007, FR-D08-024: COMPLIANCE_BLOCKED -> OVERRIDE_REQUESTED -> OVERRIDE_APPROVED.  The move
-- to OVERRIDE_APPROVED needs an APPROVED override decision for the order's CURRENT version (so an
-- override of v1 never covers v2, AC-US-D08-011-1).  The move to OVERRIDE_REQUESTED needs a BLOCK or
-- INDETERMINATE pre-trade result for the current version.  Named so it fires after order_author,
-- order_owner and order_state_machine (BEFORE triggers fire in name order).
CREATE OR REPLACE FUNCTION trading.tg_order_override_gate() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  IF NEW.state = 'OVERRIDE_REQUESTED' AND OLD.state <> 'OVERRIDE_REQUESTED'
     AND NOT EXISTS (SELECT 1 FROM trading.compliance_result_ref r
                      WHERE r.tenant_id = NEW.tenant_id AND r.order_id = NEW.order_id AND r.order_version = NEW.order_version
                        AND r.check_kind = 'PRE_TRADE' AND r.outcome IN ('BLOCK','INDETERMINATE')) THEN
    RAISE EXCEPTION 'COMPLIANCE_OUTCOME: order % version % has no BLOCK result to override', NEW.order_id, NEW.order_version
      USING ERRCODE = '23514';
  END IF;
  IF NEW.state = 'OVERRIDE_APPROVED' AND OLD.state <> 'OVERRIDE_APPROVED'
     AND NOT EXISTS (SELECT 1 FROM trading.override_ref o
                      WHERE o.tenant_id = NEW.tenant_id AND o.order_id = NEW.order_id AND o.order_version = NEW.order_version
                        AND o.decision = 'APPROVED') THEN
    RAISE EXCEPTION 'NO_APPROVED_OVERRIDE: order % version % has no approved pre-trade override (BRL-D05-007)', NEW.order_id, NEW.order_version
      USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER order_x_override_gate BEFORE UPDATE ON trading.order
  FOR EACH ROW EXECUTE FUNCTION trading.tg_order_override_gate();

-- ---------------------------------------------------------------------
-- 03  risk  (Risk module, D09; DA-001 §4.12)
-- ---------------------------------------------------------------------
-- Risk limits are Compliance rules of class INTERNAL_RISK (owner decision D-33); this schema keeps
-- models, runs, results, scenarios, alert thresholds, alerts and packs.  Long time series live in
-- the analytical store (ADR-0007, DA-001 §6.2).

-- Model inventory (MU) and model versions (VR).  BRL-D09-002 (owner decision D-36): no version is
-- APPROVED (goes live) without a PASSED validation recorded by someone other than the version's
-- developer (its maker); the approver (Risk officer, checked by the application) is the acting
-- human user at the move to APPROVED and is not the developer.
CREATE TABLE risk.risk_model (
  tenant_id     uuid NOT NULL REFERENCES platform.tenant,
  model_id      uuid NOT NULL DEFAULT gen_random_uuid(),
  model_code    text NOT NULL CHECK (model_code ~ '^[A-Z][A-Z0-9_]{1,60}$'),
  metric_family text NOT NULL,                 -- e.g. VAR, DURATION, LIQUIDITY (data)
  name          text NOT NULL,
  owner_user_id uuid NOT NULL,
  created_at    timestamptz NOT NULL DEFAULT now(),
  created_by    uuid DEFAULT platform.current_user_id(),
  updated_at    timestamptz NOT NULL DEFAULT now(),
  row_version   integer NOT NULL DEFAULT 1,
  PRIMARY KEY (tenant_id, model_id),
  UNIQUE (tenant_id, model_code)
);
CREATE TRIGGER risk_model_version BEFORE UPDATE ON risk.risk_model FOR EACH ROW EXECUTE FUNCTION platform.tg_bump_version();
CREATE TABLE risk.risk_model_version (
  tenant_id      uuid NOT NULL,
  model_id       uuid NOT NULL,
  version_no     integer NOT NULL CHECK (version_no > 0),
  engine_version text NOT NULL CHECK (engine_version ~ '^FE-05@'),
  parameters     jsonb NOT NULL,               -- model parameters whose shape is FE-05's (M20)
  valid_period   daterange NOT NULL CHECK (NOT isempty(valid_period) AND lower(valid_period) IS NOT NULL),
  status         text NOT NULL DEFAULT 'DRAFT',
  maker_user_id  uuid NOT NULL,                -- the developer
  approved_by    uuid,
  approved_at    timestamptz,
  approval_request_id uuid,
  created_at     timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (tenant_id, model_id, version_no),
  FOREIGN KEY (tenant_id, model_id) REFERENCES risk.risk_model (tenant_id, model_id),
  CHECK (status NOT IN ('APPROVED','SUPERSEDED') OR (approval_request_id IS NOT NULL AND approved_by IS NOT NULL)),
  EXCLUDE USING gist (tenant_id WITH =, model_id WITH =, valid_period WITH &&) WHERE (status = 'APPROVED')
);
SELECT pg_temp.make_vr('risk', 'risk_model_version', ARRAY['model_id','version_no'], ARRAY['uuid','integer']);
CREATE TRIGGER risk_model_version_checker BEFORE INSERT OR UPDATE ON risk.risk_model_version
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_checker('approved_by', 'status', 'APPROVED', 'maker_user_id', 'approved_at');

-- Validation records (IO).  The validator is inside the AMC (an active user, the acting user) or
-- outside (a named firm, recorded by the acting user with its report as evidence) - D-36.  In both
-- cases the person recording it is not the version's developer.
CREATE TABLE risk.model_validation (
  tenant_id      uuid NOT NULL,
  validation_id  uuid NOT NULL DEFAULT gen_random_uuid(),
  model_id       uuid NOT NULL,
  version_no     integer NOT NULL,
  validator_kind text NOT NULL CHECK (validator_kind IN ('INTERNAL','EXTERNAL')),
  validator_user_id uuid NOT NULL,             -- the acting user (INTERNAL: the validator; EXTERNAL: who recorded it)
  external_validator_name text,
  evidence_document_id uuid,                   -- ID reference to documents.document (M4)
  outcome        text NOT NULL CHECK (outcome IN ('PASSED','PASSED_WITH_CONDITIONS','FAILED')),
  conditions     text,
  validated_at   timestamptz NOT NULL DEFAULT clock_timestamp(),
  PRIMARY KEY (tenant_id, validation_id),
  FOREIGN KEY (tenant_id, model_id, version_no) REFERENCES risk.risk_model_version (tenant_id, model_id, version_no),
  CHECK ((validator_kind = 'EXTERNAL') = (external_validator_name IS NOT NULL)),
  CHECK (validator_kind = 'INTERNAL' OR evidence_document_id IS NOT NULL),
  CHECK ((outcome = 'PASSED_WITH_CONDITIONS') = (conditions IS NOT NULL))
);
SELECT pg_temp.make_insert_only('risk.model_validation');
CREATE TRIGGER model_validation_a_actor BEFORE INSERT ON risk.model_validation
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_actor('validator_user_id');
CREATE OR REPLACE FUNCTION risk.tg_model_validation_independent() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  IF EXISTS (SELECT 1 FROM identity.app_user u WHERE u.tenant_id = NEW.tenant_id AND u.user_id = NEW.validator_user_id
                AND u.is_service_identity) THEN
    RAISE EXCEPTION 'NOT_A_CHECKER: a model validation is recorded by a person, not a service identity' USING ERRCODE = '42501';
  END IF;
  IF EXISTS (SELECT 1 FROM risk.risk_model_version v
              WHERE v.tenant_id = NEW.tenant_id AND v.model_id = NEW.model_id AND v.version_no = NEW.version_no
                AND v.maker_user_id = NEW.validator_user_id) THEN
    RAISE EXCEPTION 'MAKER_CHECKER: the developer of model version %/% cannot record its validation (BRL-D09-002, D-36)',
      NEW.model_id, NEW.version_no USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER model_validation_b_independent BEFORE INSERT ON risk.model_validation
  FOR EACH ROW EXECUTE FUNCTION risk.tg_model_validation_independent();
CREATE OR REPLACE FUNCTION risk.tg_model_version_validated() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  IF NEW.status = 'APPROVED' AND OLD.status <> 'APPROVED'
     AND NOT EXISTS (SELECT 1 FROM risk.model_validation m
                      WHERE m.tenant_id = NEW.tenant_id AND m.model_id = NEW.model_id AND m.version_no = NEW.version_no
                        AND m.outcome IN ('PASSED','PASSED_WITH_CONDITIONS')
                        AND NOT EXISTS (SELECT 1 FROM risk.model_validation f
                                         WHERE f.tenant_id = m.tenant_id AND f.model_id = m.model_id AND f.version_no = m.version_no
                                           AND f.outcome = 'FAILED' AND f.validated_at > m.validated_at)) THEN
    RAISE EXCEPTION 'NOT_VALIDATED: model version %/% has no independent passed validation (BRL-D09-002)', NEW.model_id, NEW.version_no
      USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER risk_model_version_validated BEFORE UPDATE ON risk.risk_model_version
  FOR EACH ROW EXECUTE FUNCTION risk.tg_model_version_validated();

-- Stress-scenario library (VR, BRL-D09-008) with its shocks as rows (M20: values are columns).
CREATE TABLE risk.scenario (
  tenant_id      uuid NOT NULL REFERENCES platform.tenant,
  scenario_id    uuid NOT NULL,
  version_no     integer NOT NULL CHECK (version_no > 0),
  scenario_code  text NOT NULL,
  name           text NOT NULL,
  description    text,
  status         text NOT NULL DEFAULT 'DRAFT',
  maker_user_id  uuid NOT NULL,
  approval_request_id uuid,
  created_at     timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (tenant_id, scenario_id, version_no),
  CHECK (status NOT IN ('APPROVED','SUPERSEDED') OR approval_request_id IS NOT NULL)
);
SELECT pg_temp.make_vr('risk', 'scenario', ARRAY['scenario_id','version_no'], ARRAY['uuid','integer']);
CREATE TABLE risk.scenario_shock (
  tenant_id      uuid NOT NULL,
  scenario_id    uuid NOT NULL,
  version_no     integer NOT NULL,
  risk_factor    text NOT NULL,                -- e.g. a curve point, an index, a spread bucket (data)
  shock_kind     text NOT NULL CHECK (shock_kind IN ('ABSOLUTE','RELATIVE')),
  shock_value    numeric(20,10) NOT NULL,      -- ratio kind; FE-05 (Step 21) sets the scale (DA-001 §3.7)
  PRIMARY KEY (tenant_id, scenario_id, version_no, risk_factor),
  FOREIGN KEY (tenant_id, scenario_id, version_no) REFERENCES risk.scenario (tenant_id, scenario_id, version_no)
);
CREATE TRIGGER scenario_shock_draft_only BEFORE INSERT OR UPDATE OR DELETE ON risk.scenario_shock
  FOR EACH ROW EXECUTE FUNCTION platform.tg_parent_state_guard('risk.scenario', 'status', 'DRAFT',
                                                               'tenant_id', 'scenario_id', 'version_no');

-- One risk run per scheme and date (WF-033) with input manifest (M13); a re-run is a new run with a
-- higher run_no that names the run it supersedes (BRL-D09-001, FR-D09-020).
CREATE TABLE risk.risk_run (
  tenant_id      uuid NOT NULL,
  risk_run_id    uuid NOT NULL DEFAULT gen_random_uuid(),
  scheme_id      uuid NOT NULL,
  as_of_date     date NOT NULL,
  run_no         integer NOT NULL DEFAULT 1 CHECK (run_no > 0),
  supersedes_run_id uuid,
  snapshot_id    uuid NOT NULL,                -- ID reference to portfolio.snapshot (frozen, M4)
  input_manifest jsonb NOT NULL,
  engine_version text NOT NULL CHECK (engine_version ~ '^FE-05@'),
  state          text NOT NULL DEFAULT 'REQUESTED',
  status_reason  text,                         -- e.g. why the scheme was held (BRL-D09-006)
  requested_by   uuid NOT NULL,
  started_at     timestamptz,
  finished_at    timestamptz,
  created_at     timestamptz NOT NULL DEFAULT now(),
  updated_at     timestamptz NOT NULL DEFAULT now(),
  row_version    integer NOT NULL DEFAULT 1,
  PRIMARY KEY (tenant_id, risk_run_id),
  UNIQUE (tenant_id, scheme_id, as_of_date, run_no),
  FOREIGN KEY (tenant_id, scheme_id) REFERENCES product.scheme (tenant_id, scheme_id),
  FOREIGN KEY (tenant_id, supersedes_run_id) REFERENCES risk.risk_run (tenant_id, risk_run_id),
  CHECK ((run_no = 1) = (supersedes_run_id IS NULL))
);
SELECT pg_temp.make_engine_run('risk', 'risk_run', 'risk_run_id');

-- Results: added only while their run is RUNNING; insert-only.  metric_value is a placeholder of
-- the "ratio / measure" kind until FE-05 (Step 21) sets the scale of each measure (DA-001 §3.7).
CREATE TABLE risk.metric_result (
  tenant_id      uuid NOT NULL,
  risk_run_id    uuid NOT NULL,
  metric_code    text NOT NULL,
  scope_key      text NOT NULL DEFAULT 'SCHEME',
  model_id       uuid NOT NULL,
  model_version_no integer NOT NULL,
  metric_value   numeric(30,10) NOT NULL,
  is_interpolated boolean NOT NULL DEFAULT false,
  recorded_at    timestamptz NOT NULL DEFAULT clock_timestamp(),
  PRIMARY KEY (tenant_id, risk_run_id, metric_code, scope_key),
  FOREIGN KEY (tenant_id, risk_run_id) REFERENCES risk.risk_run (tenant_id, risk_run_id),
  FOREIGN KEY (tenant_id, model_id, model_version_no) REFERENCES risk.risk_model_version (tenant_id, model_id, version_no)
);
CREATE TABLE risk.stress_result (
  tenant_id      uuid NOT NULL,
  risk_run_id    uuid NOT NULL,
  scenario_id    uuid NOT NULL,
  version_no     integer NOT NULL,
  metric_code    text NOT NULL,
  result_value   numeric(30,10) NOT NULL,
  recorded_at    timestamptz NOT NULL DEFAULT clock_timestamp(),
  PRIMARY KEY (tenant_id, risk_run_id, scenario_id, version_no, metric_code),
  FOREIGN KEY (tenant_id, risk_run_id) REFERENCES risk.risk_run (tenant_id, risk_run_id),
  FOREIGN KEY (tenant_id, scenario_id, version_no) REFERENCES risk.scenario (tenant_id, scenario_id, version_no)
);
CREATE TABLE risk.attribution_result (
  tenant_id      uuid NOT NULL,
  risk_run_id    uuid NOT NULL,
  factor_code    text NOT NULL,
  contribution   numeric(30,10) NOT NULL,
  recorded_at    timestamptz NOT NULL DEFAULT clock_timestamp(),
  PRIMARY KEY (tenant_id, risk_run_id, factor_code),
  FOREIGN KEY (tenant_id, risk_run_id) REFERENCES risk.risk_run (tenant_id, risk_run_id)
);
-- Counterparty exposure per date (T5), summary only.  risk_run_id added to the key (DA-001 §11):
-- a re-run writes its own rows.
CREATE TABLE risk.counterparty_exposure (
  tenant_id      uuid NOT NULL,
  as_of_date     date NOT NULL,
  counterparty_id uuid NOT NULL,
  risk_run_id    uuid NOT NULL,
  exposure_amount numeric(24,4) NOT NULL,
  recorded_at    timestamptz NOT NULL DEFAULT clock_timestamp(),
  PRIMARY KEY (tenant_id, as_of_date, counterparty_id, risk_run_id),
  FOREIGN KEY (tenant_id, counterparty_id) REFERENCES master.counterparty (tenant_id, counterparty_id),
  FOREIGN KEY (tenant_id, risk_run_id) REFERENCES risk.risk_run (tenant_id, risk_run_id)
);
DO $$
DECLARE t text;
BEGIN
  FOREACH t IN ARRAY ARRAY['metric_result','stress_result','attribution_result','counterparty_exposure'] LOOP
    PERFORM pg_temp.make_insert_only(format('risk.%I', t)::regclass);
    EXECUTE format('CREATE TRIGGER %I BEFORE INSERT ON risk.%I FOR EACH ROW EXECUTE FUNCTION
                    platform.tg_parent_state_guard(''risk.risk_run'', ''state'', ''RUNNING'', ''tenant_id'', ''risk_run_id'')',
                   t || '_while_running', t);
  END LOOP;
END $$;
-- Results use only APPROVED model versions and APPROVED scenario versions (BRL-D09-002, -008).
CREATE OR REPLACE FUNCTION risk.tg_result_inputs_approved() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  IF TG_TABLE_NAME = 'metric_result' THEN
    IF NOT EXISTS (SELECT 1 FROM risk.risk_model_version v WHERE v.tenant_id = NEW.tenant_id AND v.model_id = NEW.model_id
                      AND v.version_no = NEW.model_version_no AND v.status = 'APPROVED') THEN
      RAISE EXCEPTION 'MODEL_NOT_APPROVED: model version %/% is not APPROVED (BRL-D09-002)', NEW.model_id, NEW.model_version_no
        USING ERRCODE = '23514';
    END IF;
  ELSE
    IF NOT EXISTS (SELECT 1 FROM risk.scenario s WHERE s.tenant_id = NEW.tenant_id AND s.scenario_id = NEW.scenario_id
                      AND s.version_no = NEW.version_no AND s.status = 'APPROVED') THEN
      RAISE EXCEPTION 'SCENARIO_NOT_APPROVED: scenario version %/% is not APPROVED (BRL-D09-008)', NEW.scenario_id, NEW.version_no
        USING ERRCODE = '23514';
    END IF;
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER metric_result_inputs_approved BEFORE INSERT ON risk.metric_result
  FOR EACH ROW EXECUTE FUNCTION risk.tg_result_inputs_approved();
CREATE TRIGGER stress_result_inputs_approved BEFORE INSERT ON risk.stress_result
  FOR EACH ROW EXECUTE FUNCTION risk.tg_result_inputs_approved();

-- Alert thresholds (early-warning levels, VR; values are tenant data, BRL-D09-005, D-46 style).
CREATE TABLE risk.alert_threshold (
  tenant_id      uuid NOT NULL REFERENCES platform.tenant,
  threshold_id   uuid NOT NULL,
  version_no     integer NOT NULL CHECK (version_no > 0),
  metric_code    text NOT NULL,
  scope_key      text NOT NULL DEFAULT '*',
  direction      text NOT NULL CHECK (direction IN ('ABOVE','BELOW')),
  threshold_value numeric(30,10) NOT NULL,
  escalate_after interval NOT NULL CHECK (escalate_after > interval '0'),
  valid_period   daterange NOT NULL CHECK (NOT isempty(valid_period) AND lower(valid_period) IS NOT NULL),
  status         text NOT NULL DEFAULT 'DRAFT',
  maker_user_id  uuid NOT NULL,
  approval_request_id uuid,
  created_at     timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (tenant_id, threshold_id, version_no),
  CHECK (status NOT IN ('APPROVED','SUPERSEDED') OR approval_request_id IS NOT NULL),
  EXCLUDE USING gist (tenant_id WITH =, threshold_id WITH =, valid_period WITH &&) WHERE (status = 'APPROVED')
);
SELECT pg_temp.make_vr('risk', 'alert_threshold', ARRAY['threshold_id','version_no'], ARRAY['uuid','integer']);

-- Alerts with owner, status and escalation history (WF-033).  An alert is raised by a completed or
-- running risk run against an APPROVED threshold version; closing needs the owner's comment.
-- History table risk.risk_alert_history (DA-001 §4.12).  States [ASSUMPTION — Q96].
CREATE TABLE risk.risk_alert (
  tenant_id      uuid NOT NULL,
  alert_id       uuid NOT NULL DEFAULT gen_random_uuid(),
  risk_run_id    uuid NOT NULL,
  threshold_id   uuid NOT NULL,
  threshold_version_no integer NOT NULL,
  scheme_id      uuid NOT NULL,
  metric_code    text NOT NULL,
  observed_value numeric(30,10) NOT NULL,
  owner_user_id  uuid NOT NULL,
  due_at         timestamptz NOT NULL,
  state          text NOT NULL DEFAULT 'RAISED',
  closure_comment text,
  closed_by      uuid,
  created_at     timestamptz NOT NULL DEFAULT now(),
  updated_at     timestamptz NOT NULL DEFAULT now(),
  row_version    integer NOT NULL DEFAULT 1,
  PRIMARY KEY (tenant_id, alert_id),
  FOREIGN KEY (tenant_id, risk_run_id) REFERENCES risk.risk_run (tenant_id, risk_run_id),
  FOREIGN KEY (tenant_id, threshold_id, threshold_version_no) REFERENCES risk.alert_threshold (tenant_id, threshold_id, version_no),
  FOREIGN KEY (tenant_id, scheme_id) REFERENCES product.scheme (tenant_id, scheme_id),
  CHECK ((state = 'CLOSED') = (closed_by IS NOT NULL)),
  CHECK (state <> 'CLOSED' OR length(btrim(coalesce(closure_comment, ''))) > 0)
);
CREATE TRIGGER risk_alert_version BEFORE UPDATE ON risk.risk_alert FOR EACH ROW EXECUTE FUNCTION platform.tg_bump_version();
CREATE TRIGGER risk_alert_closer BEFORE INSERT OR UPDATE ON risk.risk_alert
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_checker('closed_by', 'state', 'CLOSED', '');
CREATE OR REPLACE FUNCTION risk.tg_risk_alert_rules() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  IF TG_OP = 'INSERT' THEN
    IF NOT EXISTS (SELECT 1 FROM risk.alert_threshold t
                    WHERE t.tenant_id = NEW.tenant_id AND t.threshold_id = NEW.threshold_id
                      AND t.version_no = NEW.threshold_version_no AND t.status = 'APPROVED') THEN
      RAISE EXCEPTION 'THRESHOLD_NOT_APPROVED: alert threshold %/% is not APPROVED', NEW.threshold_id, NEW.threshold_version_no
        USING ERRCODE = '23514';
    END IF;
    RETURN NEW;
  END IF;
  IF (NEW.risk_run_id, NEW.threshold_id, NEW.threshold_version_no, NEW.scheme_id, NEW.metric_code, NEW.observed_value, NEW.created_at)
     IS DISTINCT FROM (OLD.risk_run_id, OLD.threshold_id, OLD.threshold_version_no, OLD.scheme_id, OLD.metric_code, OLD.observed_value, OLD.created_at) THEN
    RAISE EXCEPTION 'IMMUTABLE_RECORD: what an alert observed never changes' USING ERRCODE = '42501';
  END IF;
  IF OLD.state = 'CLOSED' THEN
    RAISE EXCEPTION 'IMMUTABLE_RECORD: alert % is closed', OLD.alert_id USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER risk_alert_rules BEFORE INSERT OR UPDATE ON risk.risk_alert FOR EACH ROW EXECUTE FUNCTION risk.tg_risk_alert_rules();
SELECT pg_temp.make_state_machine('risk', 'risk_alert', 'state', ARRAY['alert_id'], ARRAY['uuid']);
INSERT INTO risk.risk_alert_transition (from_state, to_state, cause) VALUES
  ('(NEW)','RAISED','CREATE'),
  ('RAISED','ACKNOWLEDGED','STATE_CHANGE'),
  ('RAISED','ESCALATED','ESCALATE'),
  ('ESCALATED','ESCALATED_FURTHER','ESCALATE'),
  ('ESCALATED','ACKNOWLEDGED','STATE_CHANGE'),
  ('ESCALATED_FURTHER','ACKNOWLEDGED','STATE_CHANGE'),
  ('ACKNOWLEDGED','CLOSED','STATE_CHANGE');

-- Risk packs (BRL-D09-009): leave D09 only after the Risk officer approves (approved_by: acting
-- human user other than the preparer; the role is checked by the application).  States
-- [ASSUMPTION — Q96].
CREATE TABLE risk.report_pack (
  tenant_id      uuid NOT NULL,
  pack_id        uuid NOT NULL DEFAULT gen_random_uuid(),
  pack_kind      text NOT NULL,                -- e.g. BOARD, TRUSTEES, RISK_COMMITTEE (data)
  period         daterange NOT NULL CHECK (NOT isempty(period) AND NOT lower_inf(period) AND NOT upper_inf(period)),
  content_document_id uuid,                    -- ID reference to documents.document (M4)
  content_sha256 bytea CHECK (content_sha256 IS NULL OR length(content_sha256) = 32),
  state          text NOT NULL DEFAULT 'DRAFT',
  prepared_by    uuid NOT NULL,
  approved_by    uuid,
  approved_at    timestamptz,
  approval_request_id uuid,
  created_at     timestamptz NOT NULL DEFAULT now(),
  updated_at     timestamptz NOT NULL DEFAULT now(),
  row_version    integer NOT NULL DEFAULT 1,
  PRIMARY KEY (tenant_id, pack_id),
  FOREIGN KEY (tenant_id) REFERENCES platform.tenant,
  CHECK (state NOT IN ('APPROVED','RELEASED') OR (approved_by IS NOT NULL AND approval_request_id IS NOT NULL AND content_sha256 IS NOT NULL))
);
CREATE TRIGGER report_pack_version BEFORE UPDATE ON risk.report_pack FOR EACH ROW EXECUTE FUNCTION platform.tg_bump_version();
CREATE TRIGGER report_pack_a_preparer BEFORE INSERT OR UPDATE ON risk.report_pack
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_actor('prepared_by');
CREATE TRIGGER report_pack_b_approver BEFORE INSERT OR UPDATE ON risk.report_pack
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_checker('approved_by', 'state', 'APPROVED', 'prepared_by', 'approved_at');
CREATE OR REPLACE FUNCTION risk.tg_report_pack_fixed() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  IF OLD.state NOT IN ('DRAFT')
     AND (to_jsonb(NEW) - ARRAY['state','approved_by','approved_at','approval_request_id','updated_at','row_version'])
         IS DISTINCT FROM (to_jsonb(OLD) - ARRAY['state','approved_by','approved_at','approval_request_id','updated_at','row_version']) THEN
    RAISE EXCEPTION 'IMMUTABLE_RECORD: risk pack % is %; its content cannot change', OLD.pack_id, OLD.state USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER report_pack_c_fixed BEFORE UPDATE ON risk.report_pack FOR EACH ROW EXECUTE FUNCTION risk.tg_report_pack_fixed();
SELECT pg_temp.make_state_machine('risk', 'report_pack', 'state', ARRAY['pack_id'], ARRAY['uuid']);
INSERT INTO risk.report_pack_transition (from_state, to_state, cause) VALUES
  ('(NEW)','DRAFT','CREATE'),
  ('DRAFT','PENDING_APPROVAL','STATE_CHANGE'),
  ('PENDING_APPROVAL','APPROVED','STATE_CHANGE'),
  ('PENDING_APPROVAL','DRAFT','REJECT'),
  ('APPROVED','RELEASED','STATE_CHANGE');

-- ---------------------------------------------------------------------
-- 04  accounting  (Accounting module, D10; DA-001 §4.13)
-- ---------------------------------------------------------------------
SELECT pg_temp.make_load_run('accounting');

-- Chart of accounts (DM-12): the anchor keeps the account code (foreign-key target of journal
-- lines, the parent link and scheme accounts); name, class, normal balance, postable flag, parent
-- and statement line become effective-dated versions (§3.1 rule 1).
ALTER TABLE accounting.account
  DROP COLUMN account_name, DROP COLUMN account_class, DROP COLUMN normal_balance,
  DROP COLUMN is_postable, DROP COLUMN parent_code,
  ADD COLUMN created_at timestamptz NOT NULL DEFAULT now(),
  ADD COLUMN created_by uuid DEFAULT platform.current_user_id();
SELECT pg_temp.make_insert_only('accounting.account');
CREATE TABLE accounting.account_version (
  tenant_id      uuid NOT NULL,
  account_code   text NOT NULL,
  valid_period   daterange NOT NULL CHECK (NOT isempty(valid_period) AND lower(valid_period) IS NOT NULL),
  recorded_at    timestamptz NOT NULL DEFAULT clock_timestamp(),
  superseded_at  timestamptz,
  account_name   text NOT NULL,
  account_class  text NOT NULL CHECK (account_class IN ('ASSET','LIABILITY','UNIT_CAPITAL','RESERVE','INCOME','EXPENSE')),
  normal_balance char(1) NOT NULL CHECK (normal_balance IN ('D','C')),
  is_postable    boolean NOT NULL DEFAULT true,
  parent_code    text,
  statement_line text,                         -- financial-statement line (Ninth Schedule formats [VAL], REG-001)
  approval_request_id uuid NOT NULL,
  PRIMARY KEY (tenant_id, account_code, valid_period, recorded_at),
  FOREIGN KEY (tenant_id, account_code) REFERENCES accounting.account (tenant_id, account_code),
  FOREIGN KEY (tenant_id, parent_code)  REFERENCES accounting.account (tenant_id, account_code),
  CHECK (parent_code IS DISTINCT FROM account_code),
  EXCLUDE USING gist (tenant_id WITH =, account_code WITH =, valid_period WITH &&)
    WHERE (superseded_at IS NULL) DEFERRABLE INITIALLY DEFERRED
);
SELECT pg_temp.make_bitemporal('accounting.account_version', ARRAY['tenant_id','account_code']);

-- Which accounts each scheme uses, from when (DM-12; replaces "cloned per scheme").  BT, §3.1 rule 2.
CREATE TABLE accounting.scheme_account (
  tenant_id      uuid NOT NULL,
  scheme_id      uuid NOT NULL,
  account_code   text NOT NULL,
  valid_period   daterange NOT NULL CHECK (NOT isempty(valid_period) AND lower(valid_period) IS NOT NULL),
  recorded_at    timestamptz NOT NULL DEFAULT clock_timestamp(),
  superseded_at  timestamptz,
  approval_request_id uuid NOT NULL,
  PRIMARY KEY (tenant_id, scheme_id, account_code, valid_period, recorded_at),
  FOREIGN KEY (tenant_id, scheme_id)    REFERENCES product.scheme (tenant_id, scheme_id),
  FOREIGN KEY (tenant_id, account_code) REFERENCES accounting.account (tenant_id, account_code),
  EXCLUDE USING gist (tenant_id WITH =, scheme_id WITH =, account_code WITH =, valid_period WITH &&)
    WHERE (superseded_at IS NULL) DEFERRABLE INITIALLY DEFERRED
);
SELECT pg_temp.make_bitemporal('accounting.scheme_account', ARRAY['tenant_id','scheme_id','account_code']);

-- A journal line may post only to an account that, as known now, has a current version valid on
-- the line's accounting date that is postable, and that its scheme uses on that date.
CREATE OR REPLACE FUNCTION accounting.tg_journal_line_account() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM accounting.account_version v
                  WHERE v.tenant_id = NEW.tenant_id AND v.account_code = NEW.account_code
                    AND v.superseded_at IS NULL AND v.valid_period @> NEW.accounting_date AND v.is_postable) THEN
    RAISE EXCEPTION 'ACCOUNT_NOT_POSTABLE: account % has no postable version valid on %', NEW.account_code, NEW.accounting_date
      USING ERRCODE = '23514';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM accounting.scheme_account s
                  WHERE s.tenant_id = NEW.tenant_id AND s.scheme_id = NEW.scheme_id AND s.account_code = NEW.account_code
                    AND s.superseded_at IS NULL AND s.valid_period @> NEW.accounting_date) THEN
    RAISE EXCEPTION 'ACCOUNT_NOT_IN_SCHEME: scheme % does not use account % on % (DM-12)', NEW.scheme_id, NEW.account_code, NEW.accounting_date
      USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER journal_line_account BEFORE INSERT ON accounting.journal_line
  FOR EACH ROW EXECUTE FUNCTION accounting.tg_journal_line_account();

-- Periods: state machine (M14) with reopen record (DM-12).  closed_by / closed_at are the acting
-- user and time of the close (soft or hard); reopening a CLOSED period needs a reason and the
-- approval request of the CFO + Head of Fund Accounting decision (owner decision D-42; the two
-- roles are checked by the Workflow module and the application).  Periods of one scheme and type
-- never overlap.  SOFT_CLOSED -> OPEN [ASSUMPTION — Q96].
ALTER TABLE accounting.period
  ADD COLUMN reopen_reason     text,
  ADD COLUMN reopen_request_id uuid,
  ADD COLUMN created_at  timestamptz NOT NULL DEFAULT now(),
  ADD COLUMN updated_at  timestamptz NOT NULL DEFAULT now(),
  ADD COLUMN row_version integer NOT NULL DEFAULT 1,
  ADD CONSTRAINT period_range_ck CHECK (NOT isempty(period_range) AND NOT lower_inf(period_range) AND NOT upper_inf(period_range)),
  ADD CONSTRAINT period_reopen_ck CHECK (status <> 'REOPENED' OR (reopen_reason IS NOT NULL AND reopen_request_id IS NOT NULL)),
  ADD CONSTRAINT period_closed_ck CHECK (status NOT IN ('SOFT_CLOSED','CLOSED') OR (closed_by IS NOT NULL AND closed_at IS NOT NULL)),
  ADD CONSTRAINT period_no_overlap_excl EXCLUDE USING gist (tenant_id WITH =, scheme_id WITH =, period_type WITH =, period_range WITH &&);
CREATE TRIGGER period_version BEFORE UPDATE ON accounting.period FOR EACH ROW EXECUTE FUNCTION platform.tg_bump_version();
CREATE OR REPLACE FUNCTION accounting.tg_period_rules() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  IF TG_OP = 'INSERT' THEN
    NEW.closed_by := NULL; NEW.closed_at := NULL; NEW.reopen_reason := NULL; NEW.reopen_request_id := NULL;
    RETURN NEW;
  END IF;
  IF (NEW.scheme_id, NEW.period_type, NEW.period_range, NEW.created_at) IS DISTINCT FROM (OLD.scheme_id, OLD.period_type, OLD.period_range, OLD.created_at) THEN
    RAISE EXCEPTION 'IMMUTABLE_RECORD: a period''s scheme, type and dates never change' USING ERRCODE = '42501';
  END IF;
  IF NEW.status IN ('SOFT_CLOSED','CLOSED') AND NEW.status IS DISTINCT FROM OLD.status THEN
    NEW.closed_by := platform.current_user_id();
    NEW.closed_at := clock_timestamp();
    IF NEW.closed_by IS NULL THEN
      RAISE EXCEPTION 'NO_ACTOR: closing a period needs an acting user (app.user_id)' USING ERRCODE = '42501';
    END IF;
  ELSIF NEW.status = 'REOPENED' AND OLD.status = 'CLOSED' THEN
    NULL;                                        -- reason and request checked by period_reopen_ck
  ELSE
    NEW.closed_by := OLD.closed_by; NEW.closed_at := OLD.closed_at;
    IF NEW.status = OLD.status THEN
      NEW.reopen_reason := OLD.reopen_reason; NEW.reopen_request_id := OLD.reopen_request_id;
    END IF;
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER period_rules BEFORE INSERT OR UPDATE ON accounting.period FOR EACH ROW EXECUTE FUNCTION accounting.tg_period_rules();
SELECT pg_temp.make_state_machine('accounting', 'period', 'status', ARRAY['scheme_id','period_type','period_range'],
                                  ARRAY['uuid','text','daterange']);
INSERT INTO accounting.period_transition (from_state, to_state, cause) VALUES
  ('(NEW)','OPEN','CREATE'),
  ('OPEN','SOFT_CLOSED','STATE_CHANGE'),
  ('SOFT_CLOSED','OPEN','STATE_CHANGE'),
  ('SOFT_CLOSED','CLOSED','STATE_CHANGE'),
  ('CLOSED','REOPENED','REOPEN'),
  ('REOPENED','CLOSED','STATE_CHANGE');

-- Posting rules (VR, BRL-D10-004) with test cases.  A version goes to approval only when it has at
-- least one test and every test of the version passed.  The template's shape is FE-02's (M20).
CREATE TABLE accounting.posting_rule (
  tenant_id      uuid NOT NULL REFERENCES platform.tenant,
  rule_code      text NOT NULL CHECK (rule_code ~ '^[A-Z][A-Z0-9_]{1,60}$'),
  version_no     integer NOT NULL CHECK (version_no > 0),
  event_type     text NOT NULL,
  template       jsonb NOT NULL,
  valid_period   daterange NOT NULL CHECK (NOT isempty(valid_period) AND lower(valid_period) IS NOT NULL),
  status         text NOT NULL DEFAULT 'DRAFT',
  maker_user_id  uuid NOT NULL,
  approval_request_id uuid,
  created_at     timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (tenant_id, rule_code, version_no),
  CHECK (status NOT IN ('APPROVED','SUPERSEDED') OR approval_request_id IS NOT NULL),
  EXCLUDE USING gist (tenant_id WITH =, rule_code WITH =, valid_period WITH &&) WHERE (status = 'APPROVED')
);
SELECT pg_temp.make_vr('accounting', 'posting_rule', ARRAY['rule_code','version_no'], ARRAY['text','integer']);
CREATE TABLE accounting.posting_rule_test (
  tenant_id      uuid NOT NULL,
  test_id        uuid NOT NULL DEFAULT gen_random_uuid(),
  rule_code      text NOT NULL,
  version_no     integer NOT NULL,
  input_event    jsonb NOT NULL,
  expected_lines jsonb NOT NULL,
  outcome        text NOT NULL CHECK (outcome IN ('PASSED','FAILED')),
  engine_version text NOT NULL CHECK (engine_version ~ '^FE-02@'),
  run_at         timestamptz NOT NULL DEFAULT clock_timestamp(),
  run_by         uuid DEFAULT platform.current_user_id(),
  PRIMARY KEY (tenant_id, test_id),
  FOREIGN KEY (tenant_id, rule_code, version_no) REFERENCES accounting.posting_rule (tenant_id, rule_code, version_no)
);
SELECT pg_temp.make_insert_only('accounting.posting_rule_test');
CREATE TRIGGER posting_rule_test_draft_only BEFORE INSERT ON accounting.posting_rule_test
  FOR EACH ROW EXECUTE FUNCTION platform.tg_parent_state_guard('accounting.posting_rule', 'status', 'DRAFT',
                                                               'tenant_id', 'rule_code', 'version_no');
CREATE OR REPLACE FUNCTION accounting.tg_posting_rule_tested() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  IF NEW.status = 'PENDING_APPROVAL' AND OLD.status = 'DRAFT'
     AND (NOT EXISTS (SELECT 1 FROM accounting.posting_rule_test t WHERE t.tenant_id = NEW.tenant_id
                        AND t.rule_code = NEW.rule_code AND t.version_no = NEW.version_no)
          OR EXISTS (SELECT 1 FROM accounting.posting_rule_test t WHERE t.tenant_id = NEW.tenant_id
                        AND t.rule_code = NEW.rule_code AND t.version_no = NEW.version_no AND t.outcome = 'FAILED')) THEN
    RAISE EXCEPTION 'TESTS_NOT_PASSED: posting rule % version % needs tests, all passed (BRL-D10-004)', NEW.rule_code, NEW.version_no
      USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER posting_rule_tested BEFORE UPDATE ON accounting.posting_rule FOR EACH ROW EXECUTE FUNCTION accounting.tg_posting_rule_tested();

-- Journal batches (DM-12):
--   * effective_date (the economic date a correction belongs to) next to accounting_date (the open
--     period it is posted in); it defaults to the accounting date; an earlier effective date is a
--     back-dated correction and needs the NAV-correction request (WF-017, BRL-D10-002);
--   * a batch made by a rule names the exact APPROVED posting-rule version valid on its date
--     (posting_rule_code, posting_rule_version_no replace DDL-000's free-text posting_rule_version);
--     manual and reversal batches name none;
--   * posted_by is the acting user; a manual journal is posted by a person, never a service
--     identity (BRL-D10-013: AI never creates, approves or posts a journal).
ALTER TABLE accounting.journal_batch
  DROP COLUMN posting_rule_version,
  ADD COLUMN effective_date date NOT NULL,
  ADD COLUMN posting_rule_code text,
  ADD COLUMN posting_rule_version_no integer,
  ADD COLUMN correction_request_id uuid,
  ADD CONSTRAINT journal_batch_rule_fk FOREIGN KEY (tenant_id, posting_rule_code, posting_rule_version_no)
      REFERENCES accounting.posting_rule (tenant_id, rule_code, version_no),
  ADD CONSTRAINT journal_batch_effective_ck CHECK (effective_date <= accounting_date),
  ADD CONSTRAINT journal_batch_backdated_ck CHECK (effective_date = accounting_date OR correction_request_id IS NOT NULL),
  ADD CONSTRAINT journal_batch_rule_ck CHECK ((posting_rule_code IS NULL) = (posting_rule_version_no IS NULL)
      AND ((is_manual OR reverses_batch_id IS NOT NULL) = (posting_rule_code IS NULL)));
CREATE TRIGGER journal_batch_a_poster BEFORE INSERT ON accounting.journal_batch
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_actor('posted_by');
CREATE OR REPLACE FUNCTION accounting.tg_journal_batch_rules() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  NEW.effective_date := coalesce(NEW.effective_date, NEW.accounting_date);
  IF NEW.is_manual AND EXISTS (SELECT 1 FROM identity.app_user u WHERE u.tenant_id = NEW.tenant_id
                                 AND u.user_id = NEW.posted_by AND u.is_service_identity) THEN
    RAISE EXCEPTION 'NOT_A_PERSON: a manual journal is posted by a person, never a service identity (BRL-D10-013)'
      USING ERRCODE = '42501';
  END IF;
  IF NEW.posting_rule_code IS NOT NULL AND NOT EXISTS (
       SELECT 1 FROM accounting.posting_rule p
        WHERE p.tenant_id = NEW.tenant_id AND p.rule_code = NEW.posting_rule_code AND p.version_no = NEW.posting_rule_version_no
          AND p.status = 'APPROVED' AND p.valid_period @> NEW.effective_date) THEN
    RAISE EXCEPTION 'RULE_NOT_IN_FORCE: posting rule % version % is not APPROVED and valid on %',
      NEW.posting_rule_code, NEW.posting_rule_version_no, NEW.effective_date USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER journal_batch_b_rules BEFORE INSERT ON accounting.journal_batch
  FOR EACH ROW EXECUTE FUNCTION accounting.tg_journal_batch_rules();

-- DM-12 [ASSUMPTION — owner Q82, the stricter choice]: a SOFT_CLOSED period blocks postings like a
-- CLOSED one (replaces DDL-000's check, which blocked CLOSED only).  The rest is unchanged.
CREATE OR REPLACE FUNCTION accounting.tg_check_batch() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE v_diff numeric; v_status text;
BEGIN
  SELECT sum(CASE dr_cr WHEN 'D' THEN amount ELSE -amount END)
    INTO v_diff
    FROM accounting.journal_line
   WHERE tenant_id = NEW.tenant_id AND batch_id = NEW.batch_id;
  IF coalesce(v_diff, 0) <> 0 THEN
    RAISE EXCEPTION 'UNBALANCED_BATCH: batch % differs by %', NEW.batch_id, v_diff USING ERRCODE = '23514';
  END IF;
  IF EXISTS (SELECT 1 FROM accounting.journal_line
              WHERE tenant_id = NEW.tenant_id AND batch_id = NEW.batch_id
                AND (scheme_id <> NEW.scheme_id OR accounting_date <> NEW.accounting_date)) THEN
    RAISE EXCEPTION 'BATCH_LINE_MISMATCH: all lines must share batch scheme and date' USING ERRCODE = '23514';
  END IF;
  SELECT p.status INTO v_status FROM accounting.period p
   WHERE p.tenant_id = NEW.tenant_id AND p.scheme_id = NEW.scheme_id
     AND p.status IN ('SOFT_CLOSED','CLOSED') AND p.period_range @> NEW.accounting_date
   LIMIT 1;
  IF v_status IS NOT NULL THEN
    RAISE EXCEPTION 'PERIOD_CLOSED: % is in a % period for scheme %', NEW.accounting_date, v_status, NEW.scheme_id
      USING ERRCODE = '23514';
  END IF;
  RETURN NULL;
END $$;

-- Accrual runs (FE-02, BRL-D10-008): computed and posted once, in D10.  Journals of a run name it
-- as their source (source_type 'accounting.accrual_run', source_id).
CREATE TABLE accounting.accrual_run (
  tenant_id      uuid NOT NULL,
  accrual_run_id uuid NOT NULL DEFAULT gen_random_uuid(),
  scheme_id      uuid NOT NULL,
  accrual_date   date NOT NULL,
  run_no         integer NOT NULL DEFAULT 1 CHECK (run_no > 0),
  supersedes_run_id uuid,
  input_manifest jsonb NOT NULL,
  engine_version text NOT NULL CHECK (engine_version ~ '^FE-02@'),
  state          text NOT NULL DEFAULT 'REQUESTED',
  requested_by   uuid NOT NULL,
  started_at     timestamptz,
  finished_at    timestamptz,
  created_at     timestamptz NOT NULL DEFAULT now(),
  updated_at     timestamptz NOT NULL DEFAULT now(),
  row_version    integer NOT NULL DEFAULT 1,
  PRIMARY KEY (tenant_id, accrual_run_id),
  UNIQUE (tenant_id, scheme_id, accrual_date, run_no),
  FOREIGN KEY (tenant_id, scheme_id) REFERENCES product.scheme (tenant_id, scheme_id),
  FOREIGN KEY (tenant_id, supersedes_run_id) REFERENCES accounting.accrual_run (tenant_id, accrual_run_id),
  CHECK ((run_no = 1) = (supersedes_run_id IS NULL))
);
SELECT pg_temp.make_engine_run('accounting', 'accrual_run', 'accrual_run_id');

-- Receivable and payable open items (FR-D10-013).  Each change of the outstanding amount or status
-- names the journal batch that explains it (a batch of the same scheme, other than the one it named
-- before; that the batch touches the item's account is the module's check), so the sub-ledger stays tied to
-- the books (BRL-D10-009).  A write-off is a manual journal (owner decision D-43, maker-checker).
-- Ageing bands are tenant settings, computed on read.  States [ASSUMPTION — Q96].
CREATE TABLE accounting.open_item (
  tenant_id      uuid NOT NULL,
  open_item_id   uuid NOT NULL DEFAULT gen_random_uuid(),
  scheme_id      uuid NOT NULL,
  item_kind      text NOT NULL CHECK (item_kind IN ('RECEIVABLE','PAYABLE')),
  account_code   text NOT NULL,
  counterparty_ref text NOT NULL,              -- broker, issuer, RTA, vendor ... (ID reference or code)
  document_ref   text,
  original_amount numeric(24,4) NOT NULL CHECK (original_amount > 0),
  outstanding_amount numeric(24,4) NOT NULL CHECK (outstanding_amount >= 0),
  due_date       date NOT NULL,
  status         text NOT NULL DEFAULT 'OPEN',
  last_batch_id  uuid NOT NULL,
  created_at     timestamptz NOT NULL DEFAULT now(),
  created_by     uuid DEFAULT platform.current_user_id(),
  updated_at     timestamptz NOT NULL DEFAULT now(),
  row_version    integer NOT NULL DEFAULT 1,
  PRIMARY KEY (tenant_id, open_item_id),
  FOREIGN KEY (tenant_id, scheme_id)    REFERENCES product.scheme (tenant_id, scheme_id),
  FOREIGN KEY (tenant_id, account_code) REFERENCES accounting.account (tenant_id, account_code),
  FOREIGN KEY (tenant_id, last_batch_id) REFERENCES accounting.journal_batch (tenant_id, batch_id),
  CONSTRAINT open_item_amount_ck CHECK (outstanding_amount <= original_amount),
  CONSTRAINT open_item_status_ck CHECK (
       (status = 'OPEN' AND outstanding_amount = original_amount)
    OR (status = 'PARTLY_SETTLED' AND outstanding_amount > 0 AND outstanding_amount < original_amount)
    OR (status IN ('SETTLED','WRITTEN_OFF') AND outstanding_amount = 0))
);
CREATE TRIGGER open_item_version BEFORE UPDATE ON accounting.open_item FOR EACH ROW EXECUTE FUNCTION platform.tg_bump_version();
CREATE OR REPLACE FUNCTION accounting.tg_open_item_rules() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  IF (NEW.scheme_id, NEW.item_kind, NEW.account_code, NEW.counterparty_ref, NEW.original_amount, NEW.due_date, NEW.created_at)
     IS DISTINCT FROM (OLD.scheme_id, OLD.item_kind, OLD.account_code, OLD.counterparty_ref, OLD.original_amount, OLD.due_date, OLD.created_at) THEN
    RAISE EXCEPTION 'IMMUTABLE_RECORD: an open item''s scheme, kind, account, counterparty, amount and due date never change'
      USING ERRCODE = '42501';
  END IF;
  IF (NEW.outstanding_amount, NEW.status) IS DISTINCT FROM (OLD.outstanding_amount, OLD.status)
     AND NEW.last_batch_id = OLD.last_batch_id THEN
    RAISE EXCEPTION 'NO_JOURNAL: a change of open item % needs the journal batch that explains it', OLD.open_item_id
      USING ERRCODE = '23514';
  END IF;
  IF NEW.last_batch_id <> OLD.last_batch_id AND NOT EXISTS (
       SELECT 1 FROM accounting.journal_batch b WHERE b.tenant_id = NEW.tenant_id AND b.batch_id = NEW.last_batch_id
          AND b.scheme_id = NEW.scheme_id
          AND (NEW.status <> 'WRITTEN_OFF' OR b.is_manual)) THEN
    RAISE EXCEPTION 'NO_JOURNAL: batch % is not a batch of the item''s scheme%', NEW.last_batch_id,
      CASE WHEN NEW.status = 'WRITTEN_OFF' THEN ', or not a manual journal (a write-off is a maker-checker manual journal, D-43)' ELSE '' END
      USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER open_item_rules BEFORE UPDATE ON accounting.open_item FOR EACH ROW EXECUTE FUNCTION accounting.tg_open_item_rules();
SELECT pg_temp.make_state_machine('accounting', 'open_item', 'status', ARRAY['open_item_id'], ARRAY['uuid']);
INSERT INTO accounting.open_item_transition (from_state, to_state, cause) VALUES
  ('(NEW)','OPEN','CREATE'),
  ('OPEN','PARTLY_SETTLED','STATE_CHANGE'),
  ('OPEN','SETTLED','STATE_CHANGE'),
  ('PARTLY_SETTLED','SETTLED','STATE_CHANGE'),
  ('OPEN','WRITTEN_OFF','STATE_CHANGE'),
  ('PARTLY_SETTLED','WRITTEN_OFF','STATE_CHANGE');

-- Suspense items (BRL-D10-007): an event with no posting rule goes to a suspense account with an
-- alert; it is cleared by a later batch.  States [ASSUMPTION — Q96].
CREATE TABLE accounting.suspense_item (
  tenant_id      uuid NOT NULL,
  suspense_item_id uuid NOT NULL DEFAULT gen_random_uuid(),
  scheme_id      uuid NOT NULL,
  account_code   text NOT NULL,
  batch_id       uuid NOT NULL,                -- the batch that posted to suspense
  source_event_type text NOT NULL,
  source_event_id uuid,
  amount         numeric(24,4) NOT NULL CHECK (amount > 0),
  reason         text NOT NULL,
  state          text NOT NULL DEFAULT 'OPEN',
  clearing_batch_id uuid,
  created_at     timestamptz NOT NULL DEFAULT now(),
  updated_at     timestamptz NOT NULL DEFAULT now(),
  row_version    integer NOT NULL DEFAULT 1,
  PRIMARY KEY (tenant_id, suspense_item_id),
  FOREIGN KEY (tenant_id, scheme_id)    REFERENCES product.scheme (tenant_id, scheme_id),
  FOREIGN KEY (tenant_id, account_code) REFERENCES accounting.account (tenant_id, account_code),
  FOREIGN KEY (tenant_id, batch_id)     REFERENCES accounting.journal_batch (tenant_id, batch_id),
  FOREIGN KEY (tenant_id, clearing_batch_id) REFERENCES accounting.journal_batch (tenant_id, batch_id),
  CONSTRAINT suspense_item_cleared_ck CHECK ((state = 'CLEARED') = (clearing_batch_id IS NOT NULL)),
  CHECK (clearing_batch_id IS DISTINCT FROM batch_id)
);
CREATE TRIGGER suspense_item_version BEFORE UPDATE ON accounting.suspense_item FOR EACH ROW EXECUTE FUNCTION platform.tg_bump_version();
CREATE OR REPLACE FUNCTION accounting.tg_suspense_fixed() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  IF OLD.state <> 'OPEN' OR (to_jsonb(NEW) - ARRAY['state','clearing_batch_id','updated_at','row_version'])
                            IS DISTINCT FROM (to_jsonb(OLD) - ARRAY['state','clearing_batch_id','updated_at','row_version']) THEN
    RAISE EXCEPTION 'IMMUTABLE_RECORD: suspense item % changes only once, when it is cleared', OLD.suspense_item_id USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER suspense_item_fixed BEFORE UPDATE ON accounting.suspense_item FOR EACH ROW EXECUTE FUNCTION accounting.tg_suspense_fixed();
SELECT pg_temp.make_state_machine('accounting', 'suspense_item', 'state', ARRAY['suspense_item_id'], ARRAY['uuid']);
INSERT INTO accounting.suspense_item_transition (from_state, to_state, cause) VALUES
  ('(NEW)','OPEN','CREATE'),
  ('OPEN','CLEARED','STATE_CHANGE');

-- Custodian ledger lines and trial balance loaded in mirror mode (D-16, D-40): loaded data only
-- (never typed in), insert-only.  load_run_id is part of the trial-balance key (DA-001 §11): a
-- corrected custodian file is a new load, and both stay.
CREATE TABLE accounting.mirror_ledger_line (
  tenant_id      uuid NOT NULL,
  ledger_date    date NOT NULL,
  line_id        uuid NOT NULL DEFAULT gen_random_uuid(),
  scheme_id      uuid NOT NULL,
  custodian_account_code text NOT NULL,
  account_code   text,                         -- mapped AMC OS account, if mapped
  dr_cr          char(1) NOT NULL CHECK (dr_cr IN ('D','C')),
  amount         numeric(24,4) NOT NULL CHECK (amount > 0),
  narration      text,
  PRIMARY KEY (tenant_id, ledger_date, line_id),
  FOREIGN KEY (tenant_id, scheme_id)    REFERENCES product.scheme (tenant_id, scheme_id),
  FOREIGN KEY (tenant_id, account_code) REFERENCES accounting.account (tenant_id, account_code)
);
CREATE TABLE accounting.mirror_trial_balance (
  tenant_id      uuid NOT NULL,
  scheme_id      uuid NOT NULL,
  tb_date        date NOT NULL,
  custodian_account_code text NOT NULL,
  account_code   text,
  debit_balance  numeric(26,4) NOT NULL CHECK (debit_balance >= 0),
  credit_balance numeric(26,4) NOT NULL CHECK (credit_balance >= 0),
  FOREIGN KEY (tenant_id, scheme_id)    REFERENCES product.scheme (tenant_id, scheme_id),
  FOREIGN KEY (tenant_id, account_code) REFERENCES accounting.account (tenant_id, account_code)
);
SELECT pg_temp.add_provenance('accounting.mirror_ledger_line', 'accounting.load_run');
SELECT pg_temp.add_provenance('accounting.mirror_trial_balance', 'accounting.load_run');
ALTER TABLE accounting.mirror_ledger_line ADD CONSTRAINT mirror_ledger_loaded_ck CHECK (source_system <> 'AMC_OS_MANUAL');
ALTER TABLE accounting.mirror_trial_balance
  ADD CONSTRAINT mirror_tb_loaded_ck CHECK (source_system <> 'AMC_OS_MANUAL'),
  ADD PRIMARY KEY (tenant_id, scheme_id, tb_date, custodian_account_code, load_run_id);
SELECT pg_temp.make_insert_only('accounting.mirror_ledger_line');
SELECT pg_temp.make_insert_only('accounting.mirror_trial_balance');

-- ---------------------------------------------------------------------
-- 05  valuation  (Valuation module, D11; DA-001 §4.14)
-- ---------------------------------------------------------------------
SELECT pg_temp.make_load_run('valuation');

-- Prices: provenance (M9).  A price row is a fact: only its validation result may change, once,
-- from not validated to validated (with its flags); everything else is fixed (DDL-000 already
-- refuses DELETE).  A manual price (source AMC_OS_MANUAL) is an approved override or fair value and
-- carries the approval reference.
SELECT pg_temp.add_provenance('valuation.price', 'valuation.load_run');
CREATE OR REPLACE FUNCTION valuation.tg_price_fixed() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  IF (to_jsonb(NEW) - ARRAY['is_validated','validation_flags']) IS DISTINCT FROM (to_jsonb(OLD) - ARRAY['is_validated','validation_flags'])
     OR OLD.is_validated THEN
    RAISE EXCEPTION 'IMMUTABLE_RECORD: a price changes only once, when it is validated' USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER price_fixed BEFORE UPDATE ON valuation.price FOR EACH ROW EXECUTE FUNCTION valuation.tg_price_fixed();

-- Price-source order per instrument class (VR, FR-D11-014), with its ranked sources as rows.
CREATE TABLE valuation.source_hierarchy (
  tenant_id      uuid NOT NULL REFERENCES platform.tenant,
  hierarchy_id   uuid NOT NULL,
  version_no     integer NOT NULL CHECK (version_no > 0),
  instrument_class text NOT NULL,
  valid_period   daterange NOT NULL CHECK (NOT isempty(valid_period) AND lower(valid_period) IS NOT NULL),
  status         text NOT NULL DEFAULT 'DRAFT',
  maker_user_id  uuid NOT NULL,
  approval_request_id uuid,
  created_at     timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (tenant_id, hierarchy_id, version_no),
  CHECK (status NOT IN ('APPROVED','SUPERSEDED') OR approval_request_id IS NOT NULL),
  EXCLUDE USING gist (tenant_id WITH =, instrument_class WITH =, valid_period WITH &&) WHERE (status = 'APPROVED')
);
SELECT pg_temp.make_vr('valuation', 'source_hierarchy', ARRAY['hierarchy_id','version_no'], ARRAY['uuid','integer']);
CREATE TABLE valuation.source_hierarchy_level (
  tenant_id      uuid NOT NULL,
  hierarchy_id   uuid NOT NULL,
  version_no     integer NOT NULL,
  fallback_level integer NOT NULL CHECK (fallback_level > 0),
  price_source   text NOT NULL,
  PRIMARY KEY (tenant_id, hierarchy_id, version_no, fallback_level),
  UNIQUE (tenant_id, hierarchy_id, version_no, price_source),
  FOREIGN KEY (tenant_id, hierarchy_id, version_no) REFERENCES valuation.source_hierarchy (tenant_id, hierarchy_id, version_no)
);
CREATE TRIGGER source_hierarchy_level_draft_only BEFORE INSERT OR UPDATE OR DELETE ON valuation.source_hierarchy_level
  FOR EACH ROW EXECUTE FUNCTION platform.tg_parent_state_guard('valuation.source_hierarchy', 'status', 'DRAFT',
                                                               'tenant_id', 'hierarchy_id', 'version_no');

-- Valuation policy versions (VR, FR-D11-016; Valuation Committee approval, BRL-D11-007 [IND]).
CREATE TABLE valuation.valuation_policy (
  tenant_id      uuid NOT NULL REFERENCES platform.tenant,
  policy_id      uuid NOT NULL,
  version_no     integer NOT NULL CHECK (version_no > 0),
  asset_class    text NOT NULL,
  method_summary text NOT NULL,
  policy_document_id uuid,                     -- ID reference to documents.document (M4)
  valid_period   daterange NOT NULL CHECK (NOT isempty(valid_period) AND lower(valid_period) IS NOT NULL),
  status         text NOT NULL DEFAULT 'DRAFT',
  maker_user_id  uuid NOT NULL,
  approval_request_id uuid,
  created_at     timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (tenant_id, policy_id, version_no),
  CHECK (status NOT IN ('APPROVED','SUPERSEDED') OR approval_request_id IS NOT NULL),
  EXCLUDE USING gist (tenant_id WITH =, policy_id WITH =, valid_period WITH &&) WHERE (status = 'APPROVED')
);
SELECT pg_temp.make_vr('valuation', 'valuation_policy', ARRAY['policy_id','version_no'], ARRAY['uuid','integer']);

-- Manual price override with maker-checker (FR-D11-004 / WF-007 "valuation team override with
-- justification - maker-checker"): the maker is the acting user; the checker is the acting human
-- user at APPROVED and not the maker.  Terms fixed once submitted.  States [ASSUMPTION — Q96].
CREATE TABLE valuation.price_override (
  tenant_id      uuid NOT NULL,
  override_id    uuid NOT NULL DEFAULT gen_random_uuid(),
  security_id    uuid NOT NULL,
  price_date     date NOT NULL,
  price          numeric(24,8) NOT NULL CHECK (price >= 0),
  justification  text NOT NULL CHECK (length(btrim(justification)) > 0),
  state          text NOT NULL DEFAULT 'DRAFT',
  maker_user_id  uuid NOT NULL,
  approved_by    uuid,
  approved_at    timestamptz,
  approval_request_id uuid,
  created_at     timestamptz NOT NULL DEFAULT now(),
  updated_at     timestamptz NOT NULL DEFAULT now(),
  row_version    integer NOT NULL DEFAULT 1,
  PRIMARY KEY (tenant_id, override_id),
  FOREIGN KEY (tenant_id, security_id) REFERENCES master.security (tenant_id, security_id),
  CHECK (state <> 'APPROVED' OR (approved_by IS NOT NULL AND approval_request_id IS NOT NULL))
);
CREATE TRIGGER price_override_version BEFORE UPDATE ON valuation.price_override FOR EACH ROW EXECUTE FUNCTION platform.tg_bump_version();
CREATE TRIGGER price_override_a_maker BEFORE INSERT OR UPDATE ON valuation.price_override
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_actor('maker_user_id');
CREATE TRIGGER price_override_b_checker BEFORE INSERT OR UPDATE ON valuation.price_override
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_checker('approved_by', 'state', 'APPROVED', 'maker_user_id', 'approved_at');
CREATE OR REPLACE FUNCTION valuation.tg_terms_fixed_after_draft() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE v_free text[] := ARRAY['state','approved_by','approved_at','approval_request_id','decided_value','committee_decision_ref',
                               'checked_by','checked_at','deviation_from_agency','decided_by','decided_at','updated_at','row_version'];
BEGIN
  IF OLD.state NOT IN ('DRAFT','OPEN') AND (to_jsonb(NEW) - v_free) IS DISTINCT FROM (to_jsonb(OLD) - v_free) THEN
    RAISE EXCEPTION 'IMMUTABLE_RECORD: %.% is %; its terms cannot change', TG_TABLE_SCHEMA, TG_TABLE_NAME, OLD.state
      USING ERRCODE = '42501';
  END IF;
  IF OLD.state IN ('APPROVED','REJECTED','CANCELLED') THEN
    RAISE EXCEPTION 'IMMUTABLE_RECORD: %.% is %', TG_TABLE_SCHEMA, TG_TABLE_NAME, OLD.state USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER price_override_c_fixed BEFORE UPDATE ON valuation.price_override
  FOR EACH ROW EXECUTE FUNCTION valuation.tg_terms_fixed_after_draft();
SELECT pg_temp.make_state_machine('valuation', 'price_override', 'state', ARRAY['override_id'], ARRAY['uuid']);
INSERT INTO valuation.price_override_transition (from_state, to_state, cause) VALUES
  ('(NEW)','DRAFT','CREATE'),
  ('DRAFT','PENDING_APPROVAL','STATE_CHANGE'),
  ('PENDING_APPROVAL','APPROVED','STATE_CHANGE'),
  ('PENDING_APPROVAL','REJECTED','STATE_CHANGE'),
  ('DRAFT','CANCELLED','STATE_CHANGE');

-- Fair-value case (WF-035, FR-D11-015 ... -019; owner decision D-45): opened by a Fund Accountant
-- (the acting user); checked for completeness by another person (Senior Fund Accountant; checker
-- is the acting human user at EVIDENCE_COMPLETE, not the proposer); decided by the Valuation
-- Committee - APPROVED needs the committee decision reference, the decided value and the approval
-- request; no delegate (D-45, checked by the application).  The decision is recorded (decided_by)
-- by the acting user, an active human who is not the proposer (never a service identity, AGENTS.md
-- §2.1).  States from the WF-035 diagram.
CREATE TABLE valuation.fair_value_case (
  tenant_id      uuid NOT NULL,
  case_id        uuid NOT NULL DEFAULT gen_random_uuid(),
  security_id    uuid NOT NULL,
  valid_period   daterange NOT NULL CHECK (NOT isempty(valid_period) AND NOT lower_inf(valid_period) AND NOT upper_inf(valid_period)),
  trigger_kind   text NOT NULL CHECK (trigger_kind IN ('NO_PRICE','STALE','SUSPENDED','NOT_TRADED','CREDIT_EVENT','CHALLENGE','DEVIATION')),
  policy_id      uuid NOT NULL,
  policy_version_no integer NOT NULL,
  proposed_value numeric(24,8) NOT NULL CHECK (proposed_value >= 0),
  engine_version text NOT NULL CHECK (engine_version ~ '^FE-03@'),
  evidence_document_id uuid,                   -- ID reference to documents.document (M4)
  state          text NOT NULL DEFAULT 'OPEN',
  proposed_by    uuid NOT NULL,
  checked_by     uuid,
  checked_at     timestamptz,
  decided_value  numeric(24,8) CHECK (decided_value >= 0),
  committee_decision_ref text,
  deviation_from_agency boolean,
  decided_by     uuid,
  decided_at     timestamptz,
  approval_request_id uuid,
  created_at     timestamptz NOT NULL DEFAULT now(),
  updated_at     timestamptz NOT NULL DEFAULT now(),
  row_version    integer NOT NULL DEFAULT 1,
  PRIMARY KEY (tenant_id, case_id),
  FOREIGN KEY (tenant_id, security_id) REFERENCES master.security (tenant_id, security_id),
  FOREIGN KEY (tenant_id, policy_id, policy_version_no) REFERENCES valuation.valuation_policy (tenant_id, policy_id, version_no),
  CHECK (state NOT IN ('EVIDENCE_COMPLETE','APPROVED','REJECTED') OR checked_by IS NOT NULL),
  CHECK (state NOT IN ('APPROVED','REJECTED') OR decided_by IS NOT NULL),
  CONSTRAINT fair_value_case_decision_ck CHECK (state <> 'APPROVED' OR (decided_value IS NOT NULL AND committee_decision_ref IS NOT NULL
                                                AND approval_request_id IS NOT NULL AND deviation_from_agency IS NOT NULL)),
  CHECK (state <> 'REJECTED' OR committee_decision_ref IS NOT NULL)
);
CREATE TRIGGER fair_value_case_version BEFORE UPDATE ON valuation.fair_value_case FOR EACH ROW EXECUTE FUNCTION platform.tg_bump_version();
CREATE TRIGGER fair_value_case_a_proposer BEFORE INSERT OR UPDATE ON valuation.fair_value_case
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_actor('proposed_by');
CREATE TRIGGER fair_value_case_b_checker BEFORE INSERT OR UPDATE ON valuation.fair_value_case
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_checker('checked_by', 'state', 'EVIDENCE_COMPLETE', 'proposed_by', 'checked_at');
CREATE TRIGGER fair_value_case_b_decider BEFORE INSERT OR UPDATE ON valuation.fair_value_case
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_checker('decided_by', 'state', 'APPROVED,REJECTED', 'proposed_by', 'decided_at');
CREATE TRIGGER fair_value_case_c_fixed BEFORE UPDATE ON valuation.fair_value_case
  FOR EACH ROW EXECUTE FUNCTION valuation.tg_terms_fixed_after_draft();
CREATE OR REPLACE FUNCTION valuation.tg_fair_value_policy() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM valuation.valuation_policy p
                  WHERE p.tenant_id = NEW.tenant_id AND p.policy_id = NEW.policy_id AND p.version_no = NEW.policy_version_no
                    AND p.status = 'APPROVED' AND p.valid_period @> lower(NEW.valid_period)) THEN
    RAISE EXCEPTION 'POLICY_NOT_IN_FORCE: valuation policy %/% is not APPROVED and valid on %', NEW.policy_id, NEW.policy_version_no,
      lower(NEW.valid_period) USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER fair_value_case_d_policy BEFORE INSERT ON valuation.fair_value_case
  FOR EACH ROW EXECUTE FUNCTION valuation.tg_fair_value_policy();
SELECT pg_temp.make_state_machine('valuation', 'fair_value_case', 'state', ARRAY['case_id'], ARRAY['uuid']);
INSERT INTO valuation.fair_value_case_transition (from_state, to_state, cause) VALUES
  ('(NEW)','OPEN','CREATE'),
  ('OPEN','EVIDENCE_COMPLETE','STATE_CHANGE'),
  ('EVIDENCE_COMPLETE','OPEN','REJECT'),
  ('EVIDENCE_COMPLETE','APPROVED','STATE_CHANGE'),
  ('EVIDENCE_COMPLETE','REJECTED','STATE_CHANGE'),
  ('OPEN','CANCELLED','STATE_CHANGE');

-- Deviations from the agency price and their rationale (BRL-D11-006 [REG, secondary source]):
-- one insert-only row per deviation, from an APPROVED fair-value case marked as a deviation.
-- Reporting to the board and trustees and the website disclosure are compliance / reporting runs.
CREATE TABLE valuation.deviation_report (
  tenant_id      uuid NOT NULL,
  report_id      uuid NOT NULL DEFAULT gen_random_uuid(),
  case_id        uuid NOT NULL,
  security_id    uuid NOT NULL,
  valuation_date date NOT NULL,
  agency_price   numeric(24,8) NOT NULL CHECK (agency_price >= 0),
  used_price     numeric(24,8) NOT NULL CHECK (used_price >= 0),
  rationale      text NOT NULL CHECK (length(btrim(rationale)) > 0),
  recorded_at    timestamptz NOT NULL DEFAULT clock_timestamp(),
  recorded_by    uuid DEFAULT platform.current_user_id(),
  PRIMARY KEY (tenant_id, report_id),
  UNIQUE (tenant_id, case_id, valuation_date),
  FOREIGN KEY (tenant_id, case_id) REFERENCES valuation.fair_value_case (tenant_id, case_id),
  CHECK (agency_price <> used_price)
);
SELECT pg_temp.make_insert_only('valuation.deviation_report');
CREATE OR REPLACE FUNCTION valuation.tg_deviation_case() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM valuation.fair_value_case c
                  WHERE c.tenant_id = NEW.tenant_id AND c.case_id = NEW.case_id AND c.state = 'APPROVED'
                    AND c.deviation_from_agency AND c.security_id = NEW.security_id AND c.decided_value = NEW.used_price
                    AND c.valid_period @> NEW.valuation_date) THEN
    RAISE EXCEPTION 'CASE_MISMATCH: a deviation needs an APPROVED fair-value case marked as a deviation, for the same security, date and value'
      USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER deviation_report_case BEFORE INSERT ON valuation.deviation_report
  FOR EACH ROW EXECUTE FUNCTION valuation.tg_deviation_case();

-- The validated set of prices one valuation run uses (M13; event PRICES_VALIDATED).  Members are
-- added while the set is OPEN; once VALIDATED the set never changes.  BRL-D11-005: each member names
-- its source and fallback level and its basis - a validated price row, an APPROVED override, or an
-- APPROVED fair value valid on the date.  States [ASSUMPTION — Q96].
CREATE TABLE valuation.price_set (
  tenant_id      uuid NOT NULL,
  price_set_id   uuid NOT NULL DEFAULT gen_random_uuid(),
  price_date     date NOT NULL,
  scope_kind     text NOT NULL CHECK (scope_kind IN ('ALL_SCHEMES','SCHEME')),
  scheme_id      uuid,
  state          text NOT NULL DEFAULT 'OPEN',
  content_hash   bytea CHECK (content_hash IS NULL OR length(content_hash) = 32),
  validated_at   timestamptz,
  created_at     timestamptz NOT NULL DEFAULT now(),
  created_by     uuid DEFAULT platform.current_user_id(),
  updated_at     timestamptz NOT NULL DEFAULT now(),
  row_version    integer NOT NULL DEFAULT 1,
  PRIMARY KEY (tenant_id, price_set_id),
  FOREIGN KEY (tenant_id, scheme_id) REFERENCES product.scheme (tenant_id, scheme_id),
  CHECK ((scope_kind = 'SCHEME') = (scheme_id IS NOT NULL)),
  CONSTRAINT price_set_validated_ck CHECK (state NOT IN ('VALIDATED','SUPERSEDED') OR (content_hash IS NOT NULL AND validated_at IS NOT NULL))
);
CREATE TRIGGER price_set_version BEFORE UPDATE ON valuation.price_set FOR EACH ROW EXECUTE FUNCTION platform.tg_bump_version();
CREATE OR REPLACE FUNCTION valuation.tg_price_set_fixed() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  IF OLD.state <> 'OPEN' AND (to_jsonb(NEW) - ARRAY['state','updated_at','row_version'])
                             IS DISTINCT FROM (to_jsonb(OLD) - ARRAY['state','updated_at','row_version']) THEN
    RAISE EXCEPTION 'IMMUTABLE_RECORD: price set % is %; it never changes', OLD.price_set_id, OLD.state USING ERRCODE = '42501';
  END IF;
  IF NEW.state = 'VALIDATED' AND OLD.state = 'OPEN' AND NOT EXISTS (
       SELECT 1 FROM valuation.price_set_member m WHERE m.tenant_id = NEW.tenant_id AND m.price_set_id = NEW.price_set_id) THEN
    RAISE EXCEPTION 'EMPTY_PRICE_SET: price set % has no members', NEW.price_set_id USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER price_set_fixed BEFORE UPDATE ON valuation.price_set FOR EACH ROW EXECUTE FUNCTION valuation.tg_price_set_fixed();
SELECT pg_temp.make_state_machine('valuation', 'price_set', 'state', ARRAY['price_set_id'], ARRAY['uuid']);
INSERT INTO valuation.price_set_transition (from_state, to_state, cause) VALUES
  ('(NEW)','OPEN','CREATE'),
  ('OPEN','VALIDATED','STATE_CHANGE'),
  ('OPEN','CANCELLED','STATE_CHANGE'),
  ('VALIDATED','SUPERSEDED','STATE_CHANGE');

CREATE TABLE valuation.price_set_member (
  tenant_id      uuid NOT NULL,
  price_set_id   uuid NOT NULL,
  security_id    uuid NOT NULL,
  basis          text NOT NULL CHECK (basis IN ('VALIDATED_PRICE','OVERRIDE','FAIR_VALUE')),
  price          numeric(24,8) NOT NULL CHECK (price >= 0),
  price_source   text NOT NULL,
  fallback_level integer NOT NULL CHECK (fallback_level > 0),
  override_id    uuid,
  case_id        uuid,
  PRIMARY KEY (tenant_id, price_set_id, security_id),
  FOREIGN KEY (tenant_id, price_set_id) REFERENCES valuation.price_set (tenant_id, price_set_id),
  FOREIGN KEY (tenant_id, security_id)  REFERENCES master.security (tenant_id, security_id),
  FOREIGN KEY (tenant_id, override_id)  REFERENCES valuation.price_override (tenant_id, override_id),
  FOREIGN KEY (tenant_id, case_id)      REFERENCES valuation.fair_value_case (tenant_id, case_id),
  CONSTRAINT price_set_member_basis_ck CHECK ((basis = 'OVERRIDE') = (override_id IS NOT NULL) AND (basis = 'FAIR_VALUE') = (case_id IS NOT NULL))
);
CREATE TRIGGER price_set_member_open_only BEFORE INSERT OR UPDATE OR DELETE ON valuation.price_set_member
  FOR EACH ROW EXECUTE FUNCTION platform.tg_parent_state_guard('valuation.price_set', 'state', 'OPEN', 'tenant_id', 'price_set_id');
CREATE OR REPLACE FUNCTION valuation.tg_price_set_member_basis() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE v_date date;
BEGIN
  SELECT price_date INTO v_date FROM valuation.price_set WHERE tenant_id = NEW.tenant_id AND price_set_id = NEW.price_set_id;
  IF NOT (CASE NEW.basis
       WHEN 'VALIDATED_PRICE' THEN EXISTS (
         SELECT 1 FROM valuation.price p WHERE p.tenant_id = NEW.tenant_id AND p.price_date = v_date
            AND p.security_id = NEW.security_id AND p.price_source = NEW.price_source AND p.is_validated AND p.price = NEW.price)
       WHEN 'OVERRIDE' THEN EXISTS (
         SELECT 1 FROM valuation.price_override o WHERE o.tenant_id = NEW.tenant_id AND o.override_id = NEW.override_id
            AND o.state = 'APPROVED' AND o.security_id = NEW.security_id AND o.price_date = v_date AND o.price = NEW.price)
       WHEN 'FAIR_VALUE' THEN EXISTS (
         SELECT 1 FROM valuation.fair_value_case c WHERE c.tenant_id = NEW.tenant_id AND c.case_id = NEW.case_id
            AND c.state = 'APPROVED' AND c.security_id = NEW.security_id AND c.valid_period @> v_date AND c.decided_value = NEW.price)
     END) THEN
    RAISE EXCEPTION 'PRICE_NOT_ALLOWED: % price % for security % on % has no validated source, approved override or approved fair value (BRL-D11-005)',
      NEW.basis, NEW.price, NEW.security_id, v_date USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER price_set_member_basis BEFORE INSERT OR UPDATE ON valuation.price_set_member
  FOR EACH ROW EXECUTE FUNCTION valuation.tg_price_set_member_basis();

-- Valuation runs (FE-03) and results per position (yearly partitions, DA-001 §6.1).  A run uses a
-- VALIDATED price set of its date; each result's price is that set's price for the security.
CREATE TABLE valuation.valuation_run (
  tenant_id      uuid NOT NULL,
  run_id         uuid NOT NULL DEFAULT gen_random_uuid(),
  scheme_id      uuid NOT NULL,
  valuation_date date NOT NULL,
  run_no         integer NOT NULL DEFAULT 1 CHECK (run_no > 0),
  supersedes_run_id uuid,
  price_set_id   uuid NOT NULL,
  snapshot_id    uuid NOT NULL,                -- ID reference to portfolio.snapshot (M4)
  input_manifest jsonb NOT NULL,
  engine_version text NOT NULL CHECK (engine_version ~ '^FE-03@'),
  state          text NOT NULL DEFAULT 'REQUESTED',
  requested_by   uuid NOT NULL,
  started_at     timestamptz,
  finished_at    timestamptz,
  created_at     timestamptz NOT NULL DEFAULT now(),
  updated_at     timestamptz NOT NULL DEFAULT now(),
  row_version    integer NOT NULL DEFAULT 1,
  PRIMARY KEY (tenant_id, run_id),
  UNIQUE (tenant_id, scheme_id, valuation_date, run_no),
  FOREIGN KEY (tenant_id, scheme_id)    REFERENCES product.scheme (tenant_id, scheme_id),
  FOREIGN KEY (tenant_id, price_set_id) REFERENCES valuation.price_set (tenant_id, price_set_id),
  FOREIGN KEY (tenant_id, supersedes_run_id) REFERENCES valuation.valuation_run (tenant_id, run_id),
  CHECK ((run_no = 1) = (supersedes_run_id IS NULL))
);
SELECT pg_temp.make_engine_run('valuation', 'valuation_run', 'run_id');
CREATE OR REPLACE FUNCTION valuation.tg_valuation_run_price_set() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM valuation.price_set s
                  WHERE s.tenant_id = NEW.tenant_id AND s.price_set_id = NEW.price_set_id AND s.state = 'VALIDATED'
                    AND s.price_date = NEW.valuation_date AND (s.scope_kind = 'ALL_SCHEMES' OR s.scheme_id = NEW.scheme_id)) THEN
    RAISE EXCEPTION 'PRICE_SET_NOT_VALIDATED: price set % is not a VALIDATED set for scheme % on %', NEW.price_set_id, NEW.scheme_id,
      NEW.valuation_date USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER valuation_run_price_set BEFORE INSERT ON valuation.valuation_run
  FOR EACH ROW EXECUTE FUNCTION valuation.tg_valuation_run_price_set();

CREATE TABLE valuation.valuation_result (
  tenant_id      uuid NOT NULL,
  valuation_date date NOT NULL,
  run_id         uuid NOT NULL,
  security_id    uuid NOT NULL,
  quantity       numeric(24,6) NOT NULL,
  price          numeric(24,8) NOT NULL CHECK (price >= 0),
  market_value   numeric(24,4) NOT NULL,
  accrued_interest numeric(24,4) NOT NULL DEFAULT 0,
  price_source   text NOT NULL,
  fallback_level integer NOT NULL CHECK (fallback_level > 0),
  basis          text NOT NULL CHECK (basis IN ('VALIDATED_PRICE','OVERRIDE','FAIR_VALUE')),
  recorded_at    timestamptz NOT NULL DEFAULT clock_timestamp(),
  PRIMARY KEY (tenant_id, valuation_date, run_id, security_id),
  FOREIGN KEY (tenant_id, run_id)      REFERENCES valuation.valuation_run (tenant_id, run_id),
  FOREIGN KEY (tenant_id, security_id) REFERENCES master.security (tenant_id, security_id)
) PARTITION BY RANGE (valuation_date);
CREATE TABLE valuation.valuation_result_2026 PARTITION OF valuation.valuation_result FOR VALUES FROM ('2026-01-01') TO ('2027-01-01');
CREATE TABLE valuation.valuation_result_2027 PARTITION OF valuation.valuation_result FOR VALUES FROM ('2027-01-01') TO ('2028-01-01');
CREATE TABLE valuation.valuation_result_default PARTITION OF valuation.valuation_result DEFAULT;
SELECT pg_temp.make_insert_only('valuation.valuation_result');
CREATE TRIGGER valuation_result_while_running BEFORE INSERT ON valuation.valuation_result
  FOR EACH ROW EXECUTE FUNCTION platform.tg_parent_state_guard('valuation.valuation_run', 'state', 'RUNNING', 'tenant_id', 'run_id');
CREATE OR REPLACE FUNCTION valuation.tg_valuation_result_price() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM valuation.valuation_run r
                   JOIN valuation.price_set_member m ON m.tenant_id = r.tenant_id AND m.price_set_id = r.price_set_id
                  WHERE r.tenant_id = NEW.tenant_id AND r.run_id = NEW.run_id AND r.valuation_date = NEW.valuation_date
                    AND m.security_id = NEW.security_id AND m.price = NEW.price AND m.price_source = NEW.price_source
                    AND m.fallback_level = NEW.fallback_level AND m.basis = NEW.basis) THEN
    RAISE EXCEPTION 'PRICE_NOT_IN_SET: a valuation result uses its run''s date and the price, source and level of its price set (M13)'
      USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER valuation_result_price BEFORE INSERT ON valuation.valuation_result
  FOR EACH ROW EXECUTE FUNCTION valuation.tg_valuation_result_price();

-- ---------------------------------------------------------------------
-- 06  nav  (NAV module, D11; DA-001 §4.15)
-- ---------------------------------------------------------------------
SELECT pg_temp.make_load_run('nav');

-- NAV run: PRD-011 §4.1 / BA-004 WF-007 states as a state machine (M14; the DDL-000 CHECK keeps the
-- same 11 states), with these rules [DES]:
--   * prepared_by is the acting user; approved_by is the acting user at the move to APPROVED, an
--     active human (BRL-D11-004: AI never approves) who is not the preparer (SOD-02);
--   * results and components are written only while DATA_COLLECTED; CALCULATED needs results and
--     an input manifest, which is fixed from then on;
--   * validations are written while CALCULATED; VALIDATED needs at least one and none FAIL (a FAIL
--     may be WAIVED with an approval, from VALIDATION_FAILED); VALIDATION_FAILED needs a FAIL;
--   * a re-calculation is a new run (run_no + 1); a failed run is CANCELLED, and a run the
--     approver rejects goes PENDING_APPROVAL -> CANCELLED (EA-007 §10.1 sends a rejected run back to
--     the preparer; here that means a new run, so nothing is approved unchanged after a rejection);
--   * PUBLISHED needs at least one publication and every publication that is not CANCELLED
--     acknowledged and accepted (which channels a tenant must use is its configuration, D-44,
--     checked by the application [ASSUMPTION — Q96]); a rejected channel is re-sent (RESEND);
--   * SUPERSEDED needs, by commit, a CORRECTION run that corrects it and is APPROVED or later
--     (BRL-D11-002).
ALTER TABLE nav.nav_run
  ADD COLUMN engine_version text CHECK (engine_version ~ '^FE-01@'),
  ADD COLUMN created_at timestamptz NOT NULL DEFAULT now(),
  ADD CONSTRAINT nav_run_manifest_ck CHECK (state IN ('INITIATED','DATA_COLLECTED','CANCELLED')
                                            OR (input_manifest IS NOT NULL AND engine_version IS NOT NULL));
CREATE TRIGGER nav_run_a_preparer BEFORE INSERT OR UPDATE ON nav.nav_run
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_actor('prepared_by');
CREATE TRIGGER nav_run_b_approver BEFORE INSERT OR UPDATE ON nav.nav_run
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_checker('approved_by', 'state', 'APPROVED', 'prepared_by', 'approved_at');
SELECT pg_temp.make_state_machine('nav', 'nav_run', 'state', ARRAY['nav_run_id'], ARRAY['uuid']);
INSERT INTO nav.nav_run_transition (from_state, to_state, cause) VALUES
  ('(NEW)','INITIATED','CREATE'),
  ('INITIATED','DATA_COLLECTED','STATE_CHANGE'),
  ('DATA_COLLECTED','CALCULATED','STATE_CHANGE'),
  ('CALCULATED','VALIDATED','STATE_CHANGE'),
  ('CALCULATED','VALIDATION_FAILED','STATE_CHANGE'),
  ('VALIDATION_FAILED','VALIDATED','STATE_CHANGE'),
  ('VALIDATED','PENDING_APPROVAL','STATE_CHANGE'),
  ('PENDING_APPROVAL','APPROVED','STATE_CHANGE'),
  ('APPROVED','PUBLISHING','STATE_CHANGE'),
  ('PUBLISHING','PUBLISHED','STATE_CHANGE'),
  ('PUBLISHED','SUPERSEDED','STATE_CHANGE'),
  ('INITIATED','CANCELLED','STATE_CHANGE'),
  ('DATA_COLLECTED','CANCELLED','STATE_CHANGE'),
  ('CALCULATED','CANCELLED','STATE_CHANGE'),
  ('VALIDATION_FAILED','CANCELLED','STATE_CHANGE'),
  ('VALIDATED','CANCELLED','STATE_CHANGE'),
  ('PENDING_APPROVAL','CANCELLED','STATE_CHANGE');
CREATE OR REPLACE FUNCTION nav.tg_nav_run_gates() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE v_fail int; v_all int; v_pub int; v_ok int;
BEGIN
  IF TG_OP = 'INSERT' OR NEW.state IS NOT DISTINCT FROM OLD.state THEN
    IF TG_OP = 'UPDATE' AND OLD.state NOT IN ('INITIATED','DATA_COLLECTED')
       AND (NEW.input_manifest, NEW.engine_version) IS DISTINCT FROM (OLD.input_manifest, OLD.engine_version) THEN
      RAISE EXCEPTION 'IMMUTABLE_RECORD: NAV run % is calculated; its inputs cannot change', OLD.nav_run_id USING ERRCODE = '42501';
    END IF;
    RETURN NEW;
  END IF;
  IF OLD.state NOT IN ('INITIATED','DATA_COLLECTED')
     AND (NEW.input_manifest, NEW.engine_version) IS DISTINCT FROM (OLD.input_manifest, OLD.engine_version) THEN
    RAISE EXCEPTION 'IMMUTABLE_RECORD: NAV run % is calculated; its inputs cannot change', OLD.nav_run_id USING ERRCODE = '42501';
  END IF;
  IF NEW.state = 'CALCULATED' AND NOT EXISTS (SELECT 1 FROM nav.nav_result r WHERE r.tenant_id = NEW.tenant_id AND r.nav_run_id = NEW.nav_run_id) THEN
    RAISE EXCEPTION 'NAV_GATE: run % has no results to be CALCULATED', NEW.nav_run_id USING ERRCODE = '23514';
  END IF;
  IF NEW.state IN ('VALIDATED','VALIDATION_FAILED') AND OLD.state IN ('CALCULATED','VALIDATION_FAILED') THEN
    SELECT count(*), count(*) FILTER (WHERE outcome = 'FAIL') INTO v_all, v_fail
      FROM nav.nav_validation WHERE tenant_id = NEW.tenant_id AND nav_run_id = NEW.nav_run_id;
    IF NEW.state = 'VALIDATED' AND (v_all = 0 OR v_fail > 0) THEN
      RAISE EXCEPTION 'NAV_GATE: run % has % check(s), % failed and not waived; it cannot be VALIDATED', NEW.nav_run_id, v_all, v_fail
        USING ERRCODE = '23514';
    END IF;
    IF NEW.state = 'VALIDATION_FAILED' AND v_fail = 0 THEN
      RAISE EXCEPTION 'NAV_GATE: run % has no failed check', NEW.nav_run_id USING ERRCODE = '23514';
    END IF;
  END IF;
  IF NEW.state = 'PUBLISHED' THEN
    SELECT count(*), count(*) FILTER (WHERE delivery_state = 'ACKNOWLEDGED' AND business_status = 'ACCEPTED') INTO v_pub, v_ok
      FROM nav.nav_publication WHERE tenant_id = NEW.tenant_id AND nav_run_id = NEW.nav_run_id AND business_status <> 'CANCELLED';
    IF v_pub = 0 OR v_ok < v_pub THEN
      RAISE EXCEPTION 'NAV_GATE: run % has % publication(s), % acknowledged and accepted; it cannot be PUBLISHED', NEW.nav_run_id, v_pub, v_ok
        USING ERRCODE = '23514';
    END IF;
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER nav_run_c_gates BEFORE INSERT OR UPDATE ON nav.nav_run FOR EACH ROW EXECUTE FUNCTION nav.tg_nav_run_gates();
CREATE OR REPLACE FUNCTION nav.tg_nav_run_superseded() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  IF NEW.state = 'SUPERSEDED' AND NOT EXISTS (
       SELECT 1 FROM nav.nav_run c WHERE c.tenant_id = NEW.tenant_id AND c.corrects_run_id = NEW.nav_run_id
          AND c.run_kind = 'CORRECTION' AND c.state IN ('APPROVED','PUBLISHING','PUBLISHED')) THEN
    RAISE EXCEPTION 'NAV_GATE: run % is SUPERSEDED only by an approved CORRECTION run that corrects it (BRL-D11-002)', NEW.nav_run_id
      USING ERRCODE = '23514';
  END IF;
  RETURN NULL;
END $$;
CREATE CONSTRAINT TRIGGER nav_run_superseded AFTER UPDATE ON nav.nav_run DEFERRABLE INITIALLY DEFERRED
  FOR EACH ROW EXECUTE FUNCTION nav.tg_nav_run_superseded();

-- Results and validations hang off their run's state.
CREATE TRIGGER nav_result_while_collecting BEFORE INSERT ON nav.nav_result
  FOR EACH ROW EXECUTE FUNCTION platform.tg_parent_state_guard('nav.nav_run', 'state', 'DATA_COLLECTED', 'tenant_id', 'nav_run_id');
CREATE OR REPLACE FUNCTION nav.tg_nav_result_date() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM nav.nav_run r JOIN product.plan p ON p.tenant_id = r.tenant_id AND p.scheme_id = r.scheme_id
                  WHERE r.tenant_id = NEW.tenant_id AND r.nav_run_id = NEW.nav_run_id AND r.nav_date = NEW.nav_date
                    AND p.plan_id = NEW.plan_id) THEN
    RAISE EXCEPTION 'RUN_MISMATCH: a NAV result carries its run''s date and a plan of the run''s scheme' USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER nav_result_date BEFORE INSERT ON nav.nav_result FOR EACH ROW EXECUTE FUNCTION nav.tg_nav_result_date();

-- Validations (IO): written while the run is CALCULATED; the only later change is FAIL -> WAIVED
-- with a waiver approval, while the run is VALIDATION_FAILED, by an active human other than the
-- preparer (waived_by, waived_at added).
ALTER TABLE nav.nav_validation
  ADD COLUMN waived_by uuid,
  ADD COLUMN waived_at timestamptz,
  ADD CONSTRAINT nav_validation_waiver_ck CHECK ((outcome = 'WAIVED') = (waived_by IS NOT NULL));
CREATE OR REPLACE FUNCTION nav.tg_nav_validation_rules() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE v_state text;
BEGIN
  IF TG_OP = 'DELETE' THEN
    RAISE EXCEPTION 'IMMUTABLE_RECORD: NAV validations are never deleted' USING ERRCODE = '42501';
  END IF;
  SELECT state INTO v_state FROM nav.nav_run WHERE tenant_id = NEW.tenant_id AND nav_run_id = NEW.nav_run_id FOR SHARE;
  IF TG_OP = 'INSERT' THEN
    NEW.waived_by := NULL; NEW.waived_at := NULL;
    IF v_state IS DISTINCT FROM 'CALCULATED' OR NEW.outcome = 'WAIVED' THEN
      RAISE EXCEPTION 'PARENT_FROZEN: NAV checks are recorded (PASS or FAIL) only while the run is CALCULATED, it is %', coalesce(v_state, 'missing')
        USING ERRCODE = '23514';
    END IF;
    RETURN NEW;
  END IF;
  IF NOT (OLD.outcome = 'FAIL' AND NEW.outcome = 'WAIVED' AND v_state = 'VALIDATION_FAILED'
          AND (to_jsonb(NEW) - ARRAY['outcome','waiver_approval_id','waived_by','waived_at'])
            = (to_jsonb(OLD) - ARRAY['outcome','waiver_approval_id','waived_by','waived_at'])) THEN
    RAISE EXCEPTION 'IMMUTABLE_RECORD: a NAV check changes only from FAIL to WAIVED, while the run is VALIDATION_FAILED' USING ERRCODE = '42501';
  END IF;
  -- A waiver overrides a NAV control: it is given by an active human (never a service identity,
  -- BRL-D11-004) who is not the run's preparer, and recorded with who and when.
  NEW.waived_by := platform.current_user_id();
  NEW.waived_at := clock_timestamp();
  IF NEW.waived_by IS NULL OR NOT EXISTS (SELECT 1 FROM identity.app_user u WHERE u.tenant_id = NEW.tenant_id
                                            AND u.user_id = NEW.waived_by AND u.status = 'ACTIVE' AND NOT u.is_service_identity) THEN
    RAISE EXCEPTION 'NOT_A_CHECKER: a NAV check is waived only by an active human user (BRL-D11-004)' USING ERRCODE = '42501';
  END IF;
  IF EXISTS (SELECT 1 FROM nav.nav_run r WHERE r.tenant_id = NEW.tenant_id AND r.nav_run_id = NEW.nav_run_id AND r.prepared_by = NEW.waived_by) THEN
    RAISE EXCEPTION 'MAKER_CHECKER: the preparer of NAV run % cannot waive its checks (SOD-02)', NEW.nav_run_id USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER nav_validation_rules BEFORE INSERT OR UPDATE OR DELETE ON nav.nav_validation
  FOR EACH ROW EXECUTE FUNCTION nav.tg_nav_validation_rules();

-- NAV components (NFR-AUD-011) and movement explanation (PRD-011 §10).  Insert-only.
CREATE TABLE nav.nav_component (
  tenant_id      uuid NOT NULL,
  nav_run_id     uuid NOT NULL,
  component_code text NOT NULL,                -- e.g. INVESTMENTS, ACCRUED_INCOME, EXPENSES, UNIT_CAPITAL (data)
  plan_id        uuid NOT NULL,
  amount         numeric(26,4) NOT NULL,
  input_hash     bytea NOT NULL CHECK (length(input_hash) = 32),
  source_ref     text NOT NULL,                -- version or run of the input (M13)
  recorded_at    timestamptz NOT NULL DEFAULT clock_timestamp(),
  PRIMARY KEY (tenant_id, nav_run_id, component_code, plan_id),
  FOREIGN KEY (tenant_id, nav_run_id) REFERENCES nav.nav_run (tenant_id, nav_run_id),
  FOREIGN KEY (tenant_id, plan_id)    REFERENCES product.plan (tenant_id, plan_id)
);
SELECT pg_temp.make_insert_only('nav.nav_component');
CREATE TRIGGER nav_component_while_collecting BEFORE INSERT ON nav.nav_component
  FOR EACH ROW EXECUTE FUNCTION platform.tg_parent_state_guard('nav.nav_run', 'state', 'DATA_COLLECTED', 'tenant_id', 'nav_run_id');
CREATE TABLE nav.nav_movement (
  tenant_id      uuid NOT NULL,
  nav_run_id     uuid NOT NULL,
  plan_id        uuid NOT NULL,
  driver_code    text NOT NULL,                -- e.g. MARKET_MOVE, INCOME, EXPENSES, FLOWS (data)
  amount_per_unit numeric(30,12) NOT NULL,
  explanation    text,
  recorded_at    timestamptz NOT NULL DEFAULT clock_timestamp(),
  recorded_by    uuid DEFAULT platform.current_user_id(),
  PRIMARY KEY (tenant_id, nav_run_id, plan_id, driver_code),
  FOREIGN KEY (tenant_id, nav_run_id, plan_id) REFERENCES nav.nav_result (tenant_id, nav_run_id, plan_id)
);
SELECT pg_temp.make_insert_only('nav.nav_movement');
CREATE TRIGGER nav_movement_before_approval BEFORE INSERT ON nav.nav_movement
  FOR EACH ROW EXECUTE FUNCTION platform.tg_parent_state_guard('nav.nav_run', 'state', 'CALCULATED,VALIDATED,PENDING_APPROVAL',
                                                               'tenant_id', 'nav_run_id');

-- Publication of a NAV run to one channel (DA-001 §3.5 outbound-instruction pattern; INT-001 §6):
-- re-keyed per (run, channel); attempts move to nav.nav_publication_attempt.  DDL-000's table is
-- dropped and re-created (it is empty, checked above).  Created only once the run is APPROVED or
-- PUBLISHING.  Business status [ASSUMPTION — Q96].
DROP TABLE nav.nav_publication;
CREATE TABLE nav.nav_publication (
  tenant_id        uuid NOT NULL,
  publication_id   uuid NOT NULL DEFAULT gen_random_uuid(),
  nav_run_id       uuid NOT NULL,
  channel          text NOT NULL CHECK (channel IN ('RTA','AMFI','WEBSITE','EXCHANGE','DISTRIBUTOR_FEED')),
  connection_id    uuid NOT NULL,               -- ID reference to operations.connection (M4)
  idempotency_key  text NOT NULL,               -- workflow ID + activity + step (INT-001 §5)
  client_reference text NOT NULL,
  ack_deadline     timestamptz,                 -- from the publication deadline / connection setting
  delivery_state   text NOT NULL DEFAULT 'READY',
  business_status  text NOT NULL DEFAULT 'PENDING',
  status_reason    text,
  sent_at          timestamptz,                 -- the FIRST send; every send is an attempt row
  created_at       timestamptz NOT NULL DEFAULT now(),
  created_by       uuid DEFAULT platform.current_user_id(),
  updated_at       timestamptz NOT NULL DEFAULT now(),
  row_version      integer NOT NULL DEFAULT 1,
  PRIMARY KEY (tenant_id, nav_run_id, channel),
  UNIQUE (tenant_id, publication_id),
  UNIQUE (tenant_id, idempotency_key),
  FOREIGN KEY (tenant_id, nav_run_id) REFERENCES nav.nav_run (tenant_id, nav_run_id),
  CONSTRAINT nav_publication_status_ck CHECK (business_status = 'PENDING' OR delivery_state = 'ACKNOWLEDGED'
         OR (business_status = 'CANCELLED' AND delivery_state = 'READY')),
  CONSTRAINT nav_publication_sent_ck CHECK (delivery_state = 'READY' OR sent_at IS NOT NULL)
);
CREATE TRIGGER nav_publication_version BEFORE UPDATE ON nav.nav_publication FOR EACH ROW EXECUTE FUNCTION platform.tg_bump_version();
CREATE TRIGGER nav_publication_keys_fixed BEFORE UPDATE ON nav.nav_publication
  FOR EACH ROW EXECUTE FUNCTION platform.tg_instruction_keys_fixed();
CREATE TRIGGER nav_publication_after_approval BEFORE INSERT ON nav.nav_publication
  FOR EACH ROW EXECUTE FUNCTION platform.tg_parent_state_guard('nav.nav_run', 'state', 'APPROVED,PUBLISHING', 'tenant_id', 'nav_run_id');
SELECT pg_temp.make_state_machine('nav', 'nav_publication', 'delivery_state', ARRAY['publication_id'], ARRAY['uuid'], 'nav_publication_delivery');
INSERT INTO nav.nav_publication_delivery_transition (from_state, to_state, cause) VALUES
  ('(NEW)','READY','CREATE'),
  ('READY','SENT','STATE_CHANGE'),
  ('SENT','ACKNOWLEDGED','STATE_CHANGE'),
  ('SENT','UNKNOWN_OUTCOME','STATE_CHANGE'),
  ('UNKNOWN_OUTCOME','ACKNOWLEDGED','STATE_CHANGE'),
  ('UNKNOWN_OUTCOME','READY','STATE_CHANGE'),
  ('UNKNOWN_OUTCOME','INVESTIGATION','STATE_CHANGE'),
  ('INVESTIGATION','ACKNOWLEDGED','STATE_CHANGE'),
  ('INVESTIGATION','READY','STATE_CHANGE');
SELECT pg_temp.make_state_machine('nav', 'nav_publication', 'business_status', ARRAY['publication_id'], ARRAY['uuid'], 'nav_publication_business');
INSERT INTO nav.nav_publication_business_transition (from_state, to_state, cause) VALUES
  ('(NEW)','PENDING','CREATE'),
  ('PENDING','ACCEPTED','STATE_CHANGE'),
  ('PENDING','REJECTED','STATE_CHANGE'),
  ('PENDING','CANCELLED','STATE_CHANGE'),
  -- A channel that rejected the NAV is sent again after the cause is fixed: the business status
  -- goes back to PENDING and the delivery state to READY in the same update (cause RESEND), under
  -- the same keys (INT-001 OUT2); each send is an attempt row.  [ASSUMPTION — Q96]
  ('REJECTED','PENDING','RESEND');
INSERT INTO nav.nav_publication_delivery_transition (from_state, to_state, cause) VALUES
  ('ACKNOWLEDGED','READY','RESEND');
-- A RESEND and a cancellation are a person's decisions (never a service identity: AI never
-- publishes NAV or overrides a control, AGENTS.md §2.1).  A channel may be cancelled only before it
-- was ever sent (sent_at is the time of the FIRST send; later sends are attempt rows) and with a
-- reason, and never if it is the run's last channel that is not cancelled, so a NAV that a channel
-- received or rejected is never counted as published without that channel, and a run is never left
-- with no channel at all (review STEP-16c round 2).  This relies on sent_at being set once (DDL-002
-- platform.tg_instruction_keys_fixed).  Any move with cause RESEND needs a person; the run row is
-- locked before the last-channel count, so two cancellations at once cannot both pass; the reason
-- of a cancelled channel never changes afterwards (review STEP-16c round 3).  [ASSUMPTION — Q96]
CREATE OR REPLACE FUNCTION nav.tg_nav_publication_decisions() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE v_user uuid := platform.current_user_id();
BEGIN
  IF OLD.business_status = 'CANCELLED' AND NEW.status_reason IS DISTINCT FROM OLD.status_reason THEN
    RAISE EXCEPTION 'IMMUTABLE_RECORD: the reason of cancelled publication % never changes', NEW.publication_id USING ERRCODE = '42501';
  END IF;
  IF (NEW.business_status = 'CANCELLED' AND OLD.business_status <> 'CANCELLED')
     OR (NEW.business_status = 'PENDING' AND OLD.business_status = 'REJECTED')
     OR ((NEW.delivery_state, NEW.business_status) IS DISTINCT FROM (OLD.delivery_state, OLD.business_status)
         AND current_setting('app.transition_cause', true) = 'RESEND') THEN
    IF v_user IS NULL OR NOT EXISTS (SELECT 1 FROM identity.app_user u WHERE u.tenant_id = NEW.tenant_id
                                       AND u.user_id = v_user AND u.status = 'ACTIVE' AND NOT u.is_service_identity) THEN
      RAISE EXCEPTION 'NOT_A_CHECKER: re-sending or cancelling a NAV publication is a person''s decision (AGENTS.md §2.1)'
        USING ERRCODE = '42501';
    END IF;
  END IF;
  IF NEW.business_status = 'CANCELLED' AND OLD.business_status <> 'CANCELLED' THEN
    IF OLD.sent_at IS NOT NULL THEN
      RAISE EXCEPTION 'ALREADY_SENT: publication % was sent; it cannot be cancelled (re-send it instead)', NEW.publication_id
        USING ERRCODE = '23514';
    END IF;
    IF NEW.status_reason IS NULL OR btrim(NEW.status_reason) = '' THEN
      RAISE EXCEPTION 'NO_REASON: cancelling publication % needs a reason', NEW.publication_id USING ERRCODE = '23514';
    END IF;
    PERFORM 1 FROM nav.nav_run r WHERE r.tenant_id = NEW.tenant_id AND r.nav_run_id = NEW.nav_run_id FOR UPDATE;
    IF NOT EXISTS (SELECT 1 FROM nav.nav_publication p WHERE p.tenant_id = NEW.tenant_id AND p.nav_run_id = NEW.nav_run_id
                      AND p.publication_id <> NEW.publication_id AND p.business_status <> 'CANCELLED') THEN
      RAISE EXCEPTION 'LAST_CHANNEL: publication % is the run''s last channel; it cannot be cancelled', NEW.publication_id
        USING ERRCODE = '23514';
    END IF;
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER nav_publication_decisions BEFORE UPDATE ON nav.nav_publication
  FOR EACH ROW EXECUTE FUNCTION nav.tg_nav_publication_decisions();
CREATE TABLE nav.nav_publication_attempt (
  tenant_id     uuid NOT NULL,
  attempt_id    uuid NOT NULL DEFAULT gen_random_uuid(),
  publication_id uuid NOT NULL,
  action        text NOT NULL CHECK (action IN ('SEND','ACK','STATUS_QUERY','DECISION','RESEND')),
  outcome       text NOT NULL,
  idempotency_key  text NOT NULL,
  client_reference text NOT NULL,
  provider_reference text,                      -- e.g. the channel's acknowledgement reference
  detail        text,
  actor_user_id uuid DEFAULT platform.current_user_id(),
  attempted_at  timestamptz NOT NULL DEFAULT clock_timestamp(),
  PRIMARY KEY (tenant_id, attempt_id),
  FOREIGN KEY (tenant_id, publication_id) REFERENCES nav.nav_publication (tenant_id, publication_id),
  CONSTRAINT attempt_person_ck CHECK (action NOT IN ('DECISION','RESEND') OR actor_user_id IS NOT NULL)
);
CREATE INDEX ON nav.nav_publication_attempt (tenant_id, publication_id, attempted_at);
SELECT pg_temp.make_insert_only('nav.nav_publication_attempt');

-- Custodian NAV and components loaded in mirror mode (D-16, D-44).  Loaded data only; insert-only.
CREATE TABLE nav.custodian_nav (
  tenant_id      uuid NOT NULL,
  nav_date       date NOT NULL,
  scheme_id      uuid NOT NULL,
  plan_id        uuid NOT NULL,
  nav_per_unit   numeric(20,6) NOT NULL CHECK (nav_per_unit > 0),
  net_assets     numeric(26,4) NOT NULL,
  units_outstanding numeric(26,6) NOT NULL CHECK (units_outstanding > 0),
  components     jsonb,                        -- the custodian's component breakdown as received (M20)
  FOREIGN KEY (tenant_id, scheme_id) REFERENCES product.scheme (tenant_id, scheme_id),
  FOREIGN KEY (tenant_id, plan_id)   REFERENCES product.plan (tenant_id, plan_id)
);
SELECT pg_temp.add_provenance('nav.custodian_nav', 'nav.load_run');
ALTER TABLE nav.custodian_nav
  ADD CONSTRAINT custodian_nav_loaded_ck CHECK (source_system <> 'AMC_OS_MANUAL'),
  ADD PRIMARY KEY (tenant_id, nav_date, scheme_id, plan_id, load_run_id);
SELECT pg_temp.make_insert_only('nav.custodian_nav');

-- Shadow NAV for comparison (BRL-D11-010: labelled shadow, never published).  shadow_run_id names the
-- engine run that computed it; insert-only.
CREATE TABLE nav.shadow_nav (
  tenant_id      uuid NOT NULL,
  nav_date       date NOT NULL,
  plan_id        uuid NOT NULL,
  shadow_run_id  uuid NOT NULL,
  nav_unrounded  numeric(30,12) NOT NULL,
  net_assets     numeric(26,4) NOT NULL,
  units_outstanding numeric(26,6) NOT NULL CHECK (units_outstanding > 0),
  engine_version text NOT NULL CHECK (engine_version ~ '^FE-01@'),
  input_manifest jsonb NOT NULL,
  recorded_at    timestamptz NOT NULL DEFAULT clock_timestamp(),
  PRIMARY KEY (tenant_id, nav_date, plan_id, shadow_run_id),
  FOREIGN KEY (tenant_id, plan_id) REFERENCES product.plan (tenant_id, plan_id),
  CONSTRAINT shadow_nav_arithmetic_ck CHECK (nav_unrounded = round(net_assets / units_outstanding, 12))
);
SELECT pg_temp.make_insert_only('nav.shadow_nav');

-- Publication deadlines per channel (BT, §3.1 rule 2).  The times are data from the SEBI circulars
-- in force [REG — VAL, REG-001]; none is shipped.  scheme_class lets an AMC set different times for
-- different kinds of scheme (PRD-011 regulatory note) [DES].
CREATE TABLE nav.publication_deadline (
  tenant_id      uuid NOT NULL REFERENCES platform.tenant,
  channel        text NOT NULL CHECK (channel IN ('RTA','AMFI','WEBSITE','EXCHANGE','DISTRIBUTOR_FEED')),
  scheme_class   text NOT NULL DEFAULT '*',
  valid_period   daterange NOT NULL CHECK (NOT isempty(valid_period) AND lower(valid_period) IS NOT NULL),
  recorded_at    timestamptz NOT NULL DEFAULT clock_timestamp(),
  superseded_at  timestamptz,
  deadline_time  time NOT NULL,
  business_days_after integer NOT NULL DEFAULT 0 CHECK (business_days_after >= 0),
  time_zone      text NOT NULL DEFAULT 'Asia/Kolkata',
  approval_request_id uuid NOT NULL,
  PRIMARY KEY (tenant_id, channel, scheme_class, valid_period, recorded_at),
  EXCLUDE USING gist (tenant_id WITH =, channel WITH =, scheme_class WITH =, valid_period WITH &&)
    WHERE (superseded_at IS NULL) DEFERRABLE INITIALLY DEFERRED
);
SELECT pg_temp.make_bitemporal('nav.publication_deadline', ARRAY['tenant_id','channel','scheme_class']);

-- ---------------------------------------------------------------------
-- 07  analytics - reconciliation of the OMS copies against Compliance (Reporting module, D16)
-- ---------------------------------------------------------------------
-- EA-003 B2: a module reads another module's data only through its interface; only Reporting's
-- pipelines may read across schemas.  The OMS gates orders on its own copies
-- (trading.compliance_result_ref, trading.override_ref); this view lists every copy that does not
-- match Compliance's own record, for the reconciliation that raises an exception (DA-001 §11;
-- owner question Q97 on whether a detective control is enough).  security_invoker: the reader's
-- row-level security applies.
CREATE VIEW analytics.order_compliance_mismatch WITH (security_invoker = true) AS
SELECT c.tenant_id, c.order_id, c.order_version, c.check_kind, 'RESULT_NOT_FOUND'::text AS issue,
       c.check_result_id AS reference_id, c.outcome AS oms_outcome, NULL::text AS compliance_outcome
  FROM trading.compliance_result_ref c
 WHERE NOT EXISTS (SELECT 1 FROM compliance.check_result r
                    WHERE r.tenant_id = c.tenant_id AND r.checked_on = c.checked_on AND r.result_id = c.check_result_id)
UNION ALL
SELECT c.tenant_id, c.order_id, c.order_version, c.check_kind, 'RESULT_OF_OTHER_ORDER', c.check_result_id, c.outcome, NULL
  FROM trading.compliance_result_ref c
  JOIN compliance.check_result r ON r.tenant_id = c.tenant_id AND r.checked_on = c.checked_on AND r.result_id = c.check_result_id
 WHERE (r.order_id, r.order_version, r.check_kind) IS DISTINCT FROM (c.order_id, c.order_version, c.check_kind)
UNION ALL
SELECT c.tenant_id, c.order_id, c.order_version, c.check_kind,
       CASE WHEN k.state <> 'COMPLETED' THEN 'RUN_NOT_COMPLETED' ELSE 'OUTCOME_DIFFERS' END,
       c.check_result_id, c.outcome, k.overall_outcome
  FROM trading.compliance_result_ref c
  JOIN compliance.check_result r ON r.tenant_id = c.tenant_id AND r.checked_on = c.checked_on AND r.result_id = c.check_result_id
  JOIN compliance.check_run k ON k.tenant_id = r.tenant_id AND k.check_run_id = r.check_run_id
 WHERE (r.order_id, r.order_version, r.check_kind) IS NOT DISTINCT FROM (c.order_id, c.order_version, c.check_kind)
   AND (k.state <> 'COMPLETED' OR k.overall_outcome IS DISTINCT FROM c.outcome)
UNION ALL
SELECT o.tenant_id, o.order_id, o.order_version, 'PRE_TRADE',
       CASE WHEN p.override_id IS NULL THEN 'OVERRIDE_NOT_FOUND' ELSE 'OVERRIDE_DIFFERS' END,
       o.override_id, o.decision, p.state
  FROM trading.override_ref o
  LEFT JOIN compliance.pretrade_override p ON p.tenant_id = o.tenant_id AND p.override_id = o.override_id
 WHERE p.override_id IS NULL OR p.state IS DISTINCT FROM o.decision
    OR (p.order_id, p.order_version) IS DISTINCT FROM (o.order_id, o.order_version);
COMMENT ON VIEW analytics.order_compliance_mismatch IS
  'OMS copies of compliance outcomes and override decisions that do not match Compliance''s own records (DA-001 §11, EA-003 B2). Empty when all match.';

-- ---------------------------------------------------------------------
-- 08  Row-level security and grants for every new table
-- ---------------------------------------------------------------------
SELECT platform.apply_tenant_rls();

-- Grant only on tables and views that do not have grants yet (the ones created above), so the
-- revokes made by DDL-000 ... DDL-002 stay in force.
DO $$
DECLARE r record;
BEGIN
  FOR r IN
    SELECT n.nspname AS s, c.relname AS t, c.relkind AS k
      FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
     WHERE c.relkind IN ('r','p','v')
       AND n.nspname IN ('compliance','risk','accounting','valuation','nav','trading','analytics')
       AND NOT has_table_privilege('amc_readonly', c.oid, 'SELECT')
  LOOP
    EXECUTE format('GRANT SELECT ON %I.%I TO amc_readonly, amc_auditor', r.s, r.t);
    IF r.k <> 'v' THEN
      EXECUTE format('GRANT SELECT, INSERT, UPDATE ON %I.%I TO amc_app', r.s, r.t);
    END IF;
  END LOOP;
END $$;

-- Product-level rows (M3): transition tables are read-only for application roles.
DO $$
DECLARE r record;
BEGIN
  FOR r IN SELECT n.nspname AS s, c.relname AS t FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
            WHERE c.relkind = 'r' AND c.relname LIKE '%\_transition'
              AND n.nspname IN ('compliance','risk','accounting','valuation','nav')
  LOOP
    EXECUTE format('REVOKE INSERT, UPDATE ON %I.%I FROM amc_app', r.s, r.t);
  END LOOP;
END $$;

-- Insert-only tables (history, closure, attempt, IO facts and anchors): no UPDATE for the
-- application (the triggers refuse it as well).  Partitions included.
DO $$
DECLARE r record;
BEGIN
  FOR r IN SELECT n.nspname AS s, c.relname AS t FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
            WHERE c.relkind IN ('r','p')
              AND n.nspname IN ('compliance','risk','accounting','valuation','nav','trading')
              AND (c.relname LIKE '%\_history' OR c.relname LIKE '%\_closure' OR c.relname LIKE '%\_attempt'
                   OR c.relname LIKE 'valuation\_result%'
                   OR (n.nspname, c.relname) IN (('compliance','regulation'), ('compliance','rule_test_case'),
                       ('compliance','rule_test_run'), ('compliance','backtest_result'), ('compliance','pretrade_override_result'),
                       ('compliance','pretrade_override_approval'), ('compliance','evidence_pack'), ('trading','override_ref'),
                       ('risk','model_validation'), ('risk','metric_result'), ('risk','stress_result'), ('risk','attribution_result'),
                       ('risk','counterparty_exposure'), ('accounting','account'), ('accounting','posting_rule_test'),
                       ('accounting','mirror_ledger_line'), ('accounting','mirror_trial_balance'),
                       ('valuation','deviation_report'), ('nav','nav_component'), ('nav','nav_movement'),
                       ('nav','custodian_nav'), ('nav','shadow_nav')))
  LOOP
    EXECUTE format('REVOKE UPDATE ON %I.%I FROM amc_app', r.s, r.t);
  END LOOP;
END $$;
-- History rows are written only by the state-machine triggers (they refuse a direct insert); the
-- application role keeps INSERT because triggers run with the caller's rights (no SECURITY DEFINER
-- before ADR-0020's roles exist).

COMMIT;

-- End of DDL-003.
