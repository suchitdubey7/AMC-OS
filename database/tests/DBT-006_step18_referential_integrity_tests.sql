-- =====================================================================
-- DBT-006  AMC OS - Step 18 referential-integrity and personal-data tests
--          (status: Draft, WP4 / GOV-006 Step 18; DBE-003 §5)
-- Run after every file in database/ddl (DDL-000 ... DDL-006) and after DBT-000 ... DBT-005, whose
-- fixture rows it checks:
--   psql -v ON_ERROR_STOP=1 -f DBT-006_step18_referential_integrity_tests.sql
-- Run as the migration owner (it reads every tenant's rows).  Every test prints PASS or raises an
-- exception (which stops the run).  Planted bad rows are always rolled back.
-- Rule numbers (M1, M2, M4, M12, M21, M22) are DA-001 §1 modelling rules; G4 / G5 are DBE-001 §8.
-- Checks already made by DBT-001 C1-C3 (no float or money, forced RLS, the M3 list, cross-schema
-- foreign keys, tenant-first composite foreign keys) are not repeated here.
-- =====================================================================
\set QUIET on
CREATE OR REPLACE FUNCTION pg_temp.ok(msg text) RETURNS void LANGUAGE plpgsql AS $$
BEGIN RAISE NOTICE 'PASS  %', msg; END $$;

-- ---------------------------------------------------------------------
-- Register of same-schema references that have no declared foreign key (DBE-003 §5.2).
-- A column <x>_id of schema S is a same-schema reference when S has a table named <x>.  M4 says
-- foreign keys are declared inside a schema; these 40 are not (DBE-003 G2, owner question Q107).
-- Kind CHECKED: DBT-006 R5 looks for orphan values.  Kind ID_REFERENCE: M21 makes
-- approval_request_id an ID reference everywhere (DBT fixtures use placeholder request IDs), so
-- it is listed but not checked for orphans.
-- ---------------------------------------------------------------------
CREATE TEMP TABLE ri_register (src_table text, src_column text, kind text, PRIMARY KEY (src_table, src_column));
INSERT INTO ri_register VALUES
 ('analytics.dq_result','pipeline_run_id','CHECKED'),
 ('compliance.regulation_version_closure','regulation_id','CHECKED'),
 ('distribution.certification_closure','distributor_id','CHECKED'),
 ('distribution.channel_assignment_closure','distributor_id','CHECKED'),
 ('distribution.euin_closure','distributor_id','CHECKED'),
 ('distribution.external_identifier_closure','external_identifier_id','CHECKED'),
 ('distribution.kyd_record_closure','distributor_id','CHECKED'),
 ('distribution.rm_mapping_closure','distributor_id','CHECKED'),
 ('documents.legal_hold','document_id','CHECKED'),
 ('execution.broker_limit_closure','broker_id','CHECKED'),
 ('execution.broker_version_closure','broker_id','CHECKED'),
 ('execution.brokerage_rate_closure','broker_id','CHECKED'),
 ('investor.bank_account_version_closure','bank_account_id','CHECKED'),
 ('investor.consent_version_closure','consent_id','CHECKED'),
 ('investor.external_identifier_closure','external_identifier_id','CHECKED'),
 ('investor.folio_holder_closure','folio_id','CHECKED'),
 ('investor.investor_version_closure','investor_id','CHECKED'),
 ('investor.nominee_closure','folio_id','CHECKED'),
 ('master.benchmark_version_closure','benchmark_id','CHECKED'),
 ('master.counterparty_version_closure','counterparty_id','CHECKED'),
 ('master.external_identifier_closure','external_identifier_id','CHECKED'),
 ('master.issuer_version_closure','issuer_id','CHECKED'),
 ('master.security_schedule_closure','security_id','CHECKED'),
 ('master.security_version_closure','security_id','CHECKED'),
 ('operations.connection_version_closure','connection_id','CHECKED'),
 ('operations.expected_file_version_closure','expected_file_id','CHECKED'),
 ('operations.inbound_file','connection_id','CHECKED'),
 ('operations.load_run','inbound_file_id','CHECKED'),
 ('platform.reporting_line_version_closure','reporting_line_id','CHECKED'),
 ('platform.subscription_version_closure','subscription_id','CHECKED'),
 ('product.benchmark_mapping_closure','scheme_id','CHECKED'),
 ('product.exit_load_slab_closure','plan_id','CHECKED'),
 ('product.external_identifier_closure','external_identifier_id','CHECKED'),
 ('product.fee_schedule_closure','plan_id','CHECKED'),
 ('product.scheme_document_link_closure','scheme_id','CHECKED'),
 ('settlement.ssi_version_closure','ssi_id','CHECKED'),
 ('workflow.approval_chain','approval_request_id','ID_REFERENCE'),
 ('workflow.approval_decision','delegation_id','CHECKED'),
 ('workflow.delegation_version','approval_request_id','ID_REFERENCE'),
 ('workflow.delegation_version_closure','delegation_id','CHECKED');

-- Same-schema references found in the catalogue now: (source table, column, target table, target
-- column, both sides tenant tables).  The target column is the column of the same name, or else the
-- target's only primary-key column besides tenant_id.
CREATE OR REPLACE FUNCTION pg_temp.ri_undeclared()
RETURNS TABLE (src_table text, src_column text, tgt_table text, tgt_column text, tenant_join boolean)
LANGUAGE sql AS $$
  WITH cols AS (
    SELECT n.nspname AS s, c.relname AS t, a.attname AS col, c.oid, a.attnum
      FROM pg_attribute a JOIN pg_class c ON c.oid = a.attrelid JOIN pg_namespace n ON n.oid = c.relnamespace
     WHERE c.relkind IN ('r','p') AND NOT c.relispartition
       AND n.nspname NOT IN ('pg_catalog','information_schema','pg_toast','public')
       AND a.attnum > 0 AND NOT a.attisdropped AND a.attname LIKE '%\_id' AND a.attname <> 'tenant_id'
       AND NOT EXISTS (SELECT 1 FROM pg_constraint k WHERE k.conrelid = c.oid AND k.contype = 'f' AND a.attnum = ANY (k.conkey))
       -- a table's own key column (the only non-tenant primary-key column) is not a reference
       AND NOT (a.attnum = ANY (SELECT unnest(k.conkey) FROM pg_constraint k WHERE k.conrelid = c.oid AND k.contype = 'p')
                AND regexp_replace(a.attname, '_id$', '') = c.relname)
  )
  SELECT cols.s || '.' || cols.t, cols.col, cols.s || '.' || c2.relname,
         coalesce((SELECT z.attname::text FROM pg_attribute z WHERE z.attrelid = c2.oid AND z.attname = cols.col AND NOT z.attisdropped),
                  (SELECT min(a2.attname)::text FROM pg_constraint pk JOIN pg_attribute a2 ON a2.attrelid = pk.conrelid AND a2.attnum = ANY (pk.conkey)
                    WHERE pk.conrelid = c2.oid AND pk.contype = 'p' AND a2.attname <> 'tenant_id'
                   HAVING count(*) = 1)),
         EXISTS (SELECT 1 FROM pg_attribute z WHERE z.attrelid = cols.oid AND z.attname = 'tenant_id')
           AND EXISTS (SELECT 1 FROM pg_attribute z WHERE z.attrelid = c2.oid AND z.attname = 'tenant_id')
    FROM cols
    JOIN pg_namespace n2 ON n2.nspname = cols.s
    JOIN pg_class c2 ON c2.relnamespace = n2.oid AND c2.relname = regexp_replace(cols.col, '_id$', '') AND c2.relkind IN ('r','p')
$$;

-- Orphan values of every CHECKED reference: values with no target row of the same tenant.
CREATE OR REPLACE FUNCTION pg_temp.ri_orphans()
RETURNS TABLE (reference text, orphans bigint) LANGUAGE plpgsql AS $$
DECLARE r record; n bigint;
BEGIN
  FOR r IN SELECT u.* FROM pg_temp.ri_undeclared() u JOIN ri_register g USING (src_table, src_column)
            WHERE g.kind = 'CHECKED' ORDER BY 1, 2 LOOP
    IF r.tgt_column IS NULL THEN
      RAISE EXCEPTION 'R5 FAIL: %.% has no single target column in %', r.src_table, r.src_column, r.tgt_table;
    END IF;
    EXECUTE format('SELECT count(*) FROM %s x WHERE x.%I IS NOT NULL AND NOT EXISTS (SELECT 1 FROM %s y WHERE y.%I = x.%I %s)',
                   r.src_table, r.src_column, r.tgt_table, r.tgt_column, r.src_column,
                   CASE WHEN r.tenant_join THEN 'AND y.tenant_id = x.tenant_id' ELSE '' END) INTO n;
    reference := r.src_table || '.' || r.src_column || ' -> ' || r.tgt_table || '.' || r.tgt_column;
    orphans := n;
    RETURN NEXT;
  END LOOP;
END $$;

-- Every key name, at any depth, of a JSON document (objects inside arrays included).
CREATE OR REPLACE FUNCTION pg_temp.jsonb_keys(j jsonb) RETURNS SETOF text LANGUAGE sql IMMUTABLE AS $$
  WITH RECURSIVE walk(v) AS (
    SELECT j
    UNION ALL
    SELECT e.value FROM walk w, LATERAL (
      SELECT o.value FROM jsonb_each(CASE WHEN jsonb_typeof(w.v) = 'object' THEN w.v ELSE '{}'::jsonb END) o
      UNION ALL
      SELECT x.value FROM jsonb_array_elements(CASE WHEN jsonb_typeof(w.v) = 'array' THEN w.v ELSE '[]'::jsonb END) x) e
  )
  SELECT k FROM walk w, LATERAL jsonb_object_keys(CASE WHEN jsonb_typeof(w.v) = 'object' THEN w.v ELSE '{}'::jsonb END) k
$$;

-- Plain personal-data names: the names an application would use for an unmasked identifier or
-- contact detail of a person (review STEP-18 round 1, findings 2 and 5) [DES].  Used as payload key
-- names (R8) and, except account_number, as column names that must carry a PII comment (R7):
-- settlement.scheme_bank_account_version.account_number is a scheme's own bank account, not a
-- person's, so the column check leaves that one name out; payloads still may not carry it (refer
-- to bank accounts by ID).
CREATE TEMP TABLE plain_pii_name (name text PRIMARY KEY, column_check boolean NOT NULL DEFAULT true);
INSERT INTO plain_pii_name (name) VALUES
 ('pan'), ('pan_number'), ('bank_account_number'), ('mobile'), ('mobile_number'), ('phone'),
 ('phone_number'), ('dob'), ('date_of_birth'), ('birth_date'), ('aadhaar'), ('aadhaar_number'),
 ('ckyc'), ('ckyc_number'), ('investor_name'), ('holder_name'), ('nominee_name'), ('guardian_name'),
 ('first_name'), ('last_name'), ('full_name'), ('person_name'), ('email_address'), ('contact_email'),
 ('postal_address'), ('address_line1'), ('address_line2'), ('pincode');
INSERT INTO plain_pii_name (name, column_check) VALUES ('account_number', false);

-- Personal-data key names for payloads: the names of the columns marked 'PII' (DDL-006) plus the
-- plain names above, except the generic names 'name', 'value' and 'address', which payloads also
-- use for things that are not about a person (DBE-003 §5.4, limitation L3).
CREATE OR REPLACE FUNCTION pg_temp.pii_keys() RETURNS SETOF text LANGUAGE sql STABLE AS $$
  SELECT a.attname::text
    FROM pg_description d JOIN pg_attribute a ON a.attrelid = d.objoid AND a.attnum = d.objsubid
   WHERE d.classoid = 'pg_class'::regclass AND d.objsubid > 0 AND d.description LIKE 'PII:%'
     AND a.attname NOT IN ('name','value','address')
  UNION
  SELECT name FROM plain_pii_name
$$;

-- Payload columns that must hold no personal data unmasked (DA-001 M22; DBE-001 §8 G4).
CREATE TEMP TABLE payload_column (tbl text, col text, why text, PRIMARY KEY (tbl, col));
INSERT INTO payload_column VALUES
 ('audit.audit_event','before_state','audit image'),
 ('audit.audit_event','after_state','audit image'),
 ('platform.outbox_event','payload','event payload'),
 ('trading.order_event','detail','order event detail'),
 ('ai.tool_call_log','input_payload','AI log'),
 ('ai.proposal','payload','AI proposal');

-- Rows of payload columns that carry a personal-data key.
CREATE OR REPLACE FUNCTION pg_temp.pii_in_payloads()
RETURNS TABLE (payload text, pii_key text, n_rows bigint) LANGUAGE plpgsql AS $$
DECLARE r record;
BEGIN
  FOR r IN SELECT * FROM payload_column ORDER BY 1, 2 LOOP
    RETURN QUERY EXECUTE format(
      'SELECT %L::text, k, count(*) FROM %s x, LATERAL pg_temp.jsonb_keys(x.%I) k
        WHERE k IN (SELECT pg_temp.pii_keys()) GROUP BY k', r.tbl || '.' || r.col, r.tbl, r.col);
  END LOOP;
END $$;

-- =====================================================================
-- R1  Every table has a primary key; every tenant table's key starts with tenant_id (M1, M2)
-- =====================================================================
DO $$
DECLARE n int; v text;
BEGIN
  SELECT count(*), string_agg(s.nspname || '.' || k.relname, ', ') INTO n, v
    FROM pg_class k JOIN pg_namespace s ON s.oid = k.relnamespace
   WHERE k.relkind IN ('r','p') AND NOT k.relispartition
     AND s.nspname NOT IN ('pg_catalog','information_schema','pg_toast','public')
     AND NOT EXISTS (SELECT 1 FROM pg_constraint c WHERE c.conrelid = k.oid AND c.contype = 'p');
  IF n <> 0 THEN RAISE EXCEPTION 'R1 FAIL: tables without a primary key: %', v; END IF;
  SELECT count(*), string_agg(s.nspname || '.' || k.relname, ', ') INTO n, v
    FROM pg_class k JOIN pg_namespace s ON s.oid = k.relnamespace
    JOIN pg_constraint c ON c.conrelid = k.oid AND c.contype = 'p'
   WHERE k.relkind IN ('r','p') AND NOT k.relispartition
     AND s.nspname NOT IN ('pg_catalog','information_schema','pg_toast','public')
     AND NOT (s.nspname = 'platform' AND k.relname = 'tenant')
     AND EXISTS (SELECT 1 FROM pg_attribute a WHERE a.attrelid = k.oid AND a.attname = 'tenant_id' AND NOT a.attisdropped)
     AND (SELECT a.attname FROM pg_attribute a WHERE a.attrelid = k.oid AND a.attnum = c.conkey[1]) <> 'tenant_id';
  IF n <> 0 THEN RAISE EXCEPTION 'R1 FAIL: tenant tables whose primary key does not start with tenant_id: %', v; END IF;
  PERFORM pg_temp.ok('R1 every table has a primary key; every tenant table''s key starts with tenant_id');
END $$;

-- =====================================================================
-- R2  Every foreign key is validated and never cascades or nulls (M12 [DES])
-- =====================================================================
DO $$
DECLARE n int; v text;
BEGIN
  SELECT count(*), string_agg(conrelid::regclass::text || '.' || conname, ', ') INTO n, v
    FROM pg_constraint WHERE contype = 'f' AND NOT convalidated;
  IF n <> 0 THEN RAISE EXCEPTION 'R2 FAIL: foreign keys not validated: %', v; END IF;
  SELECT count(*), string_agg(conrelid::regclass::text || '.' || conname || ' (' || confdeltype::text || confupdtype::text || ')', ', ') INTO n, v
    FROM pg_constraint WHERE contype = 'f' AND (confdeltype NOT IN ('a','r') OR confupdtype NOT IN ('a','r'));
  IF n <> 0 THEN RAISE EXCEPTION 'R2 FAIL: foreign keys that cascade, set null or set default: %', v; END IF;
  SELECT count(*) INTO n FROM pg_constraint WHERE contype = 'f';
  IF n < 800 THEN RAISE EXCEPTION 'R2 FAIL: only % foreign keys found; was the full DDL applied?', n; END IF;
  PERFORM pg_temp.ok(format('R2 all %s foreign keys are validated and use NO ACTION / RESTRICT (a referenced row is never deleted or changed under its children)', n));
END $$;

-- =====================================================================
-- R3  Foreign keys are enforced: a child row needs its parent of the same tenant, and a parent
--     with children cannot be deleted (behaviour test on DBT-000 fixtures; rolled back).  The
--     refusing constraint is checked by name (review STEP-18 round 1, finding 4).
-- =====================================================================
DO $$
DECLARE c text;
BEGIN
  BEGIN
    INSERT INTO product.plan (tenant_id, plan_id, scheme_id, plan_type, option_type, isin)
    VALUES ('00000000-0000-0000-0000-00000000000a', gen_random_uuid(), gen_random_uuid(), 'DIRECT', 'GROWTH', 'INF000R30A11');
    RAISE EXCEPTION 'R3a FAIL: a plan of a scheme that does not exist was accepted';
  EXCEPTION WHEN foreign_key_violation THEN
    GET STACKED DIAGNOSTICS c = CONSTRAINT_NAME;
    IF c <> 'plan_tenant_id_scheme_id_fkey' THEN RAISE EXCEPTION 'R3a FAIL: refused by % instead of plan_tenant_id_scheme_id_fkey', c; END IF;
  END;
  BEGIN  -- the scheme exists under tenant A; the same scheme ID under tenant B is not a parent
    INSERT INTO product.plan (tenant_id, plan_id, scheme_id, plan_type, option_type, isin)
    VALUES ('00000000-0000-0000-0000-00000000000b', gen_random_uuid(), '30000000-0000-0000-0000-000000000001', 'DIRECT', 'GROWTH', 'INF000R30B11');
    RAISE EXCEPTION 'R3b FAIL: a plan pointing at another tenant''s scheme was accepted';
  EXCEPTION WHEN foreign_key_violation THEN
    GET STACKED DIAGNOSTICS c = CONSTRAINT_NAME;
    IF c <> 'plan_tenant_id_scheme_id_fkey' THEN RAISE EXCEPTION 'R3b FAIL: refused by % instead of plan_tenant_id_scheme_id_fkey', c; END IF;
  END;
  BEGIN  -- tenant A's scheme has child rows (its versions and its plan)
    DELETE FROM product.scheme WHERE scheme_id = '30000000-0000-0000-0000-000000000001';
    RAISE EXCEPTION 'R3c FAIL: a scheme with child rows was deleted';
  EXCEPTION WHEN foreign_key_violation THEN
    GET STACKED DIAGNOSTICS c = CONSTRAINT_NAME;
    IF NOT EXISTS (SELECT 1 FROM pg_constraint k WHERE k.conname = c AND k.contype = 'f'
                     AND k.confrelid = 'product.scheme'::regclass) THEN
      RAISE EXCEPTION 'R3c FAIL: refused by %, which is not a foreign key to product.scheme', c;
    END IF;
  END;
  PERFORM pg_temp.ok('R3 a plan needs a scheme of the same tenant (plan_tenant_id_scheme_id_fkey); a scheme with child rows is not deleted (refused by a foreign key to product.scheme)');
END $$;

-- =====================================================================
-- R4  Same-schema references without a declared foreign key are exactly the register (M4)
-- =====================================================================
DO $$
DECLARE n int; v text;
BEGIN
  SELECT count(*), string_agg(u.src_table || '.' || u.src_column, ', ') INTO n, v
    FROM pg_temp.ri_undeclared() u LEFT JOIN ri_register g USING (src_table, src_column)
   WHERE g.src_table IS NULL;
  IF n <> 0 THEN RAISE EXCEPTION 'R4 FAIL: new same-schema references without a foreign key (declare one, or add to the DBT-006 register with a reason): %', v; END IF;
  SELECT count(*), string_agg(g.src_table || '.' || g.src_column, ', ') INTO n, v
    FROM ri_register g LEFT JOIN pg_temp.ri_undeclared() u USING (src_table, src_column)
   WHERE u.src_table IS NULL;
  IF n <> 0 THEN RAISE EXCEPTION 'R4 FAIL: register rows that are no longer undeclared references (remove them): %', v; END IF;
  SELECT count(*) INTO n FROM ri_register;
  PERFORM pg_temp.ok(format('R4 the %s same-schema references without a declared foreign key are all on the register', n));
END $$;

-- =====================================================================
-- R5  No orphan values in the checked references (fixture data of DBT-000 ... DBT-005)
-- =====================================================================
DO $$
DECLARE n int; v text;
BEGIN
  SELECT count(*), string_agg(reference || ' (' || orphans || ')', ', ') INTO n, v
    FROM pg_temp.ri_orphans() WHERE orphans > 0;
  IF n <> 0 THEN RAISE EXCEPTION 'R5 FAIL: orphan values: %', v; END IF;
  SELECT count(*) INTO n FROM pg_temp.ri_orphans();
  IF n <> (SELECT count(*) FROM ri_register WHERE kind = 'CHECKED') THEN
    RAISE EXCEPTION 'R5 FAIL: % references checked, register lists %', n, (SELECT count(*) FROM ri_register WHERE kind = 'CHECKED');
  END IF;
  PERFORM pg_temp.ok(format('R5 no orphan values in the %s checked references', n));
END $$;

-- R5b the orphan check finds a planted orphan (rolled back)
DO $$
DECLARE n bigint;
BEGIN
  BEGIN
    PERFORM set_config('app.tenant_id', '00000000-0000-0000-0000-00000000000a', true);
    PERFORM set_config('app.user_id', '10000000-0000-0000-0000-000000000002', true);
    INSERT INTO documents.legal_hold (tenant_id, hold_id, document_id, matter_ref, reason)
    VALUES ('00000000-0000-0000-0000-00000000000a', gen_random_uuid(), gen_random_uuid(), 'R5B-TEST', 'planted orphan');
    SELECT orphans INTO n FROM pg_temp.ri_orphans() WHERE reference LIKE 'documents.legal_hold.document_id%';
    RAISE EXCEPTION 'R5B_RESULT %', n;
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM NOT LIKE 'R5B_RESULT %' THEN RAISE; END IF;
    n := split_part(SQLERRM, ' ', 2)::bigint;
  END;
  IF n IS DISTINCT FROM 1 THEN RAISE EXCEPTION 'R5b FAIL: planted orphan not found (found %)', n; END IF;
  PERFORM pg_temp.ok('R5b a planted orphan document reference is found (and rolled back)');
END $$;

-- =====================================================================
-- R6  Undeclared cross-schema ID references (M4) are counted, not checked: DBT fixtures use
--     placeholder IDs for other modules' records (DBE-003 G3)
-- =====================================================================
DO $$
DECLARE n int;
BEGIN
  SELECT count(*) INTO n
    FROM pg_attribute a JOIN pg_class c ON c.oid = a.attrelid JOIN pg_namespace s ON s.oid = c.relnamespace
   WHERE c.relkind IN ('r','p') AND NOT c.relispartition
     AND s.nspname NOT IN ('pg_catalog','information_schema','pg_toast','public')
     AND a.attnum > 0 AND NOT a.attisdropped AND a.attname LIKE '%\_id' AND a.attname <> 'tenant_id'
     AND NOT EXISTS (SELECT 1 FROM pg_constraint k WHERE k.conrelid = c.oid AND k.contype IN ('f','p') AND a.attnum = ANY (k.conkey))
     AND NOT EXISTS (SELECT 1 FROM ri_register g WHERE g.src_table = s.nspname || '.' || c.relname AND g.src_column = a.attname);
  RAISE NOTICE 'INFO  R6 % other *_id columns are ID references without a foreign key (cross-schema per M4, or not resolvable by name); a full reference register is DBE-003 G3', n;
  PERFORM pg_temp.ok('R6 ID references counted');
END $$;

-- =====================================================================
-- R7  Personal-data columns carry the 'PII' comment (DDL-006; DBE-001 G5) and live where M22 allows
-- =====================================================================
DO $$
DECLARE n int; v text;
BEGIN
  -- every column whose name matches the DBE-001 rule C2 pattern, or is a plain personal-data name, is marked
  SELECT count(*), string_agg(s.nspname || '.' || c.relname || '.' || a.attname, ', ') INTO n, v
    FROM pg_attribute a JOIN pg_class c ON c.oid = a.attrelid JOIN pg_namespace s ON s.oid = c.relnamespace
   WHERE c.relkind IN ('r','p','v','m') AND NOT c.relispartition
     AND s.nspname NOT IN ('pg_catalog','information_schema','pg_toast','public')
     AND a.attnum > 0 AND NOT a.attisdropped
     AND (a.attname ~ '(_ciphertext$|_hmac$|^pan_last4$|^account_last4$|^email$|^display_name$|^external_subject$|^prospect_name$|^ifsc$|^folio_number$|^euin$|^arn$|^client_ip$|^residency$|^fatca_reportable$|^tax_status$)'
          OR a.attname IN (SELECT name FROM plain_pii_name WHERE column_check)
          OR a.attname ~ '(_pan|_dob|_mobile|_phone|_aadhaar)$')  -- prefixed forms (review STEP-18 round 2, finding 3)
     AND coalesce(col_description(c.oid, a.attnum), '') NOT LIKE 'PII:%';
  IF n <> 0 THEN RAISE EXCEPTION 'R7 FAIL: personal-data columns without the PII comment: %', v; END IF;
  -- the comment says what the column holds: "PII: <reason>", never an empty reason
  SELECT count(*) INTO n FROM pg_description d
   WHERE d.classoid = 'pg_class'::regclass AND d.objsubid > 0 AND d.description LIKE 'PII%'
     AND d.description !~ '^PII: \S';
  IF n <> 0 THEN RAISE EXCEPTION 'R7 FAIL: % PII comments not in the form ''PII: <reason>''', n; END IF;
  -- M22: personal data only in investor, distribution and identity; the two exceptions are recorded
  -- (staff IP addresses in audit, owner question Q106; notification addresses, DBE-001 G5)
  SELECT count(*), string_agg(s.nspname || '.' || c.relname || '.' || a.attname, ', ') INTO n, v
    FROM pg_description d JOIN pg_class c ON c.oid = d.objoid JOIN pg_namespace s ON s.oid = c.relnamespace
    JOIN pg_attribute a ON a.attrelid = c.oid AND a.attnum = d.objsubid
   WHERE d.classoid = 'pg_class'::regclass AND d.objsubid > 0 AND d.description LIKE 'PII:%'
     AND s.nspname NOT IN ('investor','distribution','identity')
     AND (s.nspname || '.' || c.relname || '.' || a.attname) NOT IN ('audit.audit_event.client_ip','platform.notification_channel.address');
  IF n <> 0 THEN RAISE EXCEPTION 'R7 FAIL: personal-data columns outside investor, distribution, identity: %', v; END IF;
  SELECT count(*) INTO n FROM pg_description d
   WHERE d.classoid = 'pg_class'::regclass AND d.objsubid > 0 AND d.description LIKE 'PII:%';
  PERFORM pg_temp.ok(format('R7 all %s personal-data columns carry ''PII: <reason>'' (none named like personal data is unmarked); none outside investor, distribution, identity except the 2 recorded', n));
END $$;

-- =====================================================================
-- R8  No personal-data key in audit images, event payloads or AI logs (M22; DBE-001 G4)
-- =====================================================================
DO $$
DECLARE n int; v text; k int;
BEGIN
  SELECT count(*) INTO k FROM pg_temp.pii_keys();
  IF k < 45 THEN RAISE EXCEPTION 'R8 FAIL: only % personal-data key names; is DDL-006 applied?', k; END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_temp.pii_keys() x WHERE x = 'pan') THEN RAISE EXCEPTION 'R8 FAIL: plain key pan not checked'; END IF;
  -- the scanner finds a key at any depth (objects and arrays)
  IF NOT EXISTS (SELECT 1 FROM pg_temp.jsonb_keys('{"a":[{"b":{"email":"x"}}]}'::jsonb) j WHERE j IN (SELECT pg_temp.pii_keys())) THEN
    RAISE EXCEPTION 'R8 FAIL: the scanner missed a nested personal-data key';
  END IF;
  SELECT count(*), string_agg(payload || ':' || pii_key || ' (' || n_rows || ' rows)', ', ') INTO n, v
    FROM pg_temp.pii_in_payloads();
  IF n <> 0 THEN RAISE EXCEPTION 'R8 FAIL: personal-data keys in payloads: %', v; END IF;
  SELECT count(*) INTO n FROM payload_column p
   WHERE to_regclass(p.tbl) IS NULL
      OR NOT EXISTS (SELECT 1 FROM pg_attribute a WHERE a.attrelid = to_regclass(p.tbl) AND a.attname = p.col
                        AND a.atttypid = 'jsonb'::regtype AND NOT a.attisdropped);
  IF n <> 0 THEN RAISE EXCEPTION 'R8 FAIL: % listed payload columns do not exist as jsonb', n; END IF;
  PERFORM pg_temp.ok(format('R8 no personal-data key (%s names) in the 6 audit, event and AI payload columns', k));
END $$;

-- R8b the payload check finds a planted personal-data key.  The six payload tables are insert-only
--     (M12), so the key is planted in a temporary table of the same shape, added to the list for
--     this block only (rolled back).
DO $$
DECLARE n bigint;
BEGIN
  BEGIN
    CREATE TEMP TABLE r8b_probe (detail jsonb);
    INSERT INTO r8b_probe VALUES ('{"investor":{"pan_last4":"1234"}}'), ('{"scheme":{"code":"X"}}'),
                                 ('{"rows":[{"pan":"ABCDE1234F"}]}');
    INSERT INTO payload_column VALUES ('pg_temp.r8b_probe','detail','planted');
    SELECT sum(n_rows) INTO n FROM pg_temp.pii_in_payloads();
    RAISE EXCEPTION 'R8B_RESULT %', coalesce(n, 0);
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM NOT LIKE 'R8B_RESULT %' THEN RAISE; END IF;
    n := split_part(SQLERRM, ' ', 2)::bigint;
  END;
  IF n IS DISTINCT FROM 2 THEN RAISE EXCEPTION 'R8b FAIL: the 2 planted personal-data keys (pan_last4, plain pan) not both found (found %)', n; END IF;
  IF to_regclass('pg_temp.r8b_probe') IS NOT NULL OR EXISTS (SELECT 1 FROM payload_column WHERE why = 'planted') THEN
    RAISE EXCEPTION 'R8b FAIL: the planted probe was not rolled back';
  END IF;
  PERFORM pg_temp.ok('R8b planted personal-data keys in a payload (pan_last4, and a plain pan inside an array) are found (and rolled back)');
END $$;

\echo 'All tests passed.'
-- End of DBT-006.
