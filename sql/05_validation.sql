/* =====================================================================
   PART 5 - VALIDATION (run after Parts 1-4)
   ===================================================================== */
USE EcommerceDW;
GO

-- 1. Row counts: expect 2557 dates, 10 dc, 29120 products, 100000 users (+1 guest in dim),
--    125226 orders, 181759 sales, 18232 returns, 490705 inventory, 681759 web sessions
SELECT 'silver.dates'            AS tbl, COUNT(*) AS n FROM silver.dates            UNION ALL
SELECT 'silver.distribution_centers',    COUNT(*)      FROM silver.distribution_centers UNION ALL
SELECT 'silver.products',                COUNT(*)      FROM silver.products         UNION ALL
SELECT 'silver.users',                   COUNT(*)      FROM silver.users            UNION ALL
SELECT 'gold.dim_user',                  COUNT(*)      FROM gold.dim_user           UNION ALL
SELECT 'silver.orders',                  COUNT(*)      FROM silver.orders           UNION ALL
SELECT 'gold.fact_sales',                COUNT(*)      FROM gold.fact_sales         UNION ALL
SELECT 'gold.fact_returns',              COUNT(*)      FROM gold.fact_returns       UNION ALL
SELECT 'gold.fact_inventory',            COUNT(*)      FROM gold.fact_inventory     UNION ALL
SELECT 'gold.fact_web_sessions',         COUNT(*)      FROM gold.fact_web_sessions;

-- 2. Grain checks: all counts must be 0
SELECT 'fact_sales_dups'        AS chk, COUNT(*) AS dup_keys FROM (SELECT order_item_id     FROM gold.fact_sales        GROUP BY order_item_id     HAVING COUNT(*) > 1) a UNION ALL
SELECT 'fact_returns_dups',             COUNT(*)              FROM (SELECT order_item_id     FROM gold.fact_returns      GROUP BY order_item_id     HAVING COUNT(*) > 1) b UNION ALL
SELECT 'fact_inventory_dups',           COUNT(*)              FROM (SELECT inventory_item_id FROM gold.fact_inventory    GROUP BY inventory_item_id HAVING COUNT(*) > 1) c UNION ALL
SELECT 'fact_web_sessions_dups',        COUNT(*)              FROM (SELECT session_id        FROM gold.fact_web_sessions GROUP BY session_id        HAVING COUNT(*) > 1) d;

-- 3. Missing dimension keys in fact_sales and fact_web_sessions: must all be 0
SELECT
    SUM(CASE WHEN order_date_key          IS NULL THEN 1 ELSE 0 END) AS no_order_date,
    SUM(CASE WHEN user_key                IS NULL THEN 1 ELSE 0 END) AS no_user,
    SUM(CASE WHEN product_key             IS NULL THEN 1 ELSE 0 END) AS no_product,
    SUM(CASE WHEN distribution_center_key IS NULL THEN 1 ELSE 0 END) AS no_dc,
    SUM(CASE WHEN order_status_key        IS NULL THEN 1 ELSE 0 END) AS no_status
FROM gold.fact_sales;

SELECT
    SUM(CASE WHEN session_date_key IS NULL THEN 1 ELSE 0 END) AS no_session_date,
    SUM(CASE WHEN user_key         IS NULL THEN 1 ELSE 0 END) AS no_user,
    SUM(CASE WHEN web_channel_key  IS NULL THEN 1 ELSE 0 END) AS no_channel
FROM gold.fact_web_sessions;

-- 4. Standardization checks: only Male/Female, no Brasil/Deutschland/Espana, no null product name/brand
SELECT gender, COUNT(*) AS n FROM silver.users GROUP BY gender;

SELECT country, COUNT(*) AS n
FROM silver.users
GROUP BY country
ORDER BY n DESC;

SELECT
    SUM(CASE WHEN product_name IS NULL THEN 1 ELSE 0 END) AS null_prod_name,
    SUM(CASE WHEN brand        IS NULL THEN 1 ELSE 0 END) AS null_prod_brand
FROM silver.products;

-- Confirm events float user_id parsed without losing non-null values (must be 0)
SELECT COUNT(*) AS unparsed_event_users
FROM bronze.events b
JOIN silver.events s ON s.event_id = TRY_CAST(b.id AS INT)
WHERE b.user_id IS NOT NULL
  AND s.user_id IS NULL;

-- 5. Reconciliation checks: all differences must be 0
SELECT
    (SELECT SUM(sale_price) FROM silver.order_items)
  - (SELECT SUM(revenue)    FROM gold.fact_sales)             AS revenue_diff,
    (SELECT COUNT(*) FROM gold.fact_inventory WHERE is_sold = 1)
  - (SELECT COUNT(*) FROM gold.fact_sales)                    AS sold_inventory_diff,
    (SELECT COUNT(*) FROM silver.events WHERE event_type = 'purchase')
  - (SELECT COUNT(*) FROM gold.fact_sales)                    AS purchase_event_diff;
GO
