-- =====================================================================
-- DDL-005  AMC OS - Step 16e DDL additions (status: Draft, WP4 / GOV-006 Step 16, part e)
-- Target: PostgreSQL 16+.  Applied after DDL-000 v0.9 and DDL-001 ... DDL-004.
-- Tested on PostgreSQL 16.15.
-- Run as a superuser / migration owner:  psql -v ON_ERROR_STOP=1 -f <this file>
--
-- What this file builds (DA-001 v0.9, Draft):
--   00  helpers: copies of the session-local helpers of DDL-003 / DDL-004 that this part uses, and
--       one new session-local helper for definitions delivered with a release (make_delivered)
--   01  distribution  (DA-001 §4.20) - distributors (DM-14 empanelment states), registrations,
--                     hierarchy, mappings, channels, agreements, rates, incentive rules, commission
--                     runs and lines (DM-14), carry-forward, RTA brokerage and comparison,
--                     statements, disputes, payment files (A2, §3.5), flows, staff incentives,
--                     segments, forecasts, opportunities, crosswalk
--   02  finance       (DA-001 §4.21) - ERP exports and expense actuals, scheme expenses borne,
--                     allocation keys, FE-08 runs and results, budgets, plans, forecasts,
--                     management period close (WF-040), AUM bridge, board packs
--   03  analytics     (DA-001 §4.22) - metric definitions as approved versions (WF-042), dataset
--                     register, catalogue, DQ rules / results / exceptions, dataset certification,
--                     access requests, pipeline runs, lineage pointers, and two reconciliation
--                     views (commission runs approved while a commission break is open; payment
--                     files whose two-signatory approval does not match Workflow)
--   04  ai            (DA-001 §4.23) - assistant, prompt and tool versions delivered with a release
--                     (DM-15), agents, sessions, messages, tool calls, retrievals and proposals (all
--                     gated by agent state, approved version and the kill switch), feedback, evaluations, model registry,
--                     corpus, kill switch, anomalies, usage counters, inventory snapshots
--   05  row-level security and grants for every new table
--
-- What this file does NOT build, and why:
--   * every per-schema outbox / inbox / dead-letter / idempotency table (DM-4, including the `ai`
--     tool-call outbox), and the change of the ai.agent -> identity.app_user key (DM-20):
--     ADR-0020 is not accepted.  ai.agent keeps DDL-000's key to identity.app_user.
--   * a database check across module schemas (EA-003 B2): a commission run's approval is not
--     tied in the database to the Operations break it raised; the view in 03 lists every approved
--     run whose comparison break is still open (same pattern as owner question Q97).
--   * the GST / TDS registration status of a distributor (FR-D14-020): its inputs are fixed by
--     the FE-09 specification (Step 23) [DES]; DA-001 §11 records the gap.
--   Step 16 ends with this part; Step 17 (DBE-001) documents every table.
--
-- Bi-temporal tables follow rules BT-1..BT-5 of DDL-001 §00 (DA-001 §11) through the shared
-- functions platform.tg_bt_stamp, tg_bt_supersede, tg_bt_guard, tg_bt_closure_stamp, tg_bt_close.
-- No trigger in this file inserts into a version table or sets superseded_at.  A trigger never
-- locks with FOR UPDATE / FOR SHARE a table on which the application has no UPDATE right (it uses
-- a transaction advisory lock instead; lesson of Step 16d).
--
-- Data: this file reshapes DDL-000 tables (distributor, rm_mapping, commission_rate / run / line,
-- metric_definition, agent, proposal) without copying rows.  It is for the empty reference
-- database and refuses to run if those tables hold rows.  The data move for a real database is
-- the Alembic migration of Step 18.  The whole file runs in one transaction.
--
-- Every decision here is [DES] unless labelled.  No business rule, rate, threshold, tolerance,
-- deadline or retention period is set as code: values are rows (tenant configuration approved
-- through WF-021).  State lists that no source document fixes are [ASSUMPTION — owner Q102] and
-- live in transition tables, so the owner can change them by migration without touching code.
-- =====================================================================

BEGIN;

DO $$
DECLARE t text; n bigint;
BEGIN
  FOREACH t IN ARRAY ARRAY['distribution.distributor','distribution.rm_mapping','distribution.commission_rate',
                           'distribution.commission_run','distribution.commission_line','analytics.metric_definition',
                           'ai.agent','ai.tool_call_log','ai.proposal']
  LOOP
    EXECUTE format('SELECT count(*) FROM %s', t) INTO n;
    IF n > 0 THEN
      RAISE EXCEPTION 'DDL-005 reshapes % but it holds % rows; use the Step 18 migration that moves the data', t, n;
    END IF;
  END LOOP;
END $$;

-- ---------------------------------------------------------------------
-- 00  Helpers
-- ---------------------------------------------------------------------
-- Session-local migration helpers (copies of DDL-002's / DDL-003's; they disappear when this
-- script ends).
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

CREATE FUNCTION pg_temp.add_delivery_transitions(p_table text) RETURNS void
LANGUAGE plpgsql AS $$
BEGIN
  EXECUTE format('INSERT INTO %s (from_state, to_state, cause) VALUES
      (''(NEW)'',''READY'',''CREATE''),
      (''READY'',''SENT'',''STATE_CHANGE''),
      (''SENT'',''ACKNOWLEDGED'',''STATE_CHANGE''),
      (''SENT'',''UNKNOWN_OUTCOME'',''STATE_CHANGE''),
      (''UNKNOWN_OUTCOME'',''ACKNOWLEDGED'',''STATE_CHANGE''),
      (''UNKNOWN_OUTCOME'',''READY'',''STATE_CHANGE''),
      (''UNKNOWN_OUTCOME'',''INVESTIGATION'',''STATE_CHANGE''),
      (''INVESTIGATION'',''ACKNOWLEDGED'',''STATE_CHANGE''),
      (''INVESTIGATION'',''READY'',''STATE_CHANGE'')', p_table);
END $$;

CREATE FUNCTION pg_temp.make_attempt_table(p_schema text, p_parent text, p_parent_key text) RETURNS void
LANGUAGE plpgsql AS $$
BEGIN
  EXECUTE format('CREATE TABLE %I.%I (
      tenant_id     uuid NOT NULL,
      attempt_id    uuid NOT NULL DEFAULT gen_random_uuid(),
      %I            uuid NOT NULL,
      action        text NOT NULL CHECK (action IN (''SEND'',''ACK'',''STATUS_QUERY'',''DECISION'',''RESEND'')),
      outcome       text NOT NULL,
      idempotency_key  text NOT NULL,
      client_reference text NOT NULL,
      detail        text,
      actor_user_id uuid DEFAULT platform.current_user_id(),
      attempted_at  timestamptz NOT NULL DEFAULT clock_timestamp(),
      PRIMARY KEY (tenant_id, attempt_id),
      FOREIGN KEY (tenant_id, %I) REFERENCES %I.%I (tenant_id, %I)
    )', p_schema, p_parent || '_attempt', p_parent_key, p_parent_key, p_schema, p_parent, p_parent_key);
  EXECUTE format('CREATE INDEX ON %I.%I (tenant_id, %I, attempted_at)', p_schema, p_parent || '_attempt', p_parent_key);
  EXECUTE format('CREATE TRIGGER insert_only BEFORE UPDATE OR DELETE ON %I.%I FOR EACH ROW EXECUTE FUNCTION platform.tg_immutable()',
                 p_schema, p_parent || '_attempt');
  -- A DECISION or RESEND is a person's act (OUT2, OUT4): it needs an acting user.
  EXECUTE format('ALTER TABLE %I.%I ADD CONSTRAINT attempt_person_ck CHECK (action NOT IN (''DECISION'',''RESEND'') OR actor_user_id IS NOT NULL)',
                 p_schema, p_parent || '_attempt');
END $$;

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

-- A column that is set once: it may go from NULL to a value, and never changes afterwards.
-- BEFORE UPDATE.  Arguments: the columns.  (New shared trigger, Step 16e.)
CREATE OR REPLACE FUNCTION platform.tg_set_once() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE c text; v_old jsonb := to_jsonb(OLD); v_new jsonb := to_jsonb(NEW);
BEGIN
  FOREACH c IN ARRAY TG_ARGV LOOP
    IF v_old ->> c IS NOT NULL AND (v_new -> c) IS DISTINCT FROM (v_old -> c) THEN
      RAISE EXCEPTION 'IMMUTABLE_RECORD: %.% of % is set once', TG_TABLE_SCHEMA, TG_TABLE_NAME, c USING ERRCODE = '42501';
    END IF;
  END LOOP;
  RETURN NEW;
END $$;
COMMENT ON FUNCTION platform.tg_set_once() IS
  'Refuses a change of the listed columns once they hold a value (NULL -> value is allowed once). DA-001 §11 (Step 16e).';

-- Definitions delivered with a release (DM-15, D-73): assistant, prompt and tool versions are one
-- shared, versioned list; each release copies a version identically into every tenant (state
-- DELIVERED, with its content hash), so no AI table holds rows shared between tenants (M3).  A
-- tenant then approves it (WF-043, D-60) before use:
--   (NEW) -> DELIVERED -> PENDING_APPROVAL -> APPROVED -> SUPERSEDED | RETIRED
--   PENDING_APPROVAL -> REJECTED; PENDING_APPROVAL -> DELIVERED (cause REJECT: sent back)
-- The content never changes after delivery; the approver is the acting human at APPROVED and the
-- approval request is set once.  [ASSUMPTION — owner Q83: each AMC approves; Q102 for the states]
-- The table must have: status, delivered_by, content_hash, approval_request_id, approved_by, approved_at.
CREATE FUNCTION pg_temp.make_delivered(p_schema text, p_table text, p_keys text[], p_key_types text[]) RETURNS void
LANGUAGE plpgsql AS $$
BEGIN
  EXECUTE format('CREATE TRIGGER delivered_a_actor BEFORE INSERT OR UPDATE ON %I.%I FOR EACH ROW EXECUTE FUNCTION platform.tg_set_actor(''delivered_by'')',
                 p_schema, p_table);
  EXECUTE format('CREATE TRIGGER delivered_b_fixed BEFORE UPDATE OR DELETE ON %I.%I FOR EACH ROW EXECUTE FUNCTION platform.tg_fixed_except(''status'', ''approval_request_id'', ''approved_by'', ''approved_at'')',
                 p_schema, p_table);
  EXECUTE format('CREATE TRIGGER delivered_c_once BEFORE UPDATE ON %I.%I FOR EACH ROW EXECUTE FUNCTION platform.tg_set_once(''approval_request_id'')',
                 p_schema, p_table);
  EXECUTE format('CREATE TRIGGER delivered_d_checker BEFORE INSERT OR UPDATE ON %I.%I FOR EACH ROW EXECUTE FUNCTION platform.tg_set_checker(''approved_by'', ''status'', ''APPROVED'', '''', ''approved_at'')',
                 p_schema, p_table);
  EXECUTE format('ALTER TABLE %I.%I ADD CONSTRAINT %I CHECK (status NOT IN (''APPROVED'',''SUPERSEDED'',''RETIRED'') OR approval_request_id IS NOT NULL),
                                    ADD CONSTRAINT %I CHECK (octet_length(content_hash) = 32)',
                 p_schema, p_table, p_table || '_approval_ck', p_table || '_hash_ck');
  PERFORM pg_temp.make_state_machine(p_schema, p_table, 'status', p_keys, p_key_types);
  EXECUTE format('INSERT INTO %I.%I (from_state, to_state, cause) VALUES
      (''(NEW)'',''DELIVERED'',''CREATE''),
      (''DELIVERED'',''PENDING_APPROVAL'',''STATE_CHANGE''),
      (''PENDING_APPROVAL'',''APPROVED'',''STATE_CHANGE''),
      (''PENDING_APPROVAL'',''REJECTED'',''STATE_CHANGE''),
      (''PENDING_APPROVAL'',''DELIVERED'',''REJECT''),
      (''APPROVED'',''SUPERSEDED'',''STATE_CHANGE''),
      (''APPROVED'',''RETIRED'',''STATE_CHANGE'')', p_schema, p_table || '_transition');
END $$;

-- Approved versions with a checker (M11): make_vr plus the checker (approved_by, approved_at) as
-- the acting human at APPROVED, never the maker; the approval request is set once.
CREATE FUNCTION pg_temp.make_vr_checked(p_schema text, p_table text, p_keys text[], p_key_types text[]) RETURNS void
LANGUAGE plpgsql AS $$
BEGIN
  PERFORM pg_temp.make_vr(p_schema, p_table, p_keys, p_key_types);
  EXECUTE format('CREATE TRIGGER vr_x_checker BEFORE INSERT OR UPDATE ON %I.%I FOR EACH ROW EXECUTE FUNCTION platform.tg_set_checker(''approved_by'', ''status'', ''APPROVED'', ''maker_user_id'', ''approved_at'')',
                 p_schema, p_table);
  EXECUTE format('CREATE TRIGGER vr_y_once BEFORE UPDATE ON %I.%I FOR EACH ROW EXECUTE FUNCTION platform.tg_set_once(''approval_request_id'')',
                 p_schema, p_table);
  EXECUTE format('ALTER TABLE %I.%I ADD CONSTRAINT %I CHECK (status NOT IN (''APPROVED'',''SUPERSEDED'') OR (approval_request_id IS NOT NULL AND approved_by IS NOT NULL))',
                 p_schema, p_table, p_table || '_approval_ck');
END $$;

-- Rows that may be written only while their parent version is a DRAFT (lines of a budget, drivers
-- of a plan, weights of a key).  Insert, update and delete all check the parent.
CREATE FUNCTION pg_temp.make_draft_child(p_child text, p_parent text, p_keys text[]) RETURNS void
LANGUAGE plpgsql AS $$
BEGIN
  EXECUTE format('CREATE TRIGGER parent_draft BEFORE INSERT OR UPDATE OR DELETE ON %s FOR EACH ROW EXECUTE FUNCTION platform.tg_parent_state_guard(%L, ''status'', ''DRAFT'', %s)',
                 p_child, p_parent, (SELECT string_agg(quote_literal(k), ', ') FROM unnest(p_keys) AS k));
END $$;

-- The acting user is the author of a row and must be an active human user of the tenant (never a
-- service identity: reviews, decisions and feedback are a person's act, ADR-0008); a typed-in value
-- is ignored and the value never changes.  BEFORE INSERT OR UPDATE.  Argument: the column.
-- (New shared trigger, Step 16e.)
CREATE OR REPLACE FUNCTION platform.tg_set_person() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE v uuid;
BEGIN
  IF TG_OP = 'UPDATE' THEN
    v := (to_jsonb(OLD) ->> TG_ARGV[0])::uuid;
  ELSE
    v := platform.current_user_id();
    IF v IS NULL OR NOT EXISTS (SELECT 1 FROM identity.app_user u
                                 WHERE u.tenant_id = NEW.tenant_id AND u.user_id = v AND u.status = 'ACTIVE'
                                   AND NOT u.is_service_identity) THEN
      RAISE EXCEPTION 'NOT_A_PERSON: %.% rows are written by an active human user of the tenant (app.user_id)',
        TG_TABLE_SCHEMA, TG_TABLE_NAME USING ERRCODE = '42501';
    END IF;
  END IF;
  NEW := jsonb_populate_record(NEW, jsonb_build_object(TG_ARGV[0], v));
  RETURN NEW;
END $$;
COMMENT ON FUNCTION platform.tg_set_person() IS
  'Sets the listed column to the acting user, who must be an active human of the tenant; never changes afterwards. DA-001 §11 (Step 16e).';

-- Drops the primary key and every exclusion constraint of a DDL-000 table that becomes bi-temporal.
CREATE FUNCTION pg_temp.drop_keys(p_table regclass) RETURNS void
LANGUAGE plpgsql AS $$
DECLARE c text;
BEGIN
  FOR c IN SELECT conname FROM pg_constraint WHERE conrelid = p_table AND contype IN ('p','x') LOOP
    EXECUTE format('ALTER TABLE %s DROP CONSTRAINT %I', p_table, c);
  END LOOP;
END $$;

-- A row that cites a version (VR) of another table of the same module, which must be in one of the
-- listed states when the row is written (an approved scheme, rule or suite version).  The cited
-- version is read FOR SHARE (the application may update VR tables), so it cannot change state
-- while this row is uncommitted.  BEFORE INSERT.  Arguments: [0] cited table, [1] its id column,
-- [2] this row's id column, [3] this row's version column, [4] allowed states (comma-separated).
-- (New shared trigger, Step 16e.)
CREATE OR REPLACE FUNCTION platform.tg_cites_version() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE v_row jsonb := to_jsonb(NEW); v_status text;
BEGIN
  EXECUTE format('SELECT status FROM %s WHERE tenant_id = $1 AND %I::text = $2 AND version_no = $3 FOR SHARE', TG_ARGV[0], TG_ARGV[1])
    INTO v_status USING NEW.tenant_id, v_row ->> TG_ARGV[2], (v_row ->> TG_ARGV[3])::integer;
  IF v_status IS NULL OR NOT (v_status = ANY (string_to_array(TG_ARGV[4], ','))) THEN
    RAISE EXCEPTION 'VERSION_NOT_USABLE: %.% cites % % version % which is %, not %', TG_TABLE_SCHEMA, TG_TABLE_NAME, TG_ARGV[0],
      v_row ->> TG_ARGV[2], v_row ->> TG_ARGV[3], coalesce(v_status, 'missing'), TG_ARGV[4] USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END $$;
COMMENT ON FUNCTION platform.tg_cites_version() IS
  'Refuses a row that cites a version not in the listed states (read FOR SHARE). DA-001 §11 (Step 16e).';

-- ---------------------------------------------------------------------
-- 01  distribution  (Distribution module, D14; DA-001 §4.20; PRD-014)
-- ---------------------------------------------------------------------
SELECT pg_temp.make_load_run('distribution');

-- Distributor (DDL-000), DM-14: the empanelment state is a state machine with the FR-D14-017 /
-- WF-039 states (DDL-000 had PENDING / ACTIVE / SUSPENDED / TERMINATED):
--   (NEW) -> APPLIED -> UNDER_REVIEW -> ACTIVE | REJECTED;  ACTIVE -> SUSPENDED -> ACTIVE;
--   ACTIVE | SUSPENDED -> TERMINATED.
-- ACTIVE needs, on its effective date, a current ARN registration (distribution.certification of
-- kind ARN, WF-039 precondition), a due-diligence review and an approved agreement (WF-039 final
-- state).  Every move after UNDER_REVIEW is a person's act under an approval request (Compliance
-- and Head of Sales, WF-039), except the automatic suspension when the ARN lapses (cause
-- REGISTRATION_LAPSED, WF-039 exceptions), which any active identity may record but only when no
-- current ARN registration covers its effective date.  Each move records its effective date (never
-- before the previous one) and, for REJECTED / SUSPENDED / TERMINATED, a reason; the state history
-- gives commission eligibility by date (BRL-D14-001, FE-09).  ARN validity moves from DDL-000's
-- arn_valid_to to the bi-temporal registration rows, so validity on any past date can be shown
-- with its source file (FR-D14-018).  PAN is held encrypted with a keyed hash (M22).
ALTER TABLE distribution.distributor RENAME COLUMN empanelment_status TO empanelment_state;
ALTER TABLE distribution.distributor DROP CONSTRAINT distributor_empanelment_status_check;
ALTER TABLE distribution.distributor
  ALTER COLUMN empanelment_state SET DEFAULT 'APPLIED',
  DROP COLUMN arn_valid_to,
  ADD COLUMN pan_ciphertext      bytea,
  ADD COLUMN pan_hmac            bytea CHECK (octet_length(pan_hmac) = 32),
  ADD COLUMN pan_last4           text CHECK (pan_last4 ~ '^[0-9A-Z]{4}$'),
  ADD COLUMN state_effective_date date,
  ADD COLUMN state_reason        text,
  ADD COLUMN state_request_id    uuid,              -- ID reference to workflow.approval_request (M4)
  ADD COLUMN created_at          timestamptz NOT NULL DEFAULT now(),
  ADD COLUMN created_by          uuid,
  ADD COLUMN updated_at          timestamptz NOT NULL DEFAULT now(),
  ADD COLUMN row_version         integer NOT NULL DEFAULT 1,
  ADD CONSTRAINT distributor_pan_ck CHECK ((pan_ciphertext IS NULL) = (pan_hmac IS NULL) AND (pan_hmac IS NULL) = (pan_last4 IS NULL)),
  ADD CONSTRAINT distributor_effective_ck CHECK (empanelment_state = 'APPLIED' OR state_effective_date IS NOT NULL),
  ADD CONSTRAINT distributor_reason_ck CHECK (empanelment_state NOT IN ('REJECTED','SUSPENDED','TERMINATED')
                                              OR length(btrim(coalesce(state_reason, ''))) > 0);
CREATE UNIQUE INDEX distributor_pan_ux ON distribution.distributor (tenant_id, pan_hmac) WHERE pan_hmac IS NOT NULL;
CREATE TRIGGER distributor_version BEFORE UPDATE ON distribution.distributor FOR EACH ROW EXECUTE FUNCTION platform.tg_bump_version();
CREATE TRIGGER distributor_a_actor BEFORE INSERT OR UPDATE ON distribution.distributor
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_actor('created_by');
CREATE TRIGGER distributor_b_fixed BEFORE UPDATE OR DELETE ON distribution.distributor
  FOR EACH ROW EXECUTE FUNCTION platform.tg_fixed_except('name', 'empanelment_state', 'state_effective_date', 'state_reason',
                                                          'state_request_id', 'pan_ciphertext', 'pan_hmac', 'pan_last4');
CREATE TRIGGER distributor_c_once BEFORE UPDATE ON distribution.distributor
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_once('pan_hmac', 'pan_last4');
SELECT pg_temp.make_state_machine('distribution', 'distributor', 'empanelment_state', ARRAY['distributor_id'], ARRAY['uuid']);
INSERT INTO distribution.distributor_transition (from_state, to_state, cause) VALUES
  ('(NEW)','APPLIED','CREATE'),
  ('APPLIED','UNDER_REVIEW','STATE_CHANGE'),
  ('UNDER_REVIEW','ACTIVE','STATE_CHANGE'),
  ('UNDER_REVIEW','REJECTED','STATE_CHANGE'),
  ('ACTIVE','SUSPENDED','STATE_CHANGE'),
  ('ACTIVE','SUSPENDED','REGISTRATION_LAPSED'),
  ('SUSPENDED','ACTIVE','STATE_CHANGE'),
  ('ACTIVE','TERMINATED','STATE_CHANGE'),
  ('SUSPENDED','TERMINATED','STATE_CHANGE');

-- Registrations (BT, §3.1 rule 2): the ARN itself (kind ARN; cert_number = the distributor's ARN)
-- and certifications such as NISM or SIF (kinds are parameters, FR-D14-002 [REG; VAL]).  Validity
-- is the row's valid_period; a cancellation is an END row (BT-3).  Loaded from AMFI ("Confirm with
-- AMFI", INT-002) or typed in with an approval (§3.3).
CREATE TABLE distribution.certification (
  tenant_id        uuid NOT NULL,
  distributor_id   uuid NOT NULL,
  cert_kind        text NOT NULL CHECK (cert_kind ~ '^[A-Z][A-Z0-9_]*$'),
  valid_period     daterange NOT NULL CHECK (NOT isempty(valid_period) AND lower(valid_period) IS NOT NULL),
  recorded_at      timestamptz NOT NULL DEFAULT clock_timestamp(),
  superseded_at    timestamptz,
  cert_number      text NOT NULL,
  PRIMARY KEY (tenant_id, distributor_id, cert_kind, valid_period, recorded_at),
  FOREIGN KEY (tenant_id, distributor_id) REFERENCES distribution.distributor (tenant_id, distributor_id),
  EXCLUDE USING gist (tenant_id WITH =, distributor_id WITH =, cert_kind WITH =, valid_period WITH &&)
    WHERE (superseded_at IS NULL) DEFERRABLE INITIALLY DEFERRED
);
SELECT pg_temp.add_provenance('distribution.certification', 'distribution.load_run');
SELECT pg_temp.make_bitemporal('distribution.certification', ARRAY['tenant_id','distributor_id','cert_kind']);
CREATE OR REPLACE FUNCTION distribution.tg_certification_arn() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  IF NEW.cert_kind = 'ARN' AND NOT platform.bt_is_continuation(TG_RELID, to_jsonb(NEW))
     AND NOT EXISTS (SELECT 1 FROM distribution.distributor d WHERE d.tenant_id = NEW.tenant_id
                       AND d.distributor_id = NEW.distributor_id AND d.arn = NEW.cert_number) THEN
    RAISE EXCEPTION 'ARN_MISMATCH: an ARN registration must carry the distributor''s own ARN' USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER certification_arn BEFORE INSERT ON distribution.certification
  FOR EACH ROW EXECUTE FUNCTION distribution.tg_certification_arn();

-- Know-your-distributor status (BT, rule 2; FR-D14-002, -018).  Status codes are parameters
-- [IND; VAL — "Confirm with AMFI"].
CREATE TABLE distribution.kyd_record (
  tenant_id        uuid NOT NULL,
  distributor_id   uuid NOT NULL,
  valid_period     daterange NOT NULL CHECK (NOT isempty(valid_period) AND lower(valid_period) IS NOT NULL),
  recorded_at      timestamptz NOT NULL DEFAULT clock_timestamp(),
  superseded_at    timestamptz,
  kyd_status       text NOT NULL CHECK (kyd_status ~ '^[A-Z][A-Z0-9_]*$'),
  PRIMARY KEY (tenant_id, distributor_id, valid_period, recorded_at),
  FOREIGN KEY (tenant_id, distributor_id) REFERENCES distribution.distributor (tenant_id, distributor_id),
  EXCLUDE USING gist (tenant_id WITH =, distributor_id WITH =, valid_period WITH &&)
    WHERE (superseded_at IS NULL) DEFERRABLE INITIALLY DEFERRED
);
SELECT pg_temp.add_provenance('distribution.kyd_record', 'distribution.load_run');
SELECT pg_temp.make_bitemporal('distribution.kyd_record', ARRAY['tenant_id','distributor_id']);

-- EUIN register (BT, rule 2; FR-D14-003): an employee code under a distributor; one EUIN belongs to
-- one distributor at a time.  The holder's name is personal data, encrypted (M22).
CREATE TABLE distribution.euin (
  tenant_id        uuid NOT NULL,
  distributor_id   uuid NOT NULL,
  euin             text NOT NULL CHECK (euin ~ '^[A-Z0-9]+$'),   -- format [IND; VAL — "Confirm with AMFI"]
  valid_period     daterange NOT NULL CHECK (NOT isempty(valid_period) AND lower(valid_period) IS NOT NULL),
  recorded_at      timestamptz NOT NULL DEFAULT clock_timestamp(),
  superseded_at    timestamptz,
  holder_name_ciphertext bytea,
  PRIMARY KEY (tenant_id, distributor_id, euin, valid_period, recorded_at),
  FOREIGN KEY (tenant_id, distributor_id) REFERENCES distribution.distributor (tenant_id, distributor_id),
  EXCLUDE USING gist (tenant_id WITH =, distributor_id WITH =, euin WITH =, valid_period WITH &&)
    WHERE (superseded_at IS NULL) DEFERRABLE INITIALLY DEFERRED,
  CONSTRAINT euin_one_distributor_excl EXCLUDE USING gist (tenant_id WITH =, euin WITH =, valid_period WITH &&)
    WHERE (superseded_at IS NULL) DEFERRABLE INITIALLY DEFERRED
);
SELECT pg_temp.add_provenance('distribution.euin', 'distribution.load_run');
SELECT pg_temp.make_bitemporal('distribution.euin', ARRAY['tenant_id','distributor_id','euin']);

-- Parent and sub-distributor links (BT, rule 2; FR-D14-004): one parent per child at a time, never
-- the distributor itself, and no cycle among the links current over the same period (checked at
-- insert under a per-tenant transaction lock, so two links cannot close a cycle together).
CREATE TABLE distribution.hierarchy_link (
  tenant_id        uuid NOT NULL,
  parent_id        uuid NOT NULL,
  child_id         uuid NOT NULL,
  valid_period     daterange NOT NULL CHECK (NOT isempty(valid_period) AND lower(valid_period) IS NOT NULL),
  recorded_at      timestamptz NOT NULL DEFAULT clock_timestamp(),
  superseded_at    timestamptz,
  approval_request_id uuid NOT NULL,
  PRIMARY KEY (tenant_id, parent_id, child_id, valid_period, recorded_at),
  FOREIGN KEY (tenant_id, parent_id) REFERENCES distribution.distributor (tenant_id, distributor_id),
  FOREIGN KEY (tenant_id, child_id) REFERENCES distribution.distributor (tenant_id, distributor_id),
  CHECK (parent_id <> child_id),
  EXCLUDE USING gist (tenant_id WITH =, parent_id WITH =, child_id WITH =, valid_period WITH &&)
    WHERE (superseded_at IS NULL) DEFERRABLE INITIALLY DEFERRED,
  CONSTRAINT hierarchy_link_one_parent_excl EXCLUDE USING gist (tenant_id WITH =, child_id WITH =, valid_period WITH &&)
    WHERE (superseded_at IS NULL) DEFERRABLE INITIALLY DEFERRED
);
SELECT pg_temp.make_bitemporal('distribution.hierarchy_link', ARRAY['tenant_id','parent_id','child_id']);
CREATE OR REPLACE FUNCTION distribution.tg_hierarchy_no_cycle() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE v_cycle boolean;
BEGIN
  IF platform.bt_is_continuation(TG_RELID, to_jsonb(NEW)) THEN RETURN NEW; END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended('distribution.hierarchy_link|' || NEW.tenant_id::text, 0));
  WITH RECURSIVE up(id, depth) AS (
    SELECT NEW.parent_id, 1
    UNION
    SELECT h.parent_id, up.depth + 1
      FROM distribution.hierarchy_link h JOIN up ON h.child_id = up.id
     WHERE h.tenant_id = NEW.tenant_id AND h.superseded_at IS NULL AND h.valid_period && NEW.valid_period AND up.depth < 1000)
  SELECT EXISTS (SELECT 1 FROM up WHERE id = NEW.child_id) INTO v_cycle;
  IF v_cycle THEN
    RAISE EXCEPTION 'HIERARCHY_CYCLE: % is already above % in the hierarchy', NEW.child_id, NEW.parent_id USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER hierarchy_link_no_cycle BEFORE INSERT ON distribution.hierarchy_link
  FOR EACH ROW EXECUTE FUNCTION distribution.tg_hierarchy_no_cycle();

-- RM / branch mapping (DDL-000) -> bi-temporal (M7, §3.1 rule 2; FR-D14-005, BRL-D14-003).  The
-- branch is also kept as the organisation unit (ID reference to platform.org_unit, M4).
ALTER TABLE distribution.rm_mapping RENAME COLUMN effective TO valid_period;
SELECT pg_temp.drop_keys('distribution.rm_mapping');
ALTER TABLE distribution.rm_mapping
  ADD COLUMN org_unit_id   uuid,
  ADD COLUMN recorded_at   timestamptz NOT NULL DEFAULT clock_timestamp(),
  ADD COLUMN superseded_at timestamptz,
  ADD CONSTRAINT rm_mapping_period_ck CHECK (NOT isempty(valid_period) AND lower(valid_period) IS NOT NULL),
  ADD PRIMARY KEY (tenant_id, distributor_id, valid_period, recorded_at),
  ADD CONSTRAINT rm_mapping_current_excl EXCLUDE USING gist (tenant_id WITH =, distributor_id WITH =, valid_period WITH &&)
      WHERE (superseded_at IS NULL) DEFERRABLE INITIALLY DEFERRED;
SELECT pg_temp.make_bitemporal('distribution.rm_mapping', ARRAY['tenant_id','distributor_id']);

-- Channels (FR-D14-016): anchor (the code, the foreign-key target) plus bi-temporal versions
-- (§3.1 rule 1) with name and channel owner; assignments of a distributor to one channel at a time.
CREATE TABLE distribution.channel (
  tenant_id        uuid NOT NULL REFERENCES platform.tenant,
  channel_code     text NOT NULL CHECK (channel_code ~ '^[A-Z][A-Z0-9_]*$'),
  created_at       timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (tenant_id, channel_code)
);
SELECT pg_temp.make_insert_only('distribution.channel');
CREATE TABLE distribution.channel_version (
  tenant_id        uuid NOT NULL,
  channel_code     text NOT NULL,
  valid_period     daterange NOT NULL CHECK (NOT isempty(valid_period) AND lower(valid_period) IS NOT NULL),
  recorded_at      timestamptz NOT NULL DEFAULT clock_timestamp(),
  superseded_at    timestamptz,
  name             text NOT NULL,
  owner_user_id    uuid NOT NULL,                -- ID reference to identity.app_user (M4)
  approval_request_id uuid NOT NULL,
  PRIMARY KEY (tenant_id, channel_code, valid_period, recorded_at),
  FOREIGN KEY (tenant_id, channel_code) REFERENCES distribution.channel (tenant_id, channel_code),
  EXCLUDE USING gist (tenant_id WITH =, channel_code WITH =, valid_period WITH &&)
    WHERE (superseded_at IS NULL) DEFERRABLE INITIALLY DEFERRED
);
SELECT pg_temp.make_bitemporal('distribution.channel_version', ARRAY['tenant_id','channel_code']);
CREATE TABLE distribution.channel_assignment (
  tenant_id        uuid NOT NULL,
  distributor_id   uuid NOT NULL,
  valid_period     daterange NOT NULL CHECK (NOT isempty(valid_period) AND lower(valid_period) IS NOT NULL),
  recorded_at      timestamptz NOT NULL DEFAULT clock_timestamp(),
  superseded_at    timestamptz,
  channel_code     text NOT NULL,
  approval_request_id uuid NOT NULL,
  PRIMARY KEY (tenant_id, distributor_id, valid_period, recorded_at),
  FOREIGN KEY (tenant_id, distributor_id) REFERENCES distribution.distributor (tenant_id, distributor_id),
  FOREIGN KEY (tenant_id, channel_code) REFERENCES distribution.channel (tenant_id, channel_code),
  EXCLUDE USING gist (tenant_id WITH =, distributor_id WITH =, valid_period WITH &&)
    WHERE (superseded_at IS NULL) DEFERRABLE INITIALLY DEFERRED
);
SELECT pg_temp.make_bitemporal('distribution.channel_assignment', ARRAY['tenant_id','distributor_id']);

-- Agreement versions with each distributor (VR; FR-D14-017): the signed document (ID reference to
-- documents.document, M4) and its validity; approved versions of one distributor never overlap.
CREATE TABLE distribution.agreement (
  tenant_id        uuid NOT NULL,
  distributor_id   uuid NOT NULL,
  version_no       integer NOT NULL CHECK (version_no > 0),
  document_id      uuid NOT NULL,
  valid_period     daterange NOT NULL CHECK (NOT isempty(valid_period) AND lower(valid_period) IS NOT NULL),
  terms_summary    text NOT NULL,
  status           text NOT NULL DEFAULT 'DRAFT',
  maker_user_id    uuid NOT NULL,
  approved_by      uuid,
  approved_at      timestamptz,
  approval_request_id uuid,
  created_at       timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (tenant_id, distributor_id, version_no),
  FOREIGN KEY (tenant_id, distributor_id) REFERENCES distribution.distributor (tenant_id, distributor_id),
  CONSTRAINT agreement_approved_excl EXCLUDE USING gist (tenant_id WITH =, distributor_id WITH =, valid_period WITH &&)
    WHERE (status = 'APPROVED') DEFERRABLE INITIALLY DEFERRED
);
SELECT pg_temp.make_vr_checked('distribution', 'agreement', ARRAY['distributor_id','version_no'], ARRAY['uuid','integer']);

-- Due-diligence reviews (IO; FR-D14-001 [REG — distributor due diligence; VAL]): category, outcome
-- and next review date, recorded by the reviewing person (never a service identity).  Categories
-- and outcomes are codes [ASSUMPTION — owner Q102].
CREATE TABLE distribution.due_diligence_review (
  tenant_id        uuid NOT NULL,
  review_id        uuid NOT NULL DEFAULT gen_random_uuid(),
  distributor_id   uuid NOT NULL,
  category         text NOT NULL CHECK (category ~ '^[A-Z][A-Z0-9_]*$'),
  outcome          text NOT NULL CHECK (outcome IN ('SATISFACTORY','SATISFACTORY_WITH_CONDITIONS','UNSATISFACTORY')),
  reviewed_on      date NOT NULL DEFAULT platform.today_ist(),
  next_review_date date NOT NULL,
  evidence_document_id uuid,                     -- ID reference to documents.document (M4)
  reviewer_user_id uuid,
  recorded_at      timestamptz NOT NULL DEFAULT clock_timestamp(),
  PRIMARY KEY (tenant_id, review_id),
  FOREIGN KEY (tenant_id, distributor_id) REFERENCES distribution.distributor (tenant_id, distributor_id),
  CHECK (next_review_date > reviewed_on)
);
SELECT pg_temp.make_insert_only('distribution.due_diligence_review');
CREATE TRIGGER due_diligence_review_person BEFORE INSERT ON distribution.due_diligence_review
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_person('reviewer_user_id');

-- The distributor's empanelment rules (see the comment at the table).  Agreements and reviews read
-- here are written only before ACTIVE is reached in the normal flow; the trigger reads them
-- without a lock (they are insert-only or frozen once approved).
CREATE OR REPLACE FUNCTION distribution.tg_distributor_state() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE
  v_user  uuid := platform.current_user_id();
  v_cause text := coalesce(NULLIF(current_setting('app.transition_cause', true), ''), 'STATE_CHANGE');
  v_person boolean;
BEGIN
  IF TG_OP = 'INSERT' THEN
    NEW.state_effective_date := NULL; NEW.state_reason := NULL; NEW.state_request_id := NULL;
    RETURN NEW;
  END IF;
  IF NEW.empanelment_state = OLD.empanelment_state THEN
    IF (NEW.state_effective_date, NEW.state_reason, NEW.state_request_id)
       IS DISTINCT FROM (OLD.state_effective_date, OLD.state_reason, OLD.state_request_id) THEN
      RAISE EXCEPTION 'IMMUTABLE_RECORD: the effective date, reason and request of a distributor change only with its state'
        USING ERRCODE = '42501';
    END IF;
    RETURN NEW;
  END IF;
  IF NEW.state_effective_date IS NULL OR NEW.state_effective_date < coalesce(OLD.state_effective_date, '-infinity'::date) THEN
    RAISE EXCEPTION 'BAD_EFFECTIVE_DATE: a state change needs an effective date not before the previous one (%)',
      OLD.state_effective_date USING ERRCODE = '23514';
  END IF;
  IF NEW.empanelment_state = 'UNDER_REVIEW' THEN
    RETURN NEW;
  END IF;
  IF NEW.empanelment_state = 'SUSPENDED' AND v_cause = 'REGISTRATION_LAPSED' THEN
    IF EXISTS (SELECT 1 FROM distribution.certification c
                WHERE c.tenant_id = NEW.tenant_id AND c.distributor_id = NEW.distributor_id AND c.cert_kind = 'ARN'
                  AND c.superseded_at IS NULL AND c.valid_period @> NEW.state_effective_date) THEN
      RAISE EXCEPTION 'REGISTRATION_VALID: the ARN of distributor % is valid on %; use an approved suspension',
        NEW.distributor_id, NEW.state_effective_date USING ERRCODE = '23514';
    END IF;
    RETURN NEW;
  END IF;
  v_person := v_user IS NOT NULL AND EXISTS (SELECT 1 FROM identity.app_user u WHERE u.tenant_id = NEW.tenant_id
                AND u.user_id = v_user AND u.status = 'ACTIVE' AND NOT u.is_service_identity);
  IF NOT v_person THEN
    RAISE EXCEPTION 'NOT_A_PERSON: moving distributor % to % is a person''s act (WF-039)', NEW.distributor_id,
      NEW.empanelment_state USING ERRCODE = '42501';
  END IF;
  IF NEW.state_request_id IS NULL OR NEW.state_request_id IS NOT DISTINCT FROM OLD.state_request_id THEN
    RAISE EXCEPTION 'NO_APPROVAL: moving distributor % to % needs its own approval request (WF-039)', NEW.distributor_id,
      NEW.empanelment_state USING ERRCODE = '23514';
  END IF;
  IF NEW.empanelment_state = 'ACTIVE' THEN
    IF NOT EXISTS (SELECT 1 FROM distribution.certification c
                    WHERE c.tenant_id = NEW.tenant_id AND c.distributor_id = NEW.distributor_id AND c.cert_kind = 'ARN'
                      AND c.superseded_at IS NULL AND c.valid_period @> NEW.state_effective_date) THEN
      RAISE EXCEPTION 'NO_VALID_ARN: distributor % has no current ARN registration on %', NEW.distributor_id,
        NEW.state_effective_date USING ERRCODE = '23514';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM distribution.due_diligence_review r
                    WHERE r.tenant_id = NEW.tenant_id AND r.distributor_id = NEW.distributor_id
                      AND r.reviewed_on <= NEW.state_effective_date AND r.next_review_date > NEW.state_effective_date
                      AND r.outcome <> 'UNSATISFACTORY') THEN
      RAISE EXCEPTION 'NO_DUE_DILIGENCE: distributor % has no satisfactory due-diligence review in force on %',
        NEW.distributor_id, NEW.state_effective_date USING ERRCODE = '23514';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM distribution.agreement a
                    WHERE a.tenant_id = NEW.tenant_id AND a.distributor_id = NEW.distributor_id
                      AND a.status = 'APPROVED' AND a.valid_period @> NEW.state_effective_date) THEN
      RAISE EXCEPTION 'NO_AGREEMENT: distributor % has no approved agreement in force on %', NEW.distributor_id,
        NEW.state_effective_date USING ERRCODE = '23514';
    END IF;
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER distributor_d_state BEFORE INSERT OR UPDATE ON distribution.distributor
  FOR EACH ROW EXECUTE FUNCTION distribution.tg_distributor_state();

-- Commission rates (DDL-000) -> bi-temporal (M7, §3.1 rule 2).  The key is DA-001's (structure,
-- plan, distributor category); current versions of one key never overlap.  Rates are approved
-- before their effective date (BRL-D14-005): a version whose start is today or earlier (India
-- date) needs a reason, and forces a superseding commission run (FE-09).
ALTER TABLE distribution.commission_rate RENAME COLUMN effective TO valid_period;
SELECT pg_temp.drop_keys('distribution.commission_rate');
ALTER TABLE distribution.commission_rate
  ADD COLUMN recorded_at     timestamptz NOT NULL DEFAULT clock_timestamp(),
  ADD COLUMN superseded_at   timestamptz,
  ADD COLUMN backdate_reason text,
  ADD CONSTRAINT commission_rate_structure_ck CHECK (structure_code ~ '^[A-Z][A-Z0-9_]*$'),
  ADD CONSTRAINT commission_rate_period_ck CHECK (NOT isempty(valid_period) AND lower(valid_period) IS NOT NULL),
  ADD PRIMARY KEY (tenant_id, structure_code, plan_id, distributor_category, valid_period, recorded_at),
  ADD CONSTRAINT commission_rate_current_excl EXCLUDE USING gist
      (tenant_id WITH =, structure_code WITH =, plan_id WITH =, distributor_category WITH =, valid_period WITH &&)
      WHERE (superseded_at IS NULL) DEFERRABLE INITIALLY DEFERRED;
SELECT pg_temp.make_bitemporal('distribution.commission_rate', ARRAY['tenant_id','structure_code','plan_id','distributor_category']);
CREATE OR REPLACE FUNCTION distribution.tg_commission_rate_backdate() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  IF NOT platform.bt_is_continuation(TG_RELID, to_jsonb(NEW))
     AND lower(NEW.valid_period) <= platform.today_ist() AND length(btrim(coalesce(NEW.backdate_reason, ''))) = 0 THEN
    RAISE EXCEPTION 'BACKDATED_RATE: a rate starting on or before today (%) needs a reason (BRL-D14-005)', platform.today_ist()
      USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER commission_rate_backdate BEFORE INSERT ON distribution.commission_rate
  FOR EACH ROW EXECUTE FUNCTION distribution.tg_commission_rate_backdate();

-- Regulatory and other incentive rules (VR; FR-D14-019, FE-09 rule set): eligibility, rate, cap,
-- exclusions, retention period and claw-back live in the rule definition (M20, the engine's shape);
-- values are confirmed by Compliance (BRL-D14-007) [REG; VAL].  Approved versions of one rule
-- never overlap.
CREATE TABLE distribution.incentive_rule (
  tenant_id        uuid NOT NULL REFERENCES platform.tenant,
  rule_id          uuid NOT NULL,
  version_no       integer NOT NULL CHECK (version_no > 0),
  rule_code        text NOT NULL CHECK (rule_code ~ '^[A-Z][A-Z0-9_]*$'),
  definition       jsonb NOT NULL CHECK (jsonb_typeof(definition) = 'object'),
  funding_source   text NOT NULL,
  is_regulatory    boolean NOT NULL,
  valid_period     daterange NOT NULL CHECK (NOT isempty(valid_period) AND lower(valid_period) IS NOT NULL),
  status           text NOT NULL DEFAULT 'DRAFT',
  maker_user_id    uuid NOT NULL,
  approved_by      uuid,
  approved_at      timestamptz,
  approval_request_id uuid,
  created_at       timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (tenant_id, rule_id, version_no),
  CONSTRAINT incentive_rule_approved_excl EXCLUDE USING gist (tenant_id WITH =, rule_id WITH =, valid_period WITH &&)
    WHERE (status = 'APPROVED') DEFERRABLE INITIALLY DEFERRED
);
SELECT pg_temp.make_vr_checked('distribution', 'incentive_rule', ARRAY['rule_id','version_no'], ARRAY['uuid','integer']);

-- Commission runs (DDL-000), FR-D14-021 / DM-14:
--   (NEW) -> DRAFT -> CALCULATED -> APPROVED -> PAID;  APPROVED -> SUPERSEDED;
--   DRAFT | CALCULATED -> CANCELLED  [ASSUMPTION — owner Q102: an abandoned draft is cancelled]
-- * the preparer is the acting user; the approver (APPROVED) is another active human, with an
--   approval request (maker in distribution operations, checker in Finance, BRL-D14-006); PAID
--   and CANCELLED are a person's act; PAID records the payment reference;
-- * lines are written only while DRAFT; from CALCULATED the engine version and input manifest
--   (M13) are required and every input is fixed;
-- * at most one current (APPROVED or PAID) run per month; a correction before payment is a
--   superseding run of the same month (supersedes_run_id) and approving it moves the old run to
--   SUPERSEDED in the same transaction; a PAID run is never superseded (corrections after payment
--   are adjustment and claw-back lines in a later month, FR-D14-021), and neither is a run with a
--   payment file that is not CANCELLED or REJECTED (it may already be paid by the bank; review
--   STEP-16e round 1, finding 1).  SUPERSEDED is reached only that way.
DROP INDEX distribution.commission_run_live_ux;
ALTER TABLE distribution.commission_run DROP CONSTRAINT commission_run_status_check;
ALTER TABLE distribution.commission_run
  ADD COLUMN supersedes_run_id uuid,
  ADD COLUMN engine_version  text CHECK (engine_version ~ '^FE-09@'),
  ADD COLUMN input_manifest  jsonb CHECK (jsonb_typeof(input_manifest) = 'object'),
  ADD COLUMN approved_at     timestamptz,
  ADD COLUMN approval_request_id uuid,
  ADD COLUMN paid_reference  text,
  ADD COLUMN paid_at         timestamptz,
  ADD COLUMN status_reason   text,
  ADD COLUMN created_at      timestamptz NOT NULL DEFAULT now(),
  ADD COLUMN updated_at      timestamptz NOT NULL DEFAULT now(),
  ADD COLUMN row_version     integer NOT NULL DEFAULT 1,
  ADD CONSTRAINT commission_run_supersedes_fk FOREIGN KEY (tenant_id, supersedes_run_id)
      REFERENCES distribution.commission_run (tenant_id, run_id),
  ADD CONSTRAINT commission_run_supersedes_ck CHECK (supersedes_run_id <> run_id),
  ADD CONSTRAINT commission_run_inputs_ck CHECK (status IN ('DRAFT','CANCELLED') OR (engine_version IS NOT NULL AND input_manifest IS NOT NULL)),
  ADD CONSTRAINT commission_run_approval_ck CHECK (status NOT IN ('APPROVED','PAID','SUPERSEDED')
                                                   OR (approval_request_id IS NOT NULL AND approved_by IS NOT NULL)),
  ADD CONSTRAINT commission_run_paid_ck CHECK ((status = 'PAID') = (paid_reference IS NOT NULL AND paid_at IS NOT NULL)),
  ADD CONSTRAINT commission_run_cancel_ck CHECK (status <> 'CANCELLED' OR length(btrim(coalesce(status_reason, ''))) > 0),
  ADD CONSTRAINT commission_run_one_current EXCLUDE USING btree (tenant_id WITH =, period_month WITH =)
      WHERE (status IN ('APPROVED','PAID')) DEFERRABLE INITIALLY DEFERRED;
CREATE TRIGGER commission_run_version BEFORE UPDATE ON distribution.commission_run FOR EACH ROW EXECUTE FUNCTION platform.tg_bump_version();
CREATE TRIGGER commission_run_a_actor BEFORE INSERT OR UPDATE ON distribution.commission_run
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_actor('prepared_by');
CREATE TRIGGER commission_run_b_checker BEFORE INSERT OR UPDATE ON distribution.commission_run
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_checker('approved_by', 'status', 'APPROVED', 'prepared_by', 'approved_at');
CREATE TRIGGER commission_run_c_once BEFORE UPDATE ON distribution.commission_run
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_once('approval_request_id', 'paid_reference', 'status_reason');
CREATE TRIGGER commission_run_d_person BEFORE UPDATE ON distribution.commission_run
  FOR EACH ROW EXECUTE FUNCTION platform.tg_human_moves('status', 'PAID,CANCELLED');
SELECT pg_temp.make_state_machine('distribution', 'commission_run', 'status', ARRAY['run_id'], ARRAY['uuid']);
INSERT INTO distribution.commission_run_transition (from_state, to_state, cause) VALUES
  ('(NEW)','DRAFT','CREATE'),
  ('DRAFT','CALCULATED','STATE_CHANGE'),
  ('DRAFT','CANCELLED','STATE_CHANGE'),
  ('CALCULATED','CANCELLED','STATE_CHANGE'),
  ('CALCULATED','APPROVED','STATE_CHANGE'),
  ('APPROVED','PAID','STATE_CHANGE'),
  ('APPROVED','SUPERSEDED','STATE_CHANGE');
-- A run with a payment file that is not CANCELLED or REJECTED is in payment and is never superseded.
-- The run row is locked by the caller (FOR UPDATE at approval) and a payment file is created only
-- with the run read FOR SHARE (payment_file_c_run_approved), so the two cannot pass each other.
CREATE OR REPLACE FUNCTION distribution.check_not_in_payment(p_tenant uuid, p_run uuid) RETURNS void
LANGUAGE plpgsql AS $$
BEGIN
  IF EXISTS (SELECT 1 FROM distribution.payment_file f WHERE f.tenant_id = p_tenant AND f.run_id = p_run
                AND f.business_status NOT IN ('CANCELLED','REJECTED')) THEN
    RAISE EXCEPTION 'RUN_IN_PAYMENT: run % has a payment file that is not cancelled or rejected; it cannot be superseded', p_run
      USING ERRCODE = '23514';
  END IF;
END $$;
CREATE OR REPLACE FUNCTION distribution.tg_commission_run_rules() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE
  v_free text[] := ARRAY['status','approved_by','approved_at','approval_request_id','paid_reference','paid_at',
                         'status_reason','updated_at','row_version'];
  v_old  distribution.commission_run%ROWTYPE;
BEGIN
  IF TG_OP = 'INSERT' THEN
    NEW.paid_at := NULL;
    IF NEW.supersedes_run_id IS NOT NULL THEN
      SELECT * INTO v_old FROM distribution.commission_run WHERE tenant_id = NEW.tenant_id AND run_id = NEW.supersedes_run_id;
      IF v_old.status IS DISTINCT FROM 'APPROVED' OR v_old.period_month <> NEW.period_month THEN
        RAISE EXCEPTION 'NOTHING_TO_SUPERSEDE: run % is not an approved, unpaid run of %', NEW.supersedes_run_id, NEW.period_month
          USING ERRCODE = '23514';
      END IF;
      PERFORM distribution.check_not_in_payment(NEW.tenant_id, NEW.supersedes_run_id);
    END IF;
    RETURN NEW;
  END IF;
  IF TG_OP = 'DELETE' THEN
    RAISE EXCEPTION 'IMMUTABLE_RECORD: commission runs are never deleted' USING ERRCODE = '42501';
  END IF;
  IF OLD.status <> 'DRAFT' AND (to_jsonb(NEW) - v_free) IS DISTINCT FROM (to_jsonb(OLD) - v_free) THEN
    RAISE EXCEPTION 'IMMUTABLE_RECORD: commission run % is %; its inputs never change', OLD.run_id, OLD.status USING ERRCODE = '42501';
  END IF;
  IF NEW.status = OLD.status THEN
    NEW.paid_at := OLD.paid_at;
    RETURN NEW;
  END IF;
  IF NEW.status = 'PAID' THEN
    NEW.paid_at := clock_timestamp();
  ELSE
    NEW.paid_at := OLD.paid_at;
  END IF;
  -- A corrected rate forces a superseding run (BRL-D14-005): a run is calculated or approved only
  -- while, for every TRAIL line, the CURRENT rate versions (superseded_at IS NULL) cover all the
  -- days of the run's month that the cited version covered, and carry the line's rate on every one
  -- of those days.  A version approved in advance for a later date splits the cited row (BT-2) but
  -- leaves that rate in force for the month, so it does not block the run; a real correction for
  -- the month does (review STEP-16e round 3, finding 1).  A superseding version that keeps the
  -- same rate for those days is not a correction [DES].  A correction cannot slip in at the same
  -- moment (round 2, finding 1; review STEP-16eb round 1, finding 1): the transition first takes
  -- each cited rate key's writer lock in SHARED mode (same lock key as platform.bt_lock_key, which
  -- rate versions and closures take exclusively), so it fails with KEY_BUSY (retry) while a rate
  -- write of that key is open, and a rate write of that key fails with KEY_BUSY until this
  -- transaction ends; two runs citing the same key do not block each other (review STEP-16eb
  -- round 2, finding 1).  One lock per distinct cited key: lock-table capacity
  -- (max_locks_per_transaction) is an operations setting [ASSUMPTION — sized with real key counts
  -- in the performance step].  Then it reads the current versions overlapping the month FOR SHARE.
  -- Like every BT path this relies on READ COMMITTED.
  IF NEW.status IN ('CALCULATED','APPROVED') THEN
    IF current_setting('transaction_isolation') <> 'read committed' THEN
      RAISE EXCEPTION 'ISOLATION_NOT_SUPPORTED: commission runs are calculated or approved only under READ COMMITTED'
        USING ERRCODE = '0A000';
    END IF;
    IF EXISTS (
      SELECT 1
        FROM (SELECT DISTINCT l.tenant_id, l.structure_code, l.plan_id, l.distributor_category
              FROM distribution.commission_line l
             WHERE l.tenant_id = NEW.tenant_id AND l.run_id = NEW.run_id AND l.line_type = 'TRAIL') k
       -- the key text is built exactly as platform.bt_lock_key builds it for this table
       WHERE NOT pg_try_advisory_xact_lock_shared(hashtextextended(
               'distribution.commission_rate|' || k.tenant_id::text || '|' || k.structure_code || '|' || k.plan_id::text
               || '|' || k.distributor_category, 0))) THEN
      RAISE EXCEPTION 'KEY_BUSY: another transaction is changing a rate cited by run %; retry', OLD.run_id USING ERRCODE = '40001';
    END IF;
    PERFORM 1 FROM distribution.commission_line l
      JOIN distribution.commission_rate c ON c.tenant_id = l.tenant_id AND c.structure_code = l.structure_code AND c.plan_id = l.plan_id
                                         AND c.distributor_category = l.distributor_category AND c.superseded_at IS NULL
                                         AND c.valid_period && daterange(NEW.period_month, (NEW.period_month + interval '1 month')::date)
     WHERE l.tenant_id = NEW.tenant_id AND l.run_id = NEW.run_id AND l.line_type = 'TRAIL'
       FOR SHARE OF c;
    IF EXISTS (
      SELECT 1
        FROM (SELECT l.*, l.rate_valid_period * daterange(NEW.period_month, (NEW.period_month + interval '1 month')::date) AS days
                FROM distribution.commission_line l
               WHERE l.tenant_id = NEW.tenant_id AND l.run_id = NEW.run_id AND l.line_type = 'TRAIL') l
       WHERE EXISTS (SELECT 1 FROM distribution.commission_rate c
                      WHERE c.tenant_id = l.tenant_id AND c.structure_code = l.structure_code AND c.plan_id = l.plan_id
                        AND c.distributor_category = l.distributor_category AND c.superseded_at IS NULL
                        AND c.valid_period && l.days AND c.trail_pct_pa IS DISTINCT FROM l.trail_pct_pa)
          OR NOT coalesce((SELECT range_agg(c.valid_period * l.days) FROM distribution.commission_rate c
                            WHERE c.tenant_id = l.tenant_id AND c.structure_code = l.structure_code AND c.plan_id = l.plan_id
                              AND c.distributor_category = l.distributor_category AND c.superseded_at IS NULL
                              AND c.valid_period && l.days AND c.trail_pct_pa = l.trail_pct_pa)
                          @> l.days, false)) THEN
      RAISE EXCEPTION 'RATE_CORRECTED: run % has a line whose rate for % was corrected after the line was written; prepare a new run',
        OLD.run_id, NEW.period_month USING ERRCODE = '23514';
    END IF;
  END IF;
  IF NEW.status = 'SUPERSEDED' AND pg_trigger_depth() < 2 THEN
    RAISE EXCEPTION 'ILLEGAL_TRANSITION: run % becomes SUPERSEDED only when its superseding run is approved', OLD.run_id
      USING ERRCODE = '23514';
  END IF;
  IF NEW.status = 'APPROVED' AND NEW.supersedes_run_id IS NOT NULL THEN
    SELECT * INTO v_old FROM distribution.commission_run
     WHERE tenant_id = NEW.tenant_id AND run_id = NEW.supersedes_run_id FOR UPDATE;
    IF v_old.status IS DISTINCT FROM 'APPROVED' THEN
      RAISE EXCEPTION 'NOTHING_TO_SUPERSEDE: run % is % and cannot be superseded', NEW.supersedes_run_id, v_old.status
        USING ERRCODE = '23514';
    END IF;
    PERFORM distribution.check_not_in_payment(NEW.tenant_id, NEW.supersedes_run_id);
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER commission_run_e_rules BEFORE INSERT OR UPDATE OR DELETE ON distribution.commission_run
  FOR EACH ROW EXECUTE FUNCTION distribution.tg_commission_run_rules();
CREATE OR REPLACE FUNCTION distribution.tg_commission_run_supersede() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE v_cause text := current_setting('app.transition_cause', true);
BEGIN
  IF NEW.status = 'APPROVED' AND OLD.status <> 'APPROVED' AND NEW.supersedes_run_id IS NOT NULL THEN
    PERFORM set_config('app.transition_cause', 'STATE_CHANGE', true);
    UPDATE distribution.commission_run SET status = 'SUPERSEDED'
     WHERE tenant_id = NEW.tenant_id AND run_id = NEW.supersedes_run_id;
    PERFORM set_config('app.transition_cause', coalesce(v_cause, ''), true);  -- restore the caller's cause
  END IF;
  RETURN NULL;
END $$;
CREATE TRIGGER commission_run_supersede AFTER UPDATE ON distribution.commission_run
  FOR EACH ROW EXECUTE FUNCTION distribution.tg_commission_run_supersede();

-- Commission lines (DDL-000), DM-14 / PRD-014 C6: own line ID, a line type and adjusts_line_id.
--   TRAIL       AUM-days x rate version (BRL-D14-004): names the exact commission_rate version and
--               carries its rate; DDL-000's arithmetic CHECKs stay;
--   INCENTIVE   names the approved incentive rule version and the eligible transaction (FR-D14-019);
--   CLAWBACK    linked to the original line (FR-D14-024): the amount recovered is in the clawback
--               column (gross 0), so it shows as its own statement figure; every other line has
--               clawback 0, so a claw-back is never counted twice (review STEP-16e round 1, finding 8);
--   ADJUSTMENT  a correction after payment, linked to the original line (FR-D14-021).
-- Line types are [ASSUMPTION — owner Q102; the FE-09 specification (Step 23) fixes the list].
-- A claw-back or adjustment points at a line of an earlier PAID run of the same distributor and
-- plan, and gives a reason.  Lines are insert-only and written only while their run is DRAFT.
ALTER TABLE distribution.commission_line DROP CONSTRAINT commission_line_pkey;
ALTER TABLE distribution.commission_line
  ALTER COLUMN aum_days DROP NOT NULL,
  ALTER COLUMN trail_pct_pa DROP NOT NULL,
  ADD COLUMN line_id         uuid NOT NULL DEFAULT gen_random_uuid(),
  ADD COLUMN line_type       text NOT NULL CHECK (line_type IN ('TRAIL','INCENTIVE','CLAWBACK','ADJUSTMENT')),
  ADD COLUMN adjusts_line_id uuid,
  ADD COLUMN structure_code  text,
  ADD COLUMN distributor_category text,
  ADD COLUMN rate_valid_period daterange,
  ADD COLUMN rate_recorded_at timestamptz,
  ADD COLUMN incentive_rule_id uuid,
  ADD COLUMN incentive_rule_version_no integer,
  ADD COLUMN eligible_txn_ref uuid,             -- ID reference to investor.investor_txn (M4)
  ADD COLUMN reason          text,
  ADD COLUMN created_at      timestamptz NOT NULL DEFAULT clock_timestamp(),
  ADD PRIMARY KEY (tenant_id, line_id),
  ADD CONSTRAINT commission_line_adjusts_fk FOREIGN KEY (tenant_id, adjusts_line_id)
      REFERENCES distribution.commission_line (tenant_id, line_id),
  ADD CONSTRAINT commission_line_rate_fk FOREIGN KEY (tenant_id, structure_code, plan_id, distributor_category, rate_valid_period, rate_recorded_at)
      REFERENCES distribution.commission_rate (tenant_id, structure_code, plan_id, distributor_category, valid_period, recorded_at),
  ADD CONSTRAINT commission_line_rule_fk FOREIGN KEY (tenant_id, incentive_rule_id, incentive_rule_version_no)
      REFERENCES distribution.incentive_rule (tenant_id, rule_id, version_no),
  ADD CONSTRAINT commission_line_plan_fk FOREIGN KEY (tenant_id, plan_id) REFERENCES product.plan (tenant_id, plan_id),
  ADD CONSTRAINT commission_line_trail_ck CHECK ((line_type = 'TRAIL') = (aum_days IS NOT NULL AND trail_pct_pa IS NOT NULL
                                                 AND structure_code IS NOT NULL AND rate_recorded_at IS NOT NULL)),
  ADD CONSTRAINT commission_line_incentive_ck CHECK ((line_type = 'INCENTIVE') = (incentive_rule_id IS NOT NULL AND eligible_txn_ref IS NOT NULL)),
  ADD CONSTRAINT commission_line_adjusts_ck CHECK ((line_type IN ('CLAWBACK','ADJUSTMENT')) = (adjusts_line_id IS NOT NULL)),
  ADD CONSTRAINT commission_line_reason_ck CHECK (line_type NOT IN ('CLAWBACK','ADJUSTMENT') OR length(btrim(coalesce(reason, ''))) > 0),
  ADD CONSTRAINT commission_line_clawback_ck CHECK (CASE WHEN line_type = 'CLAWBACK' THEN gross_commission = 0 AND clawback > 0
                                                          ELSE clawback = 0 END);
CREATE UNIQUE INDEX commission_line_trail_ux ON distribution.commission_line (tenant_id, run_id, distributor_id, plan_id)
  WHERE line_type = 'TRAIL';
CREATE UNIQUE INDEX commission_line_incentive_ux ON distribution.commission_line (tenant_id, run_id, eligible_txn_ref)
  WHERE line_type = 'INCENTIVE';
SELECT pg_temp.make_insert_only('distribution.commission_line');
CREATE TRIGGER commission_line_a_run_draft BEFORE INSERT ON distribution.commission_line
  FOR EACH ROW EXECUTE FUNCTION platform.tg_parent_state_guard('distribution.commission_run', 'status', 'DRAFT', 'tenant_id', 'run_id');
CREATE OR REPLACE FUNCTION distribution.tg_commission_line_rules() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE v_rate distribution.commission_rate%ROWTYPE; v_rule text; v_orig record; v_month date;
BEGIN
  SELECT period_month INTO v_month FROM distribution.commission_run WHERE tenant_id = NEW.tenant_id AND run_id = NEW.run_id;
  IF NEW.line_type = 'TRAIL' THEN
    -- FOR SHARE: the version cannot be corrected (superseded) while this line is uncommitted.
    SELECT * INTO v_rate FROM distribution.commission_rate
     WHERE tenant_id = NEW.tenant_id AND structure_code = NEW.structure_code AND plan_id = NEW.plan_id
       AND distributor_category = NEW.distributor_category AND valid_period = NEW.rate_valid_period
       AND recorded_at = NEW.rate_recorded_at FOR SHARE;
    IF v_rate.trail_pct_pa IS DISTINCT FROM NEW.trail_pct_pa THEN
      RAISE EXCEPTION 'RATE_MISMATCH: the line''s rate % is not the cited rate version''s rate %', NEW.trail_pct_pa, v_rate.trail_pct_pa
        USING ERRCODE = '23514';
    END IF;
    -- Only a current version in force during the run's month (FR-D14-021; a corrected rate forces a
    -- superseding run, BRL-D14-005; review STEP-16e round 1, finding 2).
    IF v_rate.superseded_at IS NOT NULL
       OR NOT (v_rate.valid_period && daterange(v_month, (v_month + interval '1 month')::date)) THEN
      RAISE EXCEPTION 'RATE_NOT_IN_FORCE: the cited rate version is superseded or not in force in %', v_month USING ERRCODE = '23514';
    END IF;
  ELSIF NEW.line_type = 'INCENTIVE' THEN
    SELECT status INTO v_rule FROM distribution.incentive_rule
     WHERE tenant_id = NEW.tenant_id AND rule_id = NEW.incentive_rule_id AND version_no = NEW.incentive_rule_version_no;
    IF v_rule IS DISTINCT FROM 'APPROVED' THEN
      RAISE EXCEPTION 'RULE_NOT_APPROVED: incentive rule version is %', coalesce(v_rule, 'missing') USING ERRCODE = '23514';
    END IF;
  ELSE
    SELECT l.distributor_id, l.plan_id, r.status, r.period_month INTO v_orig
      FROM distribution.commission_line l JOIN distribution.commission_run r ON r.tenant_id = l.tenant_id AND r.run_id = l.run_id
     WHERE l.tenant_id = NEW.tenant_id AND l.line_id = NEW.adjusts_line_id;
    IF (v_orig.distributor_id, v_orig.plan_id) IS DISTINCT FROM (NEW.distributor_id, NEW.plan_id)
       OR v_orig.status IS DISTINCT FROM 'PAID' OR v_orig.period_month >= v_month THEN
      RAISE EXCEPTION 'BAD_ADJUSTMENT: a % line adjusts a line of an earlier PAID run of the same distributor and plan',
        NEW.line_type USING ERRCODE = '23514';
    END IF;
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER commission_line_b_rules BEFORE INSERT ON distribution.commission_line
  FOR EACH ROW EXECUTE FUNCTION distribution.tg_commission_line_rules();

-- Net negative balances carried to the next month (IO; FR-D14-024: never paid as a negative).
-- run_id added to DA-001's key: a superseding run carries its own balances (§11).
CREATE TABLE distribution.carry_forward_balance (
  tenant_id        uuid NOT NULL,
  run_id           uuid NOT NULL,
  distributor_id   uuid NOT NULL,
  period_month     date NOT NULL CHECK (extract(day FROM period_month) = 1),
  amount           numeric(24,4) NOT NULL CHECK (amount < 0),
  recorded_at      timestamptz NOT NULL DEFAULT clock_timestamp(),
  PRIMARY KEY (tenant_id, run_id, distributor_id),
  FOREIGN KEY (tenant_id, run_id) REFERENCES distribution.commission_run (tenant_id, run_id),
  FOREIGN KEY (tenant_id, distributor_id) REFERENCES distribution.distributor (tenant_id, distributor_id)
);
SELECT pg_temp.make_insert_only('distribution.carry_forward_balance');
CREATE TRIGGER carry_forward_run_draft BEFORE INSERT ON distribution.carry_forward_balance
  FOR EACH ROW EXECUTE FUNCTION platform.tg_parent_state_guard('distribution.commission_run', 'status', 'DRAFT', 'tenant_id', 'run_id');

-- Brokerage lines computed by the RTA (IO, loaded only; FR-D14-022, "Confirm with CAMS / KFintech").
CREATE TABLE distribution.rta_brokerage_line (
  tenant_id        uuid NOT NULL,
  period_month     date NOT NULL CHECK (extract(day FROM period_month) = 1),
  line_id          uuid NOT NULL DEFAULT gen_random_uuid(),
  distributor_id   uuid NOT NULL,
  plan_id          uuid NOT NULL,
  brokerage_type   text NOT NULL,
  amount           numeric(24,4) NOT NULL,
  PRIMARY KEY (tenant_id, period_month, line_id),
  FOREIGN KEY (tenant_id, distributor_id) REFERENCES distribution.distributor (tenant_id, distributor_id),
  FOREIGN KEY (tenant_id, plan_id) REFERENCES product.plan (tenant_id, plan_id)
);
SELECT pg_temp.add_provenance('distribution.rta_brokerage_line', 'distribution.load_run');
ALTER TABLE distribution.rta_brokerage_line ADD CONSTRAINT rta_brokerage_line_loaded_ck CHECK (source_system <> 'AMC_OS_MANUAL');
SELECT pg_temp.make_insert_only('distribution.rta_brokerage_line');

-- Comparison of a run with the RTA's figures (IO; FR-D14-022).  The difference and whether it
-- exceeds the tolerance (a configured value, recorded here as used) are checked by the database;
-- a difference above the tolerance names the commission break raised in Operations (ID reference
-- to operations.recon_break, M4; WF-015).  Written while the run is DRAFT or CALCULATED.
CREATE TABLE distribution.brokerage_comparison (
  tenant_id        uuid NOT NULL,
  comparison_id    uuid NOT NULL DEFAULT gen_random_uuid(),
  run_id           uuid NOT NULL,
  distributor_id   uuid NOT NULL,
  plan_id          uuid NOT NULL,
  our_amount       numeric(24,4) NOT NULL,
  rta_amount       numeric(24,4) NOT NULL,
  difference       numeric(24,4) NOT NULL,
  tolerance_amount numeric(24,4) NOT NULL CHECK (tolerance_amount >= 0),
  exceeds_tolerance boolean NOT NULL,
  break_id         uuid,
  compared_at      timestamptz NOT NULL DEFAULT clock_timestamp(),
  PRIMARY KEY (tenant_id, comparison_id),
  UNIQUE (tenant_id, run_id, distributor_id, plan_id),
  FOREIGN KEY (tenant_id, run_id) REFERENCES distribution.commission_run (tenant_id, run_id),
  FOREIGN KEY (tenant_id, distributor_id) REFERENCES distribution.distributor (tenant_id, distributor_id),
  FOREIGN KEY (tenant_id, plan_id) REFERENCES product.plan (tenant_id, plan_id),
  CHECK (difference = our_amount - rta_amount),
  CHECK (exceeds_tolerance = (abs(difference) > tolerance_amount)),
  CHECK (NOT exceeds_tolerance OR break_id IS NOT NULL)
);
SELECT pg_temp.make_insert_only('distribution.brokerage_comparison');
CREATE TRIGGER brokerage_comparison_run_open BEFORE INSERT ON distribution.brokerage_comparison
  FOR EACH ROW EXECUTE FUNCTION platform.tg_parent_state_guard('distribution.commission_run', 'status', 'DRAFT,CALCULATED', 'tenant_id', 'run_id');

-- Statements to distributors (IO; FR-D14-023): only for an APPROVED or PAID run, one per
-- distributor and run, and its totals are the sums of the run's lines for that distributor
-- (checked by the database; the lines are frozen once the run left DRAFT).  BRL-D14-010: the
-- document holds only that distributor's data.
CREATE TABLE distribution.statement (
  tenant_id        uuid NOT NULL,
  statement_id     uuid NOT NULL DEFAULT gen_random_uuid(),
  run_id           uuid NOT NULL,
  distributor_id   uuid NOT NULL,
  gross_amount     numeric(24,4) NOT NULL,
  gst_amount       numeric(24,4) NOT NULL,
  tds_amount       numeric(24,4) NOT NULL,
  clawback_amount  numeric(24,4) NOT NULL,
  net_amount       numeric(24,4) NOT NULL,
  document_id      uuid NOT NULL,                -- ID reference to documents.document (M4)
  published_at     timestamptz NOT NULL DEFAULT clock_timestamp(),
  published_by     uuid,
  PRIMARY KEY (tenant_id, statement_id),
  UNIQUE (tenant_id, run_id, distributor_id),
  FOREIGN KEY (tenant_id, run_id) REFERENCES distribution.commission_run (tenant_id, run_id),
  FOREIGN KEY (tenant_id, distributor_id) REFERENCES distribution.distributor (tenant_id, distributor_id),
  CHECK (net_amount = gross_amount + gst_amount - tds_amount - clawback_amount)
);
SELECT pg_temp.make_insert_only('distribution.statement');
CREATE TRIGGER statement_a_actor BEFORE INSERT ON distribution.statement
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_actor('published_by');
CREATE TRIGGER statement_b_run_approved BEFORE INSERT ON distribution.statement
  FOR EACH ROW EXECUTE FUNCTION platform.tg_parent_state_guard('distribution.commission_run', 'status', 'APPROVED,PAID', 'tenant_id', 'run_id');
CREATE OR REPLACE FUNCTION distribution.tg_statement_totals() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE v record;
BEGIN
  SELECT coalesce(sum(gross_commission), 0) AS g, coalesce(sum(gst), 0) AS s, coalesce(sum(tds), 0) AS t,
         coalesce(sum(clawback), 0) AS c, coalesce(sum(net_payable), 0) AS n, count(*) AS k INTO v
    FROM distribution.commission_line WHERE tenant_id = NEW.tenant_id AND run_id = NEW.run_id AND distributor_id = NEW.distributor_id;
  IF v.k = 0 OR (NEW.gross_amount, NEW.gst_amount, NEW.tds_amount, NEW.clawback_amount, NEW.net_amount) IS DISTINCT FROM (v.g, v.s, v.t, v.c, v.n) THEN
    RAISE EXCEPTION 'STATEMENT_MISMATCH: statement totals differ from the run''s % line(s) for the distributor (net %)', v.k, v.n
      USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER statement_c_totals BEFORE INSERT ON distribution.statement
  FOR EACH ROW EXECUTE FUNCTION distribution.tg_statement_totals();

-- Disputes on statements (SM; FR-D14-025):
--   (NEW) -> OPEN -> UNDER_REVIEW -> RESOLVED | REJECTED;  OPEN -> WITHDRAWN   [ASSUMPTION — Q102]
-- The line, if named, belongs to the run and distributor.  RESOLVED / REJECTED are a person's
-- decision with a resolution text; a change of money happens only through a later run
-- (resolution_run_id), never by editing a line.  What was disputed never changes.
CREATE TABLE distribution.dispute (
  tenant_id        uuid NOT NULL,
  dispute_id       uuid NOT NULL DEFAULT gen_random_uuid(),
  distributor_id   uuid NOT NULL,
  run_id           uuid NOT NULL,
  line_id          uuid,
  description      text NOT NULL CHECK (length(btrim(description)) > 0),
  state            text NOT NULL DEFAULT 'OPEN',
  raised_by        uuid,
  raised_at        timestamptz NOT NULL DEFAULT clock_timestamp(),
  resolution       text,
  resolution_run_id uuid,
  resolved_by      uuid,
  resolved_at      timestamptz,
  updated_at       timestamptz NOT NULL DEFAULT now(),
  row_version      integer NOT NULL DEFAULT 1,
  PRIMARY KEY (tenant_id, dispute_id),
  FOREIGN KEY (tenant_id, distributor_id) REFERENCES distribution.distributor (tenant_id, distributor_id),
  FOREIGN KEY (tenant_id, run_id) REFERENCES distribution.commission_run (tenant_id, run_id),
  FOREIGN KEY (tenant_id, line_id) REFERENCES distribution.commission_line (tenant_id, line_id),
  FOREIGN KEY (tenant_id, resolution_run_id) REFERENCES distribution.commission_run (tenant_id, run_id),
  CHECK ((state IN ('RESOLVED','REJECTED')) = (length(btrim(coalesce(resolution, ''))) > 0))
);
CREATE TRIGGER dispute_version BEFORE UPDATE ON distribution.dispute FOR EACH ROW EXECUTE FUNCTION platform.tg_bump_version();
CREATE TRIGGER dispute_a_actor BEFORE INSERT OR UPDATE ON distribution.dispute
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_actor('raised_by');
CREATE TRIGGER dispute_b_resolver BEFORE INSERT OR UPDATE ON distribution.dispute
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_checker('resolved_by', 'state', 'RESOLVED,REJECTED', '', 'resolved_at');
CREATE TRIGGER dispute_c_fixed BEFORE UPDATE OR DELETE ON distribution.dispute
  FOR EACH ROW EXECUTE FUNCTION platform.tg_fixed_except('state', 'resolution', 'resolution_run_id', 'resolved_by', 'resolved_at');
CREATE TRIGGER dispute_d_once BEFORE UPDATE ON distribution.dispute
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_once('resolution', 'resolution_run_id');
SELECT pg_temp.make_state_machine('distribution', 'dispute', 'state', ARRAY['dispute_id'], ARRAY['uuid']);
INSERT INTO distribution.dispute_transition (from_state, to_state, cause) VALUES
  ('(NEW)','OPEN','CREATE'),
  ('OPEN','UNDER_REVIEW','STATE_CHANGE'),
  ('OPEN','WITHDRAWN','STATE_CHANGE'),
  ('UNDER_REVIEW','RESOLVED','STATE_CHANGE'),
  ('UNDER_REVIEW','REJECTED','STATE_CHANGE');
CREATE OR REPLACE FUNCTION distribution.tg_dispute_line() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  IF NEW.line_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM distribution.commission_line l WHERE l.tenant_id = NEW.tenant_id
         AND l.line_id = NEW.line_id AND l.run_id = NEW.run_id AND l.distributor_id = NEW.distributor_id) THEN
    RAISE EXCEPTION 'WRONG_LINE: line % is not a line of run % for distributor %', NEW.line_id, NEW.run_id, NEW.distributor_id
      USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER dispute_e_line BEFORE INSERT ON distribution.dispute FOR EACH ROW EXECUTE FUNCTION distribution.tg_dispute_line();

-- Commission payment files, where the AMC sends them (§3.5, INT-001 §6, class A2).  Released by at
-- least two bank-mandate signatories (SOD-07): the approval request is a Workflow request whose
-- chain needs two approvers; the database stores the request reference and the view
-- analytics.commission_payment_mismatch lists any file whose request is missing, not approved, for
-- another object or with fewer than two approvers (Workflow's record, EA-003 B2).  A file is created
-- by a person, never a service identity, and a run has at most one live file (not CANCELLED or
-- REJECTED) (review STEP-16e round 1, finding 1).  Only for an APPROVED run.  Delivery state and business status are
-- separate state machines; keys and terms never change (OUT2); PAID / REJECTED only after the
-- bank acknowledged the file; a file is CANCELLED only before it was ever sent, by a person, with
-- a reason.  A rejected payment is re-released as a new file under a new approval (PRD-014 §9).
CREATE TABLE distribution.payment_file (
  tenant_id        uuid NOT NULL,
  payment_file_id  uuid NOT NULL DEFAULT gen_random_uuid(),
  run_id           uuid NOT NULL,
  connection_id    uuid NOT NULL,                -- ID reference to operations.connection (M4)
  idempotency_key  text NOT NULL,
  client_reference text NOT NULL,
  ack_deadline     timestamptz,
  total_amount     numeric(24,4) NOT NULL CHECK (total_amount > 0),
  line_count       integer NOT NULL CHECK (line_count > 0),
  approval_request_id uuid NOT NULL,
  delivery_state   text NOT NULL DEFAULT 'READY',
  business_status  text NOT NULL DEFAULT 'PENDING',
  status_reason    text,
  sent_at          timestamptz,
  created_at       timestamptz NOT NULL DEFAULT now(),
  created_by       uuid,
  updated_at       timestamptz NOT NULL DEFAULT now(),
  row_version      integer NOT NULL DEFAULT 1,
  PRIMARY KEY (tenant_id, payment_file_id),
  UNIQUE (tenant_id, idempotency_key),
  FOREIGN KEY (tenant_id, run_id) REFERENCES distribution.commission_run (tenant_id, run_id),
  CONSTRAINT payment_file_status_ck CHECK (business_status = 'PENDING' OR delivery_state = 'ACKNOWLEDGED'
         OR (business_status = 'CANCELLED' AND delivery_state = 'READY')),
  CONSTRAINT payment_file_sent_ck CHECK (delivery_state = 'READY' OR sent_at IS NOT NULL),
  CONSTRAINT payment_file_cancel_ck CHECK (business_status <> 'CANCELLED' OR (sent_at IS NULL AND length(btrim(coalesce(status_reason, ''))) > 0))
);
CREATE TRIGGER payment_file_version BEFORE UPDATE ON distribution.payment_file FOR EACH ROW EXECUTE FUNCTION platform.tg_bump_version();
CREATE TRIGGER payment_file_a_actor BEFORE INSERT OR UPDATE ON distribution.payment_file
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_person('created_by');
CREATE UNIQUE INDEX payment_file_one_live_ux ON distribution.payment_file (tenant_id, run_id)
  WHERE business_status NOT IN ('CANCELLED','REJECTED');
CREATE TRIGGER payment_file_b_keys_fixed BEFORE UPDATE ON distribution.payment_file
  FOR EACH ROW EXECUTE FUNCTION platform.tg_instruction_keys_fixed();
CREATE TRIGGER payment_file_c_run_approved BEFORE INSERT ON distribution.payment_file
  FOR EACH ROW EXECUTE FUNCTION platform.tg_parent_state_guard('distribution.commission_run', 'status', 'APPROVED', 'tenant_id', 'run_id');
CREATE TRIGGER payment_file_d_cancel_person BEFORE UPDATE ON distribution.payment_file
  FOR EACH ROW EXECUTE FUNCTION platform.tg_human_moves('business_status', 'CANCELLED');
SELECT pg_temp.make_state_machine('distribution', 'payment_file', 'delivery_state', ARRAY['payment_file_id'], ARRAY['uuid'], 'payment_file_delivery');
SELECT pg_temp.add_delivery_transitions('distribution.payment_file_delivery_transition');
SELECT pg_temp.make_state_machine('distribution', 'payment_file', 'business_status', ARRAY['payment_file_id'], ARRAY['uuid'], 'payment_file_business');
INSERT INTO distribution.payment_file_business_transition (from_state, to_state, cause) VALUES
  ('(NEW)','PENDING','CREATE'),
  ('PENDING','PAID','STATE_CHANGE'),
  ('PENDING','REJECTED','STATE_CHANGE'),
  ('PENDING','CANCELLED','STATE_CHANGE');
SELECT pg_temp.make_attempt_table('distribution', 'payment_file', 'payment_file_id');

-- Flows and AUM per distributor, plan and day (IO; FR-D14-006 ... -009), aggregated by the module
-- from investor-transaction events (DISTRIBUTOR_FLOW_UPDATED, EA-007 E7).  A restated day is a new
-- version (the database numbers versions one after the last).
CREATE TABLE distribution.distributor_flow (
  tenant_id        uuid NOT NULL,
  flow_date        date NOT NULL,
  distributor_id   uuid NOT NULL,
  plan_id          uuid NOT NULL,
  version_no       integer NOT NULL CHECK (version_no > 0),
  gross_inflow_amount  numeric(24,4) NOT NULL CHECK (gross_inflow_amount >= 0),
  gross_outflow_amount numeric(24,4) NOT NULL CHECK (gross_outflow_amount >= 0),
  net_flow_amount  numeric(24,4) NOT NULL,
  aum_amount       numeric(26,4) CHECK (aum_amount >= 0),
  source_event_ref text NOT NULL,
  recorded_at      timestamptz NOT NULL DEFAULT clock_timestamp(),
  PRIMARY KEY (tenant_id, flow_date, distributor_id, plan_id, version_no),
  FOREIGN KEY (tenant_id, distributor_id) REFERENCES distribution.distributor (tenant_id, distributor_id),
  FOREIGN KEY (tenant_id, plan_id) REFERENCES product.plan (tenant_id, plan_id),
  CHECK (net_flow_amount = gross_inflow_amount - gross_outflow_amount)
);
SELECT pg_temp.make_insert_only('distribution.distributor_flow');
CREATE OR REPLACE FUNCTION distribution.tg_flow_version() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  PERFORM pg_advisory_xact_lock(hashtextextended('distribution.distributor_flow|' || NEW.tenant_id::text || '|' || NEW.flow_date::text
                                                 || '|' || NEW.distributor_id::text || '|' || NEW.plan_id::text, 0));
  SELECT coalesce(max(version_no), 0) + 1 INTO NEW.version_no FROM distribution.distributor_flow
   WHERE tenant_id = NEW.tenant_id AND flow_date = NEW.flow_date AND distributor_id = NEW.distributor_id AND plan_id = NEW.plan_id;
  RETURN NEW;
END $$;
CREATE TRIGGER distributor_flow_version BEFORE INSERT ON distribution.distributor_flow
  FOR EACH ROW EXECUTE FUNCTION distribution.tg_flow_version();

-- Staff incentive schemes (VR; FR-D14-026): eligibility, measures (certified metric codes), slabs,
-- period and cap in the definition; approved by the CFO (checker).  Approved versions of one scheme
-- never overlap.  Results are personal data (RESTRICTED_PII; BRL-D15-008).
CREATE TABLE distribution.staff_incentive_scheme (
  tenant_id        uuid NOT NULL REFERENCES platform.tenant,
  scheme_id        uuid NOT NULL,
  version_no       integer NOT NULL CHECK (version_no > 0),
  name             text NOT NULL,
  definition       jsonb NOT NULL CHECK (jsonb_typeof(definition) = 'object'),
  measure_codes    text[] NOT NULL CHECK (cardinality(measure_codes) > 0),
  valid_period     daterange NOT NULL CHECK (NOT isempty(valid_period) AND lower(valid_period) IS NOT NULL),
  status           text NOT NULL DEFAULT 'DRAFT',
  maker_user_id    uuid NOT NULL,
  approved_by      uuid,
  approved_at      timestamptz,
  approval_request_id uuid,
  created_at       timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (tenant_id, scheme_id, version_no),
  CONSTRAINT staff_incentive_scheme_approved_excl EXCLUDE USING gist (tenant_id WITH =, scheme_id WITH =, valid_period WITH &&)
    WHERE (status = 'APPROVED') DEFERRABLE INITIALLY DEFERRED
);
SELECT pg_temp.make_vr_checked('distribution', 'staff_incentive_scheme', ARRAY['scheme_id','version_no'], ARRAY['uuid','integer']);
-- Results (SM): CALCULATED -> APPROVED -> HANDED_TO_PAYROLL; CALCULATED -> REJECTED
-- [ASSUMPTION — Q102].  Calculated deterministically from an APPROVED scheme version (engine
-- version and inputs recorded, M13); the approver is another active human (CFO); AMC OS hands
-- the approved amount to the AMC's payroll system and does not pay it.  Values never change.
CREATE TABLE distribution.staff_incentive_result (
  tenant_id        uuid NOT NULL,
  result_id        uuid NOT NULL DEFAULT gen_random_uuid(),
  scheme_id        uuid NOT NULL,
  scheme_version_no integer NOT NULL,
  period_start     date NOT NULL,
  period_end       date NOT NULL,
  employee_user_id uuid NOT NULL,                -- ID reference to identity.app_user (M4)
  amount           numeric(24,4) NOT NULL CHECK (amount >= 0),
  engine_version   text NOT NULL CHECK (engine_version ~ '^FE-0[89]@'),
  input_manifest   jsonb NOT NULL CHECK (jsonb_typeof(input_manifest) = 'object'),
  data_classification text NOT NULL DEFAULT 'RESTRICTED_PII' CHECK (data_classification = 'RESTRICTED_PII'),
  state            text NOT NULL DEFAULT 'CALCULATED',
  calculated_by    uuid,
  calculated_at    timestamptz NOT NULL DEFAULT clock_timestamp(),
  approved_by      uuid,
  approved_at      timestamptz,
  approval_request_id uuid,
  updated_at       timestamptz NOT NULL DEFAULT now(),
  row_version      integer NOT NULL DEFAULT 1,
  PRIMARY KEY (tenant_id, result_id),
  FOREIGN KEY (tenant_id, scheme_id, scheme_version_no) REFERENCES distribution.staff_incentive_scheme (tenant_id, scheme_id, version_no),
  CHECK (period_end >= period_start),
  CHECK (state NOT IN ('APPROVED','HANDED_TO_PAYROLL') OR approval_request_id IS NOT NULL)
);
CREATE UNIQUE INDEX staff_incentive_result_live_ux ON distribution.staff_incentive_result
  (tenant_id, scheme_id, period_start, employee_user_id) WHERE state <> 'REJECTED';
CREATE TRIGGER staff_incentive_result_version BEFORE UPDATE ON distribution.staff_incentive_result
  FOR EACH ROW EXECUTE FUNCTION platform.tg_bump_version();
CREATE TRIGGER staff_incentive_result_a_actor BEFORE INSERT OR UPDATE ON distribution.staff_incentive_result
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_actor('calculated_by');
CREATE TRIGGER staff_incentive_result_b_checker BEFORE INSERT OR UPDATE ON distribution.staff_incentive_result
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_checker('approved_by', 'state', 'APPROVED,REJECTED', 'calculated_by', 'approved_at');
CREATE TRIGGER staff_incentive_result_c_fixed BEFORE UPDATE OR DELETE ON distribution.staff_incentive_result
  FOR EACH ROW EXECUTE FUNCTION platform.tg_fixed_except('state', 'approved_by', 'approved_at', 'approval_request_id');
CREATE TRIGGER staff_incentive_result_d_once BEFORE UPDATE ON distribution.staff_incentive_result
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_once('approval_request_id');
CREATE TRIGGER staff_incentive_result_e_scheme BEFORE INSERT ON distribution.staff_incentive_result
  FOR EACH ROW EXECUTE FUNCTION platform.tg_cites_version('distribution.staff_incentive_scheme', 'scheme_id', 'scheme_id',
                                                           'scheme_version_no', 'APPROVED');
SELECT pg_temp.make_state_machine('distribution', 'staff_incentive_result', 'state', ARRAY['result_id'], ARRAY['uuid']);
INSERT INTO distribution.staff_incentive_result_transition (from_state, to_state, cause) VALUES
  ('(NEW)','CALCULATED','CREATE'),
  ('CALCULATED','APPROVED','STATE_CHANGE'),
  ('CALCULATED','REJECTED','STATE_CHANGE'),
  ('APPROVED','HANDED_TO_PAYROLL','STATE_CHANGE');

-- Segment rules (VR) and membership by date (IO; FR-D14-027): defined in terms of certified
-- metrics; membership is computed on a schedule from an APPROVED rule version and kept by date.
CREATE TABLE distribution.segment_rule (
  tenant_id        uuid NOT NULL REFERENCES platform.tenant,
  rule_id          uuid NOT NULL,
  version_no       integer NOT NULL CHECK (version_no > 0),
  name             text NOT NULL,
  definition       jsonb NOT NULL CHECK (jsonb_typeof(definition) = 'object'),
  metric_codes     text[] NOT NULL CHECK (cardinality(metric_codes) > 0),
  status           text NOT NULL DEFAULT 'DRAFT',
  maker_user_id    uuid NOT NULL,
  approved_by      uuid,
  approved_at      timestamptz,
  approval_request_id uuid,
  created_at       timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (tenant_id, rule_id, version_no)
);
SELECT pg_temp.make_vr_checked('distribution', 'segment_rule', ARRAY['rule_id','version_no'], ARRAY['uuid','integer']);
CREATE TABLE distribution.segment_member (
  tenant_id        uuid NOT NULL,
  rule_id          uuid NOT NULL,
  member_id        uuid NOT NULL,                -- the distributor
  as_of_date       date NOT NULL,
  rule_version_no  integer NOT NULL,
  segment_code     text NOT NULL CHECK (segment_code ~ '^[A-Z][A-Z0-9_]*$'),
  computed_at      timestamptz NOT NULL DEFAULT clock_timestamp(),
  PRIMARY KEY (tenant_id, rule_id, member_id, as_of_date),
  FOREIGN KEY (tenant_id, rule_id, rule_version_no) REFERENCES distribution.segment_rule (tenant_id, rule_id, version_no),
  FOREIGN KEY (tenant_id, member_id) REFERENCES distribution.distributor (tenant_id, distributor_id)
);
SELECT pg_temp.make_insert_only('distribution.segment_member');
CREATE TRIGGER segment_member_rule_approved BEFORE INSERT ON distribution.segment_member
  FOR EACH ROW EXECUTE FUNCTION platform.tg_cites_version('distribution.segment_rule', 'rule_id', 'rule_id', 'rule_version_no', 'APPROVED');

-- Sales forecasts (VR; FR-D14-028): drivers and assumptions versioned and named; the figures are
-- lines (never JSONB, M20), kept apart from actuals and never an input to commission (BRL-D14-009).
CREATE TABLE distribution.sales_forecast (
  tenant_id        uuid NOT NULL REFERENCES platform.tenant,
  forecast_id      uuid NOT NULL,
  version_no       integer NOT NULL CHECK (version_no > 0),
  name             text NOT NULL,
  method           text NOT NULL CHECK (method IN ('DRIVER_BASED','ML')),
  model_ref        text,                         -- ai.model_registry for an ML forecast (M4)
  assumptions      text NOT NULL,
  horizon_start    date NOT NULL CHECK (extract(day FROM horizon_start) = 1),
  horizon_end      date NOT NULL CHECK (extract(day FROM horizon_end) = 1),
  status           text NOT NULL DEFAULT 'DRAFT',
  maker_user_id    uuid NOT NULL,
  approved_by      uuid,
  approved_at      timestamptz,
  approval_request_id uuid,
  created_at       timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (tenant_id, forecast_id, version_no),
  CHECK (horizon_end >= horizon_start),
  CHECK ((method = 'ML') = (model_ref IS NOT NULL))
);
SELECT pg_temp.make_vr_checked('distribution', 'sales_forecast', ARRAY['forecast_id','version_no'], ARRAY['uuid','integer']);
CREATE TABLE distribution.sales_forecast_line (
  tenant_id        uuid NOT NULL,
  forecast_id      uuid NOT NULL,
  version_no       integer NOT NULL,
  period_month     date NOT NULL CHECK (extract(day FROM period_month) = 1),
  channel_code     text NOT NULL,
  scheme_id        uuid NOT NULL,
  measure_code     text NOT NULL CHECK (measure_code IN ('GROSS_SALES','REDEMPTIONS','NET_FLOWS','SIP_BOOK')),
  amount           numeric(24,4) NOT NULL,
  PRIMARY KEY (tenant_id, forecast_id, version_no, period_month, channel_code, scheme_id, measure_code),
  FOREIGN KEY (tenant_id, forecast_id, version_no) REFERENCES distribution.sales_forecast (tenant_id, forecast_id, version_no),
  FOREIGN KEY (tenant_id, channel_code) REFERENCES distribution.channel (tenant_id, channel_code),
  FOREIGN KEY (tenant_id, scheme_id) REFERENCES product.scheme (tenant_id, scheme_id)
);
SELECT pg_temp.make_draft_child('distribution.sales_forecast_line', 'distribution.sales_forecast', ARRAY['tenant_id','forecast_id','version_no']);

-- Opportunities (SM; FR-D14-013): a distributor activation or scheme push, owned by an RM.
--   (NEW) -> OPEN -> IN_PROGRESS -> WON | LOST;  OPEN | IN_PROGRESS -> DROPPED   [ASSUMPTION — Q102]
CREATE TABLE distribution.opportunity (
  tenant_id        uuid NOT NULL,
  opportunity_id   uuid NOT NULL DEFAULT gen_random_uuid(),
  distributor_id   uuid,
  prospect_name    text,                         -- a prospective distributor not yet applied
  owner_user_id    uuid NOT NULL,                -- the RM (ID reference to identity.app_user, M4)
  target_scheme_id uuid,
  description      text NOT NULL,
  state            text NOT NULL DEFAULT 'OPEN',
  outcome_note     text,
  created_by       uuid,
  created_at       timestamptz NOT NULL DEFAULT now(),
  updated_at       timestamptz NOT NULL DEFAULT now(),
  row_version      integer NOT NULL DEFAULT 1,
  PRIMARY KEY (tenant_id, opportunity_id),
  FOREIGN KEY (tenant_id, distributor_id) REFERENCES distribution.distributor (tenant_id, distributor_id),
  FOREIGN KEY (tenant_id, target_scheme_id) REFERENCES product.scheme (tenant_id, scheme_id),
  CHECK ((distributor_id IS NULL) <> (prospect_name IS NULL)),
  CHECK (state NOT IN ('WON','LOST','DROPPED') OR length(btrim(coalesce(outcome_note, ''))) > 0)
);
CREATE TRIGGER opportunity_version BEFORE UPDATE ON distribution.opportunity FOR EACH ROW EXECUTE FUNCTION platform.tg_bump_version();
CREATE TRIGGER opportunity_a_actor BEFORE INSERT OR UPDATE ON distribution.opportunity
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_actor('created_by');
CREATE TRIGGER opportunity_b_person BEFORE UPDATE ON distribution.opportunity
  FOR EACH ROW EXECUTE FUNCTION platform.tg_human_moves('state', '*');
SELECT pg_temp.make_state_machine('distribution', 'opportunity', 'state', ARRAY['opportunity_id'], ARRAY['uuid']);
INSERT INTO distribution.opportunity_transition (from_state, to_state, cause) VALUES
  ('(NEW)','OPEN','CREATE'),
  ('OPEN','IN_PROGRESS','STATE_CHANGE'),
  ('OPEN','DROPPED','STATE_CHANGE'),
  ('IN_PROGRESS','WON','STATE_CHANGE'),
  ('IN_PROGRESS','LOST','STATE_CHANGE'),
  ('IN_PROGRESS','DROPPED','STATE_CHANGE');

-- Crosswalk for distributors (§3.4; BT): ARN history and RTA broker codes.  Same shape as
-- investor.external_identifier; the code types are master.identifier_scheme rows, which may now
-- name DISTRIBUTOR.
ALTER TABLE master.identifier_scheme DROP CONSTRAINT identifier_scheme_entity_types_check,
  ADD CONSTRAINT identifier_scheme_entity_types_check CHECK (
    entity_types <@ ARRAY['SECURITY','ISSUER','ISSUER_GROUP','COUNTERPARTY','BENCHMARK','SCHEME','PLAN','FOLIO','INVESTOR','DISTRIBUTOR']
    AND cardinality(entity_types) > 0);
CREATE TABLE distribution.external_identifier (
  tenant_id              uuid NOT NULL,
  external_identifier_id uuid NOT NULL DEFAULT gen_random_uuid(),
  valid_period           daterange NOT NULL CHECK (NOT isempty(valid_period) AND lower(valid_period) IS NOT NULL),
  recorded_at            timestamptz NOT NULL DEFAULT clock_timestamp(),
  superseded_at          timestamptz,
  entity_type            text NOT NULL CHECK (entity_type = 'DISTRIBUTOR'),
  entity_id              uuid NOT NULL,
  scheme_code            text NOT NULL,
  value                  text NOT NULL,
  PRIMARY KEY (tenant_id, external_identifier_id, valid_period, recorded_at),
  FOREIGN KEY (tenant_id, entity_id) REFERENCES distribution.distributor (tenant_id, distributor_id),
  FOREIGN KEY (tenant_id, scheme_code) REFERENCES master.identifier_scheme (tenant_id, scheme_code),
  EXCLUDE USING gist (tenant_id WITH =, external_identifier_id WITH =, valid_period WITH &&)
    WHERE (superseded_at IS NULL) DEFERRABLE INITIALLY DEFERRED,
  EXCLUDE USING gist (tenant_id WITH =, scheme_code WITH =, value WITH =, valid_period WITH &&)
    WHERE (superseded_at IS NULL) DEFERRABLE INITIALLY DEFERRED
);
SELECT pg_temp.add_provenance('distribution.external_identifier', 'distribution.load_run');
SELECT pg_temp.make_bitemporal('distribution.external_identifier', ARRAY['tenant_id','external_identifier_id']);
CREATE OR REPLACE FUNCTION distribution.tg_external_identifier_check() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE v_types text[]; v_regex text;
BEGIN
  IF platform.bt_is_continuation(TG_RELID, to_jsonb(NEW)) THEN RETURN NEW; END IF;  -- already checked (BT-5)
  SELECT entity_types, format_regex INTO v_types, v_regex FROM master.identifier_scheme
   WHERE tenant_id = NEW.tenant_id AND scheme_code = NEW.scheme_code;
  IF NOT (NEW.entity_type = ANY (v_types)) THEN
    RAISE EXCEPTION 'SCHEME_NOT_ALLOWED: % codes cannot identify a %', NEW.scheme_code, NEW.entity_type USING ERRCODE = '23514';
  END IF;
  IF v_regex IS NOT NULL AND NEW.value !~ v_regex THEN
    RAISE EXCEPTION 'BAD_IDENTIFIER_FORMAT: % value % fails the scheme format', NEW.scheme_code, NEW.value USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER external_identifier_check BEFORE INSERT ON distribution.external_identifier
  FOR EACH ROW EXECUTE FUNCTION distribution.tg_external_identifier_check();

-- ---------------------------------------------------------------------
-- 02  finance  (Finance module, D15; DA-001 §4.21; PRD-015).  DDL-000 had no finance tables.
--     D15 never recomputes a fee, NAV, commission or tax (BRL-D15-004): it records the owning
--     module's figure with its source version.  Plans, budgets and forecasts are kept in their
--     own tables, never mixed with actuals (BRL-D15-003).
-- ---------------------------------------------------------------------
SELECT pg_temp.make_load_run('finance');

-- ERP exports (IO, loaded only; FR-D15-012): one row per export of a month with its control totals;
-- a correction is a new export of the same month (the database numbers them).  "Confirm with the
-- AMC's ERP provider" (INT-017) for the format.
CREATE TABLE finance.erp_export (
  tenant_id        uuid NOT NULL,
  export_id        uuid NOT NULL DEFAULT gen_random_uuid(),
  period_month     date NOT NULL CHECK (extract(day FROM period_month) = 1),
  export_seq       integer NOT NULL CHECK (export_seq > 0),
  is_final         boolean NOT NULL,
  control_amount   numeric(26,4) NOT NULL,
  control_record_count integer NOT NULL CHECK (control_record_count >= 0),
  PRIMARY KEY (tenant_id, export_id),
  UNIQUE (tenant_id, export_id, period_month),
  UNIQUE (tenant_id, period_month, export_seq)
);
SELECT pg_temp.add_provenance('finance.erp_export', 'finance.load_run');
ALTER TABLE finance.erp_export ADD CONSTRAINT erp_export_loaded_ck CHECK (source_system <> 'AMC_OS_MANUAL');
SELECT pg_temp.make_insert_only('finance.erp_export');
CREATE OR REPLACE FUNCTION finance.tg_erp_export_seq() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  PERFORM pg_advisory_xact_lock(hashtextextended('finance.erp_export|' || NEW.tenant_id::text || '|' || NEW.period_month::text, 0));
  SELECT coalesce(max(export_seq), 0) + 1 INTO NEW.export_seq FROM finance.erp_export
   WHERE tenant_id = NEW.tenant_id AND period_month = NEW.period_month;
  RETURN NEW;
END $$;
CREATE TRIGGER erp_export_seq BEFORE INSERT ON finance.erp_export FOR EACH ROW EXECUTE FUNCTION finance.tg_erp_export_seq();

-- Operating-expense actuals (IO, loaded only): by account and cost centre, always of the export's
-- own month (composite key to the export).  D15 never edits an ERP figure.
CREATE TABLE finance.expense_actual (
  tenant_id        uuid NOT NULL,
  period_month     date NOT NULL,
  expense_id       uuid NOT NULL DEFAULT gen_random_uuid(),
  export_id        uuid NOT NULL,
  account_code     text NOT NULL,
  cost_centre_code text NOT NULL,              -- platform.org_unit code (CAP-D01-007; M4)
  amount           numeric(24,4) NOT NULL,
  PRIMARY KEY (tenant_id, period_month, expense_id),
  FOREIGN KEY (tenant_id, export_id, period_month) REFERENCES finance.erp_export (tenant_id, export_id, period_month)
);
SELECT pg_temp.add_provenance('finance.expense_actual', 'finance.load_run');
ALTER TABLE finance.expense_actual ADD CONSTRAINT expense_actual_loaded_ck CHECK (source_system <> 'AMC_OS_MANUAL');
SELECT pg_temp.make_insert_only('finance.expense_actual');
-- Control-total check of each export (FR-D15-012): empty difference and count gap when the loaded
-- rows match the ERP's totals.  security_invoker: the reader's row-level security applies.
CREATE VIEW finance.erp_export_check WITH (security_invoker = true) AS
SELECT e.tenant_id, e.export_id, e.period_month, e.export_seq, e.control_amount, e.control_record_count,
       coalesce(sum(a.amount), 0) AS loaded_amount, count(a.expense_id) AS loaded_record_count,
       e.control_amount - coalesce(sum(a.amount), 0) AS difference
  FROM finance.erp_export e
  LEFT JOIN finance.expense_actual a ON a.tenant_id = e.tenant_id AND a.export_id = e.export_id AND a.period_month = e.period_month
 GROUP BY e.tenant_id, e.export_id, e.period_month, e.export_seq, e.control_amount, e.control_record_count;

-- Scheme expenses borne by the AMC (IO; FR-D15-013 [REG — which expenses; VAL]): per month, scheme
-- and expense code, with reason, source record and approval; a correction is the next version.
CREATE TABLE finance.scheme_expense_borne (
  tenant_id        uuid NOT NULL,
  period_month     date NOT NULL CHECK (extract(day FROM period_month) = 1),
  scheme_id        uuid NOT NULL,
  expense_code     text NOT NULL CHECK (expense_code ~ '^[A-Z][A-Z0-9_]*$'),
  version_no       integer NOT NULL CHECK (version_no > 0),
  amount           numeric(24,4) NOT NULL,
  reason           text NOT NULL CHECK (length(btrim(reason)) > 0),
  source_module    text NOT NULL CHECK (source_module IN ('D10','D12','ERP')),
  source_ref       text NOT NULL,
  approval_request_id uuid NOT NULL,
  recorded_by      uuid,
  recorded_at      timestamptz NOT NULL DEFAULT clock_timestamp(),
  PRIMARY KEY (tenant_id, period_month, scheme_id, expense_code, version_no),
  FOREIGN KEY (tenant_id, scheme_id) REFERENCES product.scheme (tenant_id, scheme_id)
);
SELECT pg_temp.make_insert_only('finance.scheme_expense_borne');
CREATE TRIGGER scheme_expense_borne_a_actor BEFORE INSERT ON finance.scheme_expense_borne
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_actor('recorded_by');
CREATE OR REPLACE FUNCTION finance.tg_scheme_expense_version() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  PERFORM pg_advisory_xact_lock(hashtextextended('finance.scheme_expense_borne|' || NEW.tenant_id::text || '|' || NEW.period_month::text
                                                 || '|' || NEW.scheme_id::text || '|' || NEW.expense_code, 0));
  SELECT coalesce(max(version_no), 0) + 1 INTO NEW.version_no FROM finance.scheme_expense_borne
   WHERE tenant_id = NEW.tenant_id AND period_month = NEW.period_month AND scheme_id = NEW.scheme_id AND expense_code = NEW.expense_code;
  RETURN NEW;
END $$;
CREATE TRIGGER scheme_expense_borne_b_version BEFORE INSERT ON finance.scheme_expense_borne
  FOR EACH ROW EXECUTE FUNCTION finance.tg_scheme_expense_version();

-- Allocation keys (VR; FR-D15-016, BRL-D15-005: approved by the CFO, maker <> checker).  A key with
-- fixed weights must have weights that add up to exactly 1 before it goes for approval; a driver
-- key names the driver whose data the run records.  Approved versions of one key never overlap.
CREATE TABLE finance.allocation_key (
  tenant_id        uuid NOT NULL REFERENCES platform.tenant,
  key_code         text NOT NULL CHECK (key_code ~ '^[A-Z][A-Z0-9_]*$'),
  version_no       integer NOT NULL CHECK (version_no > 0),
  basis            text NOT NULL CHECK (basis IN ('FIXED_WEIGHTS','DRIVER')),
  driver_code      text,
  description      text NOT NULL,
  valid_period     daterange NOT NULL CHECK (NOT isempty(valid_period) AND lower(valid_period) IS NOT NULL),
  status           text NOT NULL DEFAULT 'DRAFT',
  maker_user_id    uuid NOT NULL,
  approved_by      uuid,
  approved_at      timestamptz,
  approval_request_id uuid,
  created_at       timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (tenant_id, key_code, version_no),
  CHECK ((basis = 'DRIVER') = (driver_code IS NOT NULL)),
  CONSTRAINT allocation_key_approved_excl EXCLUDE USING gist (tenant_id WITH =, key_code WITH =, valid_period WITH &&)
    WHERE (status = 'APPROVED') DEFERRABLE INITIALLY DEFERRED
);
SELECT pg_temp.make_vr_checked('finance', 'allocation_key', ARRAY['key_code','version_no'], ARRAY['text','integer']);
CREATE TABLE finance.allocation_key_weight (
  tenant_id        uuid NOT NULL,
  key_code         text NOT NULL,
  version_no       integer NOT NULL,
  target_code      text NOT NULL,                -- a cost centre or scheme code
  weight           numeric(12,8) NOT NULL CHECK (weight > 0 AND weight <= 1),
  PRIMARY KEY (tenant_id, key_code, version_no, target_code),
  FOREIGN KEY (tenant_id, key_code, version_no) REFERENCES finance.allocation_key (tenant_id, key_code, version_no)
);
SELECT pg_temp.make_draft_child('finance.allocation_key_weight', 'finance.allocation_key', ARRAY['tenant_id','key_code','version_no']);
CREATE OR REPLACE FUNCTION finance.tg_allocation_key_weights() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE v_sum numeric; v_n int;
BEGIN
  IF NEW.status = 'PENDING_APPROVAL' AND OLD.status = 'DRAFT' AND NEW.basis = 'FIXED_WEIGHTS' THEN
    SELECT coalesce(sum(weight), 0), count(*) INTO v_sum, v_n FROM finance.allocation_key_weight
     WHERE tenant_id = NEW.tenant_id AND key_code = NEW.key_code AND version_no = NEW.version_no;
    IF v_n = 0 OR v_sum <> 1 THEN
      RAISE EXCEPTION 'WEIGHTS_NOT_ONE: key %/% has % weight(s) adding up to %, not 1', NEW.key_code, NEW.version_no, v_n, v_sum
        USING ERRCODE = '23514';
    END IF;
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER allocation_key_weights BEFORE UPDATE ON finance.allocation_key
  FOR EACH ROW EXECUTE FUNCTION finance.tg_allocation_key_weights();

-- FE-08 calculation runs (engine run, M13): allocation, revenue and AUM bridge.  DA-001 names only
-- finance.allocation_run; revenue_result and aum_bridge_result also carry a run, so one run table
-- with a run kind serves all three (§11).  An ALLOCATION run names an allocation key version that is
-- APPROVED and in force for the month when the run is requested (a missing key blocks the run,
-- FR-D15-016); inputs never change once the run started (platform.tg_run_fixed).
--   (NEW) -> REQUESTED -> RUNNING -> COMPLETED | FAILED;  COMPLETED -> SUPERSEDED
-- One COMPLETED run per kind and month.  A re-run (run_no > 1) supersedes a COMPLETED run of the
-- same kind and month; when it completes, the old run becomes SUPERSEDED in the same transaction,
-- and SUPERSEDED is reached only that way (review STEP-16e round 1, finding 5).
CREATE TABLE finance.calc_run (
  tenant_id        uuid NOT NULL,
  calc_run_id      uuid NOT NULL DEFAULT gen_random_uuid(),
  run_kind         text NOT NULL CHECK (run_kind IN ('ALLOCATION','REVENUE','AUM_BRIDGE')),
  period_month     date NOT NULL CHECK (extract(day FROM period_month) = 1),
  run_no           integer NOT NULL DEFAULT 1 CHECK (run_no > 0),
  supersedes_run_id uuid,
  key_code         text,
  key_version_no   integer,
  input_manifest   jsonb NOT NULL CHECK (jsonb_typeof(input_manifest) = 'object'),
  engine_version   text NOT NULL CHECK (engine_version ~ '^FE-08@'),
  state            text NOT NULL DEFAULT 'REQUESTED',
  status_reason    text,
  requested_by     uuid NOT NULL,
  started_at       timestamptz,
  finished_at      timestamptz,
  created_at       timestamptz NOT NULL DEFAULT now(),
  updated_at       timestamptz NOT NULL DEFAULT now(),
  row_version      integer NOT NULL DEFAULT 1,
  PRIMARY KEY (tenant_id, calc_run_id),
  UNIQUE (tenant_id, run_kind, period_month, run_no),
  FOREIGN KEY (tenant_id, supersedes_run_id) REFERENCES finance.calc_run (tenant_id, calc_run_id),
  FOREIGN KEY (tenant_id, key_code, key_version_no) REFERENCES finance.allocation_key (tenant_id, key_code, version_no),
  CHECK ((run_no = 1) = (supersedes_run_id IS NULL)),
  CHECK ((run_kind = 'ALLOCATION') = (key_code IS NOT NULL AND key_version_no IS NOT NULL)),
  CHECK (supersedes_run_id <> calc_run_id),
  CONSTRAINT calc_run_one_current EXCLUDE USING btree (tenant_id WITH =, run_kind WITH =, period_month WITH =)
    WHERE (state = 'COMPLETED') DEFERRABLE INITIALLY DEFERRED
);
SELECT pg_temp.make_engine_run('finance', 'calc_run', 'calc_run_id');
CREATE OR REPLACE FUNCTION finance.tg_calc_run_key() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE v_status text; v_period daterange; v_old finance.calc_run%ROWTYPE;
BEGIN
  IF NEW.supersedes_run_id IS NOT NULL THEN
    SELECT * INTO v_old FROM finance.calc_run WHERE tenant_id = NEW.tenant_id AND calc_run_id = NEW.supersedes_run_id;
    IF v_old.state IS DISTINCT FROM 'COMPLETED' OR (v_old.run_kind, v_old.period_month) IS DISTINCT FROM (NEW.run_kind, NEW.period_month) THEN
      RAISE EXCEPTION 'NOTHING_TO_SUPERSEDE: run % is not a completed % run of %', NEW.supersedes_run_id, NEW.run_kind, NEW.period_month
        USING ERRCODE = '23514';
    END IF;
  END IF;
  IF NEW.run_kind = 'ALLOCATION' THEN
    SELECT status, valid_period INTO v_status, v_period FROM finance.allocation_key
     WHERE tenant_id = NEW.tenant_id AND key_code = NEW.key_code AND version_no = NEW.key_version_no FOR SHARE;
    IF v_status IS DISTINCT FROM 'APPROVED' OR NOT (v_period @> NEW.period_month) THEN
      RAISE EXCEPTION 'KEY_NOT_IN_FORCE: allocation key %/% is % and not in force for %', NEW.key_code, NEW.key_version_no,
        coalesce(v_status, 'missing'), NEW.period_month USING ERRCODE = '23514';
    END IF;
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER calc_run_key BEFORE INSERT ON finance.calc_run FOR EACH ROW EXECUTE FUNCTION finance.tg_calc_run_key();
CREATE OR REPLACE FUNCTION finance.tg_calc_run_supersede() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE v_cause text := current_setting('app.transition_cause', true);
BEGIN
  IF TG_WHEN = 'BEFORE' THEN
    IF NEW.state = 'SUPERSEDED' AND OLD.state <> 'SUPERSEDED' AND pg_trigger_depth() < 2 THEN
      RAISE EXCEPTION 'ILLEGAL_TRANSITION: run % becomes SUPERSEDED only when its re-run completes', OLD.calc_run_id USING ERRCODE = '23514';
    END IF;
    RETURN NEW;
  END IF;
  IF NEW.state = 'COMPLETED' AND OLD.state <> 'COMPLETED' AND NEW.supersedes_run_id IS NOT NULL THEN
    PERFORM set_config('app.transition_cause', 'STATE_CHANGE', true);
    UPDATE finance.calc_run SET state = 'SUPERSEDED', finished_at = finished_at
     WHERE tenant_id = NEW.tenant_id AND calc_run_id = NEW.supersedes_run_id AND state = 'COMPLETED';
    PERFORM set_config('app.transition_cause', coalesce(v_cause, ''), true);  -- restore the caller's cause
  END IF;
  RETURN NULL;
END $$;
CREATE TRIGGER calc_run_superseded_guard BEFORE UPDATE ON finance.calc_run FOR EACH ROW EXECUTE FUNCTION finance.tg_calc_run_supersede();
CREATE TRIGGER calc_run_supersede AFTER UPDATE ON finance.calc_run FOR EACH ROW EXECUTE FUNCTION finance.tg_calc_run_supersede();

-- Results are written only while their run is RUNNING and only by a run of their own kind.
CREATE OR REPLACE FUNCTION finance.tg_result_run() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE v_state text; v_kind text; v_month date;
BEGIN
  SELECT state, run_kind, period_month INTO v_state, v_kind, v_month FROM finance.calc_run
   WHERE tenant_id = NEW.tenant_id AND calc_run_id = NEW.calc_run_id FOR SHARE;
  IF v_state IS DISTINCT FROM 'RUNNING' OR v_kind IS DISTINCT FROM TG_ARGV[0] THEN
    RAISE EXCEPTION 'RUN_NOT_OPEN: %.% rows need a RUNNING % run, run % is % %', TG_TABLE_SCHEMA, TG_TABLE_NAME, TG_ARGV[0],
      NEW.calc_run_id, coalesce(v_kind, ''), coalesce(v_state, 'missing') USING ERRCODE = '23514';
  END IF;
  IF (to_jsonb(NEW) ->> 'period_month') IS NOT NULL AND (to_jsonb(NEW) ->> 'period_month')::date <> v_month THEN
    RAISE EXCEPTION 'WRONG_PERIOD: the run is for %', v_month USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END $$;
CREATE TABLE finance.allocation_result (
  tenant_id        uuid NOT NULL,
  calc_run_id      uuid NOT NULL,
  result_id        uuid NOT NULL DEFAULT gen_random_uuid(),
  source_cost_centre_code text NOT NULL,
  target_kind      text NOT NULL CHECK (target_kind IN ('SCHEME','COST_CENTRE')),
  target_code      text NOT NULL,
  scheme_id        uuid,
  amount           numeric(24,4) NOT NULL,
  recorded_at      timestamptz NOT NULL DEFAULT clock_timestamp(),
  PRIMARY KEY (tenant_id, calc_run_id, result_id),
  FOREIGN KEY (tenant_id, calc_run_id) REFERENCES finance.calc_run (tenant_id, calc_run_id),
  FOREIGN KEY (tenant_id, scheme_id) REFERENCES product.scheme (tenant_id, scheme_id),
  CHECK ((target_kind = 'SCHEME') = (scheme_id IS NOT NULL))
);
SELECT pg_temp.make_insert_only('finance.allocation_result');
CREATE TRIGGER allocation_result_run BEFORE INSERT ON finance.allocation_result
  FOR EACH ROW EXECUTE FUNCTION finance.tg_result_run('ALLOCATION');

-- Management fee and revenue per scheme, plan and month (IO; FE-08).  The fee is taken from the D10
-- accrual (source reference and version recorded, BRL-D15-004), never recomputed.
CREATE TABLE finance.revenue_result (
  tenant_id        uuid NOT NULL,
  period_month     date NOT NULL,
  scheme_id        uuid NOT NULL,
  plan_id          uuid NOT NULL,
  calc_run_id      uuid NOT NULL,
  management_fee_amount numeric(24,4) NOT NULL,
  other_revenue_amount  numeric(24,4) NOT NULL DEFAULT 0,
  total_revenue_amount  numeric(24,4) NOT NULL,
  source_accrual_ref text NOT NULL,              -- ID reference to the D10 accrual run (M4)
  source_version   text NOT NULL,
  recorded_at      timestamptz NOT NULL DEFAULT clock_timestamp(),
  PRIMARY KEY (tenant_id, period_month, scheme_id, plan_id, calc_run_id),
  FOREIGN KEY (tenant_id, calc_run_id) REFERENCES finance.calc_run (tenant_id, calc_run_id),
  FOREIGN KEY (tenant_id, scheme_id) REFERENCES product.scheme (tenant_id, scheme_id),
  FOREIGN KEY (tenant_id, plan_id) REFERENCES product.plan (tenant_id, plan_id),
  CHECK (total_revenue_amount = management_fee_amount + other_revenue_amount)
);
SELECT pg_temp.make_insert_only('finance.revenue_result');
CREATE TRIGGER revenue_result_run BEFORE INSERT ON finance.revenue_result
  FOR EACH ROW EXECUTE FUNCTION finance.tg_result_run('REVENUE');

-- AUM bridge (IO; FR-D15-018): per scheme, plan and channel ('*' = all channels); the market
-- movement is the residual, so the bridge sums exactly (checked by the database).
CREATE TABLE finance.aum_bridge_result (
  tenant_id        uuid NOT NULL,
  period_month     date NOT NULL,
  scheme_id        uuid NOT NULL,
  plan_id          uuid NOT NULL,
  channel_code     text NOT NULL DEFAULT '*',
  calc_run_id      uuid NOT NULL,
  opening_aum      numeric(26,4) NOT NULL,
  net_flows        numeric(26,4) NOT NULL,
  other_movements  numeric(26,4) NOT NULL DEFAULT 0,
  market_movement  numeric(26,4) NOT NULL,
  closing_aum      numeric(26,4) NOT NULL,
  recorded_at      timestamptz NOT NULL DEFAULT clock_timestamp(),
  PRIMARY KEY (tenant_id, period_month, scheme_id, plan_id, channel_code, calc_run_id),
  FOREIGN KEY (tenant_id, calc_run_id) REFERENCES finance.calc_run (tenant_id, calc_run_id),
  FOREIGN KEY (tenant_id, scheme_id) REFERENCES product.scheme (tenant_id, scheme_id),
  FOREIGN KEY (tenant_id, plan_id) REFERENCES product.plan (tenant_id, plan_id),
  CHECK (closing_aum = opening_aum + net_flows + other_movements + market_movement)
);
SELECT pg_temp.make_insert_only('finance.aum_bridge_result');
CREATE TRIGGER aum_bridge_result_run BEFORE INSERT ON finance.aum_bridge_result
  FOR EACH ROW EXECUTE FUNCTION finance.tg_result_run('AUM_BRIDGE');

-- Budgets (VR) and their lines (FR-D15-014; approved by the CFO and the CEO, BRL-D15-005: the
-- approval request's chain carries both; the checker is recorded).  Lines change only in DRAFT.
CREATE TABLE finance.budget_version (
  tenant_id        uuid NOT NULL REFERENCES platform.tenant,
  budget_id        uuid NOT NULL,
  version_no       integer NOT NULL CHECK (version_no > 0),
  fiscal_year      smallint NOT NULL CHECK (fiscal_year BETWEEN 2000 AND 2100),
  name             text NOT NULL,
  status           text NOT NULL DEFAULT 'DRAFT',
  maker_user_id    uuid NOT NULL,
  approved_by      uuid,
  approved_at      timestamptz,
  approval_request_id uuid,
  created_at       timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (tenant_id, budget_id, version_no),
  CONSTRAINT budget_version_one_approved EXCLUDE USING btree (tenant_id WITH =, budget_id WITH =)
    WHERE (status = 'APPROVED') DEFERRABLE INITIALLY DEFERRED
);
SELECT pg_temp.make_vr_checked('finance', 'budget_version', ARRAY['budget_id','version_no'], ARRAY['uuid','integer']);
CREATE TABLE finance.budget_line (
  tenant_id        uuid NOT NULL,
  budget_id        uuid NOT NULL,
  version_no       integer NOT NULL,
  line_no          integer NOT NULL CHECK (line_no > 0),
  cost_centre_code text NOT NULL,
  account_code     text NOT NULL,
  period_month     date NOT NULL CHECK (extract(day FROM period_month) = 1),
  amount           numeric(24,4) NOT NULL,
  PRIMARY KEY (tenant_id, budget_id, version_no, line_no),
  UNIQUE (tenant_id, budget_id, version_no, cost_centre_code, account_code, period_month),
  FOREIGN KEY (tenant_id, budget_id, version_no) REFERENCES finance.budget_version (tenant_id, budget_id, version_no)
);
SELECT pg_temp.make_draft_child('finance.budget_line', 'finance.budget_version', ARRAY['tenant_id','budget_id','version_no']);

-- Multi-year plans (VR; FR-D15-015, D-58): scenario, horizon and drivers with their assumptions;
-- approved by the CFO and the CEO.  plan_year added to the driver key (§11): drivers vary by year.
CREATE TABLE finance.plan_version (
  tenant_id        uuid NOT NULL REFERENCES platform.tenant,
  plan_id          uuid NOT NULL,
  version_no       integer NOT NULL CHECK (version_no > 0),
  name             text NOT NULL,
  scenario_code    text NOT NULL CHECK (scenario_code ~ '^[A-Z][A-Z0-9_]*$'),
  first_year       smallint NOT NULL CHECK (first_year BETWEEN 2000 AND 2100),
  horizon_years    smallint NOT NULL CHECK (horizon_years BETWEEN 1 AND 10),
  status           text NOT NULL DEFAULT 'DRAFT',
  maker_user_id    uuid NOT NULL,
  approved_by      uuid,
  approved_at      timestamptz,
  approval_request_id uuid,
  created_at       timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (tenant_id, plan_id, version_no)
);
SELECT pg_temp.make_vr_checked('finance', 'plan_version', ARRAY['plan_id','version_no'], ARRAY['uuid','integer']);
CREATE TABLE finance.plan_driver (
  tenant_id        uuid NOT NULL,
  plan_id          uuid NOT NULL,
  version_no       integer NOT NULL,
  driver_code      text NOT NULL CHECK (driver_code ~ '^[A-Z][A-Z0-9_]*$'),
  plan_year        smallint NOT NULL,
  driver_value     numeric(30,10) NOT NULL,      -- a rate, an amount or a count; the unit says which
  unit             text NOT NULL CHECK (unit IN ('AMOUNT','PERCENT','RATIO','COUNT')),
  assumption       text NOT NULL CHECK (length(btrim(assumption)) > 0),
  PRIMARY KEY (tenant_id, plan_id, version_no, driver_code, plan_year),
  FOREIGN KEY (tenant_id, plan_id, version_no) REFERENCES finance.plan_version (tenant_id, plan_id, version_no)
);
SELECT pg_temp.make_draft_child('finance.plan_driver', 'finance.plan_version', ARRAY['tenant_id','plan_id','version_no']);

-- Forecast versions (VR; FR-D15-008) and accuracy records (IO; FR-D15-023): error = actual -
-- forecast, stored per closed month and driver for an APPROVED (or since superseded) version.
CREATE TABLE finance.forecast_version (
  tenant_id        uuid NOT NULL REFERENCES platform.tenant,
  forecast_id      uuid NOT NULL,
  version_no       integer NOT NULL CHECK (version_no > 0),
  name             text NOT NULL,
  forecast_kind    text NOT NULL CHECK (forecast_kind ~ '^[A-Z][A-Z0-9_]*$'),
  method           text NOT NULL CHECK (method IN ('DRIVER_BASED','ML')),
  model_ref        text,
  status           text NOT NULL DEFAULT 'DRAFT',
  maker_user_id    uuid NOT NULL,
  approved_by      uuid,
  approved_at      timestamptz,
  approval_request_id uuid,
  created_at       timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (tenant_id, forecast_id, version_no),
  CHECK ((method = 'ML') = (model_ref IS NOT NULL))
);
SELECT pg_temp.make_vr_checked('finance', 'forecast_version', ARRAY['forecast_id','version_no'], ARRAY['uuid','integer']);
CREATE TABLE finance.forecast_accuracy (
  tenant_id        uuid NOT NULL,
  forecast_id      uuid NOT NULL,
  version_no       integer NOT NULL,
  period_month     date NOT NULL CHECK (extract(day FROM period_month) = 1),
  driver_code      text NOT NULL,
  forecast_value   numeric(30,10) NOT NULL,
  actual_value     numeric(30,10) NOT NULL,
  error_value      numeric(30,10) NOT NULL,
  recorded_at      timestamptz NOT NULL DEFAULT clock_timestamp(),
  PRIMARY KEY (tenant_id, forecast_id, version_no, period_month, driver_code),
  FOREIGN KEY (tenant_id, forecast_id, version_no) REFERENCES finance.forecast_version (tenant_id, forecast_id, version_no),
  CHECK (error_value = actual_value - forecast_value)
);
SELECT pg_temp.make_insert_only('finance.forecast_accuracy');
CREATE TRIGGER forecast_accuracy_version BEFORE INSERT ON finance.forecast_accuracy
  FOR EACH ROW EXECUTE FUNCTION platform.tg_cites_version('finance.forecast_version', 'forecast_id', 'forecast_id', 'version_no',
                                                           'APPROVED,SUPERSEDED');

-- Management period close and restatement (SM; FR-D15-017, WF-040):
--   (NEW) -> OPEN -> IN_REVIEW -> CLOSED -> RESTATED;  IN_REVIEW -> OPEN (cause REJECT)
-- * one row per month and version; the database numbers versions; version 1 starts the month, a
--   later version is a restatement of the CLOSED previous version and needs a reason; at most one
--   open version per month; the previous version becomes RESTATED (only) when the new one closes;
-- * IN_REVIEW is submitted by a person (Finance Officer, recorded) with the input versions
--   (manifest: D10 accrual run, D14 run, ERP export, key version, metric versions, M13);
-- * CLOSED is the CFO's decision: another active human than the submitter, with an approval
--   request, and only when the three FR-D15-020 reconciliations are recorded for this version and
--   each difference is zero or explained (BRL-D15-007; closing accepts the explanations);
-- * a CLOSED version is frozen (BRL-D15-002).
CREATE TABLE finance.management_period (
  tenant_id        uuid NOT NULL REFERENCES platform.tenant,
  period_month     date NOT NULL CHECK (extract(day FROM period_month) = 1),
  version_no       integer NOT NULL CHECK (version_no > 0),
  state            text NOT NULL DEFAULT 'OPEN',
  restatement_reason text,
  is_provisional   boolean NOT NULL DEFAULT false,
  provisional_reason text,
  input_manifest   jsonb CHECK (jsonb_typeof(input_manifest) = 'object'),
  created_by       uuid,
  created_at       timestamptz NOT NULL DEFAULT clock_timestamp(),
  submitted_by     uuid,
  submitted_at     timestamptz,
  closed_by        uuid,
  closed_at        timestamptz,
  approval_request_id uuid,
  updated_at       timestamptz NOT NULL DEFAULT now(),
  row_version      integer NOT NULL DEFAULT 1,
  PRIMARY KEY (tenant_id, period_month, version_no),
  CHECK ((version_no > 1) = (length(btrim(coalesce(restatement_reason, ''))) > 0)),
  CHECK (NOT is_provisional OR length(btrim(coalesce(provisional_reason, ''))) > 0),
  CHECK (state = 'OPEN' OR input_manifest IS NOT NULL),
  CHECK (state NOT IN ('CLOSED','RESTATED') OR (approval_request_id IS NOT NULL AND closed_by IS NOT NULL))
);
CREATE UNIQUE INDEX management_period_one_open_ux ON finance.management_period (tenant_id, period_month)
  WHERE state IN ('OPEN','IN_REVIEW');
CREATE TRIGGER management_period_version BEFORE UPDATE ON finance.management_period FOR EACH ROW EXECUTE FUNCTION platform.tg_bump_version();
CREATE TRIGGER management_period_a_actor BEFORE INSERT OR UPDATE ON finance.management_period
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_actor('created_by');
CREATE TRIGGER management_period_b_submitter BEFORE INSERT OR UPDATE ON finance.management_period
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_checker('submitted_by', 'state', 'IN_REVIEW', '', 'submitted_at');
CREATE TRIGGER management_period_c_closer BEFORE INSERT OR UPDATE ON finance.management_period
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_checker('closed_by', 'state', 'CLOSED', 'submitted_by', 'closed_at');
CREATE TRIGGER management_period_d_once BEFORE UPDATE ON finance.management_period
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_once('approval_request_id');
SELECT pg_temp.make_state_machine('finance', 'management_period', 'state', ARRAY['period_month','version_no'], ARRAY['date','integer']);
INSERT INTO finance.management_period_transition (from_state, to_state, cause) VALUES
  ('(NEW)','OPEN','CREATE'),
  ('OPEN','IN_REVIEW','STATE_CHANGE'),
  ('IN_REVIEW','OPEN','REJECT'),
  ('IN_REVIEW','CLOSED','STATE_CHANGE'),
  ('CLOSED','RESTATED','STATE_CHANGE');

-- The three reconciliations of FR-D15-020, recorded for a period version while it is OPEN or
-- IN_REVIEW (IO): totals, difference (checked) and, for a difference, the explanation.
CREATE TABLE finance.period_check (
  tenant_id        uuid NOT NULL,
  period_month     date NOT NULL,
  version_no       integer NOT NULL,
  check_code       text NOT NULL CHECK (check_code IN ('REVENUE_VS_D10','COMMISSION_VS_D14','OPEX_VS_ERP')),
  our_total        numeric(26,4) NOT NULL,
  source_total     numeric(26,4) NOT NULL,
  difference       numeric(26,4) NOT NULL,
  source_ref       text NOT NULL,
  explanation      text,
  recorded_by      uuid,
  recorded_at      timestamptz NOT NULL DEFAULT clock_timestamp(),
  PRIMARY KEY (tenant_id, period_month, version_no, check_code),
  FOREIGN KEY (tenant_id, period_month, version_no) REFERENCES finance.management_period (tenant_id, period_month, version_no),
  CHECK (difference = our_total - source_total),
  CHECK (difference = 0 OR length(btrim(coalesce(explanation, ''))) > 0)
);
SELECT pg_temp.make_insert_only('finance.period_check');
CREATE TRIGGER period_check_a_actor BEFORE INSERT ON finance.period_check
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_actor('recorded_by');
CREATE TRIGGER period_check_b_open BEFORE INSERT ON finance.period_check
  FOR EACH ROW EXECUTE FUNCTION platform.tg_parent_state_guard('finance.management_period', 'state', 'OPEN,IN_REVIEW',
                                                               'tenant_id', 'period_month', 'version_no');

CREATE OR REPLACE FUNCTION finance.tg_management_period_rules() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE v_prev text; v_n int;
BEGIN
  IF TG_OP = 'DELETE' THEN
    RAISE EXCEPTION 'IMMUTABLE_RECORD: management periods are never deleted' USING ERRCODE = '42501';
  END IF;
  IF TG_OP = 'INSERT' THEN
    PERFORM pg_advisory_xact_lock(hashtextextended('finance.management_period|' || NEW.tenant_id::text || '|' || NEW.period_month::text, 0));
    SELECT coalesce(max(version_no), 0) + 1 INTO NEW.version_no FROM finance.management_period
     WHERE tenant_id = NEW.tenant_id AND period_month = NEW.period_month;
    IF NEW.version_no > 1 THEN
      SELECT state INTO v_prev FROM finance.management_period
       WHERE tenant_id = NEW.tenant_id AND period_month = NEW.period_month AND version_no = NEW.version_no - 1;
      IF v_prev IS DISTINCT FROM 'CLOSED' THEN
        RAISE EXCEPTION 'NOT_CLOSED: version % of % is %; only a closed month is restated', NEW.version_no - 1, NEW.period_month, v_prev
          USING ERRCODE = '23514';
      END IF;
    END IF;
    RETURN NEW;
  END IF;
  IF (NEW.period_month, NEW.version_no, NEW.restatement_reason, NEW.created_at)
     IS DISTINCT FROM (OLD.period_month, OLD.version_no, OLD.restatement_reason, OLD.created_at)
     OR (OLD.state IN ('IN_REVIEW','CLOSED','RESTATED')
         AND (NEW.is_provisional, NEW.provisional_reason, NEW.input_manifest)
             IS DISTINCT FROM (OLD.is_provisional, OLD.provisional_reason, OLD.input_manifest)) THEN
    RAISE EXCEPTION 'IMMUTABLE_RECORD: management period %/% is %; it changes only while OPEN', OLD.period_month, OLD.version_no, OLD.state
      USING ERRCODE = '42501';
  END IF;
  IF NEW.state = 'RESTATED' AND OLD.state <> 'RESTATED' AND pg_trigger_depth() < 2 THEN
    RAISE EXCEPTION 'ILLEGAL_TRANSITION: a period version becomes RESTATED only when its restatement closes' USING ERRCODE = '23514';
  END IF;
  IF NEW.state = 'CLOSED' AND OLD.state <> 'CLOSED' THEN
    SELECT count(*) INTO v_n FROM finance.period_check
     WHERE tenant_id = NEW.tenant_id AND period_month = NEW.period_month AND version_no = NEW.version_no;
    IF v_n < 3 THEN
      RAISE EXCEPTION 'CHECKS_MISSING: % of the 3 FR-D15-020 reconciliations are recorded for %/%', v_n, NEW.period_month, NEW.version_no
        USING ERRCODE = '23514';
    END IF;
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER management_period_e_rules BEFORE INSERT OR UPDATE OR DELETE ON finance.management_period
  FOR EACH ROW EXECUTE FUNCTION finance.tg_management_period_rules();
CREATE OR REPLACE FUNCTION finance.tg_management_period_restate() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE v_cause text := current_setting('app.transition_cause', true);
BEGIN
  IF NEW.state = 'CLOSED' AND OLD.state <> 'CLOSED' AND NEW.version_no > 1 THEN
    PERFORM set_config('app.transition_cause', 'STATE_CHANGE', true);
    UPDATE finance.management_period SET state = 'RESTATED'
     WHERE tenant_id = NEW.tenant_id AND period_month = NEW.period_month AND version_no = NEW.version_no - 1;
    PERFORM set_config('app.transition_cause', coalesce(v_cause, ''), true);  -- restore the caller's cause
  END IF;
  RETURN NULL;
END $$;
CREATE TRIGGER management_period_restate AFTER UPDATE ON finance.management_period
  FOR EACH ROW EXECUTE FUNCTION finance.tg_management_period_restate();

-- Board packs (VR; FR-D15-019): produced from a CLOSED month version only; approved by the CFO,
-- then the CEO (the approval request's chain carries both).  Commentary per section (FR-D15-025)
-- by its owner, flagged when an AI copilot drafted it (FR-D15-027); changes only while DRAFT.
CREATE TABLE finance.board_pack (
  tenant_id        uuid NOT NULL REFERENCES platform.tenant,
  pack_id          uuid NOT NULL,
  version_no       integer NOT NULL CHECK (version_no > 0),
  period_month     date NOT NULL,
  period_version_no integer NOT NULL,
  document_id      uuid NOT NULL,                -- ID reference to documents.document (M4)
  status           text NOT NULL DEFAULT 'DRAFT',
  maker_user_id    uuid NOT NULL,
  approved_by      uuid,
  approved_at      timestamptz,
  approval_request_id uuid,
  created_at       timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (tenant_id, pack_id, version_no),
  FOREIGN KEY (tenant_id, period_month, period_version_no) REFERENCES finance.management_period (tenant_id, period_month, version_no)
);
SELECT pg_temp.make_vr_checked('finance', 'board_pack', ARRAY['pack_id','version_no'], ARRAY['uuid','integer']);
CREATE OR REPLACE FUNCTION finance.tg_board_pack_closed() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE v_state text;
BEGIN
  SELECT state INTO v_state FROM finance.management_period
   WHERE tenant_id = NEW.tenant_id AND period_month = NEW.period_month AND version_no = NEW.period_version_no FOR SHARE;
  IF v_state IS DISTINCT FROM 'CLOSED' THEN
    RAISE EXCEPTION 'PERIOD_NOT_CLOSED: a board pack is made from a closed month only; %/% is %', NEW.period_month,
      NEW.period_version_no, coalesce(v_state, 'missing') USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER board_pack_closed BEFORE INSERT ON finance.board_pack FOR EACH ROW EXECUTE FUNCTION finance.tg_board_pack_closed();
CREATE TABLE finance.board_pack_commentary (
  tenant_id        uuid NOT NULL,
  pack_id          uuid NOT NULL,
  version_no       integer NOT NULL,
  section_code     text NOT NULL CHECK (section_code ~ '^[A-Z][A-Z0-9_]*$'),
  commentary       text NOT NULL CHECK (length(btrim(commentary)) > 0),
  ai_drafted       boolean NOT NULL DEFAULT false,
  author_user_id   uuid,
  written_at       timestamptz NOT NULL DEFAULT clock_timestamp(),
  PRIMARY KEY (tenant_id, pack_id, version_no, section_code),
  FOREIGN KEY (tenant_id, pack_id, version_no) REFERENCES finance.board_pack (tenant_id, pack_id, version_no)
);
SELECT pg_temp.make_draft_child('finance.board_pack_commentary', 'finance.board_pack', ARRAY['tenant_id','pack_id','version_no']);
CREATE TRIGGER board_pack_commentary_author BEFORE INSERT OR UPDATE ON finance.board_pack_commentary
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_person('author_user_id');

-- ---------------------------------------------------------------------
-- 03  analytics  (Reporting module, D16; DA-001 §4.22; PRD-016).  The lake, warehouse and lineage
--     graph sit outside PostgreSQL (ADR-0007, DA-001 §6.2); these tables are their registers.
-- ---------------------------------------------------------------------

-- Metric definitions (DDL-000) as approved versions (M11; WF-042, BRL-D16-006/-007):
--   (NEW) -> DRAFT -> PENDING_APPROVAL -> APPROVED (= certified) -> SUPERSEDED; REJECTED
-- * the maker (Data Steward) is the acting user; the certifier is the metric's business owner,
--   who may not be the maker; a regulatory definition needs a Compliance sign-off in its approval
--   request's chain (PRD-016 §7) - the database records the request;
-- * DDL-000's boolean "certified" is replaced by the state: a version is certified when it is
--   APPROVED or SUPERSEDED (past outputs keep the version they used); certified versions of one
--   metric never overlap in time; a certified version is never edited.
ALTER TABLE analytics.metric_definition RENAME COLUMN effective TO valid_period;
DO $$
DECLARE c text;
BEGIN
  FOR c IN SELECT conname FROM pg_constraint WHERE conrelid = 'analytics.metric_definition'::regclass AND contype = 'x' LOOP
    EXECUTE format('ALTER TABLE analytics.metric_definition DROP CONSTRAINT %I', c);
  END LOOP;
END $$;
ALTER TABLE analytics.metric_definition
  DROP COLUMN certified,
  ADD COLUMN is_regulatory   boolean NOT NULL DEFAULT false,
  ADD COLUMN status          text NOT NULL DEFAULT 'DRAFT',
  ADD COLUMN maker_user_id   uuid NOT NULL,
  ADD COLUMN approved_by     uuid,
  ADD COLUMN approved_at     timestamptz,
  ADD COLUMN approval_request_id uuid,
  ADD COLUMN created_at      timestamptz NOT NULL DEFAULT now(),
  ADD CONSTRAINT metric_definition_code_ck CHECK (metric_code ~ '^[a-z][a-z0-9_]*$'),
  ADD CONSTRAINT metric_definition_period_ck CHECK (NOT isempty(valid_period) AND lower(valid_period) IS NOT NULL),
  ADD CONSTRAINT metric_definition_certified_excl EXCLUDE USING gist (tenant_id WITH =, metric_code WITH =, valid_period WITH &&)
      WHERE (status = 'APPROVED') DEFERRABLE INITIALLY DEFERRED;
SELECT pg_temp.make_vr_checked('analytics', 'metric_definition', ARRAY['metric_code','version_no'], ARRAY['text','integer']);
CREATE OR REPLACE FUNCTION analytics.tg_metric_owner_certifies() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  IF NEW.status = 'APPROVED' AND OLD.status <> 'APPROVED' AND platform.current_user_id() IS DISTINCT FROM NEW.owner_user_id THEN
    RAISE EXCEPTION 'NOT_THE_OWNER: metric % is certified by its business owner (BRL-D16-007)', NEW.metric_code USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER metric_definition_owner BEFORE UPDATE ON analytics.metric_definition
  FOR EACH ROW EXECUTE FUNCTION analytics.tg_metric_owner_certifies();

-- Dataset register (VR; FR-D16-008, BRL-D16-004): owner, classification, retention class (code of
-- documents.retention_class, M4), purpose tags and licence tag (INT-001 I11).  One approved
-- version per dataset.
CREATE TABLE analytics.dataset (
  tenant_id        uuid NOT NULL REFERENCES platform.tenant,
  dataset_code     text NOT NULL CHECK (dataset_code ~ '^[a-z][a-z0-9_.]*$'),
  version_no       integer NOT NULL CHECK (version_no > 0),
  description      text NOT NULL,
  owner_user_id    uuid NOT NULL,
  classification   text NOT NULL CHECK (classification IN ('PUBLIC','INTERNAL','CONFIDENTIAL','RESTRICTED_PII')),
  retention_class_code text NOT NULL,
  purpose_tags     text[] NOT NULL DEFAULT '{}',
  licence_tag      text,
  status           text NOT NULL DEFAULT 'DRAFT',
  maker_user_id    uuid NOT NULL,
  approved_by      uuid,
  approved_at      timestamptz,
  approval_request_id uuid,
  created_at       timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (tenant_id, dataset_code, version_no),
  CONSTRAINT dataset_one_approved EXCLUDE USING btree (tenant_id WITH =, dataset_code WITH =)
    WHERE (status = 'APPROVED') DEFERRABLE INITIALLY DEFERRED
);
SELECT pg_temp.make_vr_checked('analytics', 'dataset', ARRAY['dataset_code','version_no'], ARRAY['text','integer']);

-- Catalogue entries (VR; FR-D16-007): description and links of a dataset.  version_no added to
-- DA-001's key (§11: a VR row needs a version).
CREATE TABLE analytics.catalogue_entry (
  tenant_id        uuid NOT NULL REFERENCES platform.tenant,
  entry_id         uuid NOT NULL,
  version_no       integer NOT NULL CHECK (version_no > 0),
  dataset_code     text NOT NULL,
  title            text NOT NULL,
  description      text NOT NULL,
  links            text[] NOT NULL DEFAULT '{}',
  status           text NOT NULL DEFAULT 'DRAFT',
  maker_user_id    uuid NOT NULL,
  approved_by      uuid,
  approved_at      timestamptz,
  approval_request_id uuid,
  created_at       timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (tenant_id, entry_id, version_no),
  CONSTRAINT catalogue_entry_one_approved EXCLUDE USING btree (tenant_id WITH =, entry_id WITH =)
    WHERE (status = 'APPROVED') DEFERRABLE INITIALLY DEFERRED
);
SELECT pg_temp.make_vr_checked('analytics', 'catalogue_entry', ARRAY['entry_id','version_no'], ARRAY['uuid','integer']);

-- Data-quality rules (VR; FR-D16-010) with severity; the rule body is the DQ engine's shape (M20).
CREATE TABLE analytics.dq_rule (
  tenant_id        uuid NOT NULL REFERENCES platform.tenant,
  rule_code        text NOT NULL CHECK (rule_code ~ '^[A-Z][A-Z0-9_]*$'),
  version_no       integer NOT NULL CHECK (version_no > 0),
  dataset_code     text NOT NULL,
  severity         text NOT NULL CHECK (severity IN ('BLOCKING','WARNING')),
  rule_definition  jsonb NOT NULL CHECK (jsonb_typeof(rule_definition) = 'object'),
  description      text NOT NULL,
  status           text NOT NULL DEFAULT 'DRAFT',
  maker_user_id    uuid NOT NULL,
  approved_by      uuid,
  approved_at      timestamptz,
  approval_request_id uuid,
  created_at       timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (tenant_id, rule_code, version_no),
  UNIQUE (tenant_id, rule_code, version_no, dataset_code),
  CONSTRAINT dq_rule_one_approved EXCLUDE USING btree (tenant_id WITH =, rule_code WITH =)
    WHERE (status = 'APPROVED') DEFERRABLE INITIALLY DEFERRED
);
SELECT pg_temp.make_vr_checked('analytics', 'dq_rule', ARRAY['rule_code','version_no'], ARRAY['text','integer']);

-- Results per rule, dataset and business date (IO, yearly partitions, DA-001 §6.1): from an
-- APPROVED rule version, for the rule's own dataset (composite key); a PASS has no failed rows.
CREATE TABLE analytics.dq_result (
  tenant_id        uuid NOT NULL,
  business_date    date NOT NULL,
  result_id        uuid NOT NULL DEFAULT gen_random_uuid(),
  rule_code        text NOT NULL,
  rule_version_no  integer NOT NULL,
  dataset_code     text NOT NULL,
  outcome          text NOT NULL CHECK (outcome IN ('PASS','FAIL','ERROR')),
  checked_count    bigint NOT NULL CHECK (checked_count >= 0),
  failed_count     bigint NOT NULL CHECK (failed_count >= 0),
  pipeline_run_id  uuid,
  recorded_at      timestamptz NOT NULL DEFAULT clock_timestamp(),
  PRIMARY KEY (tenant_id, business_date, result_id),
  FOREIGN KEY (tenant_id, rule_code, rule_version_no, dataset_code) REFERENCES analytics.dq_rule (tenant_id, rule_code, version_no, dataset_code),
  CHECK (failed_count <= checked_count),
  CHECK (outcome <> 'PASS' OR failed_count = 0)
) PARTITION BY RANGE (business_date);
CREATE TABLE analytics.dq_result_2026 PARTITION OF analytics.dq_result FOR VALUES FROM ('2026-01-01') TO ('2027-01-01');
CREATE TABLE analytics.dq_result_2027 PARTITION OF analytics.dq_result FOR VALUES FROM ('2027-01-01') TO ('2028-01-01');
CREATE TABLE analytics.dq_result_default PARTITION OF analytics.dq_result DEFAULT;
CREATE INDEX ON analytics.dq_result (tenant_id, dataset_code, business_date, rule_code, recorded_at);
SELECT pg_temp.make_insert_only('analytics.dq_result');
CREATE TRIGGER dq_result_rule_approved BEFORE INSERT ON analytics.dq_result
  FOR EACH ROW EXECUTE FUNCTION platform.tg_cites_version('analytics.dq_rule', 'rule_code', 'rule_code', 'rule_version_no', 'APPROVED');

-- Exceptions raised by failed results, routed to the dataset owner (SM; BRL-D16-008):
--   (NEW) -> OPEN -> IN_PROGRESS -> RESOLVED;  OPEN | IN_PROGRESS -> ACCEPTED   [ASSUMPTION — Q102]
-- Only for a FAIL or ERROR result, one per result.  RESOLVED (the cause is fixed and the rule
-- passes again) and ACCEPTED (a steward accepts the exception with reason, BRL-D16-008) are a
-- person's decision with a note.
CREATE TABLE analytics.dq_exception (
  tenant_id        uuid NOT NULL,
  exception_id     uuid NOT NULL DEFAULT gen_random_uuid(),
  business_date    date NOT NULL,
  result_id        uuid NOT NULL,
  owner_user_id    uuid NOT NULL,
  state            text NOT NULL DEFAULT 'OPEN',
  decision_note    text,
  decided_by       uuid,
  decided_at       timestamptz,
  created_at       timestamptz NOT NULL DEFAULT clock_timestamp(),
  updated_at       timestamptz NOT NULL DEFAULT now(),
  row_version      integer NOT NULL DEFAULT 1,
  PRIMARY KEY (tenant_id, exception_id),
  UNIQUE (tenant_id, business_date, result_id),
  FOREIGN KEY (tenant_id, business_date, result_id) REFERENCES analytics.dq_result (tenant_id, business_date, result_id),
  CHECK ((state IN ('RESOLVED','ACCEPTED')) = (length(btrim(coalesce(decision_note, ''))) > 0))
);
CREATE TRIGGER dq_exception_version BEFORE UPDATE ON analytics.dq_exception FOR EACH ROW EXECUTE FUNCTION platform.tg_bump_version();
CREATE TRIGGER dq_exception_a_decider BEFORE INSERT OR UPDATE ON analytics.dq_exception
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_checker('decided_by', 'state', 'RESOLVED,ACCEPTED', '', 'decided_at');
CREATE TRIGGER dq_exception_b_fixed BEFORE UPDATE OR DELETE ON analytics.dq_exception
  FOR EACH ROW EXECUTE FUNCTION platform.tg_fixed_except('state', 'decision_note', 'decided_by', 'decided_at', 'owner_user_id');
CREATE TRIGGER dq_exception_c_once BEFORE UPDATE ON analytics.dq_exception
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_once('decision_note');
SELECT pg_temp.make_state_machine('analytics', 'dq_exception', 'state', ARRAY['exception_id'], ARRAY['uuid']);
INSERT INTO analytics.dq_exception_transition (from_state, to_state, cause) VALUES
  ('(NEW)','OPEN','CREATE'),
  ('OPEN','IN_PROGRESS','STATE_CHANGE'),
  ('OPEN','ACCEPTED','STATE_CHANGE'),
  ('IN_PROGRESS','RESOLVED','STATE_CHANGE'),
  ('IN_PROGRESS','ACCEPTED','STATE_CHANGE');
CREATE OR REPLACE FUNCTION analytics.tg_dq_exception_failed() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM analytics.dq_result r WHERE r.tenant_id = NEW.tenant_id AND r.business_date = NEW.business_date
                    AND r.result_id = NEW.result_id AND r.outcome IN ('FAIL','ERROR')) THEN
    RAISE EXCEPTION 'NOT_A_FAILURE: an exception is raised only for a FAIL or ERROR result' USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER dq_exception_d_failed BEFORE INSERT ON analytics.dq_exception
  FOR EACH ROW EXECUTE FUNCTION analytics.tg_dq_exception_failed();

-- Certification of a dataset for a business date (SM; FR-D16-024, WF-042, BRL-D16-008):
--   (NEW) -> PENDING -> CERTIFIED | UNCERTIFIED;  UNCERTIFIED -> CERTIFIED;  CERTIFIED -> UNCERTIFIED
-- CERTIFIED needs an APPROVED dataset version and, for every APPROVED BLOCKING rule of the dataset,
-- a latest result on that date that passed or whose exception a steward ACCEPTED.  A dataset never
-- certified stays uncertified, so dependent outputs are marked uncertified (BRL-D16-008).
CREATE TABLE analytics.dataset_certification (
  tenant_id        uuid NOT NULL REFERENCES platform.tenant,
  dataset_code     text NOT NULL,
  business_date    date NOT NULL,
  state            text NOT NULL DEFAULT 'PENDING',
  state_reason     text,
  changed_by       uuid,
  updated_at       timestamptz NOT NULL DEFAULT now(),
  row_version      integer NOT NULL DEFAULT 1,
  PRIMARY KEY (tenant_id, dataset_code, business_date)
);
CREATE TRIGGER dataset_certification_version BEFORE UPDATE ON analytics.dataset_certification FOR EACH ROW EXECUTE FUNCTION platform.tg_bump_version();
CREATE TRIGGER dataset_certification_fixed BEFORE UPDATE OR DELETE ON analytics.dataset_certification
  FOR EACH ROW EXECUTE FUNCTION platform.tg_fixed_except('state', 'state_reason', 'changed_by');
SELECT pg_temp.make_state_machine('analytics', 'dataset_certification', 'state', ARRAY['dataset_code','business_date'], ARRAY['text','date']);
INSERT INTO analytics.dataset_certification_transition (from_state, to_state, cause) VALUES
  ('(NEW)','PENDING','CREATE'),
  ('PENDING','CERTIFIED','STATE_CHANGE'),
  ('PENDING','UNCERTIFIED','STATE_CHANGE'),
  ('UNCERTIFIED','CERTIFIED','STATE_CHANGE'),
  ('CERTIFIED','UNCERTIFIED','STATE_CHANGE');
CREATE OR REPLACE FUNCTION analytics.tg_dataset_certification_gate() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE v_bad text;
BEGIN
  NEW.changed_by := platform.current_user_id();
  -- Same per-dataset-and-date lock as a new DQ result takes (analytics.tg_dq_result_uncertify).
  PERFORM pg_advisory_xact_lock(hashtextextended('analytics.cert|' || NEW.tenant_id::text || '|' || NEW.dataset_code || '|'
                                                 || NEW.business_date::text, 0));
  IF NEW.state = 'CERTIFIED' AND (TG_OP = 'INSERT' OR OLD.state <> 'CERTIFIED') THEN
    IF NOT EXISTS (SELECT 1 FROM analytics.dataset d WHERE d.tenant_id = NEW.tenant_id AND d.dataset_code = NEW.dataset_code
                      AND d.status = 'APPROVED') THEN
      RAISE EXCEPTION 'DATASET_NOT_APPROVED: dataset % has no approved register entry', NEW.dataset_code USING ERRCODE = '23514';
    END IF;
    SELECT string_agg(q.rule_code, ', ') INTO v_bad
      FROM analytics.dq_rule q
      LEFT JOIN LATERAL (SELECT r.result_id, r.outcome FROM analytics.dq_result r
                          WHERE r.tenant_id = q.tenant_id AND r.business_date = NEW.business_date
                            AND r.dataset_code = q.dataset_code AND r.rule_code = q.rule_code
                          ORDER BY r.recorded_at DESC LIMIT 1) last ON true
     WHERE q.tenant_id = NEW.tenant_id AND q.dataset_code = NEW.dataset_code AND q.status = 'APPROVED' AND q.severity = 'BLOCKING'
       AND (last.result_id IS NULL
            OR (last.outcome <> 'PASS' AND NOT EXISTS (SELECT 1 FROM analytics.dq_exception x
                                                        WHERE x.tenant_id = NEW.tenant_id AND x.business_date = NEW.business_date
                                                          AND x.result_id = last.result_id AND x.state = 'ACCEPTED')));
    IF v_bad IS NOT NULL THEN
      RAISE EXCEPTION 'DQ_BLOCKING: dataset % on % has blocking rule(s) without a pass or an accepted exception: %',
        NEW.dataset_code, NEW.business_date, v_bad USING ERRCODE = '23514';
    END IF;
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER dataset_certification_gate BEFORE INSERT OR UPDATE ON analytics.dataset_certification
  FOR EACH ROW EXECUTE FUNCTION analytics.tg_dataset_certification_gate();
-- A later failing result of an APPROVED blocking rule withdraws that day's certification at once
-- (FR-D16-024, BRL-D16-008; review STEP-16e round 2, finding 3).  Both sides take the same lock,
-- so a certification and a new failure never pass each other.
CREATE OR REPLACE FUNCTION analytics.tg_dq_result_uncertify() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE v_cause text := current_setting('app.transition_cause', true);
BEGIN
  IF NEW.outcome <> 'PASS' AND EXISTS (SELECT 1 FROM analytics.dq_rule q WHERE q.tenant_id = NEW.tenant_id AND q.rule_code = NEW.rule_code
                                          AND q.version_no = NEW.rule_version_no AND q.severity = 'BLOCKING') THEN
    PERFORM pg_advisory_xact_lock(hashtextextended('analytics.cert|' || NEW.tenant_id::text || '|' || NEW.dataset_code || '|'
                                                   || NEW.business_date::text, 0));
    PERFORM set_config('app.transition_cause', 'STATE_CHANGE', true);
    UPDATE analytics.dataset_certification SET state = 'UNCERTIFIED', state_reason = 'blocking rule ' || NEW.rule_code || ' failed'
     WHERE tenant_id = NEW.tenant_id AND dataset_code = NEW.dataset_code AND business_date = NEW.business_date AND state = 'CERTIFIED';
    PERFORM set_config('app.transition_cause', coalesce(v_cause, ''), true);  -- restore the caller's cause (review STEP-16e round 3, finding 3)
  END IF;
  RETURN NULL;
END $$;
CREATE TRIGGER dq_result_uncertify AFTER INSERT ON analytics.dq_result FOR EACH ROW EXECUTE FUNCTION analytics.tg_dq_result_uncertify();

-- Access requests and grants to datasets (SM; FR-D16-025: approved by the data owner and, for
-- Restricted-PII data, the DPO - both are in the approval request's chain):
--   (NEW) -> REQUESTED -> APPROVED | REJECTED | WITHDRAWN;  APPROVED -> REVOKED | EXPIRED
--   [ASSUMPTION — Q102]
-- The requester is the acting user; APPROVED / REJECTED are decided by another active human (the
-- dataset owner's approval request); only the requester withdraws; EXPIRED only from the expiry
-- date (India date); REVOKED by a person with a reason.  What is asked never changes.
CREATE TABLE analytics.access_request (
  tenant_id        uuid NOT NULL REFERENCES platform.tenant,
  request_id       uuid NOT NULL DEFAULT gen_random_uuid(),
  dataset_code     text NOT NULL,
  requester_user_id uuid,
  purpose          text NOT NULL CHECK (length(btrim(purpose)) > 0),
  expires_on       date NOT NULL,
  state            text NOT NULL DEFAULT 'REQUESTED',
  decided_by       uuid,
  decided_at       timestamptz,
  approval_request_id uuid,
  state_reason     text,
  created_at       timestamptz NOT NULL DEFAULT clock_timestamp(),
  updated_at       timestamptz NOT NULL DEFAULT now(),
  row_version      integer NOT NULL DEFAULT 1,
  PRIMARY KEY (tenant_id, request_id),
  CHECK (state NOT IN ('APPROVED','REVOKED','EXPIRED') OR approval_request_id IS NOT NULL),
  CHECK (state NOT IN ('REJECTED','REVOKED') OR length(btrim(coalesce(state_reason, ''))) > 0)
);
CREATE TRIGGER access_request_version BEFORE UPDATE ON analytics.access_request FOR EACH ROW EXECUTE FUNCTION platform.tg_bump_version();
CREATE TRIGGER access_request_a_actor BEFORE INSERT OR UPDATE ON analytics.access_request
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_actor('requester_user_id');
CREATE TRIGGER access_request_b_decider BEFORE INSERT OR UPDATE ON analytics.access_request
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_checker('decided_by', 'state', 'APPROVED,REJECTED', 'requester_user_id', 'decided_at');
CREATE TRIGGER access_request_c_fixed BEFORE UPDATE OR DELETE ON analytics.access_request
  FOR EACH ROW EXECUTE FUNCTION platform.tg_fixed_except('state', 'decided_by', 'decided_at', 'approval_request_id', 'state_reason');
CREATE TRIGGER access_request_d_once BEFORE UPDATE ON analytics.access_request
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_once('approval_request_id');
CREATE TRIGGER access_request_e_revoke_person BEFORE UPDATE ON analytics.access_request
  FOR EACH ROW EXECUTE FUNCTION platform.tg_human_moves('state', 'REVOKED');
SELECT pg_temp.make_state_machine('analytics', 'access_request', 'state', ARRAY['request_id'], ARRAY['uuid']);
INSERT INTO analytics.access_request_transition (from_state, to_state, cause) VALUES
  ('(NEW)','REQUESTED','CREATE'),
  ('REQUESTED','APPROVED','STATE_CHANGE'),
  ('REQUESTED','REJECTED','STATE_CHANGE'),
  ('REQUESTED','WITHDRAWN','STATE_CHANGE'),
  ('APPROVED','REVOKED','STATE_CHANGE'),
  ('APPROVED','EXPIRED','STATE_CHANGE');
CREATE OR REPLACE FUNCTION analytics.tg_access_request_rules() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  IF NEW.state = OLD.state THEN RETURN NEW; END IF;
  IF NEW.state = 'WITHDRAWN' AND platform.current_user_id() IS DISTINCT FROM OLD.requester_user_id THEN
    RAISE EXCEPTION 'NOT_THE_REQUESTER: only the requester withdraws access request %', OLD.request_id USING ERRCODE = '42501';
  ELSIF NEW.state = 'EXPIRED' AND platform.today_ist() < OLD.expires_on THEN
    RAISE EXCEPTION 'NOT_EXPIRED: access request % expires on %', OLD.request_id, OLD.expires_on USING ERRCODE = '23514';
  ELSIF NEW.state = 'APPROVED' AND OLD.expires_on <= platform.today_ist() THEN
    RAISE EXCEPTION 'ALREADY_EXPIRED: access request % expired on %', OLD.request_id, OLD.expires_on USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER access_request_f_rules BEFORE UPDATE ON analytics.access_request
  FOR EACH ROW EXECUTE FUNCTION analytics.tg_access_request_rules();

-- Pipeline run log (LOG; FR-D16-005): one row per finished run.
CREATE TABLE analytics.pipeline_run (
  tenant_id        uuid NOT NULL REFERENCES platform.tenant,
  run_id           uuid NOT NULL DEFAULT gen_random_uuid(),
  pipeline_code    text NOT NULL,
  business_date    date NOT NULL,
  started_at       timestamptz NOT NULL,
  finished_at      timestamptz NOT NULL,
  outcome          text NOT NULL CHECK (outcome IN ('SUCCEEDED','FAILED')),
  rows_read        bigint CHECK (rows_read >= 0),
  rows_written     bigint CHECK (rows_written >= 0),
  lineage_run_ref  text,
  error_summary    text,
  recorded_at      timestamptz NOT NULL DEFAULT clock_timestamp(),
  PRIMARY KEY (tenant_id, run_id),
  CHECK (finished_at >= started_at),
  CHECK (outcome <> 'FAILED' OR error_summary IS NOT NULL)
);
SELECT pg_temp.make_insert_only('analytics.pipeline_run');

-- Pointers to lineage records in the lineage store (IO; FR-D16-007, OpenLineage per ADR-0007).
CREATE TABLE analytics.lineage_pointer (
  tenant_id        uuid NOT NULL REFERENCES platform.tenant,
  pointer_id       uuid NOT NULL DEFAULT gen_random_uuid(),
  object_type      text NOT NULL CHECK (object_type IN ('DATASET','METRIC','REPORT','ENGINE_RUN','PIPELINE_RUN')),
  object_ref       text NOT NULL,
  lineage_namespace text NOT NULL,
  lineage_run_ref  text NOT NULL,
  recorded_at      timestamptz NOT NULL DEFAULT clock_timestamp(),
  PRIMARY KEY (tenant_id, pointer_id)
);
SELECT pg_temp.make_insert_only('analytics.lineage_pointer');

-- Reconciliation view (Reporting reads across modules, EA-003 B2): approved or paid commission runs
-- whose comparison with the RTA exceeded the tolerance while the commission break it raised in
-- Operations is not closed (or cannot be found).  FR-D14-022 / WF-013: the run must not be
-- approved while such a break is open; the database cannot check this across module schemas
-- (same pattern as owner question Q97).  Empty when all match.
CREATE VIEW analytics.commission_break_open WITH (security_invoker = true) AS
SELECT r.tenant_id, r.run_id, r.period_month, r.status AS run_status, c.comparison_id, c.distributor_id, c.plan_id,
       c.difference, c.break_id, b.status AS break_status,
       CASE WHEN b.break_id IS NULL THEN 'BREAK_NOT_FOUND' ELSE 'BREAK_OPEN' END AS issue
  FROM distribution.commission_run r
  JOIN distribution.brokerage_comparison c ON c.tenant_id = r.tenant_id AND c.run_id = r.run_id AND c.exceeds_tolerance
  LEFT JOIN operations.recon_break b ON b.tenant_id = c.tenant_id AND b.break_id = c.break_id
 WHERE r.status IN ('APPROVED','PAID')
   AND (b.break_id IS NULL OR b.status NOT IN ('RESOLVED','WRITTEN_OFF','AUTO_CLEARED'));
COMMENT ON VIEW analytics.commission_break_open IS
  'Approved or paid commission runs with a commission break above tolerance still open in Operations (DA-001 §11, FR-D14-022, EA-003 B2). Empty when none.';

-- Reconciliation view: commission payment files whose release approval does not match the Workflow
-- module's request - missing, not APPROVED, for another object, or with fewer than the two
-- approvers SOD-07 needs (FR-D14-023, BRL-D14-006; review STEP-16e round 1, finding 1).  The
-- request is expected on object distribution.payment_file / payment_file_id with action
-- distribution.payment_file.release (round 2, finding 4).  Empty when all match.
CREATE VIEW analytics.commission_payment_mismatch WITH (security_invoker = true) AS
SELECT f.tenant_id, f.payment_file_id, f.run_id, f.approval_request_id, f.business_status,
       CASE WHEN r.request_id IS NULL THEN 'REQUEST_NOT_FOUND'
            WHEN (r.object_type, r.object_id) IS DISTINCT FROM ('distribution.payment_file', f.payment_file_id) THEN 'REQUEST_OF_OTHER_OBJECT'
            WHEN r.action <> 'distribution.payment_file.release' THEN 'WRONG_ACTION'
            WHEN r.status <> 'APPROVED' THEN 'REQUEST_NOT_APPROVED'
            ELSE 'FEWER_THAN_TWO_APPROVERS' END AS issue,
       r.status AS workflow_status
  FROM distribution.payment_file f
  LEFT JOIN workflow.approval_request r ON r.tenant_id = f.tenant_id AND r.request_id = f.approval_request_id
 WHERE f.business_status <> 'CANCELLED'
   AND (r.request_id IS NULL
        OR (r.object_type, r.object_id) IS DISTINCT FROM ('distribution.payment_file', f.payment_file_id)
        OR r.action <> 'distribution.payment_file.release'
        OR r.status <> 'APPROVED'
        OR r.required_approvals < 2);
COMMENT ON VIEW analytics.commission_payment_mismatch IS
  'Commission payment files whose approval request is missing, not approved, for another object or has fewer than two approvers (DA-001 §11, SOD-07, EA-003 B2). Empty when all match.';

-- ---------------------------------------------------------------------
-- 04  ai  (AI module, D17; DA-001 §4.23; PRD-017).  The four layers of PRD-017 §4.4: AI explains,
--     drafts and proposes; it never calculates an official figure, approves, posts, publishes or
--     changes a record (AGENTS.md §2.1, ADR-0008).  Embeddings are in the separate pgvector
--     cluster (ADR-0007); their design is AIML-001 (Step 26).
-- ---------------------------------------------------------------------

-- Evaluation suites (VR; FR-D17-020, -009): golden set and gate definitions (thresholds are values
-- in the definition, set per suite [VAL — PRD-000 §9.4]); synthetic data only (GOV-003 §5).
CREATE TABLE ai.evaluation_suite (
  tenant_id        uuid NOT NULL REFERENCES platform.tenant,
  suite_id         uuid NOT NULL,
  version_no       integer NOT NULL CHECK (version_no > 0),
  name             text NOT NULL,
  golden_set_ref   text NOT NULL,
  gate_definition  jsonb NOT NULL CHECK (jsonb_typeof(gate_definition) = 'object'),
  gate_codes       text[] NOT NULL CHECK (cardinality(gate_codes) > 0),   -- every gate a run must pass
  synthetic_only   boolean NOT NULL DEFAULT true CHECK (synthetic_only),
  status           text NOT NULL DEFAULT 'DRAFT',
  maker_user_id    uuid NOT NULL,
  approved_by      uuid,
  approved_at      timestamptz,
  approval_request_id uuid,
  created_at       timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (tenant_id, suite_id, version_no)
);
SELECT pg_temp.make_vr_checked('ai', 'evaluation_suite', ARRAY['suite_id','version_no'], ARRAY['uuid','integer']);

-- Model registry (VR; FR-D17-013, -018, BRL-D17-010): every model version with its documentation;
-- validated by someone independent of its developer (the checker is never the maker, D-36 / D-60);
-- an ML model needs training-data and feature documentation; APPROVED needs the validation report.
-- Providers are "Confirm with provider" (owner decision D-61).
CREATE TABLE ai.model_registry (
  tenant_id        uuid NOT NULL REFERENCES platform.tenant,
  model_ref        text NOT NULL CHECK (model_ref ~ '^[a-z0-9][a-z0-9._-]*$'),
  version_no       integer NOT NULL CHECK (version_no > 0),
  model_kind       text NOT NULL CHECK (model_kind IN ('LLM','EMBEDDING','ML')),
  provider_ref     text NOT NULL,
  purpose          text NOT NULL,
  training_data_doc_ref text,
  feature_doc_ref  text,
  validation_report_ref text,
  monitoring_ref   text,
  status           text NOT NULL DEFAULT 'DRAFT',
  maker_user_id    uuid NOT NULL,
  approved_by      uuid,
  approved_at      timestamptz,
  approval_request_id uuid,
  created_at       timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (tenant_id, model_ref, version_no),
  CHECK (model_kind <> 'ML' OR (training_data_doc_ref IS NOT NULL AND feature_doc_ref IS NOT NULL)),
  CHECK (status NOT IN ('APPROVED','SUPERSEDED') OR validation_report_ref IS NOT NULL)
);
SELECT pg_temp.make_vr_checked('ai', 'model_registry', ARRAY['model_ref','version_no'], ARRAY['text','integer']);

-- Prompt versions and the tool registry: delivered with a release (DM-15, D-73), approved per
-- tenant (see pg_temp.make_delivered).  A tool is registered by its owning module (EA-003 B10) and
-- may only read, draft or propose - never write, approve, post, publish or execute (BRL-D17-001).
CREATE TABLE ai.prompt_version (
  tenant_id        uuid NOT NULL REFERENCES platform.tenant,
  prompt_code      text NOT NULL CHECK (prompt_code ~ '^[A-Z][A-Z0-9_]*$'),
  version_no       integer NOT NULL CHECK (version_no > 0),
  template         text NOT NULL,
  release_ref      text NOT NULL,
  content_hash     bytea NOT NULL,
  status           text NOT NULL DEFAULT 'DELIVERED',
  delivered_by     uuid,
  delivered_at     timestamptz NOT NULL DEFAULT clock_timestamp(),
  approved_by      uuid,
  approved_at      timestamptz,
  approval_request_id uuid,
  PRIMARY KEY (tenant_id, prompt_code, version_no)
);
SELECT pg_temp.make_delivered('ai', 'prompt_version', ARRAY['prompt_code','version_no'], ARRAY['text','integer']);
CREATE TABLE ai.tool (
  tenant_id        uuid NOT NULL REFERENCES platform.tenant,
  tool_name        text NOT NULL CHECK (tool_name ~ '^[a-z][a-z0-9_]*$'),
  version_no       integer NOT NULL CHECK (version_no > 0),
  owning_module    text NOT NULL CHECK (owning_module ~ '^D[0-9]{2}$'),
  access_kind      text NOT NULL CHECK (access_kind IN ('READ','DRAFT','PROPOSE')),
  description      text NOT NULL,
  input_schema_ref text NOT NULL,
  output_schema_ref text NOT NULL,
  release_ref      text NOT NULL,
  content_hash     bytea NOT NULL,
  status           text NOT NULL DEFAULT 'DELIVERED',
  delivered_by     uuid,
  delivered_at     timestamptz NOT NULL DEFAULT clock_timestamp(),
  approved_by      uuid,
  approved_at      timestamptz,
  approval_request_id uuid,
  PRIMARY KEY (tenant_id, tool_name, version_no)
);
SELECT pg_temp.make_delivered('ai', 'tool', ARRAY['tool_name','version_no'], ARRAY['text','integer']);

-- Assistant versions (DM-15; FR-D17-009 registry fields; D-60, D-73): delivered with a release and
-- approved in the tenant under WF-043 (business owner, CTO, Information Security Officer, Risk
-- Manager as validator, Compliance where needed: the approval request's chain carries them).
-- APPROVED needs: its prompt version APPROVED, every allowed tool with an APPROVED version, its
-- model version APPROVED, and an evaluation run of this assistant version under its suite version
-- that covers every gate code of the suite version and passed all of them (FR-D17-020; review
-- STEP-16e round 1, finding 4).
CREATE TABLE ai.assistant_version (
  tenant_id        uuid NOT NULL REFERENCES platform.tenant,
  assistant_code   text NOT NULL CHECK (assistant_code ~ '^[A-Z][A-Z0-9_]*$'),
  version_no       integer NOT NULL CHECK (version_no > 0),
  purpose          text NOT NULL,
  business_owner_department text NOT NULL CHECK (business_owner_department ~ '^DEP-[0-9]{2}$'),
  model_ref        text NOT NULL,
  model_version_no integer NOT NULL,
  prompt_code      text NOT NULL,
  prompt_version_no integer NOT NULL,
  allowed_tools    text[] NOT NULL,
  risk_tier        text NOT NULL CHECK (risk_tier IN ('LOW','MEDIUM','HIGH')),   -- meaning: AIML-001 (PRD-017 C7)
  output_schema_ref text NOT NULL,
  data_access_policy text NOT NULL,
  failure_strategy text NOT NULL,
  human_approval_policy text NOT NULL,
  suite_id         uuid NOT NULL,
  suite_version_no integer NOT NULL,
  release_ref      text NOT NULL,
  content_hash     bytea NOT NULL,
  status           text NOT NULL DEFAULT 'DELIVERED',
  delivered_by     uuid,
  delivered_at     timestamptz NOT NULL DEFAULT clock_timestamp(),
  approved_by      uuid,
  approved_at      timestamptz,
  approval_request_id uuid,
  PRIMARY KEY (tenant_id, assistant_code, version_no),
  FOREIGN KEY (tenant_id, model_ref, model_version_no) REFERENCES ai.model_registry (tenant_id, model_ref, version_no),
  FOREIGN KEY (tenant_id, prompt_code, prompt_version_no) REFERENCES ai.prompt_version (tenant_id, prompt_code, version_no),
  FOREIGN KEY (tenant_id, suite_id, suite_version_no) REFERENCES ai.evaluation_suite (tenant_id, suite_id, version_no)
);
SELECT pg_temp.make_delivered('ai', 'assistant_version', ARRAY['assistant_code','version_no'], ARRAY['text','integer']);
-- A version (assistant or tool) that leaves APPROVED takes the tenant's AI gate lock exclusively,
-- so a session or tool call being recorded at the same moment waits and then sees the new status
-- (review STEP-16e round 2, finding 2).
CREATE OR REPLACE FUNCTION ai.tg_gate_on_unapprove() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  IF OLD.status = 'APPROVED' AND NEW.status <> 'APPROVED' THEN
    PERFORM pg_advisory_xact_lock(hashtextextended('ai.gate|' || NEW.tenant_id::text, 0));
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER a_gate_lock BEFORE UPDATE ON ai.assistant_version FOR EACH ROW EXECUTE FUNCTION ai.tg_gate_on_unapprove();
CREATE TRIGGER a_gate_lock BEFORE UPDATE ON ai.tool FOR EACH ROW EXECUTE FUNCTION ai.tg_gate_on_unapprove();

-- Evaluation results (IO; synthetic data only): one row per gate of an evaluation run, for an
-- assistant version or a model version, under an APPROVED suite version.
CREATE TABLE ai.evaluation_result (
  tenant_id        uuid NOT NULL,
  result_id        uuid NOT NULL DEFAULT gen_random_uuid(),
  eval_run_id      uuid NOT NULL,
  suite_id         uuid NOT NULL,
  suite_version_no integer NOT NULL,
  subject_kind     text NOT NULL CHECK (subject_kind IN ('ASSISTANT','MODEL')),
  assistant_code   text,
  assistant_version_no integer,
  model_ref        text,
  model_version_no integer,
  gate_code        text NOT NULL CHECK (gate_code ~ '^[A-Z][A-Z0-9_]*$'),
  passed           boolean NOT NULL,
  measured_value   numeric(30,10),
  evidence_ref     text NOT NULL,
  recorded_by      uuid,
  recorded_at      timestamptz NOT NULL DEFAULT clock_timestamp(),
  PRIMARY KEY (tenant_id, result_id),
  UNIQUE (tenant_id, eval_run_id, gate_code),
  FOREIGN KEY (tenant_id, suite_id, suite_version_no) REFERENCES ai.evaluation_suite (tenant_id, suite_id, version_no),
  FOREIGN KEY (tenant_id, assistant_code, assistant_version_no) REFERENCES ai.assistant_version (tenant_id, assistant_code, version_no),
  FOREIGN KEY (tenant_id, model_ref, model_version_no) REFERENCES ai.model_registry (tenant_id, model_ref, version_no),
  CHECK ((subject_kind = 'ASSISTANT') = (assistant_code IS NOT NULL AND assistant_version_no IS NOT NULL)),
  CHECK ((subject_kind = 'MODEL') = (model_ref IS NOT NULL AND model_version_no IS NOT NULL))
);
SELECT pg_temp.make_insert_only('ai.evaluation_result');
CREATE TRIGGER evaluation_result_a_actor BEFORE INSERT ON ai.evaluation_result
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_actor('recorded_by');
CREATE TRIGGER evaluation_result_b_suite BEFORE INSERT ON ai.evaluation_result
  FOR EACH ROW EXECUTE FUNCTION platform.tg_cites_version('ai.evaluation_suite', 'suite_id', 'suite_id', 'suite_version_no', 'APPROVED');

CREATE OR REPLACE FUNCTION ai.tg_assistant_version_gate() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE v_missing text;
BEGIN
  IF NEW.status = 'APPROVED' AND OLD.status <> 'APPROVED' THEN
    IF NOT EXISTS (SELECT 1 FROM ai.prompt_version p WHERE p.tenant_id = NEW.tenant_id AND p.prompt_code = NEW.prompt_code
                      AND p.version_no = NEW.prompt_version_no AND p.status = 'APPROVED') THEN
      RAISE EXCEPTION 'PROMPT_NOT_APPROVED: prompt %/% of assistant % is not approved', NEW.prompt_code, NEW.prompt_version_no,
        NEW.assistant_code USING ERRCODE = '23514';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM ai.model_registry m WHERE m.tenant_id = NEW.tenant_id AND m.model_ref = NEW.model_ref
                      AND m.version_no = NEW.model_version_no AND m.status = 'APPROVED') THEN
      RAISE EXCEPTION 'MODEL_NOT_APPROVED: model %/% of assistant % is not approved', NEW.model_ref, NEW.model_version_no,
        NEW.assistant_code USING ERRCODE = '23514';
    END IF;
    SELECT string_agg(t, ', ') INTO v_missing FROM unnest(NEW.allowed_tools) AS t
     WHERE NOT EXISTS (SELECT 1 FROM ai.tool x WHERE x.tenant_id = NEW.tenant_id AND x.tool_name = t AND x.status = 'APPROVED');
    IF v_missing IS NOT NULL THEN
      RAISE EXCEPTION 'TOOL_NOT_APPROVED: tool(s) % of assistant % have no approved version', v_missing, NEW.assistant_code
        USING ERRCODE = '23514';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM ai.evaluation_result e
                     JOIN ai.evaluation_suite st ON st.tenant_id = e.tenant_id AND st.suite_id = e.suite_id
                                                AND st.version_no = e.suite_version_no
                    WHERE e.tenant_id = NEW.tenant_id AND e.assistant_code = NEW.assistant_code
                      AND e.assistant_version_no = NEW.version_no AND e.suite_id = NEW.suite_id
                      AND e.suite_version_no = NEW.suite_version_no
                    GROUP BY e.eval_run_id, st.gate_codes
                   HAVING bool_and(e.passed) AND array_agg(e.gate_code) @> st.gate_codes) THEN
      RAISE EXCEPTION 'GATES_NOT_PASSED: assistant %/% has no evaluation run under suite version % covering and passing every gate',
        NEW.assistant_code, NEW.version_no, NEW.suite_version_no USING ERRCODE = '23514';
    END IF;
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER assistant_version_gate BEFORE UPDATE ON ai.assistant_version
  FOR EACH ROW EXECUTE FUNCTION ai.tg_assistant_version_gate();

-- Agents (DDL-000), DM-15: the tenant's switch-on of an assistant.  The definition (model, prompt,
-- tools, risk tier) moves to the assistant version; the agent names the version it runs.
--   (NEW) -> DRAFT -> APPROVED -> ACTIVE -> SUSPENDED -> ACTIVE;  any state except RETIRED -> RETIRED
-- * every move is a person's act (agents never switch themselves on); APPROVED and re-enabling a
--   SUSPENDED agent need a new approval request (WF-043; re-enable needs two people, D-75 - the
--   request's chain); SUSPENDED needs a reason (one authorised person is enough, FR-D17-017);
-- * ACTIVE needs the assistant version APPROVED (BRL-D17-005); the version changes only while the
--   agent is DRAFT or SUSPENDED (so a new version always passes approval again);
-- * the service identity is an active service identity of the tenant (FR-D17-024, ROLE-26).
-- The key to identity.app_user stays as in DDL-000 until ADR-0020 (DM-20).
ALTER TABLE ai.agent DROP CONSTRAINT agent_status_check;
ALTER TABLE ai.agent
  DROP COLUMN model_ref, DROP COLUMN prompt_version, DROP COLUMN allowed_tools, DROP COLUMN risk_tier,
  ADD COLUMN assistant_code      text NOT NULL,
  ADD COLUMN assistant_version_no integer NOT NULL,
  ADD COLUMN approval_request_id uuid,
  ADD COLUMN status_reason       text,
  ADD COLUMN created_by          uuid,
  ADD COLUMN created_at          timestamptz NOT NULL DEFAULT now(),
  ADD COLUMN updated_at          timestamptz NOT NULL DEFAULT now(),
  ADD COLUMN row_version         integer NOT NULL DEFAULT 1,
  ALTER COLUMN status SET DEFAULT 'DRAFT',
  ADD CONSTRAINT agent_assistant_version_fk FOREIGN KEY (tenant_id, assistant_code, assistant_version_no)
      REFERENCES ai.assistant_version (tenant_id, assistant_code, version_no),
  ADD CONSTRAINT agent_code_ck CHECK (agent_code ~ '^[A-Z][A-Z0-9_]*$'),
  ADD CONSTRAINT agent_approval_ck CHECK (status IN ('DRAFT','RETIRED') OR approval_request_id IS NOT NULL),
  ADD CONSTRAINT agent_reason_ck CHECK (status NOT IN ('SUSPENDED','RETIRED') OR length(btrim(coalesce(status_reason, ''))) > 0);
CREATE UNIQUE INDEX agent_service_user_ux ON ai.agent (tenant_id, service_user_id);
CREATE TRIGGER agent_version BEFORE UPDATE ON ai.agent FOR EACH ROW EXECUTE FUNCTION platform.tg_bump_version();
CREATE TRIGGER agent_a_actor BEFORE INSERT OR UPDATE ON ai.agent
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_person('created_by');
CREATE TRIGGER agent_b_fixed BEFORE UPDATE OR DELETE ON ai.agent
  FOR EACH ROW EXECUTE FUNCTION platform.tg_fixed_except('status', 'status_reason', 'approval_request_id', 'assistant_version_no');
CREATE TRIGGER agent_c_person BEFORE UPDATE ON ai.agent
  FOR EACH ROW EXECUTE FUNCTION platform.tg_human_moves('status', '*');
SELECT pg_temp.make_state_machine('ai', 'agent', 'status', ARRAY['agent_code'], ARRAY['text']);
INSERT INTO ai.agent_transition (from_state, to_state, cause) VALUES
  ('(NEW)','DRAFT','CREATE'),
  ('DRAFT','APPROVED','STATE_CHANGE'),
  ('DRAFT','RETIRED','STATE_CHANGE'),
  ('APPROVED','ACTIVE','STATE_CHANGE'),
  ('APPROVED','RETIRED','STATE_CHANGE'),
  ('ACTIVE','SUSPENDED','STATE_CHANGE'),
  ('ACTIVE','RETIRED','STATE_CHANGE'),
  ('SUSPENDED','ACTIVE','STATE_CHANGE'),
  ('SUSPENDED','RETIRED','STATE_CHANGE');
CREATE OR REPLACE FUNCTION ai.tg_agent_rules() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE v_av text;
BEGIN
  IF TG_OP = 'INSERT' THEN
    IF NOT EXISTS (SELECT 1 FROM identity.app_user u WHERE u.tenant_id = NEW.tenant_id AND u.user_id = NEW.service_user_id
                      AND u.status = 'ACTIVE' AND u.is_service_identity) THEN
      RAISE EXCEPTION 'NOT_A_SERVICE_IDENTITY: agent % needs an active service identity of the tenant (FR-D17-024)', NEW.agent_code
        USING ERRCODE = '23514';
    END IF;
    NEW.approval_request_id := NULL;
    RETURN NEW;
  END IF;
  IF NEW.assistant_version_no <> OLD.assistant_version_no AND OLD.status NOT IN ('DRAFT','SUSPENDED') THEN
    RAISE EXCEPTION 'IMMUTABLE_RECORD: agent % changes its assistant version only while DRAFT or SUSPENDED', OLD.agent_code
      USING ERRCODE = '42501';
  END IF;
  IF NEW.status = OLD.status THEN
    IF (NEW.approval_request_id, NEW.status_reason) IS DISTINCT FROM (OLD.approval_request_id, OLD.status_reason) THEN
      RAISE EXCEPTION 'IMMUTABLE_RECORD: the request and reason of agent % change only with its status', OLD.agent_code
        USING ERRCODE = '42501';
    END IF;
    RETURN NEW;
  END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended('ai.gate|' || NEW.tenant_id::text, 0));   -- see ai.tg_tool_call_gate
  IF (NEW.status = 'APPROVED' OR (NEW.status = 'ACTIVE' AND OLD.status = 'SUSPENDED'))
     AND (NEW.approval_request_id IS NULL OR NEW.approval_request_id IS NOT DISTINCT FROM OLD.approval_request_id) THEN
    RAISE EXCEPTION 'NO_APPROVAL: moving agent % to % needs its own approval request (WF-043)', OLD.agent_code, NEW.status
      USING ERRCODE = '23514';
  END IF;
  IF NEW.status = 'ACTIVE' THEN
    SELECT status INTO v_av FROM ai.assistant_version
     WHERE tenant_id = NEW.tenant_id AND assistant_code = NEW.assistant_code AND version_no = NEW.assistant_version_no FOR SHARE;
    IF v_av IS DISTINCT FROM 'APPROVED' THEN
      RAISE EXCEPTION 'VERSION_NOT_APPROVED: assistant %/% is %', NEW.assistant_code, NEW.assistant_version_no, coalesce(v_av, 'missing')
        USING ERRCODE = '23514';
    END IF;
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER agent_d_rules BEFORE INSERT OR UPDATE ON ai.agent FOR EACH ROW EXECUTE FUNCTION ai.tg_agent_rules();

-- Kill switch (SM; FR-D17-017, D-75): per scope - all AI of the tenant, one agent, or one tool.
--   (NEW) -> ENGAGED -> RELEASED
-- Engaging is one authorised person's act with a reason, effective at once; releasing needs a
-- second person (never the one who engaged) and a WF-043 approval request.  At most one engaged
-- switch per scope and target.  Engaging (like any change of an agent's status) takes the tenant's
-- AI gate lock exclusively, so no session, tool call or proposal being recorded at the same time
-- can slip past it (they take it shared).  An advisory lock, not FOR SHARE: the AI role has no
-- UPDATE on these tables (lesson of Step 16d).
CREATE TABLE ai.kill_switch (
  tenant_id        uuid NOT NULL REFERENCES platform.tenant,
  kill_switch_id   uuid NOT NULL DEFAULT gen_random_uuid(),
  scope            text NOT NULL CHECK (scope IN ('ALL','AGENT','TOOL')),
  agent_code       text,
  tool_name        text,
  state            text NOT NULL DEFAULT 'ENGAGED',
  reason           text NOT NULL CHECK (length(btrim(reason)) > 0),
  engaged_by       uuid,
  engaged_at       timestamptz NOT NULL DEFAULT clock_timestamp(),
  released_by      uuid,
  released_at      timestamptz,
  release_request_id uuid,
  updated_at       timestamptz NOT NULL DEFAULT now(),
  row_version      integer NOT NULL DEFAULT 1,
  PRIMARY KEY (tenant_id, kill_switch_id),
  FOREIGN KEY (tenant_id, agent_code) REFERENCES ai.agent (tenant_id, agent_code),
  CHECK ((scope = 'AGENT') = (agent_code IS NOT NULL)),
  CHECK ((scope = 'TOOL') = (tool_name IS NOT NULL)),
  CHECK ((state = 'RELEASED') = (release_request_id IS NOT NULL))
);
CREATE UNIQUE INDEX kill_switch_one_engaged_ux ON ai.kill_switch (tenant_id, scope, coalesce(agent_code, ''), coalesce(tool_name, ''))
  WHERE state = 'ENGAGED';
CREATE TRIGGER kill_switch_version BEFORE UPDATE ON ai.kill_switch FOR EACH ROW EXECUTE FUNCTION platform.tg_bump_version();
CREATE TRIGGER kill_switch_a_engager BEFORE INSERT OR UPDATE ON ai.kill_switch
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_person('engaged_by');
CREATE TRIGGER kill_switch_b_releaser BEFORE INSERT OR UPDATE ON ai.kill_switch
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_checker('released_by', 'state', 'RELEASED', 'engaged_by', 'released_at');
CREATE TRIGGER kill_switch_c_fixed BEFORE UPDATE OR DELETE ON ai.kill_switch
  FOR EACH ROW EXECUTE FUNCTION platform.tg_fixed_except('state', 'released_by', 'released_at', 'release_request_id');
CREATE OR REPLACE FUNCTION ai.tg_kill_switch_lock() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  PERFORM pg_advisory_xact_lock(hashtextextended('ai.gate|' || NEW.tenant_id::text, 0));
  RETURN NEW;
END $$;
CREATE TRIGGER kill_switch_d_lock BEFORE INSERT ON ai.kill_switch FOR EACH ROW EXECUTE FUNCTION ai.tg_kill_switch_lock();
SELECT pg_temp.make_state_machine('ai', 'kill_switch', 'state', ARRAY['kill_switch_id'], ARRAY['uuid']);
INSERT INTO ai.kill_switch_transition (from_state, to_state, cause) VALUES
  ('(NEW)','ENGAGED','CREATE'),
  ('ENGAGED','RELEASED','STATE_CHANGE');


-- Whether an agent may run now (BRL-D17-005, FR-D17-017; review STEP-16e round 1, finding 3):
-- the agent is ACTIVE, its assistant version is APPROVED, and no engaged kill switch covers all AI,
-- the agent or (when given) the tool.  Takes the tenant's AI gate lock shared, so an engagement, an
-- agent status change, or an assistant or tool version leaving APPROVED, being committed, is waited for.  Used by sessions, messages, tool calls,
-- retrievals and proposals.  Returns the assistant version the agent runs.
CREATE OR REPLACE FUNCTION ai.assert_agent_runs(p_tenant uuid, p_agent text, p_tool text DEFAULT NULL) RETURNS integer
LANGUAGE plpgsql AS $$
DECLARE v_status text; v_ver int; v_av text; v_ks text;
BEGIN
  PERFORM pg_advisory_xact_lock_shared(hashtextextended('ai.gate|' || p_tenant::text, 0));
  SELECT a.status, a.assistant_version_no, v.status INTO v_status, v_ver, v_av
    FROM ai.agent a JOIN ai.assistant_version v ON v.tenant_id = a.tenant_id AND v.assistant_code = a.assistant_code
                                                AND v.version_no = a.assistant_version_no
   WHERE a.tenant_id = p_tenant AND a.agent_code = p_agent;
  IF v_status IS DISTINCT FROM 'ACTIVE' THEN
    RAISE EXCEPTION 'AGENT_NOT_ACTIVE: agent % is %', p_agent, coalesce(v_status, 'missing') USING ERRCODE = '23514';
  END IF;
  IF v_av IS DISTINCT FROM 'APPROVED' THEN
    RAISE EXCEPTION 'VERSION_NOT_APPROVED: agent % runs assistant version % which is %', p_agent, v_ver, v_av USING ERRCODE = '23514';
  END IF;
  SELECT scope INTO v_ks FROM ai.kill_switch k
   WHERE k.tenant_id = p_tenant AND k.state = 'ENGAGED'
     AND (k.scope = 'ALL' OR (k.scope = 'AGENT' AND k.agent_code = p_agent) OR (k.scope = 'TOOL' AND k.tool_name = p_tool))
   LIMIT 1;
  IF v_ks IS NOT NULL THEN
    RAISE EXCEPTION 'KILL_SWITCH_ENGAGED: AI is switched off for scope %', v_ks USING ERRCODE = '42501';
  END IF;
  RETURN v_ver;
END $$;

-- Sessions and messages (LOG; NFR-AUD-017): a session runs one agent on behalf of one user, in the
-- tenant set from the identity (BRL-D17-004); messages are numbered by the database, hashed, and
-- carry personal data only masked unless the user may see it unmasked (FR-D17-026).
CREATE TABLE ai.session (
  tenant_id        uuid NOT NULL REFERENCES platform.tenant,
  session_id       uuid NOT NULL DEFAULT gen_random_uuid(),
  agent_code       text NOT NULL,
  assistant_version_no integer NOT NULL,
  user_id          uuid NOT NULL,                -- on behalf of (ID reference to identity.app_user, M4)
  channel          text NOT NULL CHECK (channel IN ('WORKSPACE','API')),
  started_at       timestamptz NOT NULL DEFAULT clock_timestamp(),
  PRIMARY KEY (tenant_id, session_id),
  FOREIGN KEY (tenant_id, agent_code) REFERENCES ai.agent (tenant_id, agent_code)
);
SELECT pg_temp.make_insert_only('ai.session');
-- A session is opened by the agent's own service identity, on behalf of an active human user of
-- the tenant, only while the agent may run (review STEP-16e round 1, finding 3).  The on-behalf
-- user is read through a column grant (no personal data).
CREATE OR REPLACE FUNCTION ai.tg_session_agent() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  NEW.assistant_version_no := ai.assert_agent_runs(NEW.tenant_id, NEW.agent_code);   -- set by the database
  IF NOT EXISTS (SELECT 1 FROM ai.agent a WHERE a.tenant_id = NEW.tenant_id AND a.agent_code = NEW.agent_code
                    AND a.service_user_id = platform.current_user_id()) THEN
    RAISE EXCEPTION 'NOT_THE_AGENT: a session of agent % is opened only by its own service identity', NEW.agent_code
      USING ERRCODE = '42501';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM identity.app_user u WHERE u.tenant_id = NEW.tenant_id AND u.user_id = NEW.user_id
                    AND u.status = 'ACTIVE' AND NOT u.is_service_identity) THEN
    RAISE EXCEPTION 'NOT_A_PERSON: a session runs on behalf of an active human user of the tenant' USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER session_agent BEFORE INSERT ON ai.session FOR EACH ROW EXECUTE FUNCTION ai.tg_session_agent();
CREATE TABLE ai.message (
  tenant_id        uuid NOT NULL,
  session_id       uuid NOT NULL,
  message_seq      integer NOT NULL CHECK (message_seq > 0),
  role             text NOT NULL CHECK (role IN ('USER','ASSISTANT','TOOL','SYSTEM')),
  content          text NOT NULL,
  content_hash     bytea NOT NULL CHECK (octet_length(content_hash) = 32),
  pii_masked       boolean NOT NULL,
  created_at       timestamptz NOT NULL DEFAULT clock_timestamp(),
  PRIMARY KEY (tenant_id, session_id, message_seq),
  FOREIGN KEY (tenant_id, session_id) REFERENCES ai.session (tenant_id, session_id)
);
SELECT pg_temp.make_insert_only('ai.message');
CREATE OR REPLACE FUNCTION ai.tg_message_seq() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  PERFORM ai.assert_agent_runs(NEW.tenant_id, (SELECT agent_code FROM ai.session WHERE tenant_id = NEW.tenant_id AND session_id = NEW.session_id));
  PERFORM pg_advisory_xact_lock(hashtextextended('ai.message|' || NEW.tenant_id::text || '|' || NEW.session_id::text, 0));
  SELECT coalesce(max(message_seq), 0) + 1 INTO NEW.message_seq FROM ai.message
   WHERE tenant_id = NEW.tenant_id AND session_id = NEW.session_id;
  RETURN NEW;
END $$;
CREATE TRIGGER message_seq BEFORE INSERT ON ai.message FOR EACH ROW EXECUTE FUNCTION ai.tg_message_seq();

-- Tool calls (DDL-000, LOG): now tied to their session and the tool version, with monthly
-- partitions (DA-001 §6.1; the default partition stays for late rows).  A call recorded as OK is
-- refused when the agent is not ACTIVE, the tool is not on its assistant version's list, the tool
-- version is not APPROVED, or a kill switch is engaged for all AI, the agent or the tool
-- (FR-D17-017, BRL-D17-005); DENIED and ERROR calls are always recorded.  The call's agent and
-- user are the session's.  The per-schema outbox of DA-001 (DM-4) waits for ADR-0020.
ALTER TABLE ai.tool_call_log
  ADD COLUMN tool_version_no integer,
  ADD CONSTRAINT tool_call_log_session_fk FOREIGN KEY (tenant_id, session_id) REFERENCES ai.session (tenant_id, session_id),
  ADD CONSTRAINT tool_call_log_tool_fk FOREIGN KEY (tenant_id, tool_name, tool_version_no) REFERENCES ai.tool (tenant_id, tool_name, version_no),
  ADD CONSTRAINT tool_call_log_version_ck CHECK (outcome <> 'OK' OR tool_version_no IS NOT NULL);
DO $$
DECLARE m date;
BEGIN
  FOR m IN SELECT generate_series(date '2026-12-01', date '2027-12-01', interval '1 month')::date LOOP
    EXECUTE format('CREATE TABLE ai.%I PARTITION OF ai.tool_call_log FOR VALUES FROM (%L) TO (%L)',
                   'tool_call_log_' || to_char(m, 'YYYY_MM'), m, (m + interval '1 month')::date);
  END LOOP;
END $$;
CREATE OR REPLACE FUNCTION ai.tg_tool_call_gate() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE v_agent text; v_user uuid; v_tools text[]; v_tool text;
BEGIN
  SELECT s.agent_code, s.user_id INTO v_agent, v_user FROM ai.session s WHERE s.tenant_id = NEW.tenant_id AND s.session_id = NEW.session_id;
  IF (v_agent, v_user) IS DISTINCT FROM (NEW.agent_code, NEW.on_behalf_of_user_id) THEN
    RAISE EXCEPTION 'WRONG_SESSION: a tool call carries its session''s agent and user' USING ERRCODE = '23514';
  END IF;
  IF NEW.outcome <> 'OK' THEN RETURN NEW; END IF;
  PERFORM ai.assert_agent_runs(NEW.tenant_id, NEW.agent_code, NEW.tool_name);
  SELECT v.allowed_tools INTO v_tools
    FROM ai.agent a JOIN ai.assistant_version v ON v.tenant_id = a.tenant_id AND v.assistant_code = a.assistant_code
                                                AND v.version_no = a.assistant_version_no
   WHERE a.tenant_id = NEW.tenant_id AND a.agent_code = NEW.agent_code;
  IF NOT (NEW.tool_name = ANY (v_tools)) THEN
    RAISE EXCEPTION 'TOOL_NOT_ALLOWED: tool % is not on agent %''s list; record the call as DENIED', NEW.tool_name, NEW.agent_code
      USING ERRCODE = '42501';
  END IF;
  SELECT status INTO v_tool FROM ai.tool WHERE tenant_id = NEW.tenant_id AND tool_name = NEW.tool_name AND version_no = NEW.tool_version_no;
  IF v_tool IS DISTINCT FROM 'APPROVED' THEN
    RAISE EXCEPTION 'TOOL_NOT_APPROVED: tool %/% is %', NEW.tool_name, NEW.tool_version_no, coalesce(v_tool, 'missing') USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER tool_call_gate BEFORE INSERT ON ai.tool_call_log FOR EACH ROW EXECUTE FUNCTION ai.tg_tool_call_gate();

-- Retrieval corpus (VR; FR-D17-012, ADR-0008 decision 5): source, version, effective date, URL,
-- extraction time; only APPROVED documents (or, once superseded, labelled as such) are retrieved.
CREATE TABLE ai.corpus_document (
  tenant_id        uuid NOT NULL REFERENCES platform.tenant,
  corpus_document_id uuid NOT NULL,
  version_no       integer NOT NULL CHECK (version_no > 0),
  title            text NOT NULL,
  source           text NOT NULL,
  source_url       text,
  document_id      uuid,                         -- ID reference to documents.document (M4)
  effective_date   date,
  extracted_at     timestamptz NOT NULL,
  is_public_regulatory boolean NOT NULL DEFAULT false,
  content_hash     bytea NOT NULL CHECK (octet_length(content_hash) = 32),
  status           text NOT NULL DEFAULT 'DRAFT',
  maker_user_id    uuid NOT NULL,
  approved_by      uuid,
  approved_at      timestamptz,
  approval_request_id uuid,
  created_at       timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (tenant_id, corpus_document_id, version_no),
  CHECK (source_url IS NOT NULL OR document_id IS NOT NULL)
);
SELECT pg_temp.make_vr_checked('ai', 'corpus_document', ARRAY['corpus_document_id','version_no'], ARRAY['uuid','integer']);

-- Retrieved chunks per answer (LOG, monthly partitions like the tool-call log).
CREATE TABLE ai.retrieval_log (
  tenant_id        uuid NOT NULL,
  retrieved_at     timestamptz NOT NULL DEFAULT clock_timestamp(),
  retrieval_id     uuid NOT NULL DEFAULT gen_random_uuid(),
  session_id       uuid NOT NULL,
  message_seq      integer NOT NULL,
  corpus_document_id uuid NOT NULL,
  corpus_version_no integer NOT NULL,
  chunk_ref        text NOT NULL,
  page_ref         text,
  score            numeric(12,8),
  PRIMARY KEY (tenant_id, retrieved_at, retrieval_id),
  FOREIGN KEY (tenant_id, session_id, message_seq) REFERENCES ai.message (tenant_id, session_id, message_seq),
  FOREIGN KEY (tenant_id, corpus_document_id, corpus_version_no) REFERENCES ai.corpus_document (tenant_id, corpus_document_id, version_no)
) PARTITION BY RANGE (retrieved_at);
CREATE TABLE ai.retrieval_log_default PARTITION OF ai.retrieval_log DEFAULT;
DO $$
DECLARE m date;
BEGIN
  FOR m IN SELECT generate_series(date '2026-12-01', date '2027-12-01', interval '1 month')::date LOOP
    EXECUTE format('CREATE TABLE ai.%I PARTITION OF ai.retrieval_log FOR VALUES FROM (%L) TO (%L)',
                   'retrieval_log_' || to_char(m, 'YYYY_MM'), m, (m + interval '1 month')::date);
  END LOOP;
END $$;
SELECT pg_temp.make_insert_only('ai.retrieval_log');
CREATE OR REPLACE FUNCTION ai.tg_retrieval_corpus() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  PERFORM ai.assert_agent_runs(NEW.tenant_id, (SELECT agent_code FROM ai.session WHERE tenant_id = NEW.tenant_id AND session_id = NEW.session_id));
  -- No lock: an APPROVED version can only become SUPERSEDED, which is also allowed here.
  IF NOT EXISTS (SELECT 1 FROM ai.corpus_document c WHERE c.tenant_id = NEW.tenant_id AND c.corpus_document_id = NEW.corpus_document_id
                    AND c.version_no = NEW.corpus_version_no AND c.status IN ('APPROVED','SUPERSEDED')) THEN
    RAISE EXCEPTION 'CORPUS_NOT_APPROVED: corpus document %/% is not approved for retrieval (FR-D17-012)', NEW.corpus_document_id,
      NEW.corpus_version_no USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER retrieval_log_corpus BEFORE INSERT ON ai.retrieval_log FOR EACH ROW EXECUTE FUNCTION ai.tg_retrieval_corpus();

-- Proposals (DDL-000), FR-D17-016 / -027: each names its target module and workflow, the evidence
-- it rests on and an expiry; it is raised only by the agent's own service identity while the agent
-- is ACTIVE; a person accepts (possibly edited, naming what changed) or rejects it before expiry;
-- EXPIRED only after expiry.  What the AI proposed never changes.
--   (NEW) -> PROPOSED -> ACCEPTED | REJECTED | EXPIRED
ALTER TABLE ai.proposal DROP CONSTRAINT proposal_status_check;
ALTER TABLE ai.proposal
  ADD COLUMN session_id      uuid NOT NULL,
  ADD COLUMN target_workflow text NOT NULL CHECK (target_workflow ~ '^WF-[0-9]{3}$'),
  ADD COLUMN evidence_refs   text[] NOT NULL CHECK (cardinality(evidence_refs) > 0),
  ADD COLUMN expires_at      timestamptz NOT NULL,
  ADD COLUMN created_by      uuid,
  ADD COLUMN decided_at      timestamptz,
  ADD COLUMN decision_note   text,
  ADD COLUMN edited          boolean NOT NULL DEFAULT false,
  ADD COLUMN changed_fields  text[] NOT NULL DEFAULT '{}',
  ADD COLUMN updated_at      timestamptz NOT NULL DEFAULT now(),
  ADD COLUMN row_version     integer NOT NULL DEFAULT 1,
  ADD CONSTRAINT proposal_session_fk FOREIGN KEY (tenant_id, session_id) REFERENCES ai.session (tenant_id, session_id),
  ADD CONSTRAINT proposal_target_module_ck CHECK (target_module ~ '^D[0-9]{2}$'),
  ADD CONSTRAINT proposal_expiry_ck CHECK (expires_at > created_at),
  ADD CONSTRAINT proposal_edited_ck CHECK (edited = (cardinality(changed_fields) > 0)),
  ADD CONSTRAINT proposal_edit_accept_ck CHECK (NOT edited OR status = 'ACCEPTED'),
  ADD CONSTRAINT proposal_reject_note_ck CHECK (status <> 'REJECTED' OR length(btrim(coalesce(decision_note, ''))) > 0);
CREATE TRIGGER proposal_version BEFORE UPDATE ON ai.proposal FOR EACH ROW EXECUTE FUNCTION platform.tg_bump_version();
CREATE TRIGGER proposal_b_decider BEFORE INSERT OR UPDATE ON ai.proposal
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_checker('decided_by', 'status', 'ACCEPTED,REJECTED', '', 'decided_at');
CREATE TRIGGER proposal_c_fixed BEFORE UPDATE OR DELETE ON ai.proposal
  FOR EACH ROW EXECUTE FUNCTION platform.tg_fixed_except('status', 'decided_by', 'decided_at', 'decision_note', 'edited', 'changed_fields');
SELECT pg_temp.make_state_machine('ai', 'proposal', 'status', ARRAY['proposal_id'], ARRAY['uuid']);
INSERT INTO ai.proposal_transition (from_state, to_state, cause) VALUES
  ('(NEW)','PROPOSED','CREATE'),
  ('PROPOSED','ACCEPTED','STATE_CHANGE'),
  ('PROPOSED','REJECTED','STATE_CHANGE'),
  ('PROPOSED','EXPIRED','STATE_CHANGE');
CREATE OR REPLACE FUNCTION ai.tg_proposal_rules() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE v_status text; v_service uuid;
BEGIN
  IF TG_OP = 'INSERT' THEN
    NEW.created_at := clock_timestamp();
    NEW.created_by := platform.current_user_id();
    PERFORM ai.assert_agent_runs(NEW.tenant_id, NEW.agent_code);
    SELECT status, service_user_id INTO v_status, v_service FROM ai.agent
     WHERE tenant_id = NEW.tenant_id AND agent_code = NEW.agent_code;
    IF v_service IS DISTINCT FROM platform.current_user_id() THEN
      RAISE EXCEPTION 'NOT_THE_AGENT: a proposal of agent % is raised only by its own service identity', NEW.agent_code
        USING ERRCODE = '42501';
    END IF;
    IF v_status IS DISTINCT FROM 'ACTIVE' THEN
      RAISE EXCEPTION 'AGENT_NOT_ACTIVE: agent % is %', NEW.agent_code, coalesce(v_status, 'missing') USING ERRCODE = '23514';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM ai.session x WHERE x.tenant_id = NEW.tenant_id AND x.session_id = NEW.session_id
                      AND x.agent_code = NEW.agent_code) THEN
      RAISE EXCEPTION 'WRONG_SESSION: proposal of agent % names a session of another agent', NEW.agent_code USING ERRCODE = '23514';
    END IF;
    RETURN NEW;
  END IF;
  NEW.created_by := OLD.created_by;
  IF NEW.status = OLD.status THEN
    IF (NEW.decision_note, NEW.edited, NEW.changed_fields) IS DISTINCT FROM (OLD.decision_note, OLD.edited, OLD.changed_fields) THEN
      RAISE EXCEPTION 'IMMUTABLE_RECORD: the decision on proposal % is recorded with its status', OLD.proposal_id USING ERRCODE = '42501';
    END IF;
    RETURN NEW;
  END IF;
  IF NEW.status = 'ACCEPTED' AND clock_timestamp() >= OLD.expires_at THEN
    RAISE EXCEPTION 'PROPOSAL_EXPIRED: proposal % expired at %', OLD.proposal_id, OLD.expires_at USING ERRCODE = '23514';
  ELSIF NEW.status = 'EXPIRED' AND clock_timestamp() < OLD.expires_at THEN
    RAISE EXCEPTION 'NOT_EXPIRED: proposal % expires at %', OLD.proposal_id, OLD.expires_at USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER proposal_d_rules BEFORE INSERT OR UPDATE ON ai.proposal FOR EACH ROW EXECUTE FUNCTION ai.tg_proposal_rules();

-- User feedback on answers (IO; FR-D17-022): a rating or an error flag (with the correct source),
-- by the person who read the answer.
CREATE TABLE ai.feedback (
  tenant_id        uuid NOT NULL,
  feedback_id      uuid NOT NULL DEFAULT gen_random_uuid(),
  session_id       uuid NOT NULL,
  message_seq      integer NOT NULL,
  user_id          uuid,
  rating           smallint CHECK (rating BETWEEN 1 AND 5),
  flags_error      boolean NOT NULL DEFAULT false,
  correct_source   text,
  comment          text,
  created_at       timestamptz NOT NULL DEFAULT clock_timestamp(),
  PRIMARY KEY (tenant_id, feedback_id),
  FOREIGN KEY (tenant_id, session_id, message_seq) REFERENCES ai.message (tenant_id, session_id, message_seq),
  CHECK (rating IS NOT NULL OR flags_error)
);
SELECT pg_temp.make_insert_only('ai.feedback');
CREATE TRIGGER feedback_person BEFORE INSERT ON ai.feedback FOR EACH ROW EXECUTE FUNCTION platform.tg_set_person('user_id');

-- Anomalies flagged by an APPROVED model version for a person to review (SM; FR-D17-014, BRL-D17-007):
--   (NEW) -> FLAGGED -> ROUTED -> CONFIRMED | DISMISSED;  FLAGGED -> DISMISSED   [ASSUMPTION — Q102]
-- A flag never blocks, approves or changes a record: it only names the object (ID reference).
-- CONFIRMED / DISMISSED are a person's review with a note.
CREATE TABLE ai.anomaly (
  tenant_id        uuid NOT NULL,
  anomaly_id       uuid NOT NULL DEFAULT gen_random_uuid(),
  model_ref        text NOT NULL,
  model_version_no integer NOT NULL,
  domain_code      text NOT NULL CHECK (domain_code ~ '^D[0-9]{2}$'),
  object_type      text NOT NULL CHECK (object_type ~ '^[a-z_]+\.[a-z_]+$'),
  object_ref       text NOT NULL,
  score            numeric(12,8) NOT NULL,
  reason           text NOT NULL,
  routed_to_queue  text,
  state            text NOT NULL DEFAULT 'FLAGGED',
  review_note      text,
  reviewed_by      uuid,
  reviewed_at      timestamptz,
  flagged_at       timestamptz NOT NULL DEFAULT clock_timestamp(),
  updated_at       timestamptz NOT NULL DEFAULT now(),
  row_version      integer NOT NULL DEFAULT 1,
  PRIMARY KEY (tenant_id, anomaly_id),
  FOREIGN KEY (tenant_id, model_ref, model_version_no) REFERENCES ai.model_registry (tenant_id, model_ref, version_no),
  CHECK (state <> 'ROUTED' OR routed_to_queue IS NOT NULL),
  CHECK ((state IN ('CONFIRMED','DISMISSED')) = (length(btrim(coalesce(review_note, ''))) > 0))
);
CREATE TRIGGER anomaly_version BEFORE UPDATE ON ai.anomaly FOR EACH ROW EXECUTE FUNCTION platform.tg_bump_version();
CREATE TRIGGER anomaly_a_model BEFORE INSERT ON ai.anomaly
  FOR EACH ROW EXECUTE FUNCTION platform.tg_cites_version('ai.model_registry', 'model_ref', 'model_ref', 'model_version_no', 'APPROVED');
CREATE TRIGGER anomaly_b_reviewer BEFORE INSERT OR UPDATE ON ai.anomaly
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_checker('reviewed_by', 'state', 'CONFIRMED,DISMISSED', '', 'reviewed_at');
CREATE TRIGGER anomaly_c_fixed BEFORE UPDATE OR DELETE ON ai.anomaly
  FOR EACH ROW EXECUTE FUNCTION platform.tg_fixed_except('state', 'routed_to_queue', 'review_note', 'reviewed_by', 'reviewed_at');
CREATE TRIGGER anomaly_d_once BEFORE UPDATE ON ai.anomaly
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_once('routed_to_queue', 'review_note');
SELECT pg_temp.make_state_machine('ai', 'anomaly', 'state', ARRAY['anomaly_id'], ARRAY['uuid']);
INSERT INTO ai.anomaly_transition (from_state, to_state, cause) VALUES
  ('(NEW)','FLAGGED','CREATE'),
  ('FLAGGED','ROUTED','STATE_CHANGE'),
  ('FLAGGED','DISMISSED','STATE_CHANGE'),
  ('ROUTED','CONFIRMED','STATE_CHANGE'),
  ('ROUTED','DISMISSED','STATE_CHANGE');

-- Usage and cost counters per day and agent (IO; FR-D17-023): internal controls, not a metered
-- measure (D-26); a later count for the same day is the next version.
CREATE TABLE ai.usage_counter (
  tenant_id        uuid NOT NULL,
  usage_date       date NOT NULL,
  agent_code       text NOT NULL,
  version_no       integer NOT NULL CHECK (version_no > 0),
  request_count    bigint NOT NULL CHECK (request_count >= 0),
  tokens_in        bigint NOT NULL CHECK (tokens_in >= 0),
  tokens_out       bigint NOT NULL CHECK (tokens_out >= 0),
  cost_amount      numeric(24,4) NOT NULL CHECK (cost_amount >= 0),
  currency_code    char(3) NOT NULL REFERENCES master.currency (currency_code),
  counted_through  timestamptz NOT NULL,
  recorded_at      timestamptz NOT NULL DEFAULT clock_timestamp(),
  PRIMARY KEY (tenant_id, usage_date, agent_code, version_no),
  FOREIGN KEY (tenant_id, agent_code) REFERENCES ai.agent (tenant_id, agent_code)
);
SELECT pg_temp.make_insert_only('ai.usage_counter');
CREATE OR REPLACE FUNCTION ai.tg_usage_version() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  PERFORM pg_advisory_xact_lock(hashtextextended('ai.usage_counter|' || NEW.tenant_id::text || '|' || NEW.usage_date::text
                                                 || '|' || NEW.agent_code, 0));
  SELECT coalesce(max(version_no), 0) + 1 INTO NEW.version_no FROM ai.usage_counter
   WHERE tenant_id = NEW.tenant_id AND usage_date = NEW.usage_date AND agent_code = NEW.agent_code;
  RETURN NEW;
END $$;
CREATE TRIGGER usage_counter_version BEFORE INSERT ON ai.usage_counter FOR EACH ROW EXECUTE FUNCTION ai.tg_usage_version();

-- AI inventory snapshots (IO; FR-D17-021, D-64): AMC OS prepares the data, Compliance files it.
CREATE TABLE ai.inventory_snapshot (
  tenant_id        uuid NOT NULL REFERENCES platform.tenant,
  snapshot_id      uuid NOT NULL DEFAULT gen_random_uuid(),
  as_of_date       date NOT NULL,
  system_count     integer NOT NULL CHECK (system_count >= 0),
  document_id      uuid NOT NULL,                -- ID reference to documents.document (M4)
  content_hash     bytea NOT NULL CHECK (octet_length(content_hash) = 32),
  prepared_by      uuid,
  prepared_at      timestamptz NOT NULL DEFAULT clock_timestamp(),
  PRIMARY KEY (tenant_id, snapshot_id)
);
SELECT pg_temp.make_insert_only('ai.inventory_snapshot');
CREATE TRIGGER inventory_snapshot_actor BEFORE INSERT ON ai.inventory_snapshot
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_actor('prepared_by');

-- ---------------------------------------------------------------------
-- 05  Row-level security and grants for every new table
-- ---------------------------------------------------------------------
SELECT platform.apply_tenant_rls();

-- Grant only on tables and views that do not have grants yet (the ones created above), so the
-- revokes made by DDL-000 ... DDL-004 stay in force.
DO $$
DECLARE r record;
BEGIN
  FOR r IN
    SELECT n.nspname AS s, c.relname AS t, c.relkind AS k
      FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
     WHERE c.relkind IN ('r','p','v')
       AND n.nspname IN ('distribution','finance','analytics','ai')
       AND NOT has_table_privilege('amc_readonly', c.oid, 'SELECT')
  LOOP
    EXECUTE format('GRANT SELECT ON %I.%I TO amc_readonly, amc_auditor', r.s, r.t);
    IF r.k <> 'v' THEN
      EXECUTE format('GRANT SELECT, INSERT, UPDATE ON %I.%I TO amc_app', r.s, r.t);
    ELSE
      EXECUTE format('GRANT SELECT ON %I.%I TO amc_app', r.s, r.t);      -- views are read-only
    END IF;
  END LOOP;
END $$;

-- Product-level rows (M3): transition tables are read-only for application roles.
DO $$
DECLARE r record;
BEGIN
  FOR r IN SELECT n.nspname AS s, c.relname AS t FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
            WHERE c.relkind = 'r' AND c.relname LIKE '%\_transition'
              AND n.nspname IN ('distribution','finance','analytics','ai')
  LOOP
    EXECUTE format('REVOKE INSERT, UPDATE ON %I.%I FROM amc_app', r.s, r.t);
  END LOOP;
END $$;

-- Insert-only tables (history, closure, attempt, IO facts, logs and anchors): no UPDATE for the
-- application (the triggers refuse it as well).  Partitions included.
DO $$
DECLARE r record;
BEGIN
  FOR r IN SELECT n.nspname AS s, c.relname AS t FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
            WHERE c.relkind IN ('r','p')
              AND n.nspname IN ('distribution','finance','analytics','ai')
              AND (c.relname LIKE '%\_history' OR c.relname LIKE '%\_closure' OR c.relname LIKE '%\_attempt'
                   OR EXISTS (SELECT 1 FROM pg_trigger g WHERE g.tgrelid = c.oid AND g.tgname IN ('insert_only','tool_call_immutable'))
                   OR (c.relispartition AND EXISTS (SELECT 1 FROM pg_inherits i JOIN pg_trigger g ON g.tgrelid = i.inhparent
                                                     WHERE i.inhrelid = c.oid AND g.tgname IN ('insert_only','tool_call_immutable'))))
  LOOP
    EXECUTE format('REVOKE UPDATE ON %I.%I FROM amc_app', r.s, r.t);
  END LOOP;
END $$;
-- The AI role (DDL-000: INSERT on ai.tool_call_log and ai.proposal) also records sessions, messages
-- and retrievals, and reads the gate state its triggers check (triggers run with the caller's
-- rights until ADR-0020 gives each module its own role).  It reads no other schema here: the
-- proposal and tool-call triggers do not read identity.app_user.
-- The triggers on its tables call platform functions such as platform.current_user_id(), which
-- needs USAGE on the schema (tested: without it the proposal insert is refused); the role gets no
-- table there.  A proposal is a state machine, so its trigger reads the transition list and
-- writes the history row.
GRANT USAGE ON SCHEMA platform TO amc_ai_agent;
-- The session trigger checks that the on-behalf user is an active human: a column grant on the
-- four columns it reads, no personal data (review STEP-16e round 1, finding 3).
GRANT USAGE ON SCHEMA identity TO amc_ai_agent;
GRANT SELECT (tenant_id, user_id, status, is_service_identity) ON identity.app_user TO amc_ai_agent;
GRANT SELECT ON ai.agent, ai.assistant_version, ai.tool, ai.kill_switch, ai.session, ai.message, ai.corpus_document,
                ai.proposal_transition TO amc_ai_agent;
GRANT INSERT ON ai.session, ai.message, ai.retrieval_log, ai.proposal_history TO amc_ai_agent;

-- Version tables keep UPDATE: the bi-temporal triggers close the old row with the caller's rights;
-- platform.tg_bt_guard refuses every other update (as in DDL-001 ... DDL-004).

COMMIT;

-- End of DDL-005.
