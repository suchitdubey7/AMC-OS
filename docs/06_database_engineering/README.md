# docs/06_database_engineering

Data dictionary, schema standards, partition and capacity strategy (WP4).

| Document | Content |
| --- | --- |
| [DBE-001](DBE-001_data_dictionary.md) | Data dictionary: assignment rules, table index, completeness check (Step 17) |
| [DBE-001-A1](DBE-001-A1_platform_identity_audit_master.md) … [DBE-001-A5](DBE-001-A5_distribution_finance_analytics_ai.md) | Generated annexes, one per schema group |
| [`tools/`](tools/dbe001_generate.py) | Catalogue query and generator for the annexes (documentation tool, not CI) |
| [DBE-002](DBE-002_partition_index_and_capacity_strategy.md) | Partition, index and capacity strategy; ClickHouse triggers; cache time-to-live (Step 19) |
| [DBE-002-A1](DBE-002-A1_foreign_keys_without_index.md) | Generated list of foreign keys without a supporting index; generator [`tools/dbe002_fk_index_report.py`](tools/dbe002_fk_index_report.py) |
| [DBE-003](DBE-003_migrations_referential_integrity_and_seeds.md) | Migrations, schema-diff check, referential-integrity tests (DBT-006) and seeds (Step 18) |

See [GOV-006](/docs/00_governance/GOV-006_gap_analysis_and_delivery_plan.md).
