/* =====================================================================
   E-COMMERCE DATA WAREHOUSE  -  SQL Server
   Layers: Bronze (raw)  ->  Silver (clean)  ->  Gold (star schema)
   Run the parts in order. Change the folder path in PART 2 if needed.
   ===================================================================== */


/* =====================================================================
   PART 1 - DATABASE AND SCHEMAS (EcommerceDW)
   ===================================================================== */
USE master;
GO

IF DB_ID('EcommerceDW') IS NULL
    CREATE DATABASE EcommerceDW;
GO

USE EcommerceDW;
GO

IF SCHEMA_ID('bronze') IS NULL EXEC('CREATE SCHEMA bronze');
IF SCHEMA_ID('silver') IS NULL EXEC('CREATE SCHEMA silver');
IF SCHEMA_ID('gold')   IS NULL EXEC('CREATE SCHEMA gold');
GO


/* =====================================================================
   PART 2 - BRONZE LAYER (raw copy, every column is text)
   ===================================================================== */
DROP TABLE IF EXISTS bronze.distribution_centers, bronze.products, bronze.users,
                     bronze.orders, bronze.order_items, bronze.inventory_items,
                     bronze.events;
GO

CREATE TABLE bronze.distribution_centers (
    id        NVARCHAR(20),
    name      NVARCHAR(100),
    latitude  NVARCHAR(30),
    longitude NVARCHAR(30)
);

CREATE TABLE bronze.products (
    id                     NVARCHAR(20),
    cost                   NVARCHAR(40),
    category               NVARCHAR(100),
    name                   NVARCHAR(300),
    brand                  NVARCHAR(100),
    retail_price           NVARCHAR(40),
    department             NVARCHAR(30),
    sku                    NVARCHAR(60),
    distribution_center_id NVARCHAR(20)
);

CREATE TABLE bronze.users (
    id             NVARCHAR(20),
    first_name     NVARCHAR(100),
    last_name      NVARCHAR(100),
    email          NVARCHAR(200),
    age            NVARCHAR(10),
    gender         NVARCHAR(20),
    state          NVARCHAR(100),
    street_address NVARCHAR(200),
    postal_code    NVARCHAR(30),
    city           NVARCHAR(100),
    country        NVARCHAR(100),
    latitude       NVARCHAR(30),
    longitude      NVARCHAR(30),
    traffic_source NVARCHAR(50),
    created_at     NVARCHAR(50)
);

CREATE TABLE bronze.orders (
    order_id     NVARCHAR(20),
    user_id      NVARCHAR(20),
    status       NVARCHAR(30),
    gender       NVARCHAR(20),
    created_at   NVARCHAR(50),
    returned_at  NVARCHAR(50),
    shipped_at   NVARCHAR(50),
    delivered_at NVARCHAR(50),
    num_of_item  NVARCHAR(10)
);

CREATE TABLE bronze.order_items (
    id                NVARCHAR(20),
    order_id          NVARCHAR(20),
    user_id           NVARCHAR(20),
    product_id        NVARCHAR(20),
    inventory_item_id NVARCHAR(20),
    status            NVARCHAR(30),
    created_at        NVARCHAR(50),
    shipped_at        NVARCHAR(50),
    delivered_at      NVARCHAR(50),
    returned_at       NVARCHAR(50),
    sale_price        NVARCHAR(40)
);

CREATE TABLE bronze.inventory_items (
    id                             NVARCHAR(20),
    product_id                     NVARCHAR(20),
    created_at                     NVARCHAR(50),
    sold_at                        NVARCHAR(50),
    cost                           NVARCHAR(40),
    product_category               NVARCHAR(100),
    product_name                   NVARCHAR(300),
    product_brand                  NVARCHAR(100),
    product_retail_price           NVARCHAR(40),
    product_department             NVARCHAR(30),
    product_sku                    NVARCHAR(60),
    product_distribution_center_id NVARCHAR(20)
);

CREATE TABLE bronze.events (
    id              NVARCHAR(20),
    user_id         NVARCHAR(30),
    sequence_number NVARCHAR(10),
    session_id      NVARCHAR(60),
    created_at      NVARCHAR(50),
    ip_address      NVARCHAR(50),
    city            NVARCHAR(100),
    state           NVARCHAR(100),
    postal_code     NVARCHAR(30),
    browser         NVARCHAR(30),
    traffic_source  NVARCHAR(50),
    uri             NVARCHAR(200),
    event_type      NVARCHAR(30)
);
GO

-- Truncate one bronze table and bulk load its CSV (UTF-8, LF line endings)
CREATE OR ALTER PROCEDURE bronze.bulk_load
    @table  SYSNAME,
    @folder NVARCHAR(300),
    @file   NVARCHAR(100)
AS
BEGIN
    DECLARE @path NVARCHAR(400) = @folder + @file;
    DECLARE @sql  NVARCHAR(MAX) =
        N'TRUNCATE TABLE bronze.' + QUOTENAME(@table) + N';
          BULK INSERT bronze.' + QUOTENAME(@table) + N'
          FROM ''' + @path + N'''
          WITH (FORMAT = ''CSV'', CODEPAGE = ''65001'', FIRSTROW = 2,
                FIELDQUOTE = ''"'', ROWTERMINATOR = ''0x0a'', TABLOCK);';
    EXEC sp_executesql @sql;
END;
GO

CREATE OR ALTER PROCEDURE bronze.load_bronze
AS
BEGIN
    -- Change this path if you move the CSV files
    DECLARE @p NVARCHAR(300) = N'G:\E-commerce\';

    EXEC bronze.bulk_load 'distribution_centers', @p, 'distribution_centers.csv';
    EXEC bronze.bulk_load 'products',             @p, 'products.csv';
    EXEC bronze.bulk_load 'users',                @p, 'users.csv';
    EXEC bronze.bulk_load 'orders',               @p, 'orders.csv';
    EXEC bronze.bulk_load 'order_items',          @p, 'order_items.csv';
    EXEC bronze.bulk_load 'inventory_items',      @p, 'inventory_items.csv';
    EXEC bronze.bulk_load 'events',               @p, 'events.csv';
END;
GO

EXEC bronze.load_bronze;
GO

-- Quick check: expect 10, 29120, 100000, 125226, 181759, 490705, 2431963
SELECT 'distribution_centers' AS t, COUNT(*) AS n FROM bronze.distribution_centers UNION ALL
SELECT 'products',             COUNT(*) FROM bronze.products             UNION ALL
SELECT 'users',                COUNT(*) FROM bronze.users                UNION ALL
SELECT 'orders',               COUNT(*) FROM bronze.orders               UNION ALL
SELECT 'order_items',          COUNT(*) FROM bronze.order_items          UNION ALL
SELECT 'inventory_items',      COUNT(*) FROM bronze.inventory_items      UNION ALL
SELECT 'events',               COUNT(*) FROM bronze.events;
GO


/* =====================================================================
   PART 3 - SILVER LAYER (clean, typed, standardized, indexed)
   ===================================================================== */
CREATE OR ALTER PROCEDURE silver.load_silver
AS
BEGIN
    SET NOCOUNT ON;

    /* ---- dates: generate calendar 2018-2024 ---- */
    DROP TABLE IF EXISTS silver.dates;
    WITH nums AS (
        SELECT TOP (DATEDIFF(DAY, '2018-01-01', '2024-12-31') + 1)
               ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS n
        FROM sys.all_objects a
        CROSS JOIN sys.all_objects b
    ),
    cal AS (
        SELECT DATEADD(DAY, n, CAST('2018-01-01' AS DATE)) AS full_date
        FROM nums
    )
    SELECT
        CONVERT(INT, CONVERT(CHAR(8), full_date, 112))         AS date_id,
        full_date,
        DAY(full_date)                                         AS [day],
        MONTH(full_date)                                       AS [month],
        DATENAME(MONTH, full_date)                             AS month_name,
        LEFT(DATENAME(MONTH, full_date), 3)                    AS month_short,
        CONVERT(CHAR(7), full_date, 120)                       AS year_month,
        DATEPART(QUARTER, full_date)                           AS quarter,
        'Q' + CAST(DATEPART(QUARTER, full_date) AS VARCHAR(1)) AS quarter_name,
        YEAR(full_date)                                        AS [year],
        DATEPART(WEEKDAY, full_date)                           AS day_of_week,
        DATENAME(WEEKDAY, full_date)                           AS day_name,
        CAST(CASE WHEN DATENAME(WEEKDAY, full_date) IN ('Saturday', 'Sunday')
                  THEN 1 ELSE 0 END AS BIT)                    AS is_weekend,
        DATEPART(ISO_WEEK, full_date)                          AS week_of_year
    INTO silver.dates
    FROM cal;

    CREATE UNIQUE CLUSTERED INDEX IX_silver_dates_id ON silver.dates (date_id);

    /* ---- distribution centers ---- */
    DROP TABLE IF EXISTS silver.distribution_centers;
    SELECT
        TRY_CAST(id AS INT)                 AS distribution_center_id,
        TRIM(name)                          AS name,
        TRY_CAST(latitude AS DECIMAL(9,6))  AS latitude,
        TRY_CAST(longitude AS DECIMAL(9,6)) AS longitude
    INTO silver.distribution_centers
    FROM bronze.distribution_centers;

    CREATE UNIQUE CLUSTERED INDEX IX_silver_dc_id ON silver.distribution_centers (distribution_center_id);

    /* ---- products: fill missing name/brand, round prices ---- */
    DROP TABLE IF EXISTS silver.products;
    SELECT
        TRY_CAST(id AS INT)                                    AS product_id,
        ISNULL(TRIM(name), 'Unknown Product')                  AS product_name,
        TRIM(category)                                         AS category,
        ISNULL(TRIM(brand), 'Unknown Brand')                   AS brand,
        TRIM(department)                                       AS department,
        TRIM(sku)                                              AS sku,
        TRY_CAST(distribution_center_id AS INT)                AS distribution_center_id,
        CAST(TRY_CAST(cost AS FLOAT) AS DECIMAL(12,2))         AS unit_cost,
        CAST(TRY_CAST(retail_price AS FLOAT) AS DECIMAL(12,2)) AS retail_price,
        CAST(TRY_CAST(retail_price AS FLOAT) AS DECIMAL(12,2))
          - CAST(TRY_CAST(cost AS FLOAT) AS DECIMAL(12,2))     AS unit_margin
    INTO silver.products
    FROM bronze.products;

    CREATE UNIQUE CLUSTERED INDEX IX_silver_products_id ON silver.products (product_id);

    /* ---- users: fix country names, expand gender, bucket age, fill city ---- */
    DROP TABLE IF EXISTS silver.users;
    SELECT
        TRY_CAST(id AS INT)                                         AS user_id,
        TRIM(first_name)                                            AS first_name,
        TRIM(last_name)                                             AS last_name,
        TRIM(first_name) + ' ' + TRIM(last_name)                    AS full_name,
        TRIM(email)                                                 AS email,
        TRY_CAST(age AS INT)                                        AS age,
        CASE
            WHEN TRY_CAST(age AS INT) < 18  THEN '<18'
            WHEN TRY_CAST(age AS INT) <= 24 THEN '18-24'
            WHEN TRY_CAST(age AS INT) <= 34 THEN '25-34'
            WHEN TRY_CAST(age AS INT) <= 44 THEN '35-44'
            WHEN TRY_CAST(age AS INT) <= 54 THEN '45-54'
            WHEN TRY_CAST(age AS INT) <= 64 THEN '55-64'
            ELSE '65+'
        END                                                         AS age_group,
        CASE UPPER(TRIM(gender))
            WHEN 'M' THEN 'Male'
            WHEN 'F' THEN 'Female'
            ELSE 'Unknown'
        END                                                         AS gender,
        ISNULL(TRIM(city), 'Unknown')                               AS city,
        TRIM(state)                                                 AS state,
        CASE
            WHEN TRIM(country) = N'Brasil'        THEN N'Brazil'
            WHEN TRIM(country) = N'Deutschland'   THEN N'Germany'
            WHEN TRIM(country) LIKE N'Espa_a'     THEN N'Spain'
            ELSE TRIM(country)
        END                                                         AS country,
        TRIM(street_address)                                        AS street_address,
        TRIM(postal_code)                                           AS postal_code,
        TRY_CAST(latitude AS DECIMAL(9,6))                          AS latitude,
        TRY_CAST(longitude AS DECIMAL(9,6))                         AS longitude,
        TRIM(traffic_source)                                        AS traffic_source,
        CAST(TRY_CAST(created_at AS DATETIMEOFFSET) AS DATETIME2(0)) AS created_at,
        CAST(TRY_CAST(created_at AS DATETIMEOFFSET) AS DATE)        AS registration_date
    INTO silver.users
    FROM bronze.users;

    CREATE UNIQUE CLUSTERED INDEX IX_silver_users_id ON silver.users (user_id);

    /* ---- orders: parse UTC timestamps ---- */
    DROP TABLE IF EXISTS silver.orders;
    SELECT
        TRY_CAST(order_id AS INT)                                     AS order_id,
        TRY_CAST(user_id AS INT)                                      AS user_id,
        TRIM(status)                                                  AS status,
        CASE UPPER(TRIM(gender))
            WHEN 'M' THEN 'Male'
            WHEN 'F' THEN 'Female'
            ELSE 'Unknown'
        END                                                           AS gender,
        CAST(TRY_CAST(created_at   AS DATETIMEOFFSET) AS DATETIME2(0)) AS created_at,
        CAST(TRY_CAST(shipped_at   AS DATETIMEOFFSET) AS DATETIME2(0)) AS shipped_at,
        CAST(TRY_CAST(delivered_at AS DATETIMEOFFSET) AS DATETIME2(0)) AS delivered_at,
        CAST(TRY_CAST(returned_at  AS DATETIMEOFFSET) AS DATETIME2(0)) AS returned_at,
        TRY_CAST(num_of_item AS INT)                                  AS num_of_item
    INTO silver.orders
    FROM bronze.orders;

    CREATE UNIQUE CLUSTERED INDEX IX_silver_orders_id ON silver.orders (order_id);

    /* ---- order items ---- */
    DROP TABLE IF EXISTS silver.order_items;
    SELECT
        TRY_CAST(id AS INT)                                           AS order_item_id,
        TRY_CAST(order_id AS INT)                                     AS order_id,
        TRY_CAST(user_id AS INT)                                      AS user_id,
        TRY_CAST(product_id AS INT)                                   AS product_id,
        TRY_CAST(inventory_item_id AS INT)                            AS inventory_item_id,
        TRIM(status)                                                  AS status,
        CAST(TRY_CAST(created_at   AS DATETIMEOFFSET) AS DATETIME2(0)) AS created_at,
        CAST(TRY_CAST(shipped_at   AS DATETIMEOFFSET) AS DATETIME2(0)) AS shipped_at,
        CAST(TRY_CAST(delivered_at AS DATETIMEOFFSET) AS DATETIME2(0)) AS delivered_at,
        CAST(TRY_CAST(returned_at  AS DATETIMEOFFSET) AS DATETIME2(0)) AS returned_at,
        CAST(TRY_CAST(sale_price AS FLOAT) AS DECIMAL(12,2))          AS sale_price
    INTO silver.order_items
    FROM bronze.order_items;

    CREATE UNIQUE CLUSTERED INDEX IX_silver_order_items_id ON silver.order_items (order_item_id);
    CREATE INDEX IX_silver_order_items_fks ON silver.order_items (order_id, product_id, inventory_item_id, user_id);

    /* ---- inventory items ---- */
    DROP TABLE IF EXISTS silver.inventory_items;
    SELECT
        TRY_CAST(id AS INT)                                           AS inventory_item_id,
        TRY_CAST(product_id AS INT)                                   AS product_id,
        TRY_CAST(product_distribution_center_id AS INT)               AS distribution_center_id,
        CAST(TRY_CAST(created_at AS DATETIMEOFFSET) AS DATETIME2(0))  AS created_at,
        CAST(TRY_CAST(sold_at    AS DATETIMEOFFSET) AS DATETIME2(0))  AS sold_at,
        CAST(TRY_CAST(cost AS FLOAT) AS DECIMAL(12,2))                AS unit_cost,
        CAST(TRY_CAST(product_retail_price AS FLOAT) AS DECIMAL(12,2)) AS retail_price,
        CAST(CASE WHEN sold_at IS NOT NULL THEN 1 ELSE 0 END AS BIT)  AS is_sold,
        DATEDIFF(
            DAY,
            CAST(TRY_CAST(created_at AS DATETIMEOFFSET) AS DATETIME2(0)),
            CAST(TRY_CAST(sold_at    AS DATETIMEOFFSET) AS DATETIME2(0))
        )                                                             AS days_in_stock
    INTO silver.inventory_items
    FROM bronze.inventory_items;

    CREATE UNIQUE CLUSTERED INDEX IX_silver_inventory_id ON silver.inventory_items (inventory_item_id);

    /* ---- events: user_id comes as float text like '35092.0' or NULL (guests) ---- */
    DROP TABLE IF EXISTS silver.events;
    SELECT
        TRY_CAST(id AS INT)                                          AS event_id,
        CAST(TRY_CAST(user_id AS DECIMAL(18,0)) AS INT)              AS user_id,
        TRY_CAST(sequence_number AS INT)                             AS sequence_number,
        TRIM(session_id)                                             AS session_id,
        CAST(TRY_CAST(created_at AS DATETIMEOFFSET) AS DATETIME2(0)) AS created_at,
        TRIM(ip_address)                                             AS ip_address,
        ISNULL(TRIM(city), 'Unknown')                                AS city,
        TRIM(state)                                                  AS state,
        TRIM(postal_code)                                            AS postal_code,
        TRIM(browser)                                                AS browser,
        TRIM(traffic_source)                                         AS traffic_source,
        TRIM(uri)                                                    AS uri,
        TRIM(event_type)                                             AS event_type
    INTO silver.events
    FROM bronze.events;

    CREATE INDEX IX_silver_events_session
        ON silver.events (session_id)
        INCLUDE (created_at, user_id, browser, traffic_source, event_type);
END;
GO

EXEC silver.load_silver;
GO


/* =====================================================================
   PART 4 - GOLD LAYER (star schema as views)
   Key -1 in dim_user = "Guest / Unknown" for anonymous web sessions.
   ===================================================================== */
CREATE OR ALTER VIEW gold.dim_date AS
SELECT
    date_id AS date_key,
    full_date,
    [day],
    [month],
    month_name,
    month_short,
    year_month,
    quarter,
    quarter_name,
    [year],
    day_of_week,
    day_name,
    is_weekend,
    week_of_year
FROM silver.dates;
GO

CREATE OR ALTER VIEW gold.dim_distribution_center AS
SELECT
    distribution_center_id AS distribution_center_key,
    name,
    latitude,
    longitude
FROM silver.distribution_centers;
GO

CREATE OR ALTER VIEW gold.dim_product AS
SELECT
    product_id             AS product_key,
    product_id,
    product_name,
    category,
    brand,
    department,
    sku,
    unit_cost,
    retail_price,
    unit_margin,
    distribution_center_id AS distribution_center_key
FROM silver.products;
GO

CREATE OR ALTER VIEW gold.dim_user AS
SELECT
    user_id AS user_key,
    user_id,
    full_name,
    age,
    age_group,
    gender,
    city,
    state,
    country,
    postal_code,
    latitude,
    longitude,
    traffic_source,
    registration_date
FROM silver.users
UNION ALL
SELECT
    -1, -1, N'Guest / Unknown', NULL, 'Unknown', 'Unknown',
    N'Unknown', N'Unknown', N'Unknown', NULL, NULL, NULL, 'Unknown', NULL;
GO

CREATE OR ALTER VIEW gold.dim_order_status AS
SELECT
    ROW_NUMBER() OVER (ORDER BY status)                           AS order_status_key,
    status,
    CAST(CASE WHEN status = 'Complete'  THEN 1 ELSE 0 END AS BIT) AS is_completed,
    CAST(CASE WHEN status = 'Returned'  THEN 1 ELSE 0 END AS BIT) AS is_returned,
    CAST(CASE WHEN status = 'Cancelled' THEN 1 ELSE 0 END AS BIT) AS is_cancelled
FROM (SELECT DISTINCT status FROM silver.orders) s;
GO

-- Junk dimension for web sessions
CREATE OR ALTER VIEW gold.dim_web_channel AS
SELECT
    ROW_NUMBER() OVER (ORDER BY browser, traffic_source) AS web_channel_key,
    browser,
    traffic_source
FROM (SELECT DISTINCT browser, traffic_source FROM silver.events) c;
GO

-- FACT 1: grain = one order item line
CREATE OR ALTER VIEW gold.fact_sales AS
SELECT
    oi.order_item_id,
    oi.order_id,
    oi.inventory_item_id,
    CONVERT(INT, CONVERT(CHAR(8), oi.created_at, 112))   AS order_date_key,
    CONVERT(INT, CONVERT(CHAR(8), oi.shipped_at, 112))   AS ship_date_key,
    CONVERT(INT, CONVERT(CHAR(8), oi.delivered_at, 112)) AS delivery_date_key,
    CONVERT(INT, CONVERT(CHAR(8), oi.returned_at, 112))  AS return_date_key,
    oi.user_id                                           AS user_key,
    oi.product_id                                        AS product_key,
    inv.distribution_center_id                           AS distribution_center_key,
    os.order_status_key,
    1                                                    AS quantity,
    oi.sale_price                                        AS revenue,
    inv.unit_cost                                        AS cost,
    oi.sale_price - inv.unit_cost                        AS profit,
    DATEDIFF(DAY, oi.created_at, oi.shipped_at)          AS shipping_days,
    DATEDIFF(DAY, oi.shipped_at, oi.delivered_at)        AS delivery_days,
    DATEDIFF(DAY, oi.created_at, oi.delivered_at)        AS fulfillment_days
FROM silver.order_items oi
JOIN silver.inventory_items inv ON inv.inventory_item_id = oi.inventory_item_id
LEFT JOIN gold.dim_order_status os ON os.status = oi.status;
GO

-- FACT 2: grain = one returned item (role-playing order, delivery, and return dates)
CREATE OR ALTER VIEW gold.fact_returns AS
SELECT
    oi.order_item_id,
    oi.order_id,
    CONVERT(INT, CONVERT(CHAR(8), oi.created_at, 112))   AS order_date_key,
    CONVERT(INT, CONVERT(CHAR(8), oi.delivered_at, 112)) AS delivery_date_key,
    CONVERT(INT, CONVERT(CHAR(8), oi.returned_at, 112))  AS return_date_key,
    oi.user_id                                           AS user_key,
    oi.product_id                                        AS product_key,
    inv.distribution_center_id                           AS distribution_center_key,
    oi.sale_price                                        AS return_amount,
    inv.unit_cost                                        AS cost,
    DATEDIFF(DAY, oi.delivered_at, oi.returned_at)       AS days_to_return
FROM silver.order_items oi
JOIN silver.inventory_items inv ON inv.inventory_item_id = oi.inventory_item_id
WHERE oi.returned_at IS NOT NULL;
GO

-- FACT 3: grain = one physical inventory item
CREATE OR ALTER VIEW gold.fact_inventory AS
SELECT
    inv.inventory_item_id,
    CONVERT(INT, CONVERT(CHAR(8), inv.created_at, 112)) AS created_date_key,
    CONVERT(INT, CONVERT(CHAR(8), inv.sold_at, 112))    AS sold_date_key,
    inv.product_id                                      AS product_key,
    inv.distribution_center_id                          AS distribution_center_key,
    inv.unit_cost,
    inv.retail_price,
    inv.is_sold,
    inv.days_in_stock
FROM silver.inventory_items inv;
GO

-- FACT 4: grain = one web session (aggregated from 2.43M clickstream events)
CREATE OR ALTER VIEW gold.fact_web_sessions AS
WITH sess AS (
    SELECT
        session_id,
        MIN(created_at)                                                  AS session_start,
        MAX(created_at)                                                  AS session_end,
        ISNULL(MAX(user_id), -1)                                         AS user_key,
        MIN(browser)                                                     AS browser,
        MIN(traffic_source)                                              AS traffic_source,
        COUNT(*)                                                         AS event_count,
        MAX(CASE WHEN event_type = 'home'       THEN 1 ELSE 0 END)       AS reached_home,
        MAX(CASE WHEN event_type = 'department' THEN 1 ELSE 0 END)       AS reached_department,
        MAX(CASE WHEN event_type = 'product'    THEN 1 ELSE 0 END)       AS reached_product,
        MAX(CASE WHEN event_type = 'cart'       THEN 1 ELSE 0 END)       AS reached_cart,
        MAX(CASE WHEN event_type = 'purchase'   THEN 1 ELSE 0 END)       AS reached_purchase,
        MAX(CASE WHEN event_type = 'cancel'     THEN 1 ELSE 0 END)       AS reached_cancel
    FROM silver.events
    GROUP BY session_id
)
SELECT
    s.session_id,
    CONVERT(INT, CONVERT(CHAR(8), s.session_start, 112)) AS session_date_key,
    s.user_key,
    wc.web_channel_key,
    s.event_count,
    DATEDIFF(SECOND, s.session_start, s.session_end)     AS session_duration_sec,
    CAST(s.reached_home       AS BIT)                    AS reached_home,
    CAST(s.reached_department AS BIT)                    AS reached_department,
    CAST(s.reached_product    AS BIT)                    AS reached_product,
    CAST(s.reached_cart       AS BIT)                    AS reached_cart,
    CAST(s.reached_purchase   AS BIT)                    AS reached_purchase,
    CAST(s.reached_cancel     AS BIT)                    AS reached_cancel
FROM sess s
LEFT JOIN gold.dim_web_channel wc
       ON wc.browser        = s.browser
      AND wc.traffic_source = s.traffic_source;
GO


/* =====================================================================
   PART 5 - VALIDATION (run after Parts 1-4)
   ===================================================================== */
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
