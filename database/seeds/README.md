# database/seeds

Synthetic data for non-production databases only — never production data (GOV-003 §5). Rules S1–S4: [DBE-003 §7](/docs/06_database_engineering/DBE-003_migrations_referential_integrity_and_seeds.md#7-seeds).

| File | Content |
| --- | --- |
| `seed_001_synthetic_demo_tenant.sql` | One non-production cell, the tenant `DEMO_AMC`, currency INR, four demo users. Refuses to run on a database with a `PRODUCTION` cell; safe to run twice |

```bash
psql -d amcos -v ON_ERROR_STOP=1 -f database/seeds/seed_001_synthetic_demo_tenant.sql
```
