# docs/06_database_engineering

Data dictionary, schema standards, partition and capacity strategy (WP4).

| Document | Content |
| --- | --- |
| [DBE-001](DBE-001_data_dictionary.md) | Data dictionary: assignment rules, table index, completeness check (Step 17) |
| [DBE-001-A1](DBE-001-A1_platform_identity_audit_master.md) … [DBE-001-A5](DBE-001-A5_distribution_finance_analytics_ai.md) | Generated annexes, one per schema group |
| [`tools/`](tools/dbe001_generate.py) | Catalogue query and generator for the annexes (documentation tool, not CI) |
| [DBE-003](DBE-003_migrations_referential_integrity_and_seeds.md) | Migrations, schema-diff check, referential-integrity tests (DBT-006) and seeds (Step 18) |

Planned: DBE-002 partition, index and capacity strategy (Step 19). See [GOV-006](/docs/00_governance/GOV-006_gap_analysis_and_delivery_plan.md).
