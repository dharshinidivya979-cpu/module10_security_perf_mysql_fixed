# Module 10 – Performance and Security

## How to run

1. Open `module10_security_perf_mysql_fixed.sql` in MySQL Workbench (database: `plsql_capstone`, MySQL 8.0+).
2. Press **Ctrl+Shift+Enter** to run the whole script (not a single selected line).
3. Check the Output panel: every line should show a green tick.
4. Compare each result tab with the "expect" comment above its query.

The file is standalone and safe to re-run.

---

**Goal:** fast reusable functions and safe hashing of sensitive data.

**Oracle to MySQL**

| Oracle | MySQL |
|--------|-------|
| `RESULT_CACHE` function | `DETERMINISTIC NO SQL` function |
| `STANDARD_HASH(x, 'SHA256')` | `SHA2(x, 256)` |
| `DBMS_XPLAN` | `EXPLAIN` / `EXPLAIN ANALYZE` |

**What it creates**
- Function `fn_tier_discount` (same rule as Module 08).
- Function `fn_hash_tax_id`: SHA-256 (64 hex characters) of the trimmed tax id; NULL or blank returns NULL.

**Tests and expected results**

| Test | What it checks | Expected |
|------|----------------|----------|
| T1 | Tier discounts | 0.15 / 0.08 / 0.00 / 0.00 |
| T2 | SHA-256 of `abc` | `ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad` |
| T3 | Spaces are trimmed | YES |
| T4 | Different input, different hash | YES |
| T5 | NULL and blank input | Both NULL |
| T6 | Function properties | `IS_DETERMINISTIC` = YES for both |
| T7 | `EXPLAIN` plan | Look at the `type` and `key` columns |

**Security note:** tax ids have a small search space, so an unsalted hash can be brute-forced. For stronger protection use `SHA2(CONCAT(<secret salt>, id), 256)` with the salt stored outside the table.

**Optional:** `EXPLAIN ANALYZE` (MySQL 8.0.18+) for real timings, and `CREATE INDEX ix_orders_status ON orders_hdr (order_status);` to speed up status filters on big tables.

---

## Troubleshooting

| Error | Cause | Fix |
|-------|-------|-----|
| 1364 `Field 'credit_limit' doesn't have a default value` | An older `customers_tier` table already exists with no default on that column | Already handled: the inserts now fill `credit_limit` and `current_exposure` |
| 1364 or 1054 on another column | Old `orders_hdr` or `customers_tier` has extra or different columns | Un-comment the two `DROP TABLE` lines near the top of the file, run once, then comment them again |
| 1451 / 1452 foreign key error | Child rows (orders) left for a customer being deleted or inserted | Already handled: orders are deleted before customers |
| 1175 safe update mode | A single line was run instead of the whole script | Run the full script with Ctrl+Shift+Enter |
| 1418 function not deterministic | A different version of the function is being run | Re-run the file so the functions are re-created |
| Event never runs | Scheduler is off | `SET GLOBAL event_scheduler = ON;` (admin rights needed) |
