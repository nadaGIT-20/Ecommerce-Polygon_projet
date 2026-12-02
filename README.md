# Ecommerce-Polygon_projet (PostgreSQL + MongoDB)

Advanced Databases (UEF11) final project — Université Constantine 2, 2026/2027.
E-commerce marketplace: **PostgreSQL** (object-relational core, transactions, security) + **MongoDB** (product catalog), run with the course Docker lab (no engine version changed).

## Project structure

```text
├── docker-compose.yaml
├── postgres/initdb/          # run automatically, in alphabetical order, on a fresh volume
│   ├── 01_types.sql          # composite types (address_type, order_line)
│   ├── 02_schema.sql         # 13 tables, constraints, inheritance (audit_log + 2 children)
│   ├── 03_functions.sql      # 4 functions
│   ├── 04_triggers.sql       # 6 triggers (order total, status audit, restock, stock audit, status guard, payment amount)
│   ├── 05_procedures.sql     # create_order, create_order_multi, pay_order, cancel_order, register_customer
│   ├── 06_views.sql          # 2 views + 1 materialized view + refresh_reports()
│   ├── 07_security.sql       # roles, GRANT/REVOKE, column privileges, row-level security
│   └── 08_seed.sql           # categories, 50 sellers, 5 000 customers, 20 000 products, 30 000 reviews, demo orders
├── mongodb/
│   ├── 01_collections.js     # product_catalog (20 000 documents, derived from the PostgreSQL data)
│   └── 02_queries.js         # 9 queries (5 aggregations, rerunnable)
├── performance/
│   ├── 01_generate_data.sql  # 1 000 000 orders, ~2.5 M order lines, payments
│   ├── 02_benchmark.sql      # 3 queries: EXPLAIN (ANALYZE, BUFFERS) before / after indexes
│   └── results.txt           # sample output of the benchmark
├── demo/
│   ├── concurrency_demo.sh   # lost update (naive) vs atomic UPDATE (create_order)
│   ├── concurrency_unsafe.sql
│   └── security_demo.sql     # roles, RLS, column privileges
└── report/report.md          # written report (French)
```

## How to run

The services use Compose *profiles*: a plain `docker compose up -d` starts nothing.

```bash
# Clean rebuild (do this before the demo)
docker compose --profile sql --profile doc down -v
docker compose --profile sql --profile doc up -d
```

`postgres/initdb/*.sql` run automatically the first time the volume is created (wait for the healthcheck: `docker compose ps`).

```bash
# MongoDB: load the catalog, then run the queries
docker exec -i advdb-mongo mongosh -u student -p student --authenticationDatabase admin < mongodb/01_collections.js
docker exec -i advdb-mongo mongosh -u student -p student --authenticationDatabase admin < mongodb/02_queries.js

# Performance study: big volume, then benchmark (save the output for the report)
docker exec -i advdb-postgres psql -U student -d advdb < performance/01_generate_data.sql
docker exec -i advdb-postgres psql -U student -d advdb < performance/02_benchmark.sql > performance/results.txt

# Live demos
bash demo/concurrency_demo.sh
docker exec -i advdb-postgres psql -U student -d advdb < demo/security_demo.sql
```

Handy checks:

```bash
docker exec -it advdb-postgres psql -U student -d advdb
#   SELECT * FROM v_order_summary;       SELECT * FROM audit_log;  (parent + children)
#   SET app.customer_id = '1';
#   CALL create_order_multi(1, ARRAY[ROW(10,2)::order_line, ROW(11,1)::order_line], NULL);
#   CALL pay_order(<order_id>, 'card');  CALL cancel_order(<order_id>);
```

## Design notes

- **PostgreSQL is the source of truth** (price, stock, orders). MongoDB holds a read model of the catalog with category-specific `specs` and embedded reviews; ids, names, prices, tags and reviews come from the same deterministic formulas as `08_seed.sql`. (Stock of products 1–8 differs on purpose: the demo orders decrement it in PostgreSQL only.)
- **Critical operation**: stock decrement is one conditional `UPDATE` (`WHERE stock_quantity >= qty`) — prevents the *lost update* / overselling anomaly under `READ COMMITTED`; multi-product orders lock products in `product_id` order to avoid deadlocks. See `report/report.md` §4 and `demo/concurrency_demo.sh`.
- **RLS** relies on `SET app.customer_id = '<id>'` set by the application after authentication. Customer-scoped procedures use `SECURITY DEFINER` with a fixed `search_path` and re-check this identity; app_write cannot directly modify orders, order items, payments or stock.
- Demo accounts (course lab only): `reader_user/reader`, `writer_user/writer`, `admin_user/admin`.

