-- =====================================================================
-- MODULE 10 (MySQL 8 / Workbench): PERFORMANCE & SECURITY
-- DETERMINISTIC functions, SHA2 hashing, EXPLAIN.
-- Run all: Ctrl+Shift+Enter. Safe to re-run (standalone file).
-- If it fails because orders_hdr / customers_tier came from another module
-- with different columns, un-comment the 2 DROP TABLE lines below, run once,
-- then comment them again.
-- =====================================================================
SET SQL_SAFE_UPDATES = 0;
CREATE DATABASE IF NOT EXISTS plsql_capstone;
USE plsql_capstone;

-- DROP TABLE IF EXISTS orders_hdr;
-- DROP TABLE IF EXISTS customers_tier;

-- ---------- CLEAN UP ----------
DROP FUNCTION IF EXISTS fn_tier_discount;
DROP FUNCTION IF EXISTS fn_hash_tax_id;
DROP PROCEDURE IF EXISTS sp_add_col_if_missing;

-- ---------- 1. HELPER: add a column only when it is missing ----------
DELIMITER $$
CREATE PROCEDURE sp_add_col_if_missing (IN p_tab VARCHAR(64), IN p_col VARCHAR(64), IN p_def VARCHAR(200))
BEGIN
  DECLARE CONTINUE HANDLER FOR 1060 SET @col_existed = 1;   -- 1060 = duplicate column
  SET @ddl = CONCAT('ALTER TABLE `', p_tab, '` ADD COLUMN `', p_col, '` ', p_def);
  PREPARE s FROM @ddl;
  EXECUTE s;
  DEALLOCATE PREPARE s;
END$$
DELIMITER ;

-- ---------- TABLES ----------
CREATE TABLE IF NOT EXISTS customers_tier (
  customer_id      INT           NOT NULL PRIMARY KEY,
  credit_limit     DECIMAL(14,2) NOT NULL DEFAULT 0,
  current_exposure DECIMAL(14,2) NOT NULL DEFAULT 0
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS orders_hdr (
  order_id     INT           NOT NULL PRIMARY KEY,
  customer_id  INT           NOT NULL,
  total_amount DECIMAL(14,2) NOT NULL DEFAULT 0,
  CONSTRAINT fk_hdr_cust FOREIGN KEY (customer_id) REFERENCES customers_tier(customer_id)
) ENGINE=InnoDB;

CALL sp_add_col_if_missing('customers_tier', 'tier_code',    'VARCHAR(10) NOT NULL DEFAULT ''STANDARD''');
CALL sp_add_col_if_missing('orders_hdr',     'order_status', 'VARCHAR(12) NOT NULL DEFAULT ''NEW''');

-- ---------- FUNCTIONS ----------
DELIMITER $$

CREATE FUNCTION fn_tier_discount (p_tier_code VARCHAR(10)) RETURNS DECIMAL(5,2)
  DETERMINISTIC NO SQL
  RETURN CASE UPPER(p_tier_code)
           WHEN 'PLATINUM' THEN 0.15
           WHEN 'GOLD'     THEN 0.08
           ELSE 0.00
         END$$

-- SHA-256 (64 hex characters) of the trimmed tax id. NULL or blank returns NULL.
-- Security note: tax ids have a small search space, so a plain unsalted hash can be
-- brute-forced. For stronger protection use SHA2(CONCAT(<secret salt>, id), 256)
-- with the salt kept outside the table.
CREATE FUNCTION fn_hash_tax_id (p_plain_tax_id VARCHAR(50)) RETURNS CHAR(64)
  DETERMINISTIC NO SQL
  RETURN IF(TRIM(p_plain_tax_id) IS NULL OR TRIM(p_plain_tax_id) = '',
            NULL,
            SHA2(TRIM(p_plain_tax_id), 256))$$

DELIMITER ;

-- T1: tier discounts (expect 0.15 / 0.08 / 0.00 / 0.00)
SELECT fn_tier_discount('PLATINUM') AS platinum,
       fn_tier_discount('gold')     AS gold_lowercase,
       fn_tier_discount('SILVER')   AS silver,
       fn_tier_discount(NULL)       AS null_tier;

-- T2: SHA-256 of 'abc' (expect ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad)
SELECT fn_hash_tax_id('abc') AS sha256_abc;

-- T3: spaces are trimmed, so the hashes match (expect YES)
SELECT IF(fn_hash_tax_id('  abc  ') = fn_hash_tax_id('abc'), 'YES', 'NO') AS same_hash;

-- T4: different input gives a different hash (expect YES)
SELECT IF(fn_hash_tax_id('abc') <> fn_hash_tax_id('abd'), 'YES', 'NO') AS different;

-- T5: NULL and blank input (expect both NULL)
SELECT fn_hash_tax_id(NULL) AS null_in, fn_hash_tax_id('   ') AS blank_in;

-- T6: function properties (expect IS_DETERMINISTIC = YES for both)
SELECT ROUTINE_NAME, IS_DETERMINISTIC, SQL_DATA_ACCESS
FROM   information_schema.ROUTINES
WHERE  ROUTINE_SCHEMA = 'plsql_capstone'
  AND  ROUTINE_NAME IN ('fn_tier_discount', 'fn_hash_tax_id');

-- T7: execution plan (look at "type" and "key")
EXPLAIN
SELECT o.order_id, o.total_amount, fn_tier_discount(c.tier_code) AS disc_rate
FROM   orders_hdr o
JOIN   customers_tier c ON c.customer_id = o.customer_id
WHERE  o.order_status = 'READY';

-- Optional, MySQL 8.0.18+: real timings per plan step
-- EXPLAIN ANALYZE
-- SELECT o.order_id, o.total_amount, fn_tier_discount(c.tier_code) AS disc_rate
-- FROM orders_hdr o JOIN customers_tier c ON c.customer_id = o.customer_id
-- WHERE o.order_status = 'READY';

-- Optional: speed up the status filter on big tables (run once)
-- CREATE INDEX ix_orders_status ON orders_hdr (order_status);
