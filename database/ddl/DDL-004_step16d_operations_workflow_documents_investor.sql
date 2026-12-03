-- =====================================================================
-- DDL-004  AMC OS - Step 16d DDL additions (status: Draft, WP4 / GOV-006 Step 16, part d)
-- Target: PostgreSQL 16+.  Applied after DDL-000 v0.9, DDL-001, DDL-002 and DDL-003.
-- Tested on PostgreSQL 16.15.
-- Run as a superuser / migration owner:  psql -v ON_ERROR_STOP=1 -f <this file>
--
-- What this file builds (DA-001 v0.8, Draft):
--   00  helpers: copies of the session-local helpers of DDL-002 / DDL-003 that this part uses, and
--       two new shared triggers (platform.tg_fixed_except, platform.tg_human_moves)
--   01  workflow    (DA-001 §4.17) without workflow.actor_ref (DM-20, ADR-0020)
--   02  trading     addition for Step 16d: the OMS copy of an order's approval and the gate that
--                   ties PENDING_APPROVAL -> APPROVED / REJECTED to it (review STEP-16bc round 2,
--                   finding 3; PRD-005 FR-D05-006, BRL-D05-008)
--   03  operations  (DA-001 §4.16) without corporate actions (DM-8, ADR-0020)
--   04  documents   (DA-001 §4.18)
--   05  investor    (DA-001 §4.19) - the RTA mirror (owner decision Q2, D-53, D-55)
--   06  analytics   one reconciliation view: the OMS copies of order approvals against the
--                   Workflow module's requests (EA-003 B2 allows only Reporting to read across)
--   07  row-level security and grants for every new table
--
-- What this file does NOT build, and why:
--   * workflow.actor_ref and the change of the approval SoD trigger to read it (DM-20), the
--     corporate-action tables in operations (DM-8), and every per-schema outbox / inbox /
--     dead-letter / idempotency table (DM-4): ADR-0020 is not accepted.  The SoD trigger keeps
--     reading identity.app_user, as DDL-000 does.
--   * a database check across module schemas (trading reading workflow): EA-003 B2.  The OMS
--     gates on its own copy; the view in 06 finds a copy that does not match.  Owner question Q97.
--   The remaining schemas (distribution, finance, analytics, ai) follow in Step 16e.
--
-- Bi-temporal tables follow rules BT-1..BT-5 of DDL-001 §00 (DA-001 §11) through the shared
-- functions platform.tg_bt_stamp, tg_bt_supersede, tg_bt_guard, tg_bt_closure_stamp, tg_bt_close.
-- No trigger in this file inserts into a version table or sets superseded_at.
--
-- Data: this file reshapes DDL-000 tables (splits the investor into anchor and versions, retires
-- investor_txn.state, adds state machines) without copying rows.  It is for the empty reference
-- database and refuses to run if those tables hold rows.  The data move for a real database is
-- the Alembic migration of Step 18.  The whole file runs in one transaction.
--
-- Every decision here is [DES] unless labelled.  No business rule, rate, threshold, deadline,
-- cut-off or retention period is set as code: values are rows (tenant configuration approved
-- through WF-021).  State lists that no source document fixes are [ASSUMPTION — owner Q99] and
-- live in transition tables, so the owner can change them by migration without touching code.
-- =====================================================================

BEGIN;

DO $$
DECLARE t text; n bigint;
BEGIN
  FOREACH t IN ARRAY ARRAY['workflow.approval_request','workflow.approval_decision','operations.inbound_file',
                           'operations.recon_run','operations.recon_break','investor.investor','investor.folio',
                           'investor.investor_txn','investor.sip_registration','documents.document']
  LOOP
    EXECUTE format('SELECT count(*) FROM %s', t) INTO n;
    IF n > 0 THEN
      RAISE EXCEPTION 'DDL-004 reshapes % but it holds % rows; use the Step 18 migration that moves the data', t, n;
    END IF;
  END LOOP;
END $$;

-- ---------------------------------------------------------------------
-- 00  Helpers
-- ---------------------------------------------------------------------

-- A row whose columns are fixed once written, except the listed ones (state, counters, timestamps
-- the database sets).  Refuses DELETE as well.  BEFORE UPDATE OR DELETE.
-- Arguments: the columns that may change.
CREATE OR REPLACE FUNCTION platform.tg_fixed_except() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE v_free text[] := TG_ARGV[0:TG_NARGS - 1] || ARRAY['updated_at','row_version'];
BEGIN
  IF TG_OP = 'DELETE' THEN
    RAISE EXCEPTION 'IMMUTABLE_RECORD: %.% rows are never deleted', TG_TABLE_SCHEMA, TG_TABLE_NAME USING ERRCODE = '42501';
  END IF;
  IF (to_jsonb(NEW) - v_free) IS DISTINCT FROM (to_jsonb(OLD) - v_free) THEN
    RAISE EXCEPTION 'IMMUTABLE_RECORD: only % of %.% may change', array_to_string(TG_ARGV[0:TG_NARGS - 1], ', '),
      TG_TABLE_SCHEMA, TG_TABLE_NAME USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END $$;
COMMENT ON FUNCTION platform.tg_fixed_except() IS
  'Refuses DELETE and any UPDATE that changes a column other than the listed ones (and updated_at, row_version). DA-001 §11 (Step 16d).';

-- Moves into the listed states are a person's act: the acting user must be an active human user of
-- the tenant (never a service identity: AI never closes, sends or decides, ADR-0008, BRL-D13-008).
-- BEFORE INSERT OR UPDATE.  Arguments: [0] state column, [1] states (comma-separated) or '*' for
-- every move after creation.
CREATE OR REPLACE FUNCTION platform.tg_human_moves() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE v_to text := to_jsonb(NEW) ->> TG_ARGV[0]; v_user uuid := platform.current_user_id();
BEGIN
  IF TG_OP = 'UPDATE' AND v_to IS DISTINCT FROM (to_jsonb(OLD) ->> TG_ARGV[0])
     AND (TG_ARGV[1] = '*' OR v_to = ANY (string_to_array(TG_ARGV[1], ',')))
     AND (v_user IS NULL OR NOT EXISTS (SELECT 1 FROM identity.app_user u
                                         WHERE u.tenant_id = NEW.tenant_id AND u.user_id = v_user
                                           AND u.status = 'ACTIVE' AND NOT u.is_service_identity)) THEN
    RAISE EXCEPTION 'NOT_A_PERSON: the move of %.% to % needs an active human user of the tenant as the acting user',
      TG_TABLE_SCHEMA, TG_TABLE_NAME, v_to USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END $$;
COMMENT ON FUNCTION platform.tg_human_moves() IS
  'Refuses a move into the listed states unless the acting user is an active human of the tenant. DA-001 §11 (Step 16d).';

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

-- ---------------------------------------------------------------------
-- 01  workflow  (Workflow module, D12; DA-001 §4.17, §3.6)
-- ---------------------------------------------------------------------

-- Approval-chain definitions (VR): how many approvers and which approval authority an object type
-- and action need (EA-003 §3.3).  Process workflow definitions are code, not rows (DM-24).
-- The maker is the acting user; the checker (approved_by) the acting human at APPROVED, not the
-- maker; at most one APPROVED version per chain code (a new one is approved in the same step as
-- the old one is superseded).
CREATE TABLE workflow.approval_chain (
  tenant_id          uuid NOT NULL REFERENCES platform.tenant,
  chain_code         text NOT NULL CHECK (chain_code ~ '^[A-Z][A-Z0-9_]*$'),
  version_no         integer NOT NULL CHECK (version_no > 0),
  object_type        text NOT NULL CHECK (object_type ~ '^[a-z_]+\.[a-z_]+$'),
  action             text NOT NULL CHECK (action ~ '^[a-z_]+(\.[a-z_]+)+$'),
  required_approvals smallint NOT NULL CHECK (required_approvals BETWEEN 1 AND 3),
  authority_code     text,                      -- ID reference to identity.approval_authority (M4)
  description        text NOT NULL,
  status             text NOT NULL DEFAULT 'DRAFT',
  maker_user_id      uuid NOT NULL,
  approved_by        uuid,
  approved_at        timestamptz,
  approval_request_id uuid,
  created_at         timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (tenant_id, chain_code, version_no),
  CHECK (status NOT IN ('APPROVED','SUPERSEDED') OR (approval_request_id IS NOT NULL AND approved_by IS NOT NULL)),
  CONSTRAINT approval_chain_one_approved EXCLUDE USING btree (tenant_id WITH =, chain_code WITH =)
    WHERE (status = 'APPROVED') DEFERRABLE INITIALLY DEFERRED
);
SELECT pg_temp.make_vr('workflow', 'approval_chain', ARRAY['chain_code','version_no'], ARRAY['text','integer']);
CREATE TRIGGER vr_x_checker BEFORE INSERT OR UPDATE ON workflow.approval_chain
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_checker('approved_by', 'status', 'APPROVED', 'maker_user_id', 'approved_at');

-- Approval requests (DDL-000), now a state machine (M14):
--   (NEW) -> PENDING -> APPROVED | REJECTED | WITHDRAWN | EXPIRED   [ASSUMPTION — owner Q99]
--   * the maker is the acting user (a typed-in value is ignored, AGENTS.md §2.1 / SOD-01 depend on it);
--   * what is being approved (object, version, action, number of approvers, chain, reason, maker,
--     expiry) never changes; a changed request is a new request;
--   * APPROVED needs at least required_approvals APPROVE decisions and no REJECT, and is refused
--     after expires_at (as are new decisions); REJECTED needs a REJECT decision; WITHDRAWN only by the maker; EXPIRED only after expires_at;
--   * decided_at is set by the database when the request leaves PENDING;
--   * a request that names a chain takes the chain's object type, action and number of approvers,
--     and the chain version must be APPROVED when the request is created;
--   * at most one PENDING and one APPROVED request per object, version and action.
ALTER TABLE workflow.approval_request
  ADD COLUMN chain_code         text,
  ADD COLUMN chain_version_no   integer,
  ADD COLUMN expires_at         timestamptz,
  ADD COLUMN process_workflow_id text,          -- EA-007 §3, DM-24
  ADD CONSTRAINT approval_request_object_type_ck CHECK (object_type ~ '^[a-z_]+\.[a-z_]+$'),
  ADD CONSTRAINT approval_request_reason_ck CHECK (length(btrim(reason)) > 0),
  ADD CONSTRAINT approval_request_decided_ck CHECK ((status = 'PENDING') = (decided_at IS NULL)),
  ADD CONSTRAINT approval_request_chain_ck CHECK ((chain_code IS NULL) = (chain_version_no IS NULL)),
  ADD CONSTRAINT approval_request_chain_fk FOREIGN KEY (tenant_id, chain_code, chain_version_no)
      REFERENCES workflow.approval_chain (tenant_id, chain_code, version_no);
ALTER TABLE workflow.approval_request DROP CONSTRAINT approval_request_status_check;
CREATE UNIQUE INDEX approval_request_one_pending_ux ON workflow.approval_request (tenant_id, object_type, object_id, object_version, action)
  WHERE status = 'PENDING';
CREATE UNIQUE INDEX approval_request_one_approved_ux ON workflow.approval_request (tenant_id, object_type, object_id, object_version, action)
  WHERE status = 'APPROVED';
SELECT pg_temp.make_state_machine('workflow', 'approval_request', 'status', ARRAY['request_id'], ARRAY['uuid']);
INSERT INTO workflow.approval_request_transition (from_state, to_state, cause) VALUES
  ('(NEW)','PENDING','CREATE'),
  ('PENDING','APPROVED','STATE_CHANGE'),
  ('PENDING','REJECTED','STATE_CHANGE'),
  ('PENDING','WITHDRAWN','STATE_CHANGE'),
  ('PENDING','EXPIRED','STATE_CHANGE');
CREATE TRIGGER approval_request_maker BEFORE INSERT OR UPDATE ON workflow.approval_request
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_actor('maker_user_id');
CREATE OR REPLACE FUNCTION workflow.tg_approval_request_rules() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE v_chain workflow.approval_chain%ROWTYPE; n_appr int; n_rej int;
BEGIN
  IF TG_OP = 'DELETE' THEN
    RAISE EXCEPTION 'IMMUTABLE_RECORD: approval requests are never deleted' USING ERRCODE = '42501';
  END IF;
  IF TG_OP = 'INSERT' THEN
    NEW.decided_at := NULL;
    NEW.created_at := clock_timestamp();
    IF NEW.chain_code IS NOT NULL THEN
      SELECT * INTO v_chain FROM workflow.approval_chain
       WHERE tenant_id = NEW.tenant_id AND chain_code = NEW.chain_code AND version_no = NEW.chain_version_no FOR SHARE;
      IF v_chain.status IS DISTINCT FROM 'APPROVED' THEN
        RAISE EXCEPTION 'CHAIN_NOT_APPROVED: approval chain %/% is %', NEW.chain_code, NEW.chain_version_no,
          coalesce(v_chain.status, 'missing') USING ERRCODE = '23514';
      END IF;
      IF (NEW.object_type, NEW.action, NEW.required_approvals) IS DISTINCT FROM
         (v_chain.object_type, v_chain.action, v_chain.required_approvals) THEN
        RAISE EXCEPTION 'CHAIN_MISMATCH: request must take object type %, action % and % approver(s) from chain %/%',
          v_chain.object_type, v_chain.action, v_chain.required_approvals, NEW.chain_code, NEW.chain_version_no
          USING ERRCODE = '23514';
      END IF;
    END IF;
    RETURN NEW;
  END IF;
  IF (to_jsonb(NEW) - ARRAY['status','decided_at']) IS DISTINCT FROM (to_jsonb(OLD) - ARRAY['status','decided_at']) THEN
    RAISE EXCEPTION 'IMMUTABLE_RECORD: what approval request % approves never changes; raise a new request', OLD.request_id
      USING ERRCODE = '42501';
  END IF;
  IF NEW.status = OLD.status THEN
    NEW.decided_at := OLD.decided_at;
    RETURN NEW;
  END IF;
  SELECT count(*) FILTER (WHERE decision = 'APPROVE'), count(*) FILTER (WHERE decision = 'REJECT')
    INTO n_appr, n_rej
    FROM workflow.approval_decision WHERE tenant_id = NEW.tenant_id AND request_id = NEW.request_id;
  IF NEW.status = 'APPROVED' AND NEW.expires_at <= clock_timestamp() THEN
    RAISE EXCEPTION 'REQUEST_EXPIRED: request % expired at %', NEW.request_id, NEW.expires_at USING ERRCODE = '23514';
  ELSIF NEW.status = 'APPROVED' AND (n_appr < NEW.required_approvals OR n_rej > 0) THEN
    RAISE EXCEPTION 'APPROVALS_MISSING: request % has % of % approvals and % rejection(s)', NEW.request_id, n_appr,
      NEW.required_approvals, n_rej USING ERRCODE = '23514';
  ELSIF NEW.status = 'REJECTED' AND n_rej = 0 THEN
    RAISE EXCEPTION 'NO_REJECTION: request % has no REJECT decision', NEW.request_id USING ERRCODE = '23514';
  ELSIF NEW.status = 'WITHDRAWN' AND platform.current_user_id() IS DISTINCT FROM NEW.maker_user_id THEN
    RAISE EXCEPTION 'NOT_THE_MAKER: only the maker withdraws request %', NEW.request_id USING ERRCODE = '42501';
  ELSIF NEW.status = 'EXPIRED' AND (NEW.expires_at IS NULL OR NEW.expires_at > clock_timestamp()) THEN
    RAISE EXCEPTION 'NOT_EXPIRED: request % has no expiry time in the past', NEW.request_id USING ERRCODE = '23514';
  END IF;
  NEW.decided_at := clock_timestamp();
  RETURN NEW;
END $$;
CREATE TRIGGER approval_request_rules BEFORE INSERT OR UPDATE OR DELETE ON workflow.approval_request
  FOR EACH ROW EXECUTE FUNCTION workflow.tg_approval_request_rules();

-- Approval decisions (DDL-000): the approver is the acting user (DDL-000 took a typed-in
-- approver_user_id, so anyone could record a decision in another person's name); decisions are
-- added only while the request is PENDING (the request is read FOR SHARE, so it cannot be decided
-- while the decision is uncommitted); a REJECT needs a comment.  The SoD trigger of DDL-000 now
-- also refuses users who are not ACTIVE and checks a delegation (below).  Trigger names: the actor
-- trigger fires first (BEFORE triggers fire in name order).
ALTER TABLE workflow.approval_decision
  ADD COLUMN on_behalf_of_user_id uuid,
  ADD COLUMN delegation_id        uuid,
  ADD CONSTRAINT approval_decision_reject_comment_ck CHECK (decision <> 'REJECT' OR length(btrim(coalesce(comment, ''))) > 0),
  ADD CONSTRAINT approval_decision_delegation_ck CHECK ((on_behalf_of_user_id IS NULL) = (delegation_id IS NULL));
CREATE TRIGGER approval_a_actor BEFORE INSERT ON workflow.approval_decision
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_actor('approver_user_id');
CREATE TRIGGER approval_b_request_pending BEFORE INSERT ON workflow.approval_decision
  FOR EACH ROW EXECUTE FUNCTION platform.tg_parent_state_guard('workflow.approval_request', 'status', 'PENDING',
                                                               'tenant_id', 'request_id');
CREATE OR REPLACE FUNCTION workflow.tg_check_sod() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE v_maker uuid; v_expires timestamptz;
BEGIN
  NEW.decided_at := clock_timestamp();
  SELECT maker_user_id, expires_at INTO v_maker, v_expires FROM workflow.approval_request
   WHERE tenant_id = NEW.tenant_id AND request_id = NEW.request_id;
  IF v_expires <= NEW.decided_at THEN
    RAISE EXCEPTION 'REQUEST_EXPIRED: request % expired at %', NEW.request_id, v_expires USING ERRCODE = '23514';
  END IF;
  IF v_maker = NEW.approver_user_id OR v_maker = NEW.on_behalf_of_user_id THEN
    RAISE EXCEPTION 'SOD_VIOLATION: maker cannot approve own request' USING ERRCODE = '42501';
  END IF;
  -- AI never approves (AGENTS.md §2.1): service, unknown or inactive identities cannot decide.
  IF NOT EXISTS (SELECT 1 FROM identity.app_user u
                  WHERE u.tenant_id = NEW.tenant_id AND u.user_id = NEW.approver_user_id
                    AND u.status = 'ACTIVE' AND NOT u.is_service_identity) THEN
    RAISE EXCEPTION 'SOD_VIOLATION: service, unknown or inactive identity cannot approve' USING ERRCODE = '42501';
  END IF;
  -- Deciding for someone else needs a delegation from that person to the approver for this action,
  -- with a current version valid today (India business date).
  IF NEW.delegation_id IS NOT NULL AND NOT EXISTS (
       SELECT 1 FROM workflow.delegation d
         JOIN workflow.approval_request r ON r.tenant_id = d.tenant_id AND r.request_id = NEW.request_id
         JOIN workflow.delegation_version v ON v.tenant_id = d.tenant_id AND v.delegation_id = d.delegation_id
        WHERE d.tenant_id = NEW.tenant_id AND d.delegation_id = NEW.delegation_id
          AND d.delegator_user_id = NEW.on_behalf_of_user_id AND d.delegate_user_id = NEW.approver_user_id
          AND d.action = r.action
          AND v.superseded_at IS NULL AND v.valid_period @> platform.today_ist()) THEN
    RAISE EXCEPTION 'NO_DELEGATION: no delegation in force from % to % for this action', NEW.on_behalf_of_user_id,
      NEW.approver_user_id USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END $$;
DROP TRIGGER approval_sod ON workflow.approval_decision;
CREATE TRIGGER approval_c_sod BEFORE INSERT ON workflow.approval_decision
  FOR EACH ROW EXECUTE FUNCTION workflow.tg_check_sod();
-- One decision per person per request, whether they decide for themselves or for a delegator.
CREATE UNIQUE INDEX approval_decision_principal_ux ON workflow.approval_decision
  (tenant_id, request_id, coalesce(on_behalf_of_user_id, approver_user_id));

-- Time-limited delegation of approval rights (BT, §3.1 rule 1).  The anchor fixes who delegates
-- what to whom; versions give the period, always with an end date, and the approval.  The
-- delegator is the acting user; both people are active humans and different (AI never approves).
-- Ending early is an END row in delegation_version_closure (BT-3).
CREATE TABLE workflow.delegation (
  tenant_id          uuid NOT NULL REFERENCES platform.tenant,
  delegation_id      uuid NOT NULL DEFAULT gen_random_uuid(),
  delegator_user_id  uuid NOT NULL,
  delegate_user_id   uuid NOT NULL,
  action             text NOT NULL CHECK (action ~ '^[a-z_]+(\.[a-z_]+)+$'),
  created_at         timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (tenant_id, delegation_id),
  CHECK (delegator_user_id <> delegate_user_id)
);
SELECT pg_temp.make_insert_only('workflow.delegation');
CREATE TRIGGER delegation_a_actor BEFORE INSERT ON workflow.delegation
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_actor('delegator_user_id');
CREATE OR REPLACE FUNCTION workflow.tg_delegation_people() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  IF (SELECT count(*) FROM identity.app_user u
       WHERE u.tenant_id = NEW.tenant_id AND u.user_id IN (NEW.delegator_user_id, NEW.delegate_user_id)
         AND u.status = 'ACTIVE' AND NOT u.is_service_identity) <> 2 THEN
    RAISE EXCEPTION 'BAD_DELEGATION: delegator and delegate must be two active human users of the tenant'
      USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER delegation_b_people BEFORE INSERT ON workflow.delegation
  FOR EACH ROW EXECUTE FUNCTION workflow.tg_delegation_people();
CREATE TABLE workflow.delegation_version (
  tenant_id          uuid NOT NULL,
  delegation_id      uuid NOT NULL,
  valid_period       daterange NOT NULL CHECK (NOT isempty(valid_period) AND lower(valid_period) IS NOT NULL
                                               AND upper(valid_period) IS NOT NULL),
  recorded_at        timestamptz NOT NULL DEFAULT clock_timestamp(),
  superseded_at      timestamptz,
  reason             text NOT NULL CHECK (length(btrim(reason)) > 0),
  approval_request_id uuid NOT NULL,
  PRIMARY KEY (tenant_id, delegation_id, valid_period, recorded_at),
  FOREIGN KEY (tenant_id, delegation_id) REFERENCES workflow.delegation (tenant_id, delegation_id),
  EXCLUDE USING gist (tenant_id WITH =, delegation_id WITH =, valid_period WITH &&)
    WHERE (superseded_at IS NULL) DEFERRABLE INITIALLY DEFERRED
);
SELECT pg_temp.make_bitemporal('workflow.delegation_version', ARRAY['tenant_id','delegation_id']);

-- Human tasks and inbox items, including human-task channels (DA-001 §3.5).
--   (NEW) -> OPEN -> CLAIMED -> DONE; CLAIMED -> OPEN (cause RELEASE); OPEN | CLAIMED -> CANCELLED
--   [ASSUMPTION — owner Q99].  A task is claimed by the acting user and done only by the person who
--   holds it, an active human (AI never completes a human task); DONE needs an outcome.  What the
--   task is about never changes; escalation only goes up.
CREATE TABLE workflow.task (
  tenant_id          uuid NOT NULL REFERENCES platform.tenant,
  task_id            uuid NOT NULL DEFAULT gen_random_uuid(),
  task_type          text NOT NULL CHECK (task_type ~ '^[A-Z][A-Z0-9_]*$'),
  title              text NOT NULL,
  object_type        text CHECK (object_type ~ '^[a-z_]+\.[a-z_]+$'),
  object_id          uuid,
  channel_code       text,                      -- human-task channel (scheme set-up, ISIN request, SEBI filing ...)
  assigned_role      text,
  assignee_user_id   uuid,
  due_at             timestamptz,
  escalation_level   smallint NOT NULL DEFAULT 0 CHECK (escalation_level >= 0),
  state              text NOT NULL DEFAULT 'OPEN',
  outcome            text,
  completed_by       uuid,
  completed_at       timestamptz,
  process_workflow_id text,
  created_at         timestamptz NOT NULL DEFAULT now(),
  created_by         uuid,
  updated_at         timestamptz NOT NULL DEFAULT now(),
  row_version        integer NOT NULL DEFAULT 1,
  PRIMARY KEY (tenant_id, task_id),
  CHECK ((object_type IS NULL) = (object_id IS NULL)),
  CHECK (state <> 'CLAIMED' OR assignee_user_id IS NOT NULL),
  CHECK ((state = 'DONE') = (completed_by IS NOT NULL)),
  CHECK (state <> 'DONE' OR length(btrim(coalesce(outcome, ''))) > 0)
);
CREATE TRIGGER task_version BEFORE UPDATE ON workflow.task FOR EACH ROW EXECUTE FUNCTION platform.tg_bump_version();
CREATE TRIGGER task_a_actor BEFORE INSERT OR UPDATE ON workflow.task FOR EACH ROW EXECUTE FUNCTION platform.tg_set_actor('created_by');
CREATE TRIGGER task_b_checker BEFORE INSERT OR UPDATE ON workflow.task
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_checker('completed_by', 'state', 'DONE', '', 'completed_at');
SELECT pg_temp.make_state_machine('workflow', 'task', 'state', ARRAY['task_id'], ARRAY['uuid']);
INSERT INTO workflow.task_transition (from_state, to_state, cause) VALUES
  ('(NEW)','OPEN','CREATE'),
  ('OPEN','CLAIMED','STATE_CHANGE'),
  ('CLAIMED','OPEN','RELEASE'),
  ('CLAIMED','DONE','STATE_CHANGE'),
  ('OPEN','CANCELLED','STATE_CHANGE'),
  ('CLAIMED','CANCELLED','STATE_CHANGE');
CREATE OR REPLACE FUNCTION workflow.tg_task_rules() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  IF TG_OP = 'DELETE' THEN
    RAISE EXCEPTION 'IMMUTABLE_RECORD: tasks are never deleted' USING ERRCODE = '42501';
  END IF;
  IF TG_OP = 'INSERT' THEN
    IF NEW.state = 'OPEN' THEN NEW.assignee_user_id := NULL; END IF;
    RETURN NEW;
  END IF;
  IF (NEW.task_type, NEW.object_type, NEW.object_id, NEW.channel_code, NEW.process_workflow_id, NEW.created_at)
     IS DISTINCT FROM (OLD.task_type, OLD.object_type, OLD.object_id, OLD.channel_code, OLD.process_workflow_id, OLD.created_at) THEN
    RAISE EXCEPTION 'IMMUTABLE_RECORD: what task % is about never changes', OLD.task_id USING ERRCODE = '42501';
  END IF;
  IF OLD.state IN ('DONE','CANCELLED') THEN
    RAISE EXCEPTION 'IMMUTABLE_RECORD: task % is %', OLD.task_id, OLD.state USING ERRCODE = '42501';
  END IF;
  IF NEW.escalation_level < OLD.escalation_level THEN
    RAISE EXCEPTION 'ILLEGAL_CHANGE: escalation of task % only goes up', OLD.task_id USING ERRCODE = '23514';
  END IF;
  IF NEW.state = 'CLAIMED' AND OLD.state = 'OPEN' THEN
    NEW.assignee_user_id := platform.current_user_id();     -- a person claims a task for themselves
  ELSIF NEW.state = 'OPEN' AND OLD.state = 'CLAIMED' THEN
    NEW.assignee_user_id := NULL;
  ELSIF NEW.assignee_user_id IS DISTINCT FROM OLD.assignee_user_id AND OLD.state = 'CLAIMED' THEN
    RAISE EXCEPTION 'ILLEGAL_CHANGE: release task % before it is given to someone else', OLD.task_id USING ERRCODE = '23514';
  END IF;
  IF NEW.state = 'DONE' AND platform.current_user_id() IS DISTINCT FROM OLD.assignee_user_id THEN
    RAISE EXCEPTION 'NOT_THE_ASSIGNEE: only the person who holds task % completes it', OLD.task_id USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER task_c_rules BEFORE INSERT OR UPDATE OR DELETE ON workflow.task
  FOR EACH ROW EXECUTE FUNCTION workflow.tg_task_rules();

-- ---------------------------------------------------------------------
-- 02  trading - addition of Step 16d (OMS module, D05)
-- ---------------------------------------------------------------------
-- The OMS's own copy of the approval of an order version (PRD-005 CAP-D05-003, FR-D05-006,
-- BRL-D05-008).  Two bases:
--   * APPROVAL_REQUEST: the Workflow module's request for object type 'trading.order', the order
--     and its version, with its outcome (APPROVED or REJECTED) - ID references (M4);
--   * WITHIN_AUTHORITY: FR-D05-006 "auto-approve within the fund manager's authority"; recorded by
--     the order's owner (D-80) and naming the configuration version whose approval matrix put the
--     order within that authority (BRL-D05-008).  Whether the order really is within the matrix is
--     the application's check; the database records who claimed it under which configuration
--     [ASSUMPTION — owner Q100].
-- Insert-only; at most one APPROVED and one REJECTED copy per order version.  recorded_by is the
-- acting user.  A copy that differs from the Workflow module's record is found by the view in 06.
CREATE TABLE trading.approval_ref (
  tenant_id       uuid NOT NULL,
  approval_ref_id uuid NOT NULL DEFAULT gen_random_uuid(),
  order_id        uuid NOT NULL,
  order_version   integer NOT NULL,
  basis           text NOT NULL CHECK (basis IN ('APPROVAL_REQUEST','WITHIN_AUTHORITY')),
  request_id      uuid,                         -- ID reference to workflow.approval_request (M4)
  config_version_id uuid,                       -- ID reference to platform.config_version (M4)
  decision        text NOT NULL CHECK (decision IN ('APPROVED','REJECTED')),
  decided_at      timestamptz NOT NULL,
  recorded_at     timestamptz NOT NULL DEFAULT clock_timestamp(),
  recorded_by     uuid,
  PRIMARY KEY (tenant_id, approval_ref_id),
  FOREIGN KEY (tenant_id, order_id, order_version) REFERENCES trading.order_version (tenant_id, order_id, order_version),
  CHECK ((basis = 'APPROVAL_REQUEST') = (request_id IS NOT NULL)),
  CHECK ((basis = 'WITHIN_AUTHORITY') = (config_version_id IS NOT NULL)),
  CHECK (basis = 'APPROVAL_REQUEST' OR decision = 'APPROVED')
);
CREATE UNIQUE INDEX approval_ref_one_ux ON trading.approval_ref (tenant_id, order_id, order_version, decision);
SELECT pg_temp.make_insert_only('trading.approval_ref');
CREATE TRIGGER approval_ref_a_actor BEFORE INSERT ON trading.approval_ref
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_actor('recorded_by');
CREATE OR REPLACE FUNCTION trading.tg_approval_ref_rules() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  IF NEW.basis = 'WITHIN_AUTHORITY' THEN
    NEW.decided_at := clock_timestamp();     -- the owner's own decision: its time is set by the database
  END IF;
  IF NEW.basis = 'WITHIN_AUTHORITY' AND NOT EXISTS (
       SELECT 1 FROM trading.order o
        WHERE o.tenant_id = NEW.tenant_id AND o.order_id = NEW.order_id AND o.owner_user_id = NEW.recorded_by) THEN
    RAISE EXCEPTION 'NOT_ORDER_FUND_MANAGER: only the order''s owner records an approval within their own authority (FR-D05-006)'
      USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER approval_ref_b_rules BEFORE INSERT ON trading.approval_ref
  FOR EACH ROW EXECUTE FUNCTION trading.tg_approval_ref_rules();

-- CAP-D05-003: PENDING_APPROVAL -> APPROVED needs an APPROVED copy for the order's CURRENT version,
-- PENDING_APPROVAL -> REJECTED a REJECTED copy (so an approval of v1 never covers v2).  Who moves
-- the order is checked by trading.tg_order_owner (an acting user; never a service identity for
-- APPROVED).  Named so it fires after the other order triggers.
CREATE OR REPLACE FUNCTION trading.tg_order_approval_gate() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  IF OLD.state = 'PENDING_APPROVAL' AND NEW.state IN ('APPROVED','REJECTED') AND NOT EXISTS (
       SELECT 1 FROM trading.approval_ref a
        WHERE a.tenant_id = NEW.tenant_id AND a.order_id = NEW.order_id AND a.order_version = NEW.order_version
          AND a.decision = NEW.state) THEN
    RAISE EXCEPTION 'NO_ORDER_APPROVAL: order % version % has no % approval record (CAP-D05-003)', NEW.order_id,
      NEW.order_version, NEW.state USING ERRCODE = '23514';
  END IF;
  -- A rejection is a decision too: never by a service identity or with no acting user (AGENTS.md §2.1;
  -- trading.tg_order_owner already refuses them for APPROVED).
  IF OLD.state = 'PENDING_APPROVAL' AND NEW.state = 'REJECTED' AND NOT EXISTS (
       SELECT 1 FROM identity.app_user u WHERE u.tenant_id = NEW.tenant_id AND u.user_id = platform.current_user_id()
                                           AND u.status = 'ACTIVE' AND NOT u.is_service_identity) THEN
    RAISE EXCEPTION 'NOT_ORDER_FUND_MANAGER: only a person rejects order % (AGENTS.md §2.1)', NEW.order_id USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER order_y_approval_gate BEFORE UPDATE ON trading.order
  FOR EACH ROW EXECUTE FUNCTION trading.tg_order_approval_gate();

-- ---------------------------------------------------------------------
-- 03  operations  (Operations module, D12; DA-001 §4.16) - corporate actions wait for ADR-0020 (DM-8)
-- ---------------------------------------------------------------------
SELECT pg_temp.make_load_run('operations');

-- Connection register (BT, §3.1 rule 1; INT-001 §2, OUT3).  The anchor fixes the provider, channel
-- and owning module; versions hold the settings, each with its approval.  credentials_ref names a
-- secret in the secret store, never the secret itself (INT-001 I4).  Provider interfaces are
-- "Confirm with <provider>" (INT-002 ... INT-018); nothing here names one.
CREATE TABLE operations.connection (
  tenant_id       uuid NOT NULL REFERENCES platform.tenant,
  connection_id   uuid NOT NULL DEFAULT gen_random_uuid(),
  provider_code   text NOT NULL CHECK (provider_code ~ '^[A-Z][A-Z0-9_]*$'),
  channel         text NOT NULL CHECK (channel IN ('SFTP','API','MESSAGE_QUEUE','FIX','EMAIL','PORTAL','HUMAN_TASK')),
  owning_module   text NOT NULL CHECK (owning_module ~ '^D[0-9]{2}$'),
  direction       text NOT NULL CHECK (direction IN ('INBOUND','OUTBOUND','BOTH')),
  created_at      timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (tenant_id, connection_id),
  UNIQUE (tenant_id, provider_code, channel, owning_module, direction)
);
SELECT pg_temp.make_insert_only('operations.connection');
CREATE TABLE operations.connection_version (
  tenant_id        uuid NOT NULL,
  connection_id    uuid NOT NULL,
  valid_period     daterange NOT NULL CHECK (NOT isempty(valid_period) AND lower(valid_period) IS NOT NULL),
  recorded_at      timestamptz NOT NULL DEFAULT clock_timestamp(),
  superseded_at    timestamptz,
  endpoint_ref     text NOT NULL,
  credentials_ref  text CHECK (credentials_ref ~ '^secret://'),
  ack_time_limit   interval CHECK (ack_time_limit > interval '0'),   -- OUT3; value is configuration
  status           text NOT NULL CHECK (status IN ('ACTIVE','SUSPENDED')),
  approval_request_id uuid NOT NULL,
  PRIMARY KEY (tenant_id, connection_id, valid_period, recorded_at),
  FOREIGN KEY (tenant_id, connection_id) REFERENCES operations.connection (tenant_id, connection_id),
  EXCLUDE USING gist (tenant_id WITH =, connection_id WITH =, valid_period WITH &&)
    WHERE (superseded_at IS NULL) DEFERRABLE INITIALLY DEFERRED
);
SELECT pg_temp.make_bitemporal('operations.connection_version', ARRAY['tenant_id','connection_id']);

-- Inbound file register (DDL-000; §3.3, BRL-D12-001, BRL-D12-002).  The raw file's identity
-- (sender, type, date, object key, hash, receipt time, connection, control totals) never changes;
-- parse_status is a state machine with LOADED added (§3.3):
--   (NEW) -> RECEIVED -> PARSED -> LOADED; RECEIVED -> QUARANTINED | DUPLICATE; PARSED -> QUARANTINED
--   [ASSUMPTION — owner Q99: a quarantined file is not re-parsed; a corrected file is a new file].
-- LOADED needs every load registered for the file (operations.file_load) finished and at least one.
ALTER TABLE operations.inbound_file
  ADD COLUMN connection_id   uuid,                 -- ID reference to operations.connection (M4); DA-001 §4.16 "C"
  ADD COLUMN record_count    integer CHECK (record_count >= 0),
  ADD COLUMN control_amount  numeric(24,4),
  ADD COLUMN control_units   numeric(24,6),
  ADD COLUMN status_reason   text,
  ADD COLUMN updated_at      timestamptz NOT NULL DEFAULT now(),
  ADD COLUMN row_version     integer NOT NULL DEFAULT 1,
  ADD CONSTRAINT inbound_file_sha256_ck CHECK (octet_length(sha256) = 32),
  ADD CONSTRAINT inbound_file_quarantine_ck CHECK (parse_status NOT IN ('QUARANTINED','DUPLICATE') OR status_reason IS NOT NULL);
ALTER TABLE operations.inbound_file DROP CONSTRAINT inbound_file_parse_status_check;
CREATE TRIGGER inbound_file_version BEFORE UPDATE ON operations.inbound_file FOR EACH ROW EXECUTE FUNCTION platform.tg_bump_version();
CREATE TRIGGER inbound_file_fixed BEFORE UPDATE OR DELETE ON operations.inbound_file
  FOR EACH ROW EXECUTE FUNCTION platform.tg_fixed_except('parse_status', 'status_reason');
SELECT pg_temp.make_state_machine('operations', 'inbound_file', 'parse_status', ARRAY['file_id'], ARRAY['uuid']);
INSERT INTO operations.inbound_file_transition (from_state, to_state, cause) VALUES
  ('(NEW)','RECEIVED','CREATE'),
  ('RECEIVED','PARSED','STATE_CHANGE'),
  ('RECEIVED','QUARANTINED','STATE_CHANGE'),
  ('RECEIVED','DUPLICATE','STATE_CHANGE'),
  ('PARSED','QUARANTINED','STATE_CHANGE'),
  ('PARSED','LOADED','STATE_CHANGE');
-- Which modules are loading a file (review STEP-16d round 1, finding 2).  Every module that loads
-- rows from an inbound file (DA-001 §3.3: master, product, execution, settlement, compliance,
-- accounting, valuation, nav, operations, investor, ...) registers its load here through the
-- Operations module's interface when it starts and records the end when its own load run finishes,
-- so the file register never reads another module's load_run table (EA-003 B2).  A load is
-- registered only while the file is PARSED (the file row is read FOR SHARE, so the move to LOADED
-- waits for it); module and load run never change; STARTED -> FINISHED | FAILED.  Whether the
-- module's own load run really finished is the module's record; a difference is found by
-- reconciliation, not by this table [DES].
CREATE TABLE operations.file_load (
  tenant_id        uuid NOT NULL,
  file_id          uuid NOT NULL,
  module_code      text NOT NULL CHECK (module_code ~ '^D[0-9]{2}$'),
  load_run_ref     uuid NOT NULL,                -- ID reference to <module schema>.load_run (M4)
  state            text NOT NULL DEFAULT 'STARTED',
  registered_by    uuid,
  registered_at    timestamptz NOT NULL DEFAULT clock_timestamp(),
  finished_at      timestamptz,
  updated_at       timestamptz NOT NULL DEFAULT now(),
  row_version      integer NOT NULL DEFAULT 1,
  PRIMARY KEY (tenant_id, file_id, module_code, load_run_ref),
  FOREIGN KEY (tenant_id, file_id) REFERENCES operations.inbound_file (tenant_id, file_id),
  CHECK ((state = 'STARTED') = (finished_at IS NULL))
);
CREATE TRIGGER file_load_version BEFORE UPDATE ON operations.file_load FOR EACH ROW EXECUTE FUNCTION platform.tg_bump_version();
CREATE TRIGGER file_load_a_actor BEFORE INSERT OR UPDATE ON operations.file_load
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_actor('registered_by');
CREATE TRIGGER file_load_b_fixed BEFORE UPDATE OR DELETE ON operations.file_load
  FOR EACH ROW EXECUTE FUNCTION platform.tg_fixed_except('state', 'finished_at');
CREATE TRIGGER file_load_c_parsed BEFORE INSERT ON operations.file_load
  FOR EACH ROW EXECUTE FUNCTION platform.tg_parent_state_guard('operations.inbound_file', 'parse_status', 'PARSED', 'tenant_id', 'file_id');
SELECT pg_temp.make_state_machine('operations', 'file_load', 'state', ARRAY['file_id','module_code','load_run_ref'], ARRAY['uuid','text','uuid']);
INSERT INTO operations.file_load_transition (from_state, to_state, cause) VALUES
  ('(NEW)','STARTED','CREATE'),
  ('STARTED','FINISHED','STATE_CHANGE'),
  ('STARTED','FAILED','STATE_CHANGE');
CREATE OR REPLACE FUNCTION operations.tg_file_load_finished() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  -- Only the identity that registered a load ends it (review STEP-16d round 2, finding 2).
  IF NEW.state <> OLD.state AND platform.current_user_id() IS DISTINCT FROM OLD.registered_by THEN
    RAISE EXCEPTION 'NOT_THE_LOADER: only the identity that registered this load of file % ends it', OLD.file_id USING ERRCODE = '42501';
  END IF;
  IF NEW.state <> OLD.state THEN NEW.finished_at := clock_timestamp(); ELSE NEW.finished_at := OLD.finished_at; END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER file_load_d_finished BEFORE UPDATE ON operations.file_load
  FOR EACH ROW EXECUTE FUNCTION operations.tg_file_load_finished();

-- LOADED needs at least one FINISHED load of the file and none STARTED or FAILED (§3.3: "every load
-- run from the file has finished"); a file with a failed load is not LOADED - it is re-loaded by a
-- new registration of the module, or QUARANTINED [ASSUMPTION — owner Q99].
CREATE OR REPLACE FUNCTION operations.tg_inbound_file_loaded() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE v_open int; v_done int;
BEGIN
  IF NEW.parse_status = 'LOADED' AND OLD.parse_status <> 'LOADED' THEN
    SELECT count(*) FILTER (WHERE state <> 'FINISHED'), count(*) FILTER (WHERE state = 'FINISHED') INTO v_open, v_done
      FROM operations.file_load WHERE tenant_id = NEW.tenant_id AND file_id = NEW.file_id;
    IF v_open > 0 OR v_done = 0 THEN
      RAISE EXCEPTION 'LOAD_NOT_FINISHED: file % has % running or failed and % finished load(s)', NEW.file_id, v_open, v_done
        USING ERRCODE = '23514';
    END IF;
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER inbound_file_loaded BEFORE UPDATE ON operations.inbound_file
  FOR EACH ROW EXECUTE FUNCTION operations.tg_inbound_file_loaded();

-- Outbound file register (IO; PRD-012 §10): what was sent, to whom, its checksum and the
-- instruction that owns it (ID reference, M4).  Recorded by the acting user (a person or the
-- module's sender worker).
CREATE TABLE operations.outbound_file (
  tenant_id        uuid NOT NULL REFERENCES platform.tenant,
  outbound_file_id uuid NOT NULL DEFAULT gen_random_uuid(),
  connection_id    uuid NOT NULL,
  recipient        text NOT NULL,
  file_type        text NOT NULL,
  business_date    date NOT NULL,
  object_key       text NOT NULL,
  sha256           bytea NOT NULL CHECK (octet_length(sha256) = 32),
  instruction_type text NOT NULL CHECK (instruction_type ~ '^[a-z_]+\.[a-z_]+$'),
  instruction_id   uuid NOT NULL,
  created_at       timestamptz NOT NULL DEFAULT clock_timestamp(),
  created_by       uuid,
  PRIMARY KEY (tenant_id, outbound_file_id),
  UNIQUE (tenant_id, recipient, business_date, sha256),
  FOREIGN KEY (tenant_id, connection_id) REFERENCES operations.connection (tenant_id, connection_id)
);
SELECT pg_temp.make_insert_only('operations.outbound_file');
CREATE TRIGGER outbound_file_actor BEFORE INSERT ON operations.outbound_file
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_actor('created_by');

-- Expected-file schedule (BT, §3.1 rule 1; PRD-012 §10, WF-036): which file from which connection,
-- in which time window (India time), on which calendar's business days, and whether it is critical
-- for the day close.  Windows and critical flags are configuration (BRL-D12-009); no values shipped.
CREATE TABLE operations.expected_file (
  tenant_id        uuid NOT NULL REFERENCES platform.tenant,
  expected_file_id uuid NOT NULL DEFAULT gen_random_uuid(),
  connection_id    uuid NOT NULL,
  file_type        text NOT NULL,
  created_at       timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (tenant_id, expected_file_id),
  UNIQUE (tenant_id, connection_id, file_type),
  FOREIGN KEY (tenant_id, connection_id) REFERENCES operations.connection (tenant_id, connection_id)
);
SELECT pg_temp.make_insert_only('operations.expected_file');
CREATE TABLE operations.expected_file_version (
  tenant_id        uuid NOT NULL,
  expected_file_id uuid NOT NULL,
  valid_period     daterange NOT NULL CHECK (NOT isempty(valid_period) AND lower(valid_period) IS NOT NULL),
  recorded_at      timestamptz NOT NULL DEFAULT clock_timestamp(),
  superseded_at    timestamptz,
  calendar_code    text NOT NULL,               -- platform.business_calendar (D01); D12 keeps no holiday list (BRL-D12-008)
  window_start     time NOT NULL,
  window_end       time NOT NULL,
  is_critical      boolean NOT NULL,
  owner_department text NOT NULL CHECK (owner_department ~ '^DEP-[0-9]{2}$'),
  approval_request_id uuid NOT NULL,
  PRIMARY KEY (tenant_id, expected_file_id, valid_period, recorded_at),
  FOREIGN KEY (tenant_id, expected_file_id) REFERENCES operations.expected_file (tenant_id, expected_file_id),
  CHECK (window_end > window_start),
  EXCLUDE USING gist (tenant_id WITH =, expected_file_id WITH =, valid_period WITH &&)
    WHERE (superseded_at IS NULL) DEFERRABLE INITIALLY DEFERRED
);
SELECT pg_temp.make_bitemporal('operations.expected_file_version', ARRAY['tenant_id','expected_file_id']);

-- For each business date, what was observed about each expected file (IO).  A later observation is
-- a new row with the next observation number (for example MISSING at the window end, then LATE
-- when the file arrives); DA-001 §4.16's key gets observation_no (§11).  ARRIVED and LATE name the
-- inbound file, which must be of the expected type.
CREATE TABLE operations.expected_file_status (
  tenant_id        uuid NOT NULL,
  business_date    date NOT NULL,
  expected_file_id uuid NOT NULL,
  observation_no   integer NOT NULL CHECK (observation_no > 0),
  status           text NOT NULL CHECK (status IN ('ARRIVED','LATE','MISSING')),
  inbound_file_id  uuid,
  observed_at      timestamptz NOT NULL DEFAULT clock_timestamp(),
  PRIMARY KEY (tenant_id, business_date, expected_file_id, observation_no),
  FOREIGN KEY (tenant_id, expected_file_id) REFERENCES operations.expected_file (tenant_id, expected_file_id),
  FOREIGN KEY (tenant_id, inbound_file_id) REFERENCES operations.inbound_file (tenant_id, file_id),
  CHECK ((status = 'MISSING') = (inbound_file_id IS NULL))
);
SELECT pg_temp.make_insert_only('operations.expected_file_status');
CREATE OR REPLACE FUNCTION operations.tg_expected_file_status() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE v_next int;
BEGIN
  -- Observations of one file and date are numbered one at a time (transaction-scoped lock).
  PERFORM pg_advisory_xact_lock(hashtextextended(NEW.tenant_id::text || '|' || NEW.expected_file_id::text || '|' || NEW.business_date::text, 0));
  SELECT coalesce(max(observation_no), 0) + 1 INTO v_next FROM operations.expected_file_status
   WHERE tenant_id = NEW.tenant_id AND business_date = NEW.business_date AND expected_file_id = NEW.expected_file_id;
  NEW.observation_no := v_next;                   -- set by the database, one after the last
  IF NEW.inbound_file_id IS NOT NULL AND NOT EXISTS (
       SELECT 1 FROM operations.inbound_file f JOIN operations.expected_file e
           ON e.tenant_id = f.tenant_id AND e.expected_file_id = NEW.expected_file_id
        WHERE f.tenant_id = NEW.tenant_id AND f.file_id = NEW.inbound_file_id
          AND f.file_type = e.file_type AND f.business_date = NEW.business_date) THEN
    RAISE EXCEPTION 'WRONG_FILE: inbound file % is not the expected file type for %', NEW.inbound_file_id, NEW.business_date
      USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER expected_file_status_rules BEFORE INSERT ON operations.expected_file_status
  FOR EACH ROW EXECUTE FUNCTION operations.tg_expected_file_status();

-- Cut-off register on top of the holiday calendar (BT, §3.1 rule 2; T17, BRL-D12-009).  Times are
-- configuration [REG — VAL]; AMC OS ships none.
CREATE TABLE operations.cutoff (
  tenant_id        uuid NOT NULL REFERENCES platform.tenant,
  cutoff_code      text NOT NULL CHECK (cutoff_code ~ '^[A-Z][A-Z0-9_]*$'),
  valid_period     daterange NOT NULL CHECK (NOT isempty(valid_period) AND lower(valid_period) IS NOT NULL),
  recorded_at      timestamptz NOT NULL DEFAULT clock_timestamp(),
  superseded_at    timestamptz,
  calendar_code    text NOT NULL,
  cutoff_time      time NOT NULL,
  applies_to       text NOT NULL,
  regulatory       boolean NOT NULL,             -- a regulatory parameter is checked by Compliance (SOD-12)
  approval_request_id uuid NOT NULL,
  PRIMARY KEY (tenant_id, cutoff_code, valid_period, recorded_at),
  EXCLUDE USING gist (tenant_id WITH =, cutoff_code WITH =, valid_period WITH &&)
    WHERE (superseded_at IS NULL) DEFERRABLE INITIALLY DEFERRED
);
SELECT pg_temp.make_bitemporal('operations.cutoff', ARRAY['tenant_id','cutoff_code']);

-- Reconciliation definitions (VR; DM-23, T11, T12): type (ENTITLEMENT, BROKER_STATEMENT and BANK
-- added to DDL-000's list), owning department (BRL-D12-010) and the match rule set (EA-008 domain
-- rule set; tolerances are values in it, none shipped).  Maker = acting user; checker at APPROVED
-- (permission operations.recon_definition.approve, EA-008 §6.2) is another active human.
CREATE TABLE operations.recon_definition (
  tenant_id        uuid NOT NULL REFERENCES platform.tenant,
  definition_id    uuid NOT NULL,
  version_no       integer NOT NULL CHECK (version_no > 0),
  name             text NOT NULL,
  recon_type       text NOT NULL CHECK (recon_type IN ('HOLDINGS','CASH','TRADES','UNITS','NAV','FEES','COMMISSION',
                                                       'ENTITLEMENT','BROKER_STATEMENT','BANK')),
  owner_department text NOT NULL CHECK (owner_department ~ '^DEP-[0-9]{2}$'),
  match_rules      jsonb NOT NULL CHECK (jsonb_typeof(match_rules) = 'object'),
  status           text NOT NULL DEFAULT 'DRAFT',
  maker_user_id    uuid NOT NULL,
  approved_by      uuid,
  approved_at      timestamptz,
  approval_request_id uuid,
  created_at       timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (tenant_id, definition_id, version_no),
  CHECK (status NOT IN ('APPROVED','SUPERSEDED') OR (approval_request_id IS NOT NULL AND approved_by IS NOT NULL)),
  CONSTRAINT recon_definition_one_approved EXCLUDE USING btree (tenant_id WITH =, definition_id WITH =)
    WHERE (status = 'APPROVED') DEFERRABLE INITIALLY DEFERRED
);
SELECT pg_temp.make_vr('operations', 'recon_definition', ARRAY['definition_id','version_no'], ARRAY['uuid','integer']);
CREATE TRIGGER vr_x_checker BEFORE INSERT OR UPDATE ON operations.recon_definition
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_checker('approved_by', 'status', 'APPROVED', 'maker_user_id', 'approved_at');

-- Reconciliation runs (DDL-000): each run names the exact definition version it used (M13, DM-23),
-- which must be APPROVED when the run starts and of the run's type.  Status is a state machine
--   (NEW) -> RUNNING -> COMPLETE | FAILED.
-- Matches and breaks are written only while RUNNING; at COMPLETE the counts are set by the database
-- from them.  Inputs are fixed; started_by is the acting user.
ALTER TABLE operations.recon_run
  ADD COLUMN definition_id  uuid NOT NULL,
  ADD COLUMN started_by     uuid,
  ADD COLUMN finished_at    timestamptz,
  ADD COLUMN updated_at     timestamptz NOT NULL DEFAULT now(),
  ADD COLUMN row_version    integer NOT NULL DEFAULT 1,
  ADD CONSTRAINT recon_run_definition_fk FOREIGN KEY (tenant_id, definition_id, definition_version)
      REFERENCES operations.recon_definition (tenant_id, definition_id, version_no),
  ADD CONSTRAINT recon_run_finished_ck CHECK ((status = 'RUNNING') = (finished_at IS NULL));
ALTER TABLE operations.recon_run DROP CONSTRAINT recon_run_recon_type_check,
  ADD CONSTRAINT recon_run_recon_type_check CHECK (recon_type IN ('HOLDINGS','CASH','TRADES','UNITS','NAV','FEES','COMMISSION',
                                                                  'ENTITLEMENT','BROKER_STATEMENT','BANK'));
ALTER TABLE operations.recon_run DROP CONSTRAINT recon_run_status_check;
CREATE TRIGGER recon_run_version BEFORE UPDATE ON operations.recon_run FOR EACH ROW EXECUTE FUNCTION platform.tg_bump_version();
CREATE TRIGGER recon_run_a_actor BEFORE INSERT OR UPDATE ON operations.recon_run
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_actor('started_by');
CREATE TRIGGER recon_run_fixed BEFORE UPDATE OR DELETE ON operations.recon_run
  FOR EACH ROW EXECUTE FUNCTION platform.tg_fixed_except('status', 'matched_count', 'break_count', 'finished_at');
SELECT pg_temp.make_state_machine('operations', 'recon_run', 'status', ARRAY['recon_run_id'], ARRAY['uuid']);
INSERT INTO operations.recon_run_transition (from_state, to_state, cause) VALUES
  ('(NEW)','RUNNING','CREATE'),
  ('RUNNING','COMPLETE','STATE_CHANGE'),
  ('RUNNING','FAILED','STATE_CHANGE');
CREATE OR REPLACE FUNCTION operations.tg_recon_run_rules() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE v_def operations.recon_definition%ROWTYPE;
BEGIN
  IF TG_OP = 'INSERT' THEN
    SELECT * INTO v_def FROM operations.recon_definition
     WHERE tenant_id = NEW.tenant_id AND definition_id = NEW.definition_id AND version_no = NEW.definition_version FOR SHARE;
    IF v_def.status IS DISTINCT FROM 'APPROVED' THEN
      RAISE EXCEPTION 'DEFINITION_NOT_APPROVED: reconciliation definition %/% is %', NEW.definition_id, NEW.definition_version,
        coalesce(v_def.status, 'missing') USING ERRCODE = '23514';
    END IF;
    IF v_def.recon_type <> NEW.recon_type THEN
      RAISE EXCEPTION 'DEFINITION_MISMATCH: run type % but definition type %', NEW.recon_type, v_def.recon_type USING ERRCODE = '23514';
    END IF;
    NEW.matched_count := 0; NEW.break_count := 0; NEW.finished_at := NULL; NEW.started_at := clock_timestamp();
    RETURN NEW;
  END IF;
  IF NEW.status <> OLD.status THEN
    NEW.finished_at := clock_timestamp();
    SELECT count(*) INTO NEW.matched_count FROM operations.recon_match WHERE tenant_id = NEW.tenant_id AND recon_run_id = NEW.recon_run_id;
    SELECT count(*) INTO NEW.break_count FROM operations.recon_break WHERE tenant_id = NEW.tenant_id AND recon_run_id = NEW.recon_run_id;
  ELSIF (NEW.matched_count, NEW.break_count, NEW.finished_at) IS DISTINCT FROM (OLD.matched_count, OLD.break_count, OLD.finished_at) THEN
    RAISE EXCEPTION 'IMMUTABLE_RECORD: counts of run % are set by the database at completion', OLD.recon_run_id USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER recon_run_rules BEFORE INSERT OR UPDATE ON operations.recon_run
  FOR EACH ROW EXECUTE FUNCTION operations.tg_recon_run_rules();

-- Matches found by a run (IO).  Written only while the run is RUNNING.
CREATE TABLE operations.recon_match (
  tenant_id        uuid NOT NULL,
  recon_run_id     uuid NOT NULL,
  match_id         uuid NOT NULL DEFAULT gen_random_uuid(),
  business_key     text NOT NULL,
  our_item_ref     text NOT NULL,
  their_item_ref   text NOT NULL,
  our_value        numeric(26,6),
  their_value      numeric(26,6),
  matched_at       timestamptz NOT NULL DEFAULT clock_timestamp(),
  PRIMARY KEY (tenant_id, recon_run_id, match_id),
  FOREIGN KEY (tenant_id, recon_run_id) REFERENCES operations.recon_run (tenant_id, recon_run_id)
);
SELECT pg_temp.make_insert_only('operations.recon_match');
CREATE TRIGGER recon_match_run_open BEFORE INSERT ON operations.recon_match
  FOR EACH ROW EXECUTE FUNCTION platform.tg_parent_state_guard('operations.recon_run', 'status', 'RUNNING', 'tenant_id', 'recon_run_id');

-- Breaks (DDL-000), PRD-012 §4.3 as a state machine (moves marked [DES] there are taken as drawn):
--   (NEW) -> OPEN; OPEN -> AUTO_CLEARED | ASSIGNED; ASSIGNED -> INVESTIGATING;
--   INVESTIGATING -> PROPOSED_RESOLUTION | RESOLVED; PROPOSED_RESOLUTION -> RESOLVED | WRITTEN_OFF;
--   PROPOSED_RESOLUTION -> INVESTIGATING (cause REJECT).
--   * a break is raised only while its run is RUNNING; what was found (run, type, key, values,
--     opening time) never changes; a closed break never changes;
--   * the proposer is the acting human at PROPOSED_RESOLUTION; RESOLVED from there (force-match,
--     BRL-D12-004) and WRITTEN_OFF (BRL-D12-006, D-50) are decided by another active human, with a
--     reason and the approval request (the amount above which Fund Accounting also approves is
--     tenant configuration, checked by the Workflow module's chain);
--   * RESOLVED from INVESTIGATING ("source corrected, re-run matches") and AUTO_CLEARED name the
--     later run of the same definition that matched the item;
--   * resolved_at is set by the database.
ALTER TABLE operations.recon_break
  ADD COLUMN proposed_by          uuid,
  ADD COLUMN proposed_at          timestamptz,
  ADD COLUMN decided_by           uuid,
  ADD COLUMN decided_at           timestamptz,
  ADD COLUMN resolution_reason    text,
  ADD COLUMN cleared_by_run_id    uuid,
  ADD COLUMN updated_at           timestamptz NOT NULL DEFAULT now(),
  ADD COLUMN row_version          integer NOT NULL DEFAULT 1,
  ADD CONSTRAINT recon_break_clearing_run_fk FOREIGN KEY (tenant_id, cleared_by_run_id)
      REFERENCES operations.recon_run (tenant_id, recon_run_id),
  ADD CONSTRAINT recon_break_closed_ck CHECK ((status IN ('RESOLVED','WRITTEN_OFF','AUTO_CLEARED')) = (resolved_at IS NOT NULL)),
  ADD CONSTRAINT recon_break_reason_ck CHECK (status NOT IN ('RESOLVED','WRITTEN_OFF') OR length(btrim(coalesce(resolution_reason, ''))) > 0);
ALTER TABLE operations.recon_break DROP CONSTRAINT recon_break_status_check;
CREATE TRIGGER recon_break_version BEFORE UPDATE ON operations.recon_break FOR EACH ROW EXECUTE FUNCTION platform.tg_bump_version();
SELECT pg_temp.make_state_machine('operations', 'recon_break', 'status', ARRAY['break_id'], ARRAY['uuid']);
INSERT INTO operations.recon_break_transition (from_state, to_state, cause) VALUES
  ('(NEW)','OPEN','CREATE'),
  ('OPEN','AUTO_CLEARED','STATE_CHANGE'),
  ('OPEN','ASSIGNED','STATE_CHANGE'),
  ('ASSIGNED','INVESTIGATING','STATE_CHANGE'),
  ('INVESTIGATING','PROPOSED_RESOLUTION','STATE_CHANGE'),
  ('INVESTIGATING','RESOLVED','STATE_CHANGE'),
  ('PROPOSED_RESOLUTION','RESOLVED','STATE_CHANGE'),
  ('PROPOSED_RESOLUTION','WRITTEN_OFF','STATE_CHANGE'),
  ('PROPOSED_RESOLUTION','INVESTIGATING','REJECT');
CREATE TRIGGER recon_break_a_proposer BEFORE INSERT OR UPDATE ON operations.recon_break
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_checker('proposed_by', 'status', 'PROPOSED_RESOLUTION', '', 'proposed_at');
CREATE OR REPLACE FUNCTION operations.tg_recon_break_rules() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE v_user uuid := platform.current_user_id(); v_def uuid; v_ok boolean;
BEGIN
  IF TG_OP = 'DELETE' THEN
    RAISE EXCEPTION 'IMMUTABLE_RECORD: breaks are never deleted' USING ERRCODE = '42501';
  END IF;
  IF TG_OP = 'INSERT' THEN
    PERFORM 1 FROM operations.recon_run WHERE tenant_id = NEW.tenant_id AND recon_run_id = NEW.recon_run_id AND status = 'RUNNING' FOR SHARE;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'PARENT_FROZEN: breaks are raised only while run % is RUNNING', NEW.recon_run_id USING ERRCODE = '23514';
    END IF;
    NEW.opened_at := clock_timestamp();
    NEW.resolved_at := NULL; NEW.decided_by := NULL; NEW.decided_at := NULL; NEW.cleared_by_run_id := NULL;
    NEW.resolution_approval_id := NULL; NEW.resolution_reason := NULL;
    RETURN NEW;
  END IF;
  IF OLD.status IN ('RESOLVED','WRITTEN_OFF','AUTO_CLEARED') THEN
    RAISE EXCEPTION 'IMMUTABLE_RECORD: break % is closed (%)', OLD.break_id, OLD.status USING ERRCODE = '42501';
  END IF;
  IF (NEW.recon_run_id, NEW.break_type, NEW.business_key, NEW.our_value, NEW.their_value, NEW.opened_at)
     IS DISTINCT FROM (OLD.recon_run_id, OLD.break_type, OLD.business_key, OLD.our_value, OLD.their_value, OLD.opened_at) THEN
    RAISE EXCEPTION 'IMMUTABLE_RECORD: what break % found never changes', OLD.break_id USING ERRCODE = '42501';
  END IF;
  IF NEW.status = OLD.status OR NEW.status NOT IN ('RESOLVED','WRITTEN_OFF','AUTO_CLEARED') THEN
    IF (NEW.resolved_at, NEW.decided_by, NEW.decided_at, NEW.cleared_by_run_id, NEW.resolution_approval_id)
       IS DISTINCT FROM (OLD.resolved_at, OLD.decided_by, OLD.decided_at, OLD.cleared_by_run_id, OLD.resolution_approval_id) THEN
      RAISE EXCEPTION 'IMMUTABLE_RECORD: the decision columns of break % are set only when it closes', OLD.break_id USING ERRCODE = '42501';
    END IF;
    RETURN NEW;
  END IF;
  NEW.resolved_at := clock_timestamp();
  IF OLD.status = 'PROPOSED_RESOLUTION' THEN
    -- Force-match or write-off: maker-checker (BRL-D12-004, BRL-D12-006, D-50).
    IF v_user IS NULL OR NOT EXISTS (SELECT 1 FROM identity.app_user u WHERE u.tenant_id = NEW.tenant_id AND u.user_id = v_user
                                                                      AND u.status = 'ACTIVE' AND NOT u.is_service_identity) THEN
      RAISE EXCEPTION 'NOT_A_CHECKER: break % is decided by an active human user of the tenant', OLD.break_id USING ERRCODE = '42501';
    END IF;
    IF v_user = OLD.proposed_by THEN
      RAISE EXCEPTION 'MAKER_CHECKER: the proposer of break % cannot also decide it', OLD.break_id USING ERRCODE = '42501';
    END IF;
    IF NEW.resolution_approval_id IS NULL THEN
      RAISE EXCEPTION 'NO_APPROVAL: % of break % needs its approval request', NEW.status, OLD.break_id USING ERRCODE = '23514';
    END IF;
    NEW.decided_by := v_user; NEW.decided_at := NEW.resolved_at; NEW.cleared_by_run_id := NULL;
  ELSE
    -- Cleared by a later run of the same definition that matched the item.
    SELECT definition_id INTO v_def FROM operations.recon_run WHERE tenant_id = NEW.tenant_id AND recon_run_id = OLD.recon_run_id;
    SELECT EXISTS (SELECT 1 FROM operations.recon_run r
                    WHERE r.tenant_id = NEW.tenant_id AND r.recon_run_id = NEW.cleared_by_run_id
                      AND r.definition_id = v_def AND r.recon_run_id <> OLD.recon_run_id
                      AND r.started_at > OLD.opened_at AND r.status IN ('RUNNING','COMPLETE')
                      AND EXISTS (SELECT 1 FROM operations.recon_match m
                                   WHERE m.tenant_id = r.tenant_id AND m.recon_run_id = r.recon_run_id
                                     AND m.business_key = OLD.business_key)) INTO v_ok;
    IF NOT v_ok THEN
      RAISE EXCEPTION 'NO_CLEARING_RUN: break % closes as % only with a later run of its definition that matched key %',
        OLD.break_id, NEW.status, OLD.business_key USING ERRCODE = '23514';
    END IF;
    NEW.decided_by := NULL; NEW.decided_at := NULL;
    IF NEW.status = 'RESOLVED' THEN NEW.resolution_approval_id := NULL; END IF;
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER recon_break_b_rules BEFORE INSERT OR UPDATE OR DELETE ON operations.recon_break
  FOR EACH ROW EXECUTE FUNCTION operations.tg_recon_break_rules();

-- Actions on a break and links between breaks (IO; PRD-012 §10).  The actor is the acting user.
CREATE TABLE operations.break_action (
  tenant_id        uuid NOT NULL,
  action_id        uuid NOT NULL DEFAULT gen_random_uuid(),
  break_id         uuid NOT NULL,
  action_type      text NOT NULL CHECK (action_type IN ('COMMENT','ASSIGN','LINK','EVIDENCE','PROPOSE','REJECT_PROPOSAL')),
  linked_break_id  uuid,
  evidence_document_id uuid,                     -- ID reference to documents.document (M4)
  comment          text,
  actor_user_id    uuid,
  acted_at         timestamptz NOT NULL DEFAULT clock_timestamp(),
  PRIMARY KEY (tenant_id, action_id),
  FOREIGN KEY (tenant_id, break_id) REFERENCES operations.recon_break (tenant_id, break_id),
  FOREIGN KEY (tenant_id, linked_break_id) REFERENCES operations.recon_break (tenant_id, break_id),
  CHECK ((action_type = 'LINK') = (linked_break_id IS NOT NULL)),
  CHECK (linked_break_id IS DISTINCT FROM break_id),
  CHECK ((action_type = 'EVIDENCE') = (evidence_document_id IS NOT NULL)),
  CHECK (action_type NOT IN ('COMMENT','PROPOSE','REJECT_PROPOSAL') OR length(btrim(coalesce(comment, ''))) > 0)
);
SELECT pg_temp.make_insert_only('operations.break_action');
CREATE TRIGGER break_action_actor BEFORE INSERT ON operations.break_action
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_actor('actor_user_id');

-- Operations exception queue (SM; PRD-012 §10, CAP-D12-008), including dead letters raised by any
-- module (EA-007 D6) and items carried to the next day.
--   (NEW) -> OPEN -> ASSIGNED -> RESOLVED; OPEN | ASSIGNED -> CARRIED_FORWARD (non-critical only)
--   [ASSUMPTION — owner Q99].  Whether an item is critical comes from the tenant's critical
--   categories (BRL-D12-007, WF-021); once raised it never becomes non-critical.  RESOLVED needs
--   a resolution note by an active human (AI never closes an exception).
CREATE TABLE operations.exception (
  tenant_id        uuid NOT NULL REFERENCES platform.tenant,
  exception_id     uuid NOT NULL DEFAULT gen_random_uuid(),
  business_date    date NOT NULL,
  source_module    text NOT NULL CHECK (source_module ~ '^D[0-9]{2}$'),
  category         text NOT NULL,
  is_critical      boolean NOT NULL,
  object_type      text CHECK (object_type ~ '^[a-z_]+\.[a-z_]+$'),
  object_id        uuid,
  dead_letter_ref  uuid,                          -- ID reference to <schema>.dead_letter_event (DM-4, ADR-0020)
  description      text NOT NULL,
  owner_user_id    uuid,
  carried_to_date  date,
  state            text NOT NULL DEFAULT 'OPEN',
  resolution_note  text,
  resolved_by      uuid,
  resolved_at      timestamptz,
  raised_by        uuid,
  raised_at        timestamptz NOT NULL DEFAULT clock_timestamp(),
  updated_at       timestamptz NOT NULL DEFAULT now(),
  row_version      integer NOT NULL DEFAULT 1,
  PRIMARY KEY (tenant_id, exception_id),
  CHECK ((object_type IS NULL) = (object_id IS NULL)),
  CHECK (state <> 'ASSIGNED' OR owner_user_id IS NOT NULL),
  CHECK ((state = 'CARRIED_FORWARD') = (carried_to_date IS NOT NULL)),
  CHECK (carried_to_date IS NULL OR carried_to_date > business_date),
  CHECK (state <> 'CARRIED_FORWARD' OR NOT is_critical),
  CHECK ((state = 'RESOLVED') = (resolved_by IS NOT NULL)),
  CHECK (state <> 'RESOLVED' OR length(btrim(coalesce(resolution_note, ''))) > 0)
);
CREATE INDEX exception_open_ix ON operations.exception (tenant_id, business_date, is_critical) WHERE state IN ('OPEN','ASSIGNED');
CREATE TRIGGER exception_version BEFORE UPDATE ON operations.exception FOR EACH ROW EXECUTE FUNCTION platform.tg_bump_version();
CREATE TRIGGER exception_a_actor BEFORE INSERT OR UPDATE ON operations.exception
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_actor('raised_by');
CREATE TRIGGER exception_b_checker BEFORE INSERT OR UPDATE ON operations.exception
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_checker('resolved_by', 'state', 'RESOLVED', '', 'resolved_at');
CREATE TRIGGER exception_c_fixed BEFORE UPDATE OR DELETE ON operations.exception
  FOR EACH ROW EXECUTE FUNCTION platform.tg_fixed_except('state', 'owner_user_id', 'carried_to_date', 'resolution_note',
                                                         'resolved_by', 'resolved_at');
SELECT pg_temp.make_state_machine('operations', 'exception', 'state', ARRAY['exception_id'], ARRAY['uuid']);
INSERT INTO operations.exception_transition (from_state, to_state, cause) VALUES
  ('(NEW)','OPEN','CREATE'),
  ('OPEN','ASSIGNED','STATE_CHANGE'),
  ('OPEN','RESOLVED','STATE_CHANGE'),
  ('ASSIGNED','RESOLVED','STATE_CHANGE'),
  ('OPEN','CARRIED_FORWARD','STATE_CHANGE'),
  ('ASSIGNED','CARRIED_FORWARD','STATE_CHANGE');
-- A critical exception and the day close of its date take the same per-date lock, so neither slips
-- past the other; a critical exception for a day already closed is refused - it is raised on the
-- current business date instead (review STEP-16d round 1, finding 8) [DES].  Whether an item is
-- critical is set by the application from the tenant's critical categories (BRL-D12-007); the
-- database keeps it fixed once raised.  Remaining gap: a critical exception for an earlier open day
-- inserted at the same moment as a later day's close takes a different date lock; the next close
-- catches it (its gate counts every date up to its own).
CREATE OR REPLACE FUNCTION operations.tg_exception_day_open() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  IF NEW.is_critical THEN
    PERFORM pg_advisory_xact_lock(hashtextextended(NEW.tenant_id::text || '|day|' || NEW.business_date::text, 0));
    -- Refused when its own day or any later day is already closed (that close would have been
    -- refused with it open; review STEP-16d round 2, finding 4).
    IF EXISTS (SELECT 1 FROM operations.day_close WHERE tenant_id = NEW.tenant_id AND business_date >= NEW.business_date
                                                    AND state = 'CLOSED') THEN
      RAISE EXCEPTION 'DAY_CLOSED: % or a later day is closed; raise the critical exception on the current business date', NEW.business_date
        USING ERRCODE = '23514';
    END IF;
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER exception_e_day_open BEFORE INSERT ON operations.exception
  FOR EACH ROW EXECUTE FUNCTION operations.tg_exception_day_open();
CREATE OR REPLACE FUNCTION operations.tg_exception_closed() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  IF OLD.state IN ('RESOLVED','CARRIED_FORWARD') AND to_jsonb(NEW) IS DISTINCT FROM to_jsonb(OLD) THEN
    RAISE EXCEPTION 'IMMUTABLE_RECORD: exception % is %', OLD.exception_id, OLD.state USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER exception_d_closed BEFORE UPDATE ON operations.exception
  FOR EACH ROW EXECUTE FUNCTION operations.tg_exception_closed();

-- Day-close checklist definitions (VR) and their items.  Items change only while the version is
-- DRAFT; which items are critical is the tenant's configuration (BRL-D12-007).
CREATE TABLE operations.checklist_definition (
  tenant_id        uuid NOT NULL REFERENCES platform.tenant,
  checklist_id     uuid NOT NULL,
  version_no       integer NOT NULL CHECK (version_no > 0),
  name             text NOT NULL,
  status           text NOT NULL DEFAULT 'DRAFT',
  maker_user_id    uuid NOT NULL,
  approved_by      uuid,
  approved_at      timestamptz,
  approval_request_id uuid,
  created_at       timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (tenant_id, checklist_id, version_no),
  CHECK (status NOT IN ('APPROVED','SUPERSEDED') OR (approval_request_id IS NOT NULL AND approved_by IS NOT NULL)),
  CONSTRAINT checklist_definition_one_approved EXCLUDE USING btree (tenant_id WITH =, checklist_id WITH =)
    WHERE (status = 'APPROVED') DEFERRABLE INITIALLY DEFERRED
);
SELECT pg_temp.make_vr('operations', 'checklist_definition', ARRAY['checklist_id','version_no'], ARRAY['uuid','integer']);
CREATE TRIGGER vr_x_checker BEFORE INSERT OR UPDATE ON operations.checklist_definition
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_checker('approved_by', 'status', 'APPROVED', 'maker_user_id', 'approved_at');
CREATE TABLE operations.checklist_item (
  tenant_id        uuid NOT NULL,
  checklist_id     uuid NOT NULL,
  version_no       integer NOT NULL,
  item_code        text NOT NULL CHECK (item_code ~ '^[A-Z][A-Z0-9_]*$'),
  description      text NOT NULL,
  owner_department text NOT NULL CHECK (owner_department ~ '^DEP-[0-9]{2}$'),
  is_critical      boolean NOT NULL,
  PRIMARY KEY (tenant_id, checklist_id, version_no, item_code),
  FOREIGN KEY (tenant_id, checklist_id, version_no) REFERENCES operations.checklist_definition (tenant_id, checklist_id, version_no)
);
CREATE TRIGGER checklist_item_draft_only BEFORE INSERT OR UPDATE OR DELETE ON operations.checklist_item
  FOR EACH ROW EXECUTE FUNCTION platform.tg_parent_state_guard('operations.checklist_definition', 'status', 'DRAFT',
                                                               'tenant_id', 'checklist_id', 'version_no');

-- Operational day plan per business date (SM; WF-036): built from the D01 calendar and the
-- approved checklist version, recomputed when a holiday changes.
--   (NEW) -> PREPARED -> ACTIVE -> CLOSED; ACTIVE -> PREPARED (cause RECOMPUTE, a new plan revision;
--   a PREPARED plan is simply edited)  [ASSUMPTION — owner Q99].  CLOSED needs the day's close
--   record CLOSED.
CREATE TABLE operations.day_plan (
  tenant_id        uuid NOT NULL REFERENCES platform.tenant,
  business_date    date NOT NULL,
  calendar_code    text NOT NULL,
  checklist_id     uuid NOT NULL,
  checklist_version_no integer NOT NULL,
  plan_revision    integer NOT NULL DEFAULT 1 CHECK (plan_revision > 0),
  state            text NOT NULL DEFAULT 'PREPARED',
  prepared_at      timestamptz NOT NULL DEFAULT clock_timestamp(),
  updated_at       timestamptz NOT NULL DEFAULT now(),
  row_version      integer NOT NULL DEFAULT 1,
  PRIMARY KEY (tenant_id, business_date),
  FOREIGN KEY (tenant_id, checklist_id, checklist_version_no)
    REFERENCES operations.checklist_definition (tenant_id, checklist_id, version_no)
);
CREATE TRIGGER day_plan_version BEFORE UPDATE ON operations.day_plan FOR EACH ROW EXECUTE FUNCTION platform.tg_bump_version();
SELECT pg_temp.make_state_machine('operations', 'day_plan', 'state', ARRAY['business_date'], ARRAY['date']);
INSERT INTO operations.day_plan_transition (from_state, to_state, cause) VALUES
  ('(NEW)','PREPARED','CREATE'),
  ('PREPARED','ACTIVE','STATE_CHANGE'),
  ('ACTIVE','PREPARED','RECOMPUTE'),
  ('ACTIVE','CLOSED','STATE_CHANGE');

-- Each day-close record (SM; WF-036, BRL-D12-007, D-48) and the status of each checklist item.
--   (NEW) -> IN_PROGRESS -> CLOSED.  CLOSED (sign-off by the Operations Manager, operations.day.close)
--   is refused while (a) any item of the checklist version is not DONE or CARRIED, (b) a critical
--   item is CARRIED, or (c) a critical exception of that date or earlier is OPEN or ASSIGNED.
--   There is no override (D-48).  signed_off_by is the acting human at CLOSED.
CREATE TABLE operations.day_close (
  tenant_id        uuid NOT NULL,
  business_date    date NOT NULL,
  state            text NOT NULL DEFAULT 'IN_PROGRESS',
  signed_off_by    uuid,
  signed_off_at    timestamptz,
  updated_at       timestamptz NOT NULL DEFAULT now(),
  row_version      integer NOT NULL DEFAULT 1,
  PRIMARY KEY (tenant_id, business_date),
  FOREIGN KEY (tenant_id, business_date) REFERENCES operations.day_plan (tenant_id, business_date),
  CHECK ((state = 'CLOSED') = (signed_off_by IS NOT NULL))
);
CREATE TRIGGER day_close_version BEFORE UPDATE ON operations.day_close FOR EACH ROW EXECUTE FUNCTION platform.tg_bump_version();
CREATE TRIGGER day_close_a_checker BEFORE INSERT OR UPDATE ON operations.day_close
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_checker('signed_off_by', 'state', 'CLOSED', '', 'signed_off_at');
SELECT pg_temp.make_state_machine('operations', 'day_close', 'state', ARRAY['business_date'], ARRAY['date']);
INSERT INTO operations.day_close_transition (from_state, to_state, cause) VALUES
  ('(NEW)','IN_PROGRESS','CREATE'),
  ('IN_PROGRESS','CLOSED','STATE_CHANGE');
CREATE TABLE operations.day_close_item (
  tenant_id        uuid NOT NULL,
  business_date    date NOT NULL,
  item_code        text NOT NULL,
  status           text NOT NULL DEFAULT 'OPEN' CHECK (status IN ('OPEN','DONE','CARRIED')),
  exception_id     uuid,
  done_by          uuid,
  done_at          timestamptz,
  PRIMARY KEY (tenant_id, business_date, item_code),
  FOREIGN KEY (tenant_id, business_date) REFERENCES operations.day_close (tenant_id, business_date),
  FOREIGN KEY (tenant_id, exception_id) REFERENCES operations.exception (tenant_id, exception_id),
  CHECK ((status = 'CARRIED') = (exception_id IS NOT NULL))
);
CREATE TRIGGER day_close_item_open BEFORE INSERT OR UPDATE OR DELETE ON operations.day_close_item
  FOR EACH ROW EXECUTE FUNCTION platform.tg_parent_state_guard('operations.day_close', 'state', 'IN_PROGRESS', 'tenant_id', 'business_date');
CREATE OR REPLACE FUNCTION operations.tg_day_close_item_rules() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM operations.day_plan p JOIN operations.checklist_item i
                     ON i.tenant_id = p.tenant_id AND i.checklist_id = p.checklist_id AND i.version_no = p.checklist_version_no
                  WHERE p.tenant_id = NEW.tenant_id AND p.business_date = NEW.business_date AND i.item_code = NEW.item_code) THEN
    RAISE EXCEPTION 'UNKNOWN_ITEM: % is not an item of the day''s checklist', NEW.item_code USING ERRCODE = '23503';
  END IF;
  IF NEW.status = 'DONE' AND (TG_OP = 'INSERT' OR OLD.status <> 'DONE') THEN
    NEW.done_by := platform.current_user_id(); NEW.done_at := clock_timestamp();
    IF NEW.done_by IS NULL THEN
      RAISE EXCEPTION 'NO_ACTOR: a checklist item is marked done by an acting user' USING ERRCODE = '42501';
    END IF;
  ELSIF NEW.status <> 'DONE' THEN
    NEW.done_by := NULL; NEW.done_at := NULL;
  ELSE
    NEW.done_by := OLD.done_by; NEW.done_at := OLD.done_at;
  END IF;
  IF NEW.status = 'CARRIED' AND NOT EXISTS (
       SELECT 1 FROM operations.exception e
        WHERE e.tenant_id = NEW.tenant_id AND e.exception_id = NEW.exception_id AND NOT e.is_critical
          AND e.business_date = NEW.business_date) THEN
    RAISE EXCEPTION 'CRITICAL_ITEM: item % is carried only with a non-critical exception of the same day', NEW.item_code
      USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER day_close_item_rules BEFORE INSERT OR UPDATE ON operations.day_close_item
  FOR EACH ROW EXECUTE FUNCTION operations.tg_day_close_item_rules();
CREATE OR REPLACE FUNCTION operations.tg_day_close_gate() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE v_missing int; v_crit_carried int; v_crit_open int;
BEGIN
  IF NEW.state = 'CLOSED' AND OLD.state <> 'CLOSED' THEN
    -- Lock the items and the day's exceptions so nothing changes under the check; the per-date lock
    -- keeps a new critical exception of this date from being raised meanwhile.
    PERFORM pg_advisory_xact_lock(hashtextextended(NEW.tenant_id::text || '|day|' || NEW.business_date::text, 0));
    PERFORM 1 FROM operations.day_close_item WHERE tenant_id = NEW.tenant_id AND business_date = NEW.business_date FOR UPDATE;
    PERFORM 1 FROM operations.exception WHERE tenant_id = NEW.tenant_id AND business_date <= NEW.business_date
                                          AND is_critical AND state IN ('OPEN','ASSIGNED') FOR SHARE;
    SELECT count(*) INTO v_missing
      FROM operations.day_plan p JOIN operations.checklist_item i
        ON i.tenant_id = p.tenant_id AND i.checklist_id = p.checklist_id AND i.version_no = p.checklist_version_no
     WHERE p.tenant_id = NEW.tenant_id AND p.business_date = NEW.business_date
       AND NOT EXISTS (SELECT 1 FROM operations.day_close_item d
                        WHERE d.tenant_id = p.tenant_id AND d.business_date = p.business_date AND d.item_code = i.item_code
                          AND d.status IN ('DONE','CARRIED'));
    SELECT count(*) INTO v_crit_carried
      FROM operations.day_plan p JOIN operations.checklist_item i
        ON i.tenant_id = p.tenant_id AND i.checklist_id = p.checklist_id AND i.version_no = p.checklist_version_no
      JOIN operations.day_close_item d ON d.tenant_id = p.tenant_id AND d.business_date = p.business_date AND d.item_code = i.item_code
     WHERE p.tenant_id = NEW.tenant_id AND p.business_date = NEW.business_date AND i.is_critical AND d.status = 'CARRIED';
    SELECT count(*) INTO v_crit_open FROM operations.exception
     WHERE tenant_id = NEW.tenant_id AND business_date <= NEW.business_date AND is_critical AND state IN ('OPEN','ASSIGNED');
    IF v_missing + v_crit_carried + v_crit_open > 0 THEN
      RAISE EXCEPTION 'DAY_CLOSE_BLOCKED: % item(s) not done, % critical item(s) carried, % critical exception(s) open (BRL-D12-007, D-48)',
        v_missing, v_crit_carried, v_crit_open USING ERRCODE = '23514';
    END IF;
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER day_close_b_gate BEFORE UPDATE ON operations.day_close
  FOR EACH ROW EXECUTE FUNCTION operations.tg_day_close_gate();
CREATE OR REPLACE FUNCTION operations.tg_day_plan_closed() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  IF NEW.state = 'CLOSED' AND OLD.state <> 'CLOSED' AND NOT EXISTS (
       SELECT 1 FROM operations.day_close WHERE tenant_id = NEW.tenant_id AND business_date = NEW.business_date AND state = 'CLOSED') THEN
    RAISE EXCEPTION 'DAY_NOT_SIGNED_OFF: day plan % closes only after the day-close sign-off', NEW.business_date USING ERRCODE = '23514';
  END IF;
  IF NEW.state = 'PREPARED' AND OLD.state = 'ACTIVE' THEN
    NEW.plan_revision := OLD.plan_revision + 1;      -- a recompute is a new revision of the plan
  ELSIF (NEW.calendar_code, NEW.checklist_id, NEW.checklist_version_no, NEW.plan_revision, NEW.prepared_at)
        IS DISTINCT FROM (OLD.calendar_code, OLD.checklist_id, OLD.checklist_version_no, OLD.plan_revision, OLD.prepared_at)
        AND NOT (OLD.state = 'PREPARED' AND NEW.state = 'PREPARED') THEN
    RAISE EXCEPTION 'IMMUTABLE_RECORD: day plan % changes only while PREPARED', NEW.business_date USING ERRCODE = '42501';
  END IF;
  IF OLD.state = 'CLOSED' THEN
    RAISE EXCEPTION 'IMMUTABLE_RECORD: day plan % is closed', NEW.business_date USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER day_plan_closed BEFORE UPDATE ON operations.day_plan
  FOR EACH ROW EXECUTE FUNCTION operations.tg_day_plan_closed();
CREATE OR REPLACE FUNCTION operations.tg_day_plan_checklist() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM operations.checklist_definition
                  WHERE tenant_id = NEW.tenant_id AND checklist_id = NEW.checklist_id AND version_no = NEW.checklist_version_no
                    AND status = 'APPROVED') THEN
    RAISE EXCEPTION 'CHECKLIST_NOT_APPROVED: the day plan needs an APPROVED checklist version' USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER day_plan_checklist BEFORE INSERT OR UPDATE OF checklist_id, checklist_version_no ON operations.day_plan
  FOR EACH ROW EXECUTE FUNCTION operations.tg_day_plan_checklist();

-- ---------------------------------------------------------------------
-- 04  documents  (Documents module, D12; DA-001 §4.18; EA-003 §3.4; M17)
-- ---------------------------------------------------------------------

-- Retention classes (VR).  One class per kind of record (DA-001 §7); the period is a reference to
-- REG-001 and a value the tenant enters and Compliance checks [VAL — REG-001, Step 25]; AMC OS
-- ships no periods.  A class version without a period can be used for documents but no document
-- of it can be disposed of.
CREATE TABLE documents.retention_class (
  tenant_id        uuid NOT NULL REFERENCES platform.tenant,
  class_code       text NOT NULL CHECK (class_code ~ '^[A-Z][A-Z0-9_]*$'),
  version_no       integer NOT NULL CHECK (version_no > 0),
  description      text NOT NULL,
  period_reference text NOT NULL,               -- REG-001 entry or statute reference [VAL]
  retention_period interval CHECK (retention_period > interval '0'),
  status           text NOT NULL DEFAULT 'DRAFT',
  maker_user_id    uuid NOT NULL,
  approved_by      uuid,
  approved_at      timestamptz,
  approval_request_id uuid,
  created_at       timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (tenant_id, class_code, version_no),
  CHECK (status NOT IN ('APPROVED','SUPERSEDED') OR (approval_request_id IS NOT NULL AND approved_by IS NOT NULL)),
  CONSTRAINT retention_class_one_approved EXCLUDE USING btree (tenant_id WITH =, class_code WITH =)
    WHERE (status = 'APPROVED') DEFERRABLE INITIALLY DEFERRED
);
SELECT pg_temp.make_vr('documents', 'retention_class', ARRAY['class_code','version_no'], ARRAY['text','integer']);
CREATE TRIGGER vr_x_checker BEFORE INSERT OR UPDATE ON documents.retention_class
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_checker('approved_by', 'status', 'APPROVED', 'maker_user_id', 'approved_at');

-- Documents (DDL-000): insert-only, a change is a new version (IO).  Version numbers run 1, 2, 3 …
-- per document (set by the database; DA-001 §4.18).  The uploader is the acting user.  Each version
-- names the APPROVED retention class version in force when it is stored.  A document whose kind or
-- link changes is a new document.
ALTER TABLE documents.document
  ADD COLUMN retention_class_version_no integer,
  ADD COLUMN content_type text,
  ADD CONSTRAINT document_sha256_ck CHECK (octet_length(sha256) = 32),
  ADD CONSTRAINT document_link_ck CHECK ((linked_object_type IS NULL) = (linked_object_id IS NULL)),
  ADD CONSTRAINT document_retention_class_fk FOREIGN KEY (tenant_id, retention_class, retention_class_version_no)
      REFERENCES documents.retention_class (tenant_id, class_code, version_no);
ALTER TABLE documents.document ALTER COLUMN retention_class_version_no SET NOT NULL;
ALTER TABLE documents.document ALTER COLUMN version_no DROP DEFAULT;
SELECT pg_temp.make_insert_only('documents.document');
CREATE TRIGGER document_a_actor BEFORE INSERT ON documents.document
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_actor('uploaded_by');
CREATE OR REPLACE FUNCTION documents.tg_document_version() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE v_prev documents.document%ROWTYPE;
BEGIN
  -- Serialise new versions of one document (transaction-scoped advisory lock on its ID).
  PERFORM pg_advisory_xact_lock(hashtextextended(NEW.tenant_id::text || NEW.document_id::text, 0));
  SELECT * INTO v_prev FROM documents.document
   WHERE tenant_id = NEW.tenant_id AND document_id = NEW.document_id ORDER BY version_no DESC LIMIT 1;
  NEW.version_no := coalesce(v_prev.version_no, 0) + 1;
  NEW.uploaded_at := clock_timestamp();
  IF v_prev.document_id IS NOT NULL AND (NEW.doc_type, NEW.linked_object_type, NEW.linked_object_id)
       IS DISTINCT FROM (v_prev.doc_type, v_prev.linked_object_type, v_prev.linked_object_id) THEN
    RAISE EXCEPTION 'IMMUTABLE_RECORD: a new version of document % keeps its type and link; a different one is a new document',
      NEW.document_id USING ERRCODE = '23514';
  END IF;
  IF v_prev.document_id IS NOT NULL AND EXISTS (SELECT 1 FROM documents.disposal_record d
                                                 WHERE d.tenant_id = NEW.tenant_id AND d.document_id = NEW.document_id) THEN
    RAISE EXCEPTION 'DISPOSED: document % has been disposed of', NEW.document_id USING ERRCODE = '23514';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM documents.retention_class c
                  WHERE c.tenant_id = NEW.tenant_id AND c.class_code = NEW.retention_class
                    AND c.version_no = NEW.retention_class_version_no AND c.status = 'APPROVED') THEN
    RAISE EXCEPTION 'CLASS_NOT_APPROVED: retention class %/% is not the APPROVED version', NEW.retention_class,
      NEW.retention_class_version_no USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER document_b_version BEFORE INSERT ON documents.document
  FOR EACH ROW EXECUTE FUNCTION documents.tg_document_version();

-- Legal holds (SM; EA-003 §3.4) stop disposal.  A hold covers one document (all versions) or every
-- document linked to one object.  (NEW) -> ACTIVE -> RELEASED [ASSUMPTION — owner Q99].  Placed by
-- the acting user; released by another active human with the release approval and a reason.
CREATE TABLE documents.legal_hold (
  tenant_id        uuid NOT NULL REFERENCES platform.tenant,
  hold_id          uuid NOT NULL DEFAULT gen_random_uuid(),
  document_id      uuid,
  linked_object_type text CHECK (linked_object_type ~ '^[a-z_]+\.[a-z_]+$'),
  linked_object_id uuid,
  matter_ref       text NOT NULL,
  reason           text NOT NULL CHECK (length(btrim(reason)) > 0),
  state            text NOT NULL DEFAULT 'ACTIVE',
  placed_by        uuid,
  placed_at        timestamptz NOT NULL DEFAULT clock_timestamp(),
  released_by      uuid,
  released_at      timestamptz,
  release_reason   text,
  release_request_id uuid,
  updated_at       timestamptz NOT NULL DEFAULT now(),
  row_version      integer NOT NULL DEFAULT 1,
  PRIMARY KEY (tenant_id, hold_id),
  CHECK ((document_id IS NULL) <> (linked_object_id IS NULL)),
  CHECK ((linked_object_type IS NULL) = (linked_object_id IS NULL)),
  CHECK ((state = 'RELEASED') = (released_by IS NOT NULL)),
  CHECK (state <> 'RELEASED' OR (release_request_id IS NOT NULL AND length(btrim(coalesce(release_reason, ''))) > 0))
);
CREATE TRIGGER legal_hold_version BEFORE UPDATE ON documents.legal_hold FOR EACH ROW EXECUTE FUNCTION platform.tg_bump_version();
CREATE TRIGGER legal_hold_a_actor BEFORE INSERT OR UPDATE ON documents.legal_hold
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_actor('placed_by');
CREATE TRIGGER legal_hold_b_checker BEFORE INSERT OR UPDATE ON documents.legal_hold
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_checker('released_by', 'state', 'RELEASED', 'placed_by', 'released_at');
CREATE TRIGGER legal_hold_c_fixed BEFORE UPDATE OR DELETE ON documents.legal_hold
  FOR EACH ROW EXECUTE FUNCTION platform.tg_fixed_except('state', 'released_by', 'released_at', 'release_reason', 'release_request_id');
SELECT pg_temp.make_state_machine('documents', 'legal_hold', 'state', ARRAY['hold_id'], ARRAY['uuid']);
INSERT INTO documents.legal_hold_transition (from_state, to_state, cause) VALUES
  ('(NEW)','ACTIVE','CREATE'),
  ('ACTIVE','RELEASED','STATE_CHANGE');

-- Proof that a document was disposed of at the end of retention (IO; M17).  One record per
-- document (all its versions go together).  Refused while a legal hold on the document or its
-- linked object is ACTIVE, before the retention period of every version's class has run from that
-- version's upload, or when any version's class has no period.  The acting user records it, with
-- the disposal approval.  Removing the object from storage is the Documents module's job.
CREATE TABLE documents.disposal_record (
  tenant_id        uuid NOT NULL REFERENCES platform.tenant,
  disposal_id      uuid NOT NULL DEFAULT gen_random_uuid(),
  document_id      uuid NOT NULL,
  last_version_no  integer NOT NULL,
  class_code       text NOT NULL,
  class_version_no integer NOT NULL,
  retention_end    timestamptz NOT NULL,
  approval_request_id uuid NOT NULL,
  disposed_by      uuid,
  disposed_at      timestamptz NOT NULL DEFAULT clock_timestamp(),
  PRIMARY KEY (tenant_id, disposal_id),
  UNIQUE (tenant_id, document_id),
  FOREIGN KEY (tenant_id, document_id, last_version_no) REFERENCES documents.document (tenant_id, document_id, version_no),
  FOREIGN KEY (tenant_id, class_code, class_version_no) REFERENCES documents.retention_class (tenant_id, class_code, version_no)
);
SELECT pg_temp.make_insert_only('documents.disposal_record');
CREATE TRIGGER disposal_record_a_actor BEFORE INSERT ON documents.disposal_record
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_actor('disposed_by');
CREATE OR REPLACE FUNCTION documents.tg_disposal_rules() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE v_doc documents.document%ROWTYPE;
BEGIN
  PERFORM pg_advisory_xact_lock(hashtextextended(NEW.tenant_id::text || NEW.document_id::text, 0));
  SELECT * INTO v_doc FROM documents.document WHERE tenant_id = NEW.tenant_id AND document_id = NEW.document_id
   ORDER BY version_no DESC LIMIT 1;
  IF v_doc.document_id IS NULL THEN
    RAISE EXCEPTION 'UNKNOWN_DOCUMENT: %', NEW.document_id USING ERRCODE = '23503';
  END IF;
  -- The record is what the database found, not what the caller typed.
  NEW.last_version_no := v_doc.version_no;
  NEW.class_code := v_doc.retention_class; NEW.class_version_no := v_doc.retention_class_version_no;
  NEW.disposed_at := clock_timestamp();
  -- Every version is kept for its own class's period from its own upload, so a later version with a
  -- shorter class never shortens the retention of an earlier one (review STEP-16d round 1, finding 3).
  IF EXISTS (SELECT 1 FROM documents.document d JOIN documents.retention_class c
                 ON c.tenant_id = d.tenant_id AND c.class_code = d.retention_class AND c.version_no = d.retention_class_version_no
              WHERE d.tenant_id = NEW.tenant_id AND d.document_id = NEW.document_id AND c.retention_period IS NULL) THEN
    RAISE EXCEPTION 'NO_RETENTION_PERIOD: a version of document % has a class with no retention period [VAL REG-001]', NEW.document_id
      USING ERRCODE = '23514';
  END IF;
  SELECT max(d.uploaded_at + c.retention_period) INTO NEW.retention_end
    FROM documents.document d JOIN documents.retention_class c
      ON c.tenant_id = d.tenant_id AND c.class_code = d.retention_class AND c.version_no = d.retention_class_version_no
   WHERE d.tenant_id = NEW.tenant_id AND d.document_id = NEW.document_id;
  IF NEW.retention_end > NEW.disposed_at THEN
    RAISE EXCEPTION 'RETENTION_NOT_ENDED: document % is kept until %', NEW.document_id, NEW.retention_end USING ERRCODE = '23514';
  END IF;
  IF EXISTS (SELECT 1 FROM documents.legal_hold h
              WHERE h.tenant_id = NEW.tenant_id AND h.state = 'ACTIVE'
                AND (h.document_id = NEW.document_id
                     OR (h.linked_object_type, h.linked_object_id) = (v_doc.linked_object_type, v_doc.linked_object_id))
             FOR SHARE) THEN
    RAISE EXCEPTION 'LEGAL_HOLD: document % is under an active legal hold', NEW.document_id USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER disposal_record_b_rules BEFORE INSERT ON documents.disposal_record
  FOR EACH ROW EXECUTE FUNCTION documents.tg_disposal_rules();
-- A hold placed while a disposal is being recorded waits for the same per-document lock.
CREATE OR REPLACE FUNCTION documents.tg_legal_hold_lock() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE r record;
BEGIN
  FOR r IN SELECT DISTINCT document_id FROM documents.document
            WHERE tenant_id = NEW.tenant_id
              AND (document_id = NEW.document_id
                   OR (linked_object_type, linked_object_id) = (NEW.linked_object_type, NEW.linked_object_id))
            ORDER BY document_id
  LOOP
    PERFORM pg_advisory_xact_lock(hashtextextended(NEW.tenant_id::text || r.document_id::text, 0));
  END LOOP;
  RETURN NEW;
END $$;
CREATE TRIGGER legal_hold_d_lock BEFORE INSERT ON documents.legal_hold
  FOR EACH ROW EXECUTE FUNCTION documents.tg_legal_hold_lock();

-- ---------------------------------------------------------------------
-- 05  investor  (Investor module, D13; DA-001 §4.19)
-- ---------------------------------------------------------------------
-- In release 1 the investor register is the RTA's (owner decision Q2, mirror-and-check).  AMC OS
-- keeps checked copies with provenance (M9) and never corrects them except through the RTA
-- (D-53, BRL-D13-005, BRL-D13-006): every mirrored row is a LOADED row (source_system is never
-- AMC_OS_MANUAL), and a mirrored row that may change (MU, SM) changes only inside a RUNNING load
-- run of the investor module.  Personal data is encrypted by the application (bytea columns,
-- AES-256-GCM with the tenant key, DDL-000) and the tables are classified RESTRICTED_PII.
SELECT pg_temp.make_load_run('investor');
-- The identity that runs a load is recorded (loaded_by, the acting user) and must be an active
-- service identity - the RTA adapter's worker - never a person: a person cannot open a "load" and
-- type mirrored data in (D-53; review STEP-16d round 1, finding 1).  Only that identity writes or
-- changes mirrored rows under the run.  WHICH service identity may run RTA loads (one per RTA
-- connection) is enforced by the per-module database roles of ADR-0020 and by the application
-- until then; the database cannot yet tell one service identity from another [DES].
ALTER TABLE investor.load_run ADD COLUMN loaded_by uuid;
CREATE TRIGGER load_run_a_actor BEFORE INSERT OR UPDATE ON investor.load_run
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_actor('loaded_by');
CREATE OR REPLACE FUNCTION investor.tg_load_run_loader() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM identity.app_user u WHERE u.tenant_id = NEW.tenant_id AND u.user_id = NEW.loaded_by
                                                    AND u.is_service_identity) THEN
    RAISE EXCEPTION 'NOT_A_LOADER: an RTA mirror load is run by the adapter''s service identity, never by a person (D-53)'
      USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER load_run_b_loader BEFORE INSERT ON investor.load_run
  FOR EACH ROW EXECUTE FUNCTION investor.tg_load_run_loader();
ALTER TABLE investor.load_run ALTER COLUMN loaded_by SET NOT NULL;

-- A load run cited by a mirrored row (or a status move) must be RUNNING and run by the acting user.
-- Returns nothing; raises LOAD_RUN_CLOSED or NOT_THE_LOADER.
CREATE OR REPLACE FUNCTION investor.check_load_run(p_tenant uuid, p_run uuid) RETURNS void
LANGUAGE plpgsql AS $$
DECLARE v_status text; v_by uuid;
BEGIN
  SELECT status, loaded_by INTO v_status, v_by FROM investor.load_run WHERE tenant_id = p_tenant AND load_run_id = p_run FOR SHARE;
  IF v_status IS DISTINCT FROM 'RUNNING' THEN
    RAISE EXCEPTION 'LOAD_RUN_CLOSED: load run % is %, mirrored data changes only inside a RUNNING load run',
      p_run, coalesce(v_status, 'unknown') USING ERRCODE = '23514';
  END IF;
  IF v_by IS DISTINCT FROM platform.current_user_id() THEN
    RAISE EXCEPTION 'NOT_THE_LOADER: only the identity that runs load run % writes under it', p_run USING ERRCODE = '42501';
  END IF;
END $$;

-- BEFORE INSERT on every mirrored table: the row's load run is run by the acting user
-- (continuations written by the bi-temporal triggers keep the row they continue, BT-5).
CREATE OR REPLACE FUNCTION investor.tg_mirror_loader() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  IF NEW.load_run_id IS NULL OR platform.bt_is_continuation(TG_RELID, to_jsonb(NEW)) THEN RETURN NEW; END IF;
  PERFORM investor.check_load_run(NEW.tenant_id, NEW.load_run_id);
  RETURN NEW;
END $$;

-- Mirror rows that may change: the change must come from a RUNNING investor load run (a newer RTA
-- record), never from a person (BRL-D13-006).  The listed columns never change at all.
-- BEFORE UPDATE OR DELETE.  Arguments: the fixed columns.
CREATE OR REPLACE FUNCTION investor.tg_mirror_update() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE c text;
BEGIN
  IF TG_OP = 'DELETE' THEN
    RAISE EXCEPTION 'IMMUTABLE_RECORD: mirrored %.% rows are never deleted', TG_TABLE_SCHEMA, TG_TABLE_NAME USING ERRCODE = '42501';
  END IF;
  FOREACH c IN ARRAY TG_ARGV[0:TG_NARGS - 1] LOOP
    IF (to_jsonb(NEW) -> c) IS DISTINCT FROM (to_jsonb(OLD) -> c) THEN
      RAISE EXCEPTION 'IMMUTABLE_RECORD: %.%.% never changes', TG_TABLE_SCHEMA, TG_TABLE_NAME, c USING ERRCODE = '42501';
    END IF;
  END LOOP;
  IF NEW.source_system = 'AMC_OS_MANUAL' OR NEW.load_run_id IS NULL OR NEW.source_record_ref IS NULL THEN
    RAISE EXCEPTION 'MIRROR_FIELD: %.% changes only through an RTA feed (D-53); raise a correction request instead',
      TG_TABLE_SCHEMA, TG_TABLE_NAME USING ERRCODE = '42501';
  END IF;
  PERFORM investor.check_load_run(NEW.tenant_id, NEW.load_run_id);
  RETURN NEW;
END $$;

-- Mirror tables get provenance (§3.3) with the investor load run, are loaded only, and are
-- classified RESTRICTED_PII where they hold personal data.
CREATE FUNCTION pg_temp.make_mirror(p_table regclass, p_pii boolean) RETURNS void
LANGUAGE plpgsql AS $$
DECLARE v_name text := (SELECT relname FROM pg_class WHERE oid = p_table);
BEGIN
  PERFORM pg_temp.add_provenance(p_table, 'investor.load_run');
  EXECUTE format('CREATE TRIGGER mirror_loader BEFORE INSERT ON %s FOR EACH ROW EXECUTE FUNCTION investor.tg_mirror_loader()', p_table);
  EXECUTE format('ALTER TABLE %s ADD CONSTRAINT %I CHECK (source_system <> ''AMC_OS_MANUAL'')', p_table, v_name || '_loaded_ck');
  IF p_pii THEN
    EXECUTE format('ALTER TABLE %s ALTER COLUMN data_classification SET DEFAULT ''RESTRICTED_PII'',
                    ADD CONSTRAINT %I CHECK (data_classification = ''RESTRICTED_PII'')', p_table, v_name || '_pii_ck');
  END IF;
END $$;

-- Investor -> anchor plus bi-temporal versions (§3.1 rule 1: folios, holders, consents point at
-- it).  The anchor keeps what never changes for one investor: the PAN (encrypted, keyed hash,
-- last four; §3.1 rule 3 - a PAN that never changes may be a plain unique key on the anchor).
-- Everything else is versioned as the RTA reports it.  dpdp_consent_ref is replaced by
-- investor.consent.
DROP TRIGGER investor_version ON investor.investor;
ALTER TABLE investor.investor
  DROP COLUMN investor_type, DROP COLUMN name_ciphertext, DROP COLUMN tax_status, DROP COLUMN residency,
  DROP COLUMN kyc_status, DROP COLUMN kyc_source, DROP COLUMN ckyc_number_ciphertext, DROP COLUMN fatca_reportable,
  DROP COLUMN dpdp_consent_ref, DROP COLUMN updated_at, DROP COLUMN row_version,
  ADD COLUMN created_at timestamptz NOT NULL DEFAULT now(),
  ADD CONSTRAINT investor_pan_hmac_ck CHECK (octet_length(pan_hmac) = 32),
  ADD CONSTRAINT investor_pan_last4_ck CHECK (pan_last4 ~ '^[A-Z0-9]{4}$');
SELECT pg_temp.make_mirror('investor.investor', true);
SELECT pg_temp.make_insert_only('investor.investor');
CREATE TABLE investor.investor_version (
  tenant_id        uuid NOT NULL,
  investor_id      uuid NOT NULL,
  valid_period     daterange NOT NULL CHECK (NOT isempty(valid_period) AND lower(valid_period) IS NOT NULL),
  recorded_at      timestamptz NOT NULL DEFAULT clock_timestamp(),
  superseded_at    timestamptz,
  investor_type    text NOT NULL CHECK (investor_type IN ('INDIVIDUAL','HUF','COMPANY','TRUST','PARTNERSHIP','FPI','OTHER')),
  name_ciphertext  bytea NOT NULL,
  birth_or_incorporation_ciphertext bytea,
  contact_ciphertext bytea,
  tax_status       text NOT NULL,
  residency        text NOT NULL CHECK (residency IN ('RESIDENT','NRI','FOREIGN')),
  kyc_status       text NOT NULL CHECK (kyc_status IN ('VALIDATED','REGISTERED','ON_HOLD','REJECTED','PENDING')),  -- [VAL] KRA statuses
  kyc_source       text,
  ckyc_number_ciphertext bytea,
  fatca_reportable boolean,
  PRIMARY KEY (tenant_id, investor_id, valid_period, recorded_at),
  FOREIGN KEY (tenant_id, investor_id) REFERENCES investor.investor (tenant_id, investor_id),
  EXCLUDE USING gist (tenant_id WITH =, investor_id WITH =, valid_period WITH &&)
    WHERE (superseded_at IS NULL) DEFERRABLE INITIALLY DEFERRED
);
SELECT pg_temp.make_mirror('investor.investor_version', true);
SELECT pg_temp.make_bitemporal('investor.investor_version', ARRAY['tenant_id','investor_id']);

-- Folio (MU, mirrored): status and primary holder change only through a load; the folio number
-- never changes.
ALTER TABLE investor.folio
  ADD COLUMN created_at  timestamptz NOT NULL DEFAULT now(),
  ADD COLUMN updated_at  timestamptz NOT NULL DEFAULT now(),
  ADD COLUMN row_version integer NOT NULL DEFAULT 1;
SELECT pg_temp.make_mirror('investor.folio', true);
CREATE TRIGGER folio_version BEFORE UPDATE ON investor.folio FOR EACH ROW EXECUTE FUNCTION platform.tg_bump_version();
CREATE TRIGGER folio_mirror BEFORE UPDATE OR DELETE ON investor.folio
  FOR EACH ROW EXECUTE FUNCTION investor.tg_mirror_update('folio_number', 'created_at');

-- Joint holders and their order (BT, §3.1 rule 2).
CREATE TABLE investor.folio_holder (
  tenant_id        uuid NOT NULL,
  folio_id         uuid NOT NULL,
  holder_seq       smallint NOT NULL CHECK (holder_seq BETWEEN 1 AND 3),
  valid_period     daterange NOT NULL CHECK (NOT isempty(valid_period) AND lower(valid_period) IS NOT NULL),
  recorded_at      timestamptz NOT NULL DEFAULT clock_timestamp(),
  superseded_at    timestamptz,
  investor_id      uuid NOT NULL,
  PRIMARY KEY (tenant_id, folio_id, holder_seq, valid_period, recorded_at),
  FOREIGN KEY (tenant_id, folio_id) REFERENCES investor.folio (tenant_id, folio_id),
  FOREIGN KEY (tenant_id, investor_id) REFERENCES investor.investor (tenant_id, investor_id),
  EXCLUDE USING gist (tenant_id WITH =, folio_id WITH =, holder_seq WITH =, valid_period WITH &&)
    WHERE (superseded_at IS NULL) DEFERRABLE INITIALLY DEFERRED
);
SELECT pg_temp.make_mirror('investor.folio_holder', true);
SELECT pg_temp.make_bitemporal('investor.folio_holder', ARRAY['tenant_id','folio_id','holder_seq']);

-- Nominees and shares (BT, §3.1 rule 2; FR-D13-005).  The maximum number of nominees is a
-- versioned parameter [REG — VAL] checked by the application; the database checks that on any
-- date the current nominees of a folio share at most 100 % (checked at commit, BT-1).
CREATE TABLE investor.nominee (
  tenant_id        uuid NOT NULL,
  folio_id         uuid NOT NULL,
  nominee_seq      smallint NOT NULL CHECK (nominee_seq > 0),
  valid_period     daterange NOT NULL CHECK (NOT isempty(valid_period) AND lower(valid_period) IS NOT NULL),
  recorded_at      timestamptz NOT NULL DEFAULT clock_timestamp(),
  superseded_at    timestamptz,
  name_ciphertext  bytea NOT NULL,
  relationship     text,
  share_pct        numeric(7,4) NOT NULL CHECK (share_pct > 0 AND share_pct <= 100),
  guardian_name_ciphertext bytea,
  PRIMARY KEY (tenant_id, folio_id, nominee_seq, valid_period, recorded_at),
  FOREIGN KEY (tenant_id, folio_id) REFERENCES investor.folio (tenant_id, folio_id),
  EXCLUDE USING gist (tenant_id WITH =, folio_id WITH =, nominee_seq WITH =, valid_period WITH &&)
    WHERE (superseded_at IS NULL) DEFERRABLE INITIALLY DEFERRED
);
SELECT pg_temp.make_mirror('investor.nominee', true);
SELECT pg_temp.make_bitemporal('investor.nominee', ARRAY['tenant_id','folio_id','nominee_seq']);
CREATE OR REPLACE FUNCTION investor.tg_nominee_shares() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE v_date date; v_sum numeric;
BEGIN
  -- Every date on which the folio's current nominee set can change is the start of some current row.
  FOR v_date IN SELECT DISTINCT lower(valid_period) FROM investor.nominee
                 WHERE tenant_id = NEW.tenant_id AND folio_id = NEW.folio_id AND superseded_at IS NULL
  LOOP
    SELECT sum(share_pct) INTO v_sum FROM investor.nominee
     WHERE tenant_id = NEW.tenant_id AND folio_id = NEW.folio_id AND superseded_at IS NULL AND valid_period @> v_date;
    IF v_sum > 100 THEN
      RAISE EXCEPTION 'NOMINEE_SHARES: nominees of folio % share % %% on %', NEW.folio_id, v_sum, v_date USING ERRCODE = '23514';
    END IF;
  END LOOP;
  RETURN NULL;
END $$;
CREATE CONSTRAINT TRIGGER nominee_shares AFTER INSERT ON investor.nominee DEFERRABLE INITIALLY DEFERRED
  FOR EACH ROW EXECUTE FUNCTION investor.tg_nominee_shares();

-- Bank accounts per folio (BT, §3.1 rule 1: mandates and SWPs point at them).  The anchor fixes
-- the folio; versions carry the encrypted account number, its keyed hash and the IFSC.  On any
-- date a folio has at most one current default payout account.
CREATE TABLE investor.bank_account (
  tenant_id        uuid NOT NULL,
  bank_account_id  uuid NOT NULL DEFAULT gen_random_uuid(),
  folio_id         uuid NOT NULL,
  created_at       timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (tenant_id, bank_account_id),
  UNIQUE (tenant_id, bank_account_id, folio_id),
  FOREIGN KEY (tenant_id, folio_id) REFERENCES investor.folio (tenant_id, folio_id)
);
SELECT pg_temp.make_mirror('investor.bank_account', true);
SELECT pg_temp.make_insert_only('investor.bank_account');
CREATE TABLE investor.bank_account_version (
  tenant_id        uuid NOT NULL,
  bank_account_id  uuid NOT NULL,
  folio_id         uuid NOT NULL,
  valid_period     daterange NOT NULL CHECK (NOT isempty(valid_period) AND lower(valid_period) IS NOT NULL),
  recorded_at      timestamptz NOT NULL DEFAULT clock_timestamp(),
  superseded_at    timestamptz,
  account_number_ciphertext bytea NOT NULL,
  account_hmac     bytea NOT NULL CHECK (octet_length(account_hmac) = 32),
  account_last4    char(4) NOT NULL,
  ifsc             text NOT NULL CHECK (ifsc ~ '^[A-Z]{4}0[A-Z0-9]{6}$'),     -- RBI IFSC format [IND]
  account_type     text NOT NULL,
  is_default_payout boolean NOT NULL,
  verification_status text NOT NULL CHECK (verification_status IN ('VERIFIED','PENDING','FAILED')),
  PRIMARY KEY (tenant_id, bank_account_id, valid_period, recorded_at),
  FOREIGN KEY (tenant_id, bank_account_id, folio_id) REFERENCES investor.bank_account (tenant_id, bank_account_id, folio_id),
  EXCLUDE USING gist (tenant_id WITH =, bank_account_id WITH =, valid_period WITH &&)
    WHERE (superseded_at IS NULL) DEFERRABLE INITIALLY DEFERRED,
  CONSTRAINT bank_account_one_default EXCLUDE USING gist (tenant_id WITH =, folio_id WITH =, valid_period WITH &&)
    WHERE (superseded_at IS NULL AND is_default_payout) DEFERRABLE INITIALLY DEFERRED
);
SELECT pg_temp.make_mirror('investor.bank_account_version', true);
SELECT pg_temp.make_bitemporal('investor.bank_account_version', ARRAY['tenant_id','bank_account_id']);

-- Payment mandates (SM, mirrored; FR-D13-006).  States as the RTA reports them
--   (NEW) -> PENDING_REGISTRATION | ACTIVE; PENDING_REGISTRATION -> ACTIVE | REJECTED;
--   ACTIVE -> SUSPENDED | CANCELLED | EXPIRED; SUSPENDED -> ACTIVE | CANCELLED
--   [ASSUMPTION — owner Q99; Confirm with CAMS / KFin].
CREATE TABLE investor.mandate (
  tenant_id        uuid NOT NULL,
  mandate_id       uuid NOT NULL DEFAULT gen_random_uuid(),
  folio_id         uuid NOT NULL,
  bank_account_id  uuid NOT NULL,
  mandate_type     text NOT NULL CHECK (mandate_type IN ('E_NACH','UPI_AUTOPAY','OTHER')),
  rta_mandate_ref  text NOT NULL,
  max_amount       numeric(24,4) CHECK (max_amount > 0),
  valid_from       date NOT NULL,
  valid_to         date,
  state            text NOT NULL,
  created_at       timestamptz NOT NULL DEFAULT now(),
  updated_at       timestamptz NOT NULL DEFAULT now(),
  row_version      integer NOT NULL DEFAULT 1,
  PRIMARY KEY (tenant_id, mandate_id),
  UNIQUE (tenant_id, rta_mandate_ref),
  FOREIGN KEY (tenant_id, bank_account_id, folio_id) REFERENCES investor.bank_account (tenant_id, bank_account_id, folio_id),
  CHECK (valid_to IS NULL OR valid_to >= valid_from)
);
SELECT pg_temp.make_mirror('investor.mandate', true);
CREATE TRIGGER mandate_version BEFORE UPDATE ON investor.mandate FOR EACH ROW EXECUTE FUNCTION platform.tg_bump_version();
CREATE TRIGGER mandate_mirror BEFORE UPDATE OR DELETE ON investor.mandate
  FOR EACH ROW EXECUTE FUNCTION investor.tg_mirror_update('folio_id', 'bank_account_id', 'mandate_type', 'rta_mandate_ref', 'created_at');
SELECT pg_temp.make_state_machine('investor', 'mandate', 'state', ARRAY['mandate_id'], ARRAY['uuid']);
INSERT INTO investor.mandate_transition (from_state, to_state, cause) VALUES
  ('(NEW)','PENDING_REGISTRATION','CREATE'),
  ('(NEW)','ACTIVE','CREATE'),
  ('PENDING_REGISTRATION','ACTIVE','STATE_CHANGE'),
  ('PENDING_REGISTRATION','REJECTED','STATE_CHANGE'),
  ('ACTIVE','SUSPENDED','STATE_CHANGE'),
  ('ACTIVE','CANCELLED','STATE_CHANGE'),
  ('ACTIVE','EXPIRED','STATE_CHANGE'),
  ('SUSPENDED','ACTIVE','STATE_CHANGE'),
  ('SUSPENDED','CANCELLED','STATE_CHANGE');

-- Versioned map from each RTA's transaction type and status codes to the canonical values
-- (VR; DA-000 §8.1, DM-13).  At most one APPROVED version per RTA, kind and source code.
CREATE TABLE investor.code_map (
  tenant_id        uuid NOT NULL REFERENCES platform.tenant,
  rta_code         text NOT NULL CHECK (rta_code ~ '^[A-Z][A-Z0-9_]*$'),
  code_kind        text NOT NULL CHECK (code_kind IN ('TXN_TYPE','TXN_STATUS')),
  source_code      text NOT NULL,
  version_no       integer NOT NULL CHECK (version_no > 0),
  canonical_value  text NOT NULL CHECK (canonical_value ~ '^[A-Z][A-Z0-9_]*$'),
  status           text NOT NULL DEFAULT 'DRAFT',
  maker_user_id    uuid NOT NULL,
  approved_by      uuid,
  approved_at      timestamptz,
  approval_request_id uuid,
  created_at       timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (tenant_id, rta_code, code_kind, source_code, version_no),
  CHECK (status NOT IN ('APPROVED','SUPERSEDED') OR (approval_request_id IS NOT NULL AND approved_by IS NOT NULL)),
  CHECK (code_kind <> 'TXN_TYPE' OR canonical_value IN
         ('PURCHASE','ADDITIONAL_PURCHASE','REDEMPTION','SWITCH_IN','SWITCH_OUT','SIP','STP_IN','STP_OUT',
          'SWP','IDCW_PAYOUT','IDCW_REINVEST','NFO_ALLOTMENT','TRANSMISSION','REVERSAL')),
  CONSTRAINT code_map_one_approved EXCLUDE USING btree (tenant_id WITH =, rta_code WITH =, code_kind WITH =, source_code WITH =)
    WHERE (status = 'APPROVED') DEFERRABLE INITIALLY DEFERRED
);
SELECT pg_temp.make_vr('investor', 'code_map', ARRAY['rta_code','code_kind','source_code','version_no'], ARRAY['text','text','text','integer']);
CREATE TRIGGER vr_x_checker BEFORE INSERT OR UPDATE ON investor.code_map
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_checker('approved_by', 'status', 'APPROVED', 'maker_user_id', 'approved_at');

-- Investor transactions (DDL-000) as reported by the RTA, one row per RTA record version
-- (DM-9, DM-13).  DDL-000's single `state` (processing and payout steps mixed) is retired:
--   * rta_status: the RTA's own status as received (rta_status_raw) mapped through the APPROVED
--     code map; txn_type likewise from txn_type_raw.  The database sets both canonical values and
--     records the map versions used (M13); a code with no approved mapping is refused (the load
--     quarantines the row, FR-D16-017);
--   * check_status: NOT_CHECKED, MATCHED or FLAGGED, set only by investor.txn_check_result;
--   * the payout: investor.payout.
-- A row is insert-only (apart from check_status).  A newer RTA record of the same transaction is a
-- new row; the database links it to the current one (supersedes_*) and moves investor.txn_current.
-- Replays are refused: a record whose content hash equals the current version's, or whose
-- (RTA, reference, feed kind, record reference, hash) was already stored.  The same record
-- reference with a different hash (a corrected file) is accepted only with an approved correction
-- (INT-001 IN6: correction_request_id), never silently.
ALTER TABLE investor.investor_txn DROP COLUMN state;
ALTER TABLE investor.investor_txn DROP CONSTRAINT investor_txn_tenant_id_txn_date_rta_txn_ref_key;
ALTER TABLE investor.investor_txn
  ADD COLUMN rta_code           text NOT NULL CHECK (rta_code ~ '^[A-Z][A-Z0-9_]*$'),
  ADD COLUMN feed_kind          text NOT NULL CHECK (feed_kind IN ('PROVISIONAL','FINAL','STATUS')),
  ADD COLUMN rta_record_ref     text NOT NULL,      -- RTA record version, or the file's business date (DM-9) - Confirm with CAMS / KFin
  ADD COLUMN content_hash       bytea NOT NULL CHECK (octet_length(content_hash) = 32),
  ADD COLUMN txn_type_raw       text NOT NULL,
  ADD COLUMN rta_status_raw     text NOT NULL,
  ADD COLUMN rta_status         text,
  ADD COLUMN txn_type_map_version integer,
  ADD COLUMN status_map_version integer,
  ADD COLUMN check_status       text NOT NULL DEFAULT 'NOT_CHECKED' CHECK (check_status IN ('NOT_CHECKED','MATCHED','FLAGGED')),
  ADD COLUMN supersedes_txn_date date,
  ADD COLUMN supersedes_txn_id  uuid,
  ADD COLUMN correction_request_id uuid,
  ADD CONSTRAINT investor_txn_supersedes_ck CHECK ((supersedes_txn_date IS NULL) = (supersedes_txn_id IS NULL)),
  ADD CONSTRAINT investor_txn_supersedes_fk FOREIGN KEY (tenant_id, supersedes_txn_date, supersedes_txn_id)
      REFERENCES investor.investor_txn (tenant_id, txn_date, txn_id),
  ADD CONSTRAINT investor_txn_folio_fk FOREIGN KEY (tenant_id, folio_id) REFERENCES investor.folio (tenant_id, folio_id),
  ADD CONSTRAINT investor_txn_plan_fk FOREIGN KEY (tenant_id, plan_id) REFERENCES product.plan (tenant_id, plan_id);
SELECT pg_temp.make_mirror('investor.investor_txn', true);
CREATE INDEX investor_txn_ref_ix ON investor.investor_txn (tenant_id, rta_code, rta_txn_ref);

-- One row per RTA record version (DM-9), written only by investor_txn's trigger.  Unpartitioned,
-- so the key holds across monthly partitions.  The content hash is part of the key (DA-001 §11),
-- so an approved correction with the same record reference can be stored next to the original.
CREATE TABLE investor.txn_dedup_key (
  tenant_id        uuid NOT NULL,
  rta_code         text NOT NULL,
  rta_txn_ref      text NOT NULL,
  feed_kind        text NOT NULL,
  rta_record_ref   text NOT NULL,
  content_hash     bytea NOT NULL,
  txn_date         date NOT NULL,
  txn_id           uuid NOT NULL,
  recorded_at      timestamptz NOT NULL DEFAULT clock_timestamp(),
  PRIMARY KEY (tenant_id, rta_code, rta_txn_ref, feed_kind, rta_record_ref, content_hash),
  FOREIGN KEY (tenant_id, txn_date, txn_id) REFERENCES investor.investor_txn (tenant_id, txn_date, txn_id)
);
SELECT pg_temp.make_insert_only('investor.txn_dedup_key');
CREATE TRIGGER txn_dedup_key_via_trigger BEFORE INSERT ON investor.txn_dedup_key
  FOR EACH ROW EXECUTE FUNCTION platform.tg_written_by_trigger_only();

-- Pointer from each RTA transaction to its latest version, moved only by investor_txn's trigger.
CREATE TABLE investor.txn_current (
  tenant_id        uuid NOT NULL,
  rta_code         text NOT NULL,
  rta_txn_ref      text NOT NULL,
  txn_date         date NOT NULL,
  txn_id           uuid NOT NULL,
  content_hash     bytea NOT NULL,
  updated_at       timestamptz NOT NULL DEFAULT clock_timestamp(),
  PRIMARY KEY (tenant_id, rta_code, rta_txn_ref),
  FOREIGN KEY (tenant_id, txn_date, txn_id) REFERENCES investor.investor_txn (tenant_id, txn_date, txn_id)
);
CREATE TRIGGER txn_current_via_trigger BEFORE INSERT OR UPDATE ON investor.txn_current
  FOR EACH ROW EXECUTE FUNCTION platform.tg_written_by_trigger_only();
CREATE TRIGGER txn_current_no_delete BEFORE DELETE ON investor.txn_current
  FOR EACH ROW EXECUTE FUNCTION platform.tg_immutable();

CREATE OR REPLACE FUNCTION investor.tg_txn_insert() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE v_cur investor.txn_current%ROWTYPE; v_val text; v_ver int;
BEGIN
  -- Canonical type and status from the APPROVED code map (typed-in values are ignored).
  SELECT canonical_value, version_no INTO v_val, v_ver FROM investor.code_map
   WHERE tenant_id = NEW.tenant_id AND rta_code = NEW.rta_code AND code_kind = 'TXN_TYPE'
     AND source_code = NEW.txn_type_raw AND status = 'APPROVED';
  IF v_val IS NULL THEN
    RAISE EXCEPTION 'UNMAPPED_CODE: % transaction type % has no approved mapping', NEW.rta_code, NEW.txn_type_raw USING ERRCODE = '23514';
  END IF;
  NEW.txn_type := v_val; NEW.txn_type_map_version := v_ver; v_val := NULL;
  SELECT canonical_value, version_no INTO v_val, v_ver FROM investor.code_map
   WHERE tenant_id = NEW.tenant_id AND rta_code = NEW.rta_code AND code_kind = 'TXN_STATUS'
     AND source_code = NEW.rta_status_raw AND status = 'APPROVED';
  IF v_val IS NULL THEN
    RAISE EXCEPTION 'UNMAPPED_CODE: % status % has no approved mapping', NEW.rta_code, NEW.rta_status_raw USING ERRCODE = '23514';
  END IF;
  NEW.rta_status := v_val; NEW.status_map_version := v_ver;
  NEW.check_status := 'NOT_CHECKED';
  NEW.loaded_at := clock_timestamp();
  -- Versions of one RTA transaction are written one at a time (transaction-scoped lock).
  PERFORM pg_advisory_xact_lock(hashtextextended(NEW.tenant_id::text || '|' || NEW.rta_code || '|' || NEW.rta_txn_ref, 0));
  SELECT * INTO v_cur FROM investor.txn_current
   WHERE tenant_id = NEW.tenant_id AND rta_code = NEW.rta_code AND rta_txn_ref = NEW.rta_txn_ref;
  IF v_cur.txn_id IS NOT NULL AND v_cur.content_hash = NEW.content_hash THEN
    RAISE EXCEPTION 'REPLAY: % record % is unchanged from its current version', NEW.rta_code, NEW.rta_txn_ref USING ERRCODE = '23505';
  END IF;
  IF EXISTS (SELECT 1 FROM investor.txn_dedup_key k
              WHERE k.tenant_id = NEW.tenant_id AND k.rta_code = NEW.rta_code AND k.rta_txn_ref = NEW.rta_txn_ref
                AND k.feed_kind = NEW.feed_kind AND k.rta_record_ref = NEW.rta_record_ref) THEN
    IF EXISTS (SELECT 1 FROM investor.txn_dedup_key k
                WHERE k.tenant_id = NEW.tenant_id AND k.rta_code = NEW.rta_code AND k.rta_txn_ref = NEW.rta_txn_ref
                  AND k.feed_kind = NEW.feed_kind AND k.rta_record_ref = NEW.rta_record_ref AND k.content_hash = NEW.content_hash) THEN
      RAISE EXCEPTION 'REPLAY: % record % % % was already stored', NEW.rta_code, NEW.rta_txn_ref, NEW.feed_kind, NEW.rta_record_ref
        USING ERRCODE = '23505';
    END IF;
    IF NEW.correction_request_id IS NULL THEN
      RAISE EXCEPTION 'RECORD_CONFLICT: % record % % % arrived again with different content; it needs an approved correction (INT-001 IN6)',
        NEW.rta_code, NEW.rta_txn_ref, NEW.feed_kind, NEW.rta_record_ref USING ERRCODE = '23514';
    END IF;
  END IF;
  NEW.supersedes_txn_date := v_cur.txn_date;      -- linked by the database, never typed in
  NEW.supersedes_txn_id := v_cur.txn_id;
  RETURN NEW;
END $$;
CREATE TRIGGER investor_txn_a_insert BEFORE INSERT ON investor.investor_txn
  FOR EACH ROW EXECUTE FUNCTION investor.tg_txn_insert();
CREATE OR REPLACE FUNCTION investor.tg_txn_after_insert() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  INSERT INTO investor.txn_dedup_key (tenant_id, rta_code, rta_txn_ref, feed_kind, rta_record_ref, content_hash, txn_date, txn_id)
  VALUES (NEW.tenant_id, NEW.rta_code, NEW.rta_txn_ref, NEW.feed_kind, NEW.rta_record_ref, NEW.content_hash, NEW.txn_date, NEW.txn_id);
  INSERT INTO investor.txn_current (tenant_id, rta_code, rta_txn_ref, txn_date, txn_id, content_hash)
  VALUES (NEW.tenant_id, NEW.rta_code, NEW.rta_txn_ref, NEW.txn_date, NEW.txn_id, NEW.content_hash)
  ON CONFLICT (tenant_id, rta_code, rta_txn_ref) DO UPDATE
    SET txn_date = EXCLUDED.txn_date, txn_id = EXCLUDED.txn_id, content_hash = EXCLUDED.content_hash,
        updated_at = clock_timestamp();
  RETURN NULL;
END $$;
CREATE TRIGGER investor_txn_b_after_insert AFTER INSERT ON investor.investor_txn
  FOR EACH ROW EXECUTE FUNCTION investor.tg_txn_after_insert();
CREATE OR REPLACE FUNCTION investor.tg_txn_fixed() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  IF TG_OP = 'DELETE' OR (to_jsonb(NEW) - 'check_status') IS DISTINCT FROM (to_jsonb(OLD) - 'check_status')
     OR (NEW.check_status IS DISTINCT FROM OLD.check_status AND pg_trigger_depth() < 2) THEN
    RAISE EXCEPTION 'IMMUTABLE_RECORD: an RTA transaction record never changes; a newer RTA record is a new row (DM-13)'
      USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER investor_txn_c_fixed BEFORE UPDATE OR DELETE ON investor.investor_txn
  FOR EACH ROW EXECUTE FUNCTION investor.tg_txn_fixed();

-- Result of each unit, amount and IDCW check (IO; T12): Operations runs the checks with FE-07 and
-- publishes the outcome; Investor records the result it receives.  The transaction's check_status
-- follows: FLAGGED if any result is FLAGGED, else MATCHED.
CREATE TABLE investor.txn_check_result (
  tenant_id        uuid NOT NULL,
  txn_date         date NOT NULL,
  txn_id           uuid NOT NULL,
  check_code       text NOT NULL CHECK (check_code ~ '^[A-Z][A-Z0-9_]*$'),
  outcome          text NOT NULL CHECK (outcome IN ('MATCHED','FLAGGED')),
  expected_value   numeric(26,6),
  actual_value     numeric(26,6),
  engine_version   text NOT NULL CHECK (engine_version ~ '^FE-07@'),
  rule_set_ref     text NOT NULL,
  operations_ref   uuid,                         -- ID reference to the Operations check or break (M4)
  recorded_by      uuid,
  recorded_at      timestamptz NOT NULL DEFAULT clock_timestamp(),
  PRIMARY KEY (tenant_id, txn_date, txn_id, check_code),
  FOREIGN KEY (tenant_id, txn_date, txn_id) REFERENCES investor.investor_txn (tenant_id, txn_date, txn_id)
);
SELECT pg_temp.make_insert_only('investor.txn_check_result');
CREATE TRIGGER txn_check_result_actor BEFORE INSERT ON investor.txn_check_result
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_actor('recorded_by');
CREATE OR REPLACE FUNCTION investor.tg_txn_check_status() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  UPDATE investor.investor_txn t
     SET check_status = CASE WHEN EXISTS (SELECT 1 FROM investor.txn_check_result r
                                           WHERE r.tenant_id = t.tenant_id AND r.txn_date = t.txn_date AND r.txn_id = t.txn_id
                                             AND r.outcome = 'FLAGGED') THEN 'FLAGGED' ELSE 'MATCHED' END
   WHERE t.tenant_id = NEW.tenant_id AND t.txn_date = NEW.txn_date AND t.txn_id = NEW.txn_id;
  RETURN NULL;
END $$;
CREATE TRIGGER txn_check_result_status AFTER INSERT ON investor.txn_check_result
  FOR EACH ROW EXECUTE FUNCTION investor.tg_txn_check_status();

-- Daily flows per scheme and plan from the RTA feeds (SM; FR-D13-018, FR-D13-032; events
-- INVESTOR_FLOWS_PROVISIONAL / _FINAL).  (NEW) -> RECEIVED -> PUBLISHED -> SUPERSEDED
-- [ASSUMPTION — owner Q99].  Figures are fixed once written; net = in - out; at most one PUBLISHED
-- batch per scheme, plan, date and kind.
CREATE TABLE investor.flow_batch (
  tenant_id        uuid NOT NULL,
  flow_batch_id    uuid NOT NULL DEFAULT gen_random_uuid(),
  scheme_id        uuid NOT NULL,
  plan_id          uuid NOT NULL,
  business_date    date NOT NULL,
  flow_kind        text NOT NULL CHECK (flow_kind IN ('PROVISIONAL','FINAL')),
  load_run_id      uuid NOT NULL,
  gross_inflow_amount  numeric(24,4) NOT NULL CHECK (gross_inflow_amount >= 0),
  gross_outflow_amount numeric(24,4) NOT NULL CHECK (gross_outflow_amount >= 0),
  net_flow_amount  numeric(24,4) NOT NULL,
  units_in         numeric(24,6) NOT NULL CHECK (units_in >= 0),
  units_out        numeric(24,6) NOT NULL CHECK (units_out >= 0),
  state            text NOT NULL DEFAULT 'RECEIVED',
  created_at       timestamptz NOT NULL DEFAULT clock_timestamp(),
  updated_at       timestamptz NOT NULL DEFAULT now(),
  row_version      integer NOT NULL DEFAULT 1,
  PRIMARY KEY (tenant_id, flow_batch_id),
  FOREIGN KEY (tenant_id, scheme_id) REFERENCES product.scheme (tenant_id, scheme_id),
  FOREIGN KEY (tenant_id, plan_id) REFERENCES product.plan (tenant_id, plan_id),
  FOREIGN KEY (tenant_id, load_run_id) REFERENCES investor.load_run (tenant_id, load_run_id),
  CHECK (net_flow_amount = gross_inflow_amount - gross_outflow_amount),
  CONSTRAINT flow_batch_one_published EXCLUDE USING btree (tenant_id WITH =, plan_id WITH =, business_date WITH =, flow_kind WITH =)
    WHERE (state = 'PUBLISHED') DEFERRABLE INITIALLY DEFERRED
);
CREATE TRIGGER flow_batch_version BEFORE UPDATE ON investor.flow_batch FOR EACH ROW EXECUTE FUNCTION platform.tg_bump_version();
CREATE TRIGGER flow_batch_load_run_open BEFORE INSERT ON investor.flow_batch
  FOR EACH ROW EXECUTE FUNCTION investor.tg_mirror_loader();
CREATE TRIGGER flow_batch_fixed BEFORE UPDATE OR DELETE ON investor.flow_batch
  FOR EACH ROW EXECUTE FUNCTION platform.tg_fixed_except('state');
SELECT pg_temp.make_state_machine('investor', 'flow_batch', 'state', ARRAY['flow_batch_id'], ARRAY['uuid']);
INSERT INTO investor.flow_batch_transition (from_state, to_state, cause) VALUES
  ('(NEW)','RECEIVED','CREATE'),
  ('RECEIVED','PUBLISHED','STATE_CHANGE'),
  ('PUBLISHED','SUPERSEDED','STATE_CHANGE');
CREATE OR REPLACE FUNCTION investor.tg_flow_batch_plan() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM product.plan WHERE tenant_id = NEW.tenant_id AND plan_id = NEW.plan_id AND scheme_id = NEW.scheme_id) THEN
    RAISE EXCEPTION 'PLAN_NOT_IN_SCHEME: plan % is not a plan of scheme %', NEW.plan_id, NEW.scheme_id USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER flow_batch_plan BEFORE INSERT ON investor.flow_batch FOR EACH ROW EXECUTE FUNCTION investor.tg_flow_batch_plan();

-- Unit lots created by inflows and used by outflows, as rebuilt from the mirrored transactions with
-- FE-07 (FR-D13-014; IO).  The use of a lot is its own insert-only row (investor.unit_lot_use, not
-- in DA-001 §4.19: M12 - a lot never changes).  At commit the units used of a lot never exceed its
-- units.  investor.unit_balance (DER) is a view.
CREATE TABLE investor.unit_lot (
  tenant_id        uuid NOT NULL,
  lot_id           uuid NOT NULL DEFAULT gen_random_uuid(),
  folio_id         uuid NOT NULL,
  plan_id          uuid NOT NULL,
  txn_date         date NOT NULL,
  txn_id           uuid NOT NULL,
  lot_date         date NOT NULL,
  units            numeric(24,6) NOT NULL CHECK (units > 0),
  cost_amount      numeric(24,4) NOT NULL CHECK (cost_amount >= 0),
  engine_version   text NOT NULL CHECK (engine_version ~ '^FE-07@'),
  created_at       timestamptz NOT NULL DEFAULT clock_timestamp(),
  PRIMARY KEY (tenant_id, lot_id),
  FOREIGN KEY (tenant_id, folio_id) REFERENCES investor.folio (tenant_id, folio_id),
  FOREIGN KEY (tenant_id, plan_id) REFERENCES product.plan (tenant_id, plan_id),
  FOREIGN KEY (tenant_id, txn_date, txn_id) REFERENCES investor.investor_txn (tenant_id, txn_date, txn_id)
);
SELECT pg_temp.make_insert_only('investor.unit_lot');
CREATE TABLE investor.unit_lot_use (
  tenant_id        uuid NOT NULL,
  use_id           uuid NOT NULL DEFAULT gen_random_uuid(),
  lot_id           uuid NOT NULL,
  txn_date         date NOT NULL,
  txn_id           uuid NOT NULL,
  units_used       numeric(24,6) NOT NULL CHECK (units_used > 0),
  engine_version   text NOT NULL CHECK (engine_version ~ '^FE-07@'),
  created_at       timestamptz NOT NULL DEFAULT clock_timestamp(),
  PRIMARY KEY (tenant_id, use_id),
  FOREIGN KEY (tenant_id, lot_id) REFERENCES investor.unit_lot (tenant_id, lot_id),
  FOREIGN KEY (tenant_id, txn_date, txn_id) REFERENCES investor.investor_txn (tenant_id, txn_date, txn_id)
);
SELECT pg_temp.make_insert_only('investor.unit_lot_use');
-- A lot is used only by a transaction of its own folio and plan (review STEP-16d round 1, finding 10).
CREATE OR REPLACE FUNCTION investor.tg_unit_lot_use_owner() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM investor.unit_lot l JOIN investor.investor_txn t
                     ON t.tenant_id = l.tenant_id AND t.txn_date = NEW.txn_date AND t.txn_id = NEW.txn_id
                  WHERE l.tenant_id = NEW.tenant_id AND l.lot_id = NEW.lot_id
                    AND t.folio_id = l.folio_id AND t.plan_id = l.plan_id) THEN
    RAISE EXCEPTION 'WRONG_LOT: lot % is not of the folio and plan of transaction %', NEW.lot_id, NEW.txn_id USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER unit_lot_use_owner BEFORE INSERT ON investor.unit_lot_use
  FOR EACH ROW EXECUTE FUNCTION investor.tg_unit_lot_use_owner();
CREATE OR REPLACE FUNCTION investor.tg_unit_lot_use() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE v_units numeric; v_used numeric;
BEGIN
  -- Uses of one lot are counted one transaction at a time (unit_lot is insert-only, so no row lock).
  PERFORM pg_advisory_xact_lock(hashtextextended(NEW.tenant_id::text || '|lot|' || NEW.lot_id::text, 0));
  SELECT units INTO v_units FROM investor.unit_lot WHERE tenant_id = NEW.tenant_id AND lot_id = NEW.lot_id;
  SELECT coalesce(sum(units_used), 0) INTO v_used FROM investor.unit_lot_use WHERE tenant_id = NEW.tenant_id AND lot_id = NEW.lot_id;
  IF v_used > v_units THEN
    RAISE EXCEPTION 'LOT_OVERUSED: lot % has % units, % used', NEW.lot_id, v_units, v_used USING ERRCODE = '23514';
  END IF;
  RETURN NULL;
END $$;
CREATE CONSTRAINT TRIGGER unit_lot_use_limit AFTER INSERT ON investor.unit_lot_use DEFERRABLE INITIALLY DEFERRED
  FOR EACH ROW EXECUTE FUNCTION investor.tg_unit_lot_use();
CREATE VIEW investor.unit_balance WITH (security_invoker = true) AS
SELECT l.tenant_id, l.folio_id, l.plan_id,
       sum(l.units) - coalesce(sum((SELECT sum(u.units_used) FROM investor.unit_lot_use u
                                     WHERE u.tenant_id = l.tenant_id AND u.lot_id = l.lot_id)), 0) AS units
  FROM investor.unit_lot l
 GROUP BY l.tenant_id, l.folio_id, l.plan_id;
COMMENT ON VIEW investor.unit_balance IS 'Units per folio and plan from the mirrored lots (DER, DA-001 §4.19); checked against the RTA holding.';

-- SIP, STP and SWP registrations (SM, mirrored; FR-D13-010, FR-D13-022).  States as the RTA
-- reports them: (NEW) -> ACTIVE; ACTIVE -> PAUSED | CANCELLED | COMPLETED | TERMINATED;
-- PAUSED -> ACTIVE | CANCELLED | TERMINATED  [ASSUMPTION — owner Q99; TERMINATED = ended by the RTA,
-- for example after consecutive failures, whose limit is VAL].
CREATE FUNCTION pg_temp.add_registration_transitions(p_table text) RETURNS void
LANGUAGE plpgsql AS $$
BEGIN
  EXECUTE format('INSERT INTO %s (from_state, to_state, cause) VALUES
      (''(NEW)'',''ACTIVE'',''CREATE''),
      (''ACTIVE'',''PAUSED'',''STATE_CHANGE''),
      (''ACTIVE'',''CANCELLED'',''STATE_CHANGE''),
      (''ACTIVE'',''COMPLETED'',''STATE_CHANGE''),
      (''ACTIVE'',''TERMINATED'',''STATE_CHANGE''),
      (''PAUSED'',''ACTIVE'',''STATE_CHANGE''),
      (''PAUSED'',''CANCELLED'',''STATE_CHANGE''),
      (''PAUSED'',''TERMINATED'',''STATE_CHANGE'')', p_table);
END $$;
ALTER TABLE investor.sip_registration DROP CONSTRAINT sip_registration_status_check;
ALTER TABLE investor.sip_registration
  ADD COLUMN mandate_id  uuid,
  ADD COLUMN created_at  timestamptz NOT NULL DEFAULT now(),
  ADD COLUMN updated_at  timestamptz NOT NULL DEFAULT now(),
  ADD COLUMN row_version integer NOT NULL DEFAULT 1,
  ADD CONSTRAINT sip_registration_mandate_fk FOREIGN KEY (tenant_id, mandate_id) REFERENCES investor.mandate (tenant_id, mandate_id);
SELECT pg_temp.make_mirror('investor.sip_registration', true);
CREATE TRIGGER sip_registration_version BEFORE UPDATE ON investor.sip_registration FOR EACH ROW EXECUTE FUNCTION platform.tg_bump_version();
CREATE TRIGGER sip_registration_mirror BEFORE UPDATE OR DELETE ON investor.sip_registration
  FOR EACH ROW EXECUTE FUNCTION investor.tg_mirror_update('folio_id', 'plan_id', 'start_date', 'created_at');
SELECT pg_temp.make_state_machine('investor', 'sip_registration', 'status', ARRAY['sip_id'], ARRAY['uuid']);
SELECT pg_temp.add_registration_transitions('investor.sip_registration_transition');

CREATE TABLE investor.stp_registration (
  tenant_id        uuid NOT NULL,
  stp_id           uuid NOT NULL DEFAULT gen_random_uuid(),
  folio_id         uuid NOT NULL,
  source_plan_id   uuid NOT NULL,
  target_plan_id   uuid NOT NULL,
  amount           numeric(24,4) CHECK (amount > 0),
  units            numeric(24,6) CHECK (units > 0),
  frequency        text NOT NULL CHECK (frequency IN ('DAILY','WEEKLY','FORTNIGHTLY','MONTHLY','QUARTERLY')),
  start_date       date NOT NULL,
  end_date         date,
  status           text NOT NULL,
  rta_registration_ref text NOT NULL,
  created_at       timestamptz NOT NULL DEFAULT now(),
  updated_at       timestamptz NOT NULL DEFAULT now(),
  row_version      integer NOT NULL DEFAULT 1,
  PRIMARY KEY (tenant_id, stp_id),
  UNIQUE (tenant_id, rta_registration_ref),
  FOREIGN KEY (tenant_id, folio_id) REFERENCES investor.folio (tenant_id, folio_id),
  FOREIGN KEY (tenant_id, source_plan_id) REFERENCES product.plan (tenant_id, plan_id),
  FOREIGN KEY (tenant_id, target_plan_id) REFERENCES product.plan (tenant_id, plan_id),
  CHECK (source_plan_id <> target_plan_id),
  CHECK ((amount IS NULL) <> (units IS NULL)),
  CHECK (end_date IS NULL OR end_date > start_date)
);
SELECT pg_temp.make_mirror('investor.stp_registration', true);
CREATE TRIGGER stp_registration_version BEFORE UPDATE ON investor.stp_registration FOR EACH ROW EXECUTE FUNCTION platform.tg_bump_version();
CREATE TRIGGER stp_registration_mirror BEFORE UPDATE OR DELETE ON investor.stp_registration
  FOR EACH ROW EXECUTE FUNCTION investor.tg_mirror_update('folio_id', 'source_plan_id', 'target_plan_id', 'start_date',
                                                          'rta_registration_ref', 'created_at');
SELECT pg_temp.make_state_machine('investor', 'stp_registration', 'status', ARRAY['stp_id'], ARRAY['uuid']);
SELECT pg_temp.add_registration_transitions('investor.stp_registration_transition');

CREATE TABLE investor.swp_registration (
  tenant_id        uuid NOT NULL,
  swp_id           uuid NOT NULL DEFAULT gen_random_uuid(),
  folio_id         uuid NOT NULL,
  plan_id          uuid NOT NULL,
  bank_account_id  uuid NOT NULL,
  amount           numeric(24,4) CHECK (amount > 0),
  units            numeric(24,6) CHECK (units > 0),
  frequency        text NOT NULL CHECK (frequency IN ('DAILY','WEEKLY','FORTNIGHTLY','MONTHLY','QUARTERLY')),
  start_date       date NOT NULL,
  end_date         date,
  status           text NOT NULL,
  rta_registration_ref text NOT NULL,
  created_at       timestamptz NOT NULL DEFAULT now(),
  updated_at       timestamptz NOT NULL DEFAULT now(),
  row_version      integer NOT NULL DEFAULT 1,
  PRIMARY KEY (tenant_id, swp_id),
  UNIQUE (tenant_id, rta_registration_ref),
  FOREIGN KEY (tenant_id, plan_id) REFERENCES product.plan (tenant_id, plan_id),
  FOREIGN KEY (tenant_id, bank_account_id, folio_id) REFERENCES investor.bank_account (tenant_id, bank_account_id, folio_id),
  CHECK ((amount IS NULL) <> (units IS NULL)),
  CHECK (end_date IS NULL OR end_date > start_date)
);
SELECT pg_temp.make_mirror('investor.swp_registration', true);
CREATE TRIGGER swp_registration_version BEFORE UPDATE ON investor.swp_registration FOR EACH ROW EXECUTE FUNCTION platform.tg_bump_version();
CREATE TRIGGER swp_registration_mirror BEFORE UPDATE OR DELETE ON investor.swp_registration
  FOR EACH ROW EXECUTE FUNCTION investor.tg_mirror_update('folio_id', 'plan_id', 'start_date', 'rta_registration_ref', 'created_at');
SELECT pg_temp.make_state_machine('investor', 'swp_registration', 'status', ARRAY['swp_id'], ARRAY['uuid']);
SELECT pg_temp.add_registration_transitions('investor.swp_registration_transition');

-- Expected IDCW per folio from the declaration (IO; FR-D13-023).  declaration_id is an ID reference;
-- which module owns the declaration is open (DA-001 §10 G10).  Amounts from FE-07 (BRL-D13-003);
-- net = gross - TDS.  Rounding is the engine's [VAL].
CREATE TABLE investor.idcw_expected (
  tenant_id        uuid NOT NULL,
  declaration_id   uuid NOT NULL,
  folio_id         uuid NOT NULL,
  plan_id          uuid NOT NULL,
  record_date      date NOT NULL,
  units_held       numeric(24,6) NOT NULL CHECK (units_held >= 0),
  rate_per_unit    numeric(24,8) NOT NULL CHECK (rate_per_unit > 0),
  gross_amount     numeric(24,4) NOT NULL CHECK (gross_amount >= 0),
  tds_amount       numeric(24,4) NOT NULL CHECK (tds_amount >= 0),
  net_amount       numeric(24,4) NOT NULL,
  payout_mode      text NOT NULL CHECK (payout_mode IN ('PAYOUT','REINVEST')),
  engine_version   text NOT NULL CHECK (engine_version ~ '^FE-07@'),
  input_manifest   jsonb NOT NULL,
  created_at       timestamptz NOT NULL DEFAULT clock_timestamp(),
  PRIMARY KEY (tenant_id, declaration_id, folio_id, plan_id),
  FOREIGN KEY (tenant_id, folio_id) REFERENCES investor.folio (tenant_id, folio_id),
  FOREIGN KEY (tenant_id, plan_id) REFERENCES product.plan (tenant_id, plan_id),
  CHECK (net_amount = gross_amount - tds_amount)
);
SELECT pg_temp.make_insert_only('investor.idcw_expected');

-- Payouts (SM; FR-D13-020, DM-13): due date, status history and bank confirmation, separate from
-- the transaction.  The RTA sends the payout file (D-52); AMC OS only tracks it, so every status
-- after DUE comes from a bank or RTA feed: each move names a RUNNING investor load run
-- (status_load_run_id).  (NEW) -> DUE -> PAYOUT_INITIATED -> PAID | PAYOUT_FAILED;
-- PAYOUT_FAILED -> REPROCESSED -> PAID | PAYOUT_FAILED (FR-D13-020).  The due date comes from the
-- deadline parameter and the D01 calendar [REG — VAL] and never changes.  PAID needs the paid date
-- and the bank reference.
CREATE TABLE investor.payout (
  tenant_id        uuid NOT NULL,
  payout_id        uuid NOT NULL DEFAULT gen_random_uuid(),
  payout_kind      text NOT NULL CHECK (payout_kind IN ('REDEMPTION','SWP','IDCW')),
  txn_date         date NOT NULL,
  txn_id           uuid NOT NULL,
  folio_id         uuid NOT NULL,
  amount           numeric(24,4) NOT NULL CHECK (amount > 0),
  due_date         date NOT NULL,
  state            text NOT NULL DEFAULT 'DUE',
  status_load_run_id uuid,
  paid_on          date,
  bank_reference   text,
  created_at       timestamptz NOT NULL DEFAULT clock_timestamp(),
  created_by       uuid,
  updated_at       timestamptz NOT NULL DEFAULT now(),
  row_version      integer NOT NULL DEFAULT 1,
  PRIMARY KEY (tenant_id, payout_id),
  FOREIGN KEY (tenant_id, txn_date, txn_id) REFERENCES investor.investor_txn (tenant_id, txn_date, txn_id),
  FOREIGN KEY (tenant_id, folio_id) REFERENCES investor.folio (tenant_id, folio_id),
  FOREIGN KEY (tenant_id, status_load_run_id) REFERENCES investor.load_run (tenant_id, load_run_id),
  CHECK ((state = 'PAID') = (paid_on IS NOT NULL AND bank_reference IS NOT NULL))
);
CREATE TRIGGER payout_version BEFORE UPDATE ON investor.payout FOR EACH ROW EXECUTE FUNCTION platform.tg_bump_version();
CREATE TRIGGER payout_a_actor BEFORE INSERT OR UPDATE ON investor.payout FOR EACH ROW EXECUTE FUNCTION platform.tg_set_actor('created_by');
CREATE TRIGGER payout_b_fixed BEFORE UPDATE OR DELETE ON investor.payout
  FOR EACH ROW EXECUTE FUNCTION platform.tg_fixed_except('state', 'status_load_run_id', 'paid_on', 'bank_reference');
SELECT pg_temp.make_state_machine('investor', 'payout', 'state', ARRAY['payout_id'], ARRAY['uuid']);
INSERT INTO investor.payout_transition (from_state, to_state, cause) VALUES
  ('(NEW)','DUE','CREATE'),
  ('DUE','PAYOUT_INITIATED','STATE_CHANGE'),
  ('PAYOUT_INITIATED','PAID','STATE_CHANGE'),
  ('PAYOUT_INITIATED','PAYOUT_FAILED','STATE_CHANGE'),
  ('PAYOUT_FAILED','REPROCESSED','STATE_CHANGE'),
  ('REPROCESSED','PAID','STATE_CHANGE'),
  ('REPROCESSED','PAYOUT_FAILED','STATE_CHANGE');
CREATE OR REPLACE FUNCTION investor.tg_payout_rules() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE v_status text;
BEGIN
  IF TG_OP = 'INSERT' THEN
    NEW.status_load_run_id := NULL; NEW.paid_on := NULL; NEW.bank_reference := NULL;
    IF NOT EXISTS (SELECT 1 FROM investor.investor_txn t
                    WHERE t.tenant_id = NEW.tenant_id AND t.txn_date = NEW.txn_date AND t.txn_id = NEW.txn_id
                      AND t.folio_id = NEW.folio_id
                      AND t.txn_type = CASE NEW.payout_kind WHEN 'REDEMPTION' THEN 'REDEMPTION' WHEN 'SWP' THEN 'SWP'
                                                            ELSE 'IDCW_PAYOUT' END) THEN
      RAISE EXCEPTION 'WRONG_TRANSACTION: a % payout needs a % transaction of the same folio', NEW.payout_kind, NEW.payout_kind
        USING ERRCODE = '23514';
    END IF;
    RETURN NEW;
  END IF;
  IF NEW.state = OLD.state THEN
    IF (NEW.status_load_run_id, NEW.paid_on, NEW.bank_reference) IS DISTINCT FROM (OLD.status_load_run_id, OLD.paid_on, OLD.bank_reference) THEN
      RAISE EXCEPTION 'IMMUTABLE_RECORD: payout % status details change only with a status move', OLD.payout_id USING ERRCODE = '42501';
    END IF;
    RETURN NEW;
  END IF;
  IF NEW.status_load_run_id IS NOT DISTINCT FROM OLD.status_load_run_id THEN
    RAISE EXCEPTION 'MIRROR_FIELD: payout % moves only on a bank or RTA status in a new load run (D-52)', OLD.payout_id USING ERRCODE = '42501';
  END IF;
  PERFORM investor.check_load_run(NEW.tenant_id, NEW.status_load_run_id);
  RETURN NEW;
END $$;
CREATE TRIGGER payout_c_rules BEFORE INSERT OR UPDATE ON investor.payout FOR EACH ROW EXECUTE FUNCTION investor.tg_payout_rules();

-- Service requests (SM; FR-D13-015, FR-D13-024, WF-038):
--   (NEW) -> RECEIVED -> VALIDATED -> SENT_TO_RTA -> COMPLETED | REJECTED;
--   RECEIVED | VALIDATED -> REJECTED; RECEIVED | VALIDATED | SENT_TO_RTA -> CANCELLED (by the investor).
--   * moves are a person's act (AI never acts for an investor, BRL-D13-008), except COMPLETED, which
--     only the RTA feed confirms: it names a RUNNING investor load run;
--   * SENT_TO_RTA needs the RTA's request reference; REJECTED and CANCELLED need a reason;
--   * the due time (from the request type's service level, tenant configuration) never changes.
CREATE TABLE investor.service_request (
  tenant_id        uuid NOT NULL,
  request_id       uuid NOT NULL DEFAULT gen_random_uuid(),
  investor_id      uuid,
  folio_id         uuid,
  request_type     text NOT NULL CHECK (request_type ~ '^[A-Z][A-Z0-9_]*$'),
  channel          text NOT NULL CHECK (channel IN ('EMAIL','WEB','CALL_CENTRE','BRANCH','DISTRIBUTOR','MF_CENTRAL','RTA','OTHER')),
  description      text NOT NULL,
  received_at      timestamptz NOT NULL DEFAULT clock_timestamp(),
  due_at           timestamptz NOT NULL,
  state            text NOT NULL DEFAULT 'RECEIVED',
  rta_request_ref  text,
  status_reason    text,
  completion_load_run_id uuid,
  recorded_by      uuid,
  updated_at       timestamptz NOT NULL DEFAULT now(),
  row_version      integer NOT NULL DEFAULT 1,
  PRIMARY KEY (tenant_id, request_id),
  FOREIGN KEY (tenant_id, investor_id) REFERENCES investor.investor (tenant_id, investor_id),
  FOREIGN KEY (tenant_id, folio_id) REFERENCES investor.folio (tenant_id, folio_id),
  FOREIGN KEY (tenant_id, completion_load_run_id) REFERENCES investor.load_run (tenant_id, load_run_id),
  CHECK (investor_id IS NOT NULL OR folio_id IS NOT NULL),
  CHECK (due_at > received_at),
  CHECK (state NOT IN ('SENT_TO_RTA','COMPLETED') OR rta_request_ref IS NOT NULL),
  CHECK ((state = 'COMPLETED') = (completion_load_run_id IS NOT NULL)),
  CHECK (state NOT IN ('REJECTED','CANCELLED') OR length(btrim(coalesce(status_reason, ''))) > 0)
);
CREATE TRIGGER service_request_version BEFORE UPDATE ON investor.service_request FOR EACH ROW EXECUTE FUNCTION platform.tg_bump_version();
CREATE TRIGGER service_request_a_actor BEFORE INSERT OR UPDATE ON investor.service_request
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_actor('recorded_by');
CREATE TRIGGER service_request_b_human BEFORE UPDATE ON investor.service_request
  FOR EACH ROW EXECUTE FUNCTION platform.tg_human_moves('state', 'VALIDATED,SENT_TO_RTA,REJECTED,CANCELLED');
CREATE TRIGGER service_request_c_fixed BEFORE UPDATE OR DELETE ON investor.service_request
  FOR EACH ROW EXECUTE FUNCTION platform.tg_fixed_except('state', 'rta_request_ref', 'status_reason', 'completion_load_run_id');
SELECT pg_temp.make_state_machine('investor', 'service_request', 'state', ARRAY['request_id'], ARRAY['uuid']);
INSERT INTO investor.service_request_transition (from_state, to_state, cause) VALUES
  ('(NEW)','RECEIVED','CREATE'),
  ('RECEIVED','VALIDATED','STATE_CHANGE'),
  ('VALIDATED','SENT_TO_RTA','STATE_CHANGE'),
  ('SENT_TO_RTA','COMPLETED','STATE_CHANGE'),
  ('SENT_TO_RTA','REJECTED','STATE_CHANGE'),
  ('RECEIVED','REJECTED','STATE_CHANGE'),
  ('VALIDATED','REJECTED','STATE_CHANGE'),
  ('RECEIVED','CANCELLED','STATE_CHANGE'),
  ('VALIDATED','CANCELLED','STATE_CHANGE'),
  ('SENT_TO_RTA','CANCELLED','STATE_CHANGE');
CREATE OR REPLACE FUNCTION investor.tg_service_request_rules() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE v_status text;
BEGIN
  IF TG_OP = 'INSERT' THEN
    NEW.received_at := clock_timestamp(); NEW.completion_load_run_id := NULL; NEW.rta_request_ref := NULL;
    RETURN NEW;
  END IF;
  IF OLD.state IN ('COMPLETED','REJECTED','CANCELLED') THEN
    RAISE EXCEPTION 'IMMUTABLE_RECORD: service request % is %', OLD.request_id, OLD.state USING ERRCODE = '42501';
  END IF;
  IF OLD.rta_request_ref IS NOT NULL AND NEW.rta_request_ref IS DISTINCT FROM OLD.rta_request_ref THEN
    RAISE EXCEPTION 'IMMUTABLE_RECORD: the RTA reference of request % is set once', OLD.request_id USING ERRCODE = '42501';
  END IF;
  IF NEW.state = 'COMPLETED' AND OLD.state <> 'COMPLETED' THEN
    -- Only the RTA feed confirms completion (FR-D13-024): a RUNNING load run, run by the acting user.
    PERFORM investor.check_load_run(NEW.tenant_id, NEW.completion_load_run_id);
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER service_request_d_rules BEFORE INSERT OR UPDATE ON investor.service_request
  FOR EACH ROW EXECUTE FUNCTION investor.tg_service_request_rules();

-- A flag on an investor, folio or transaction record raised by a check or a person, until the RTA
-- corrects the record (SM; D-53, BRL-D13-006; event INVESTOR_DATA_FLAGGED).
--   (NEW) -> OPEN -> SENT_TO_RTA -> CLEARED; OPEN | SENT_TO_RTA -> WITHDRAWN  [ASSUMPTION — owner Q99].
--   SENT_TO_RTA names the correction service request; CLEARED names the investor load run that
--   brought the corrected record; WITHDRAWN is a person's act with a reason.
CREATE TABLE investor.data_flag (
  tenant_id        uuid NOT NULL,
  flag_id          uuid NOT NULL DEFAULT gen_random_uuid(),
  subject_type     text NOT NULL CHECK (subject_type IN ('INVESTOR','FOLIO','TXN')),
  investor_id      uuid,
  folio_id         uuid,
  txn_date         date,
  txn_id           uuid,
  field_name       text NOT NULL,
  reason           text NOT NULL CHECK (length(btrim(reason)) > 0),
  state            text NOT NULL DEFAULT 'OPEN',
  correction_request_id uuid,
  cleared_by_load_run_id uuid,
  withdraw_reason  text,
  raised_by        uuid,
  raised_at        timestamptz NOT NULL DEFAULT clock_timestamp(),
  updated_at       timestamptz NOT NULL DEFAULT now(),
  row_version      integer NOT NULL DEFAULT 1,
  PRIMARY KEY (tenant_id, flag_id),
  FOREIGN KEY (tenant_id, investor_id) REFERENCES investor.investor (tenant_id, investor_id),
  FOREIGN KEY (tenant_id, folio_id) REFERENCES investor.folio (tenant_id, folio_id),
  FOREIGN KEY (tenant_id, txn_date, txn_id) REFERENCES investor.investor_txn (tenant_id, txn_date, txn_id),
  FOREIGN KEY (tenant_id, correction_request_id) REFERENCES investor.service_request (tenant_id, request_id),
  FOREIGN KEY (tenant_id, cleared_by_load_run_id) REFERENCES investor.load_run (tenant_id, load_run_id),
  CHECK ((subject_type = 'INVESTOR') = (investor_id IS NOT NULL)),
  CHECK ((subject_type = 'FOLIO') = (folio_id IS NOT NULL)),
  CHECK ((subject_type = 'TXN') = (txn_id IS NOT NULL)),
  CHECK ((txn_date IS NULL) = (txn_id IS NULL)),
  CHECK (state NOT IN ('SENT_TO_RTA','CLEARED') OR correction_request_id IS NOT NULL),
  CHECK ((state = 'CLEARED') = (cleared_by_load_run_id IS NOT NULL)),
  CHECK (state <> 'WITHDRAWN' OR length(btrim(coalesce(withdraw_reason, ''))) > 0)
);
CREATE TRIGGER data_flag_version BEFORE UPDATE ON investor.data_flag FOR EACH ROW EXECUTE FUNCTION platform.tg_bump_version();
CREATE TRIGGER data_flag_a_actor BEFORE INSERT OR UPDATE ON investor.data_flag
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_actor('raised_by');
CREATE TRIGGER data_flag_b_human BEFORE UPDATE ON investor.data_flag
  FOR EACH ROW EXECUTE FUNCTION platform.tg_human_moves('state', 'SENT_TO_RTA,WITHDRAWN');
CREATE TRIGGER data_flag_c_fixed BEFORE UPDATE OR DELETE ON investor.data_flag
  FOR EACH ROW EXECUTE FUNCTION platform.tg_fixed_except('state', 'correction_request_id', 'cleared_by_load_run_id', 'withdraw_reason');
SELECT pg_temp.make_state_machine('investor', 'data_flag', 'state', ARRAY['flag_id'], ARRAY['uuid']);
INSERT INTO investor.data_flag_transition (from_state, to_state, cause) VALUES
  ('(NEW)','OPEN','CREATE'),
  ('OPEN','SENT_TO_RTA','STATE_CHANGE'),
  ('SENT_TO_RTA','CLEARED','STATE_CHANGE'),
  ('OPEN','WITHDRAWN','STATE_CHANGE'),
  ('SENT_TO_RTA','WITHDRAWN','STATE_CHANGE');
CREATE OR REPLACE FUNCTION investor.tg_data_flag_rules() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE v_status text;
BEGIN
  IF TG_OP = 'INSERT' THEN
    NEW.correction_request_id := NULL; NEW.cleared_by_load_run_id := NULL; NEW.withdraw_reason := NULL;
    RETURN NEW;
  END IF;
  IF OLD.state IN ('CLEARED','WITHDRAWN') THEN
    RAISE EXCEPTION 'IMMUTABLE_RECORD: flag % is %', OLD.flag_id, OLD.state USING ERRCODE = '42501';
  END IF;
  IF OLD.correction_request_id IS NOT NULL AND NEW.correction_request_id IS DISTINCT FROM OLD.correction_request_id THEN
    RAISE EXCEPTION 'IMMUTABLE_RECORD: the correction request of flag % is set once', OLD.flag_id USING ERRCODE = '42501';
  END IF;
  IF NEW.state = 'CLEARED' AND OLD.state <> 'CLEARED' THEN
    -- Cleared only by the RTA feed that brought the corrected record (D-53).
    PERFORM investor.check_load_run(NEW.tenant_id, NEW.cleared_by_load_run_id);
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER data_flag_d_rules BEFORE INSERT OR UPDATE ON investor.data_flag
  FOR EACH ROW EXECUTE FUNCTION investor.tg_data_flag_rules();

-- Complaints (SM; FR-D13-016, FR-D13-025, FR-D13-026, WF-038):
--   (NEW) -> RECEIVED -> ACKNOWLEDGED -> UNDER_INVESTIGATION -> RESOLVED -> CLOSED;
--   RESOLVED | CLOSED -> REOPENED -> UNDER_INVESTIGATION; RESOLVED | CLOSED -> IN_REVIEW (SCORES
--   review) -> UNDER_INVESTIGATION | RESOLVED; RESOLVED | CLOSED | IN_REVIEW -> IN_ODR -> RESOLVED | CLOSED
--   (FR-D13-025 names the states; the moves between them are [ASSUMPTION — owner Q99]).
--   * every move is a person's act (AI never closes a complaint, BRL-D13-008);
--   * RESOLVED needs the resolution note and the approval of the reply (Investor Service Supervisor);
--   * CLOSED needs the resolution note and root cause and is recorded by an active human
--     (BRL-D13-010); a SCORES complaint closes only once SEBI has closed it on SCORES (scores_closed_on);
--   * a SCORES complaint carries its SCORES reference, an ODR case its ODR reference;
--   * the source, the due time (from the source's deadline parameter) and the receipt never change.
CREATE TABLE investor.complaint (
  tenant_id        uuid NOT NULL,
  complaint_id     uuid NOT NULL DEFAULT gen_random_uuid(),
  investor_id      uuid,
  folio_id         uuid,
  source           text NOT NULL CHECK (source IN ('EMAIL','WEB','BRANCH','CALL_CENTRE','DISTRIBUTOR','SCORES','ODR','RTA','OTHER')),
  category_code    text NOT NULL,
  description      text NOT NULL,
  received_at      timestamptz NOT NULL DEFAULT clock_timestamp(),
  due_at           timestamptz NOT NULL,
  state            text NOT NULL DEFAULT 'RECEIVED',
  scores_ref       text,
  scores_atr_uploaded_on date,
  scores_closed_on date,
  odr_ref          text,
  odr_outcome      text,
  escalation_level smallint NOT NULL DEFAULT 0 CHECK (escalation_level >= 0),
  resolution_note  text,
  root_cause_code  text,
  reply_approval_request_id uuid,
  closed_by        uuid,
  closed_at        timestamptz,
  recorded_by      uuid,
  updated_at       timestamptz NOT NULL DEFAULT now(),
  row_version      integer NOT NULL DEFAULT 1,
  PRIMARY KEY (tenant_id, complaint_id),
  FOREIGN KEY (tenant_id, investor_id) REFERENCES investor.investor (tenant_id, investor_id),
  FOREIGN KEY (tenant_id, folio_id) REFERENCES investor.folio (tenant_id, folio_id),
  CHECK (due_at > received_at),
  CHECK (source <> 'SCORES' OR scores_ref IS NOT NULL),
  CHECK (state <> 'IN_REVIEW' OR scores_ref IS NOT NULL),
  CHECK (state <> 'IN_ODR' OR odr_ref IS NOT NULL),
  CHECK (state NOT IN ('RESOLVED','CLOSED') OR (length(btrim(coalesce(resolution_note, ''))) > 0 AND reply_approval_request_id IS NOT NULL)),
  CHECK (state <> 'CLOSED' OR (root_cause_code IS NOT NULL AND closed_by IS NOT NULL)),
  CHECK (state <> 'CLOSED' OR source <> 'SCORES' OR scores_closed_on IS NOT NULL)
);
CREATE TRIGGER complaint_version BEFORE UPDATE ON investor.complaint FOR EACH ROW EXECUTE FUNCTION platform.tg_bump_version();
CREATE TRIGGER complaint_a_actor BEFORE INSERT OR UPDATE ON investor.complaint
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_actor('recorded_by');
CREATE TRIGGER complaint_b_human BEFORE UPDATE ON investor.complaint
  FOR EACH ROW EXECUTE FUNCTION platform.tg_human_moves('state', '*');
CREATE TRIGGER complaint_c_checker BEFORE INSERT OR UPDATE ON investor.complaint
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_checker('closed_by', 'state', 'CLOSED', '', 'closed_at');
CREATE OR REPLACE FUNCTION investor.tg_complaint_rules() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  IF TG_OP = 'DELETE' THEN
    RAISE EXCEPTION 'IMMUTABLE_RECORD: complaints are never deleted' USING ERRCODE = '42501';
  END IF;
  IF TG_OP = 'INSERT' THEN
    NEW.received_at := clock_timestamp();
    RETURN NEW;
  END IF;
  IF (NEW.investor_id, NEW.folio_id, NEW.source, NEW.received_at, NEW.due_at, NEW.description)
     IS DISTINCT FROM (OLD.investor_id, OLD.folio_id, OLD.source, OLD.received_at, OLD.due_at, OLD.description) THEN
    RAISE EXCEPTION 'IMMUTABLE_RECORD: the source, subject and deadline of complaint % never change', OLD.complaint_id USING ERRCODE = '42501';
  END IF;
  IF (OLD.scores_ref IS NOT NULL AND NEW.scores_ref IS DISTINCT FROM OLD.scores_ref)
     OR (OLD.odr_ref IS NOT NULL AND NEW.odr_ref IS DISTINCT FROM OLD.odr_ref)
     OR (OLD.scores_closed_on IS NOT NULL AND NEW.scores_closed_on IS DISTINCT FROM OLD.scores_closed_on) THEN
    RAISE EXCEPTION 'IMMUTABLE_RECORD: SCORES and ODR references of complaint % are set once', OLD.complaint_id USING ERRCODE = '42501';
  END IF;
  IF NEW.escalation_level < OLD.escalation_level THEN
    RAISE EXCEPTION 'ILLEGAL_CHANGE: escalation of complaint % only goes up', OLD.complaint_id USING ERRCODE = '23514';
  END IF;
  IF OLD.state = 'CLOSED' AND NEW.state = 'CLOSED' AND to_jsonb(NEW) - ARRAY['updated_at','row_version'] IS DISTINCT FROM to_jsonb(OLD) - ARRAY['updated_at','row_version'] THEN
    RAISE EXCEPTION 'IMMUTABLE_RECORD: complaint % is closed; reopen it first', OLD.complaint_id USING ERRCODE = '42501';
  END IF;
  IF NEW.state = 'REOPENED' AND OLD.state <> 'REOPENED' THEN
    -- A reopened complaint needs a new resolution and approval; the previous ones stay in the history
    -- (complaint_history records the moves; the old note is in the audit trail, B8).
    NEW.closed_by := NULL; NEW.closed_at := NULL; NEW.resolution_note := NULL; NEW.reply_approval_request_id := NULL;
    NEW.root_cause_code := NULL;
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER complaint_d_rules BEFORE INSERT OR UPDATE OR DELETE ON investor.complaint
  FOR EACH ROW EXECUTE FUNCTION investor.tg_complaint_rules();
SELECT pg_temp.make_state_machine('investor', 'complaint', 'state', ARRAY['complaint_id'], ARRAY['uuid']);
INSERT INTO investor.complaint_transition (from_state, to_state, cause) VALUES
  ('(NEW)','RECEIVED','CREATE'),
  ('RECEIVED','ACKNOWLEDGED','STATE_CHANGE'),
  ('ACKNOWLEDGED','UNDER_INVESTIGATION','STATE_CHANGE'),
  ('UNDER_INVESTIGATION','RESOLVED','STATE_CHANGE'),
  ('RESOLVED','CLOSED','STATE_CHANGE'),
  ('RESOLVED','REOPENED','STATE_CHANGE'),
  ('CLOSED','REOPENED','STATE_CHANGE'),
  ('REOPENED','UNDER_INVESTIGATION','STATE_CHANGE'),
  ('RESOLVED','IN_REVIEW','STATE_CHANGE'),
  ('CLOSED','IN_REVIEW','STATE_CHANGE'),
  ('IN_REVIEW','UNDER_INVESTIGATION','STATE_CHANGE'),
  ('IN_REVIEW','RESOLVED','STATE_CHANGE'),
  ('RESOLVED','IN_ODR','STATE_CHANGE'),
  ('CLOSED','IN_ODR','STATE_CHANGE'),
  ('IN_REVIEW','IN_ODR','STATE_CHANGE'),
  ('IN_ODR','RESOLVED','STATE_CHANGE'),
  ('IN_ODR','CLOSED','STATE_CHANGE');
-- The transactions and service requests a complaint concerns (insert-only links).
CREATE TABLE investor.complaint_link (
  tenant_id        uuid NOT NULL,
  link_id          uuid NOT NULL DEFAULT gen_random_uuid(),
  complaint_id     uuid NOT NULL,
  txn_date         date,
  txn_id           uuid,
  request_id       uuid,
  linked_by        uuid,
  linked_at        timestamptz NOT NULL DEFAULT clock_timestamp(),
  PRIMARY KEY (tenant_id, link_id),
  FOREIGN KEY (tenant_id, complaint_id) REFERENCES investor.complaint (tenant_id, complaint_id),
  FOREIGN KEY (tenant_id, txn_date, txn_id) REFERENCES investor.investor_txn (tenant_id, txn_date, txn_id),
  FOREIGN KEY (tenant_id, request_id) REFERENCES investor.service_request (tenant_id, request_id),
  CHECK ((txn_id IS NULL) <> (request_id IS NULL)),
  CHECK ((txn_date IS NULL) = (txn_id IS NULL))
);
SELECT pg_temp.make_insert_only('investor.complaint_link');
CREATE TRIGGER complaint_link_actor BEFORE INSERT ON investor.complaint_link
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_actor('linked_by');

-- Purpose register for personal data (VR; NFR-PRIV-002, BRL-D13-004, BRL-D13-011).  The legal basis
-- is consent or a legitimate use [REG — DPDP Act 2023 s.4, s.7; VAL]; at most one APPROVED version
-- per purpose.
CREATE TABLE investor.purpose (
  tenant_id        uuid NOT NULL REFERENCES platform.tenant,
  purpose_code     text NOT NULL CHECK (purpose_code ~ '^[A-Z][A-Z0-9_]*$'),
  version_no       integer NOT NULL CHECK (version_no > 0),
  description      text NOT NULL,
  legal_basis      text NOT NULL CHECK (legal_basis IN ('CONSENT','LEGITIMATE_USE')),
  retention_class_code text NOT NULL,           -- ID reference to documents.retention_class (M4)
  status           text NOT NULL DEFAULT 'DRAFT',
  maker_user_id    uuid NOT NULL,
  approved_by      uuid,
  approved_at      timestamptz,
  approval_request_id uuid,
  created_at       timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (tenant_id, purpose_code, version_no),
  CHECK (status NOT IN ('APPROVED','SUPERSEDED') OR (approval_request_id IS NOT NULL AND approved_by IS NOT NULL)),
  CONSTRAINT purpose_one_approved EXCLUDE USING btree (tenant_id WITH =, purpose_code WITH =)
    WHERE (status = 'APPROVED') DEFERRABLE INITIALLY DEFERRED
);
SELECT pg_temp.make_vr('investor', 'purpose', ARRAY['purpose_code','version_no'], ARRAY['text','integer']);
CREATE TRIGGER vr_x_checker BEFORE INSERT OR UPDATE ON investor.purpose
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_checker('approved_by', 'status', 'APPROVED', 'maker_user_id', 'approved_at');

-- Consents per purpose (BT, §3.1 rule 1).  The anchor fixes the investor and purpose (one per
-- pair); versions say GRANTED or WITHDRAWN from when, with the evidence.  A withdrawal is a new
-- version (BRL-D13-004), so the history stays.
CREATE TABLE investor.consent (
  tenant_id        uuid NOT NULL,
  consent_id       uuid NOT NULL DEFAULT gen_random_uuid(),
  investor_id      uuid NOT NULL,
  purpose_code     text NOT NULL,
  created_at       timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (tenant_id, consent_id),
  UNIQUE (tenant_id, investor_id, purpose_code),
  FOREIGN KEY (tenant_id, investor_id) REFERENCES investor.investor (tenant_id, investor_id)
);
SELECT pg_temp.make_insert_only('investor.consent');
CREATE TABLE investor.consent_version (
  tenant_id        uuid NOT NULL,
  consent_id       uuid NOT NULL,
  valid_period     daterange NOT NULL CHECK (NOT isempty(valid_period) AND lower(valid_period) IS NOT NULL),
  recorded_at      timestamptz NOT NULL DEFAULT clock_timestamp(),
  superseded_at    timestamptz,
  status           text NOT NULL CHECK (status IN ('GRANTED','WITHDRAWN')),
  captured_via     text NOT NULL,
  notice_version   text NOT NULL,
  evidence_ref     text NOT NULL,
  source_system    text NOT NULL,
  load_run_id      uuid,
  recorded_by      uuid,
  PRIMARY KEY (tenant_id, consent_id, valid_period, recorded_at),
  FOREIGN KEY (tenant_id, consent_id) REFERENCES investor.consent (tenant_id, consent_id),
  FOREIGN KEY (tenant_id, load_run_id) REFERENCES investor.load_run (tenant_id, load_run_id),
  EXCLUDE USING gist (tenant_id WITH =, consent_id WITH =, valid_period WITH &&)
    WHERE (superseded_at IS NULL) DEFERRABLE INITIALLY DEFERRED
);
SELECT pg_temp.make_bitemporal('investor.consent_version', ARRAY['tenant_id','consent_id']);
-- Who recorded a consent (review STEP-16d round 1, finding 9): the acting user.  A person records
-- one captured by the AMC (with its evidence); a service identity only inside a RUNNING investor
-- load run that it runs (a consent captured by the RTA or a platform and loaded from its feed).
-- Continuation rows written by the bi-temporal triggers keep the row they continue (BT-5).
-- Named after bt_stamp, so it sees the stamped row.
CREATE OR REPLACE FUNCTION investor.tg_consent_recorder() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE v_service boolean;
BEGIN
  IF platform.bt_is_continuation(TG_RELID, to_jsonb(NEW)) THEN RETURN NEW; END IF;
  NEW.recorded_by := platform.current_user_id();
  SELECT u.is_service_identity INTO v_service FROM identity.app_user u
   WHERE u.tenant_id = NEW.tenant_id AND u.user_id = NEW.recorded_by AND u.status = 'ACTIVE';
  IF v_service IS NULL THEN
    RAISE EXCEPTION 'NO_ACTOR: a consent is recorded by an active user of the tenant' USING ERRCODE = '42501';
  END IF;
  IF v_service THEN
    IF NEW.load_run_id IS NULL THEN
      RAISE EXCEPTION 'NOT_A_PERSON: a service identity records a consent only from a feed it is loading (BRL-D13-004)'
        USING ERRCODE = '42501';
    END IF;
    PERFORM investor.check_load_run(NEW.tenant_id, NEW.load_run_id);
  ELSIF NEW.load_run_id IS NOT NULL THEN
    RAISE EXCEPTION 'NOT_THE_LOADER: a person does not record a consent under a load run' USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER consent_recorder BEFORE INSERT ON investor.consent_version
  FOR EACH ROW EXECUTE FUNCTION investor.tg_consent_recorder();
ALTER TABLE investor.consent_version ALTER COLUMN recorded_by SET NOT NULL;

-- Messages to investors (SM; FR-D13-017, owner decision D-55): AMC OS prepares, consent-checks and
-- tracks; the RTA or the AMC's own provider sends.
--   (NEW) -> PREPARED -> HANDED_OVER -> DELIVERED | FAILED; PREPARED -> BLOCKED | CANCELLED
--   [ASSUMPTION — owner Q99].
--   * HANDED_OVER is a person's act (AI never sends, BRL-D13-008) and needs the APPROVED purpose
--     version; when its legal basis is CONSENT, a current GRANTED consent of the investor for that
--     purpose valid today (BRL-D13-011) - checked at the move, under the consent key lock;
--   * BLOCKED records that the check failed; the sender is never AMC OS.
CREATE TABLE investor.communication (
  tenant_id        uuid NOT NULL,
  communication_id uuid NOT NULL DEFAULT gen_random_uuid(),
  investor_id      uuid NOT NULL,
  folio_id         uuid,
  purpose_code     text NOT NULL,
  purpose_version_no integer NOT NULL,
  channel          text NOT NULL CHECK (channel IN ('EMAIL','SMS','WHATSAPP','LETTER')),
  template_document_id uuid,                    -- ID reference to documents.document (M4)
  content_document_id  uuid,                    -- ID reference to documents.document (M4)
  sender           text NOT NULL CHECK (sender IN ('RTA','AMC_PROVIDER')),
  provider_message_ref text,
  state            text NOT NULL DEFAULT 'PREPARED',
  status_reason    text,
  prepared_by      uuid,
  handed_over_by   uuid,
  handed_over_at   timestamptz,
  created_at       timestamptz NOT NULL DEFAULT clock_timestamp(),
  updated_at       timestamptz NOT NULL DEFAULT now(),
  row_version      integer NOT NULL DEFAULT 1,
  PRIMARY KEY (tenant_id, communication_id),
  FOREIGN KEY (tenant_id, investor_id) REFERENCES investor.investor (tenant_id, investor_id),
  FOREIGN KEY (tenant_id, folio_id) REFERENCES investor.folio (tenant_id, folio_id),
  FOREIGN KEY (tenant_id, purpose_code, purpose_version_no) REFERENCES investor.purpose (tenant_id, purpose_code, version_no),
  CHECK ((state IN ('HANDED_OVER','DELIVERED','FAILED')) = (handed_over_by IS NOT NULL)),
  CHECK (state NOT IN ('BLOCKED','FAILED','CANCELLED') OR length(btrim(coalesce(status_reason, ''))) > 0)
);
CREATE TRIGGER communication_version BEFORE UPDATE ON investor.communication FOR EACH ROW EXECUTE FUNCTION platform.tg_bump_version();
CREATE TRIGGER communication_a_actor BEFORE INSERT OR UPDATE ON investor.communication
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_actor('prepared_by');
CREATE TRIGGER communication_b_checker BEFORE INSERT OR UPDATE ON investor.communication
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_checker('handed_over_by', 'state', 'HANDED_OVER', '', 'handed_over_at');
CREATE TRIGGER communication_c_fixed BEFORE UPDATE OR DELETE ON investor.communication
  FOR EACH ROW EXECUTE FUNCTION platform.tg_fixed_except('state', 'status_reason', 'provider_message_ref', 'handed_over_by', 'handed_over_at');
SELECT pg_temp.make_state_machine('investor', 'communication', 'state', ARRAY['communication_id'], ARRAY['uuid']);
INSERT INTO investor.communication_transition (from_state, to_state, cause) VALUES
  ('(NEW)','PREPARED','CREATE'),
  ('PREPARED','HANDED_OVER','STATE_CHANGE'),
  ('PREPARED','BLOCKED','STATE_CHANGE'),
  ('PREPARED','CANCELLED','STATE_CHANGE'),
  ('HANDED_OVER','DELIVERED','STATE_CHANGE'),
  ('HANDED_OVER','FAILED','STATE_CHANGE');
CREATE OR REPLACE FUNCTION investor.tg_communication_consent() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE v_basis text; v_status text; v_consent uuid;
BEGIN
  IF NEW.state = 'HANDED_OVER' AND OLD.state <> 'HANDED_OVER' THEN
    SELECT legal_basis, status INTO v_basis, v_status FROM investor.purpose
     WHERE tenant_id = NEW.tenant_id AND purpose_code = NEW.purpose_code AND version_no = NEW.purpose_version_no;
    IF v_status IS DISTINCT FROM 'APPROVED' THEN
      RAISE EXCEPTION 'PURPOSE_NOT_APPROVED: purpose %/% is %', NEW.purpose_code, NEW.purpose_version_no, v_status USING ERRCODE = '23514';
    END IF;
    IF v_basis = 'CONSENT' THEN
      SELECT consent_id INTO v_consent FROM investor.consent
       WHERE tenant_id = NEW.tenant_id AND investor_id = NEW.investor_id AND purpose_code = NEW.purpose_code;
      IF v_consent IS NOT NULL THEN
        -- Same key lock as a new consent version or END, so a withdrawal cannot slip in under the check.
        PERFORM platform.bt_lock_key('investor.consent_version', ARRAY['tenant_id','consent_id'],
                                     jsonb_build_object('tenant_id', NEW.tenant_id, 'consent_id', v_consent));
      END IF;
      IF v_consent IS NULL OR NOT EXISTS (
           SELECT 1 FROM investor.consent_version v
            WHERE v.tenant_id = NEW.tenant_id AND v.consent_id = v_consent AND v.superseded_at IS NULL
              AND v.status = 'GRANTED' AND v.valid_period @> platform.today_ist()) THEN
        RAISE EXCEPTION 'NO_CONSENT: investor % has no consent in force for purpose % (BRL-D13-011)', NEW.investor_id, NEW.purpose_code
          USING ERRCODE = '23514';
      END IF;
    END IF;
  END IF;
  IF OLD.state IN ('DELIVERED','FAILED','BLOCKED','CANCELLED') THEN
    RAISE EXCEPTION 'IMMUTABLE_RECORD: communication % is %', OLD.communication_id, OLD.state USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER communication_d_consent BEFORE UPDATE ON investor.communication
  FOR EACH ROW EXECUTE FUNCTION investor.tg_communication_consent();

-- Data-principal rights requests and their deadlines (SM; FR-D13-030, NFR-PRIV-002).
--   (NEW) -> RECEIVED -> IN_PROGRESS -> COMPLETED | REFUSED | FORWARDED_TO_RTA;
--   FORWARDED_TO_RTA -> COMPLETED  [ASSUMPTION — owner Q99].
--   * every move is a person's act (the DPO's team); COMPLETED and REFUSED are recorded by an active
--     human (closed_by); REFUSED needs the legal reason (for example a record the law requires to be
--     kept, NFR-RET-005); FORWARDED_TO_RTA (correction of RTA-held data, FR-D13-031) names the
--     correction service request;
--   * the due time is set from the request type's deadline parameter [REG — DPDP Rules 2025; VAL]
--     and never changes.
CREATE TABLE investor.rights_request (
  tenant_id        uuid NOT NULL,
  rights_request_id uuid NOT NULL DEFAULT gen_random_uuid(),
  investor_id      uuid NOT NULL,
  request_type     text NOT NULL CHECK (request_type IN ('ACCESS','CORRECTION','ERASURE','GRIEVANCE','NOMINATION')),
  received_at      timestamptz NOT NULL DEFAULT clock_timestamp(),
  due_at           timestamptz NOT NULL,
  state            text NOT NULL DEFAULT 'RECEIVED',
  refusal_reason   text,
  correction_request_id uuid,
  closed_by        uuid,
  closed_at        timestamptz,
  recorded_by      uuid,
  updated_at       timestamptz NOT NULL DEFAULT now(),
  row_version      integer NOT NULL DEFAULT 1,
  PRIMARY KEY (tenant_id, rights_request_id),
  FOREIGN KEY (tenant_id, investor_id) REFERENCES investor.investor (tenant_id, investor_id),
  FOREIGN KEY (tenant_id, correction_request_id) REFERENCES investor.service_request (tenant_id, request_id),
  CHECK (due_at > received_at),
  CHECK (state <> 'REFUSED' OR length(btrim(coalesce(refusal_reason, ''))) > 0),
  CHECK (state <> 'FORWARDED_TO_RTA' OR correction_request_id IS NOT NULL),
  CHECK ((state IN ('COMPLETED','REFUSED')) = (closed_by IS NOT NULL))
);
CREATE TRIGGER rights_request_version BEFORE UPDATE ON investor.rights_request FOR EACH ROW EXECUTE FUNCTION platform.tg_bump_version();
CREATE TRIGGER rights_request_a_actor BEFORE INSERT OR UPDATE ON investor.rights_request
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_actor('recorded_by');
CREATE TRIGGER rights_request_b_human BEFORE UPDATE ON investor.rights_request
  FOR EACH ROW EXECUTE FUNCTION platform.tg_human_moves('state', '*');
CREATE TRIGGER rights_request_c_checker BEFORE INSERT OR UPDATE ON investor.rights_request
  FOR EACH ROW EXECUTE FUNCTION platform.tg_set_checker('closed_by', 'state', 'COMPLETED,REFUSED', '', 'closed_at');
CREATE TRIGGER rights_request_d_fixed BEFORE UPDATE OR DELETE ON investor.rights_request
  FOR EACH ROW EXECUTE FUNCTION platform.tg_fixed_except('state', 'refusal_reason', 'correction_request_id', 'closed_by', 'closed_at');
SELECT pg_temp.make_state_machine('investor', 'rights_request', 'state', ARRAY['rights_request_id'], ARRAY['uuid']);
INSERT INTO investor.rights_request_transition (from_state, to_state, cause) VALUES
  ('(NEW)','RECEIVED','CREATE'),
  ('RECEIVED','IN_PROGRESS','STATE_CHANGE'),
  ('IN_PROGRESS','COMPLETED','STATE_CHANGE'),
  ('IN_PROGRESS','REFUSED','STATE_CHANGE'),
  ('IN_PROGRESS','FORWARDED_TO_RTA','STATE_CHANGE'),
  ('FORWARDED_TO_RTA','COMPLETED','STATE_CHANGE');
CREATE OR REPLACE FUNCTION investor.tg_rights_request_closed() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  IF TG_OP = 'INSERT' THEN
    NEW.received_at := clock_timestamp(); NEW.refusal_reason := NULL; NEW.correction_request_id := NULL;
    RETURN NEW;
  END IF;
  IF OLD.state IN ('COMPLETED','REFUSED') THEN
    RAISE EXCEPTION 'IMMUTABLE_RECORD: rights request % is %', OLD.rights_request_id, OLD.state USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER rights_request_e_closed BEFORE INSERT OR UPDATE ON investor.rights_request
  FOR EACH ROW EXECUTE FUNCTION investor.tg_rights_request_closed();

-- Files to MF platforms only where the AMC, not the RTA, sends them (DA-001 §3.5; INT-001 §6).
-- Outbound-instruction pattern: delivery_state and business status (PENDING -> ACCEPTED | REJECTED
-- | CANCELLED [ASSUMPTION — owner Q99]); keys and terms fixed; READY needs the approval request;
-- SENT needs sent_at.  Attempts in investor.platform_file_attempt.
CREATE TABLE investor.platform_file (
  tenant_id        uuid NOT NULL,
  platform_file_id uuid NOT NULL DEFAULT gen_random_uuid(),
  platform_code    text NOT NULL CHECK (platform_code ~ '^[A-Z][A-Z0-9_]*$'),
  file_type        text NOT NULL,
  business_date    date NOT NULL,
  connection_id    uuid NOT NULL,                -- ID reference to operations.connection (M4)
  outbound_file_id uuid,                         -- ID reference to operations.outbound_file (M4)
  idempotency_key  text NOT NULL,
  client_reference text NOT NULL,
  ack_deadline     timestamptz,
  delivery_state   text NOT NULL DEFAULT 'READY',
  business_status  text NOT NULL DEFAULT 'PENDING',
  status_reason    text,
  approval_request_id uuid NOT NULL,
  sent_at          timestamptz,
  created_at       timestamptz NOT NULL DEFAULT now(),
  created_by       uuid DEFAULT platform.current_user_id(),
  updated_at       timestamptz NOT NULL DEFAULT now(),
  row_version      integer NOT NULL DEFAULT 1,
  PRIMARY KEY (tenant_id, platform_file_id),
  UNIQUE (tenant_id, idempotency_key),
  UNIQUE (tenant_id, platform_code, client_reference),
  CHECK (business_status = 'PENDING' OR delivery_state = 'ACKNOWLEDGED'
         OR (business_status = 'CANCELLED' AND delivery_state = 'READY')),
  CHECK (delivery_state = 'READY' OR sent_at IS NOT NULL)
);
CREATE TRIGGER platform_file_version BEFORE UPDATE ON investor.platform_file FOR EACH ROW EXECUTE FUNCTION platform.tg_bump_version();
CREATE TRIGGER platform_file_keys_fixed BEFORE UPDATE ON investor.platform_file
  FOR EACH ROW EXECUTE FUNCTION platform.tg_instruction_keys_fixed();
SELECT pg_temp.make_state_machine('investor', 'platform_file', 'delivery_state', ARRAY['platform_file_id'], ARRAY['uuid'], 'platform_file_delivery');
SELECT pg_temp.add_delivery_transitions('investor.platform_file_delivery_transition');
SELECT pg_temp.make_state_machine('investor', 'platform_file', 'business_status', ARRAY['platform_file_id'], ARRAY['uuid'], 'platform_file_business');
INSERT INTO investor.platform_file_business_transition (from_state, to_state, cause) VALUES
  ('(NEW)','PENDING','CREATE'),
  ('PENDING','ACCEPTED','STATE_CHANGE'),
  ('PENDING','REJECTED','STATE_CHANGE'),
  ('PENDING','CANCELLED','STATE_CHANGE');
SELECT pg_temp.make_attempt_table('investor', 'platform_file', 'platform_file_id');

-- RTA folio references where they differ (§3.4; BT).  Same shape as product.external_identifier;
-- the code types are master.identifier_scheme rows, which may now name FOLIO and INVESTOR.
ALTER TABLE master.identifier_scheme DROP CONSTRAINT identifier_scheme_entity_types_check,
  ADD CONSTRAINT identifier_scheme_entity_types_check CHECK (
    entity_types <@ ARRAY['SECURITY','ISSUER','ISSUER_GROUP','COUNTERPARTY','BENCHMARK','SCHEME','PLAN','FOLIO','INVESTOR']
    AND cardinality(entity_types) > 0);
CREATE TABLE investor.external_identifier (
  tenant_id              uuid NOT NULL,
  external_identifier_id uuid NOT NULL DEFAULT gen_random_uuid(),
  valid_period           daterange NOT NULL CHECK (NOT isempty(valid_period) AND lower(valid_period) IS NOT NULL),
  recorded_at            timestamptz NOT NULL DEFAULT clock_timestamp(),
  superseded_at          timestamptz,
  entity_type            text NOT NULL CHECK (entity_type IN ('FOLIO','INVESTOR')),
  entity_id              uuid NOT NULL,
  scheme_code            text NOT NULL,
  value                  text NOT NULL,
  PRIMARY KEY (tenant_id, external_identifier_id, valid_period, recorded_at),
  FOREIGN KEY (tenant_id, scheme_code) REFERENCES master.identifier_scheme (tenant_id, scheme_code),
  EXCLUDE USING gist (tenant_id WITH =, external_identifier_id WITH =, valid_period WITH &&)
    WHERE (superseded_at IS NULL) DEFERRABLE INITIALLY DEFERRED,
  EXCLUDE USING gist (tenant_id WITH =, scheme_code WITH =, value WITH =, valid_period WITH &&)
    WHERE (superseded_at IS NULL) DEFERRABLE INITIALLY DEFERRED
);
SELECT pg_temp.make_mirror('investor.external_identifier', false);
SELECT pg_temp.make_bitemporal('investor.external_identifier', ARRAY['tenant_id','external_identifier_id']);
CREATE OR REPLACE FUNCTION investor.tg_external_identifier_check() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE v_ok boolean; v_types text[]; v_regex text;
BEGIN
  IF platform.bt_is_continuation(TG_RELID, to_jsonb(NEW)) THEN RETURN NEW; END IF;  -- already checked (BT-5)
  v_ok := CASE NEW.entity_type
    WHEN 'FOLIO'    THEN EXISTS (SELECT 1 FROM investor.folio WHERE tenant_id = NEW.tenant_id AND folio_id = NEW.entity_id)
    WHEN 'INVESTOR' THEN EXISTS (SELECT 1 FROM investor.investor WHERE tenant_id = NEW.tenant_id AND investor_id = NEW.entity_id)
  END;
  IF NOT v_ok THEN
    RAISE EXCEPTION 'UNKNOWN_ENTITY: % % does not exist', NEW.entity_type, NEW.entity_id USING ERRCODE = '23503';
  END IF;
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
CREATE TRIGGER external_identifier_check BEFORE INSERT ON investor.external_identifier
  FOR EACH ROW EXECUTE FUNCTION investor.tg_external_identifier_check();

-- ---------------------------------------------------------------------
-- 06  analytics - reconciliation of the OMS approval copies against Workflow (Reporting module, D16)
-- ---------------------------------------------------------------------
-- Same pattern as analytics.order_compliance_mismatch (DDL-003 §07, owner question Q97): the OMS
-- gates orders on its own copy (trading.approval_ref); this view lists every copy that does not
-- match the Workflow module's request, or whose configuration version is unknown, was never
-- approved or was not the version in force on the decision date (D-77).  Whether that version's
-- approval matrix (BRL-D05-008) put the order within the owner's authority is not checked here:
-- the matrix's setting key is not yet defined (EA-008 catalogue) [DES — owner Q100].  security_invoker: the reader's row-level security applies.
CREATE VIEW analytics.order_approval_mismatch WITH (security_invoker = true) AS
SELECT a.tenant_id, a.order_id, a.order_version, a.approval_ref_id, 'REQUEST_NOT_FOUND'::text AS issue,
       a.decision AS oms_decision, NULL::text AS workflow_status
  FROM trading.approval_ref a
 WHERE a.basis = 'APPROVAL_REQUEST'
   AND NOT EXISTS (SELECT 1 FROM workflow.approval_request r WHERE r.tenant_id = a.tenant_id AND r.request_id = a.request_id)
UNION ALL
SELECT a.tenant_id, a.order_id, a.order_version, a.approval_ref_id,
       CASE WHEN (r.object_type, r.object_id, r.object_version) IS DISTINCT FROM ('trading.order', a.order_id, a.order_version)
            THEN 'REQUEST_OF_OTHER_OBJECT' ELSE 'DECISION_DIFFERS' END,
       a.decision, r.status
  FROM trading.approval_ref a
  JOIN workflow.approval_request r ON r.tenant_id = a.tenant_id AND r.request_id = a.request_id
 WHERE a.basis = 'APPROVAL_REQUEST'
   AND ((r.object_type, r.object_id, r.object_version) IS DISTINCT FROM ('trading.order', a.order_id, a.order_version)
        OR r.status IS DISTINCT FROM a.decision)
UNION ALL
SELECT a.tenant_id, a.order_id, a.order_version, a.approval_ref_id,
       CASE WHEN c.config_version_id IS NULL THEN 'CONFIG_VERSION_NOT_FOUND'
            WHEN c.status NOT IN ('APPROVED','EFFECTIVE','SUPERSEDED') THEN 'CONFIG_VERSION_NOT_APPROVED'
            ELSE 'CONFIG_VERSION_NOT_IN_FORCE' END,
       a.decision, c.status
  FROM trading.approval_ref a
  LEFT JOIN platform.config_version c ON c.tenant_id = a.tenant_id AND c.config_version_id = a.config_version_id
 WHERE a.basis = 'WITHIN_AUTHORITY'
   AND (c.config_version_id IS NULL OR c.status NOT IN ('APPROVED','EFFECTIVE','SUPERSEDED')
        -- D-77: the version in force on the decision's India business date
        OR c.config_version_id IS DISTINCT FROM platform.config_version_in_force(a.tenant_id, (a.decided_at AT TIME ZONE 'Asia/Kolkata')::date));
COMMENT ON VIEW analytics.order_approval_mismatch IS
  'OMS copies of order approvals that do not match the Workflow module''s requests or an approved configuration version (DA-001 §11, EA-003 B2). Empty when all match.';

-- ---------------------------------------------------------------------
-- 07  Row-level security and grants for every new table
-- ---------------------------------------------------------------------
SELECT platform.apply_tenant_rls();

-- Grant only on tables and views that do not have grants yet (the ones created above), so the
-- revokes made by DDL-000 ... DDL-003 stay in force.
DO $$
DECLARE r record;
BEGIN
  FOR r IN
    SELECT n.nspname AS s, c.relname AS t, c.relkind AS k
      FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
     WHERE c.relkind IN ('r','p','v')
       AND n.nspname IN ('workflow','operations','documents','investor','trading','analytics','master')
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
              AND n.nspname IN ('workflow','operations','documents','investor')
  LOOP
    EXECUTE format('REVOKE INSERT, UPDATE ON %I.%I FROM amc_app', r.s, r.t);
  END LOOP;
END $$;

-- Insert-only tables (history, closure, attempt, IO facts and anchors): no UPDATE for the
-- application (the triggers refuse it as well).  Partitions included.  investor.investor_txn keeps
-- UPDATE because its check_status is moved by the trigger of txn_check_result (triggers run with
-- the caller's rights; its own trigger refuses every other change).
DO $$
DECLARE r record;
BEGIN
  FOR r IN SELECT n.nspname AS s, c.relname AS t FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
            WHERE c.relkind IN ('r','p')
              AND n.nspname IN ('workflow','operations','documents','investor','trading')
              AND (c.relname LIKE '%\_history' OR c.relname LIKE '%\_closure' OR c.relname LIKE '%\_attempt'
                   OR (n.nspname, c.relname) IN (('workflow','approval_decision'), ('workflow','delegation'),
                       ('trading','approval_ref'), ('operations','connection'), ('operations','outbound_file'),
                       ('operations','expected_file'), ('operations','expected_file_status'), ('operations','recon_match'),
                       ('operations','break_action'), ('documents','document'), ('documents','disposal_record'),
                       ('investor','investor'), ('investor','bank_account'), ('investor','txn_dedup_key'),
                       ('investor','txn_check_result'), ('investor','unit_lot'), ('investor','unit_lot_use'),
                       ('investor','idcw_expected'), ('investor','complaint_link'), ('investor','consent')))
  LOOP
    EXECUTE format('REVOKE UPDATE ON %I.%I FROM amc_app', r.s, r.t);
  END LOOP;
END $$;
-- History rows and trigger-written tables (investor.txn_dedup_key, investor.txn_current) refuse a
-- direct insert; the application role keeps INSERT because triggers run with the caller's rights
-- (no SECURITY DEFINER before ADR-0020's roles exist).

COMMIT;

-- End of DDL-004.
