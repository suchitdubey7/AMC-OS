-- DBE-001 catalogue query.  Reads the PostgreSQL catalogue of a database on which every
-- database/ddl/*.sql file has been applied (and, for example rows, database/tests/*.sql run)
-- and returns one JSON document describing every table and view of the AMC OS schemas.
-- Read-only: it changes nothing.  Used by dbe001_generate.py; can be run on its own:
--   psql -At -d amcos -f docs/06_database_engineering/tools/catalogue.sql
WITH s AS (
  SELECT n.oid, n.nspname FROM pg_namespace n
   WHERE n.nspname NOT IN ('pg_catalog', 'information_schema', 'pg_toast', 'public')
     AND n.nspname NOT LIKE 'pg_temp%' AND n.nspname NOT LIKE 'pg_toast_temp%'
), t AS (
  SELECT c.oid, s.nspname AS schema, c.relname AS name, c.relkind AS kind,
         obj_description(c.oid, 'pg_class') AS comment,
         c.relrowsecurity AS rls, c.relforcerowsecurity AS rls_forced,
         CASE WHEN c.relkind = 'p' THEN pg_get_partkeydef(c.oid) END AS partition_key,
         (SELECT count(*) FROM pg_inherits i WHERE i.inhparent = c.oid) AS partitions
    FROM pg_class c JOIN s ON s.oid = c.relnamespace
   WHERE c.relkind IN ('r', 'p', 'v', 'm') AND NOT c.relispartition
)
SELECT json_agg(json_build_object(
  'schema', t.schema, 'name', t.name, 'kind', t.kind, 'comment', t.comment,
  'rls', t.rls, 'rls_forced', t.rls_forced,
  'partition_key', t.partition_key, 'partitions', t.partitions,
  'columns', (SELECT json_agg(json_build_object(
                 'name', a.attname, 'type', format_type(a.atttypid, a.atttypmod),
                 'not_null', a.attnotnull,
                 'default', pg_get_expr(d.adbin, d.adrelid),
                 'generated', a.attgenerated <> '',
                 'comment', col_description(a.attrelid, a.attnum)) ORDER BY a.attnum)
                FROM pg_attribute a LEFT JOIN pg_attrdef d ON d.adrelid = a.attrelid AND d.adnum = a.attnum
               WHERE a.attrelid = t.oid AND a.attnum > 0 AND NOT a.attisdropped),
  'constraints', (SELECT json_agg(json_build_object(
                     'name', k.conname, 'type', k.contype, 'def', pg_get_constraintdef(k.oid))
                     ORDER BY k.contype, k.conname)
                    FROM pg_constraint k WHERE k.conrelid = t.oid AND k.contype IN ('p', 'f', 'u', 'x', 'c')),
  'indexes', (SELECT json_agg(json_build_object(
                 'name', ic.relname, 'def', pg_get_indexdef(x.indexrelid),
                 'constraint', EXISTS (SELECT 1 FROM pg_constraint k WHERE k.conindid = x.indexrelid
                                          AND k.conrelid = t.oid))
                 ORDER BY ic.relname)
                FROM pg_index x JOIN pg_class ic ON ic.oid = x.indexrelid WHERE x.indrelid = t.oid),
  'triggers', (SELECT json_agg(json_build_object('name', g.tgname, 'function', pn.nspname || '.' || p.proname)
                  ORDER BY g.tgname)
                 FROM pg_trigger g JOIN pg_proc p ON p.oid = g.tgfoid JOIN pg_namespace pn ON pn.oid = p.pronamespace
                WHERE g.tgrelid = t.oid AND NOT g.tgisinternal)
) ORDER BY t.schema, t.name)
FROM t;
