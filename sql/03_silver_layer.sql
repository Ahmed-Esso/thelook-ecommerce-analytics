/* =====================================================================
   PART 3 - SILVER LAYER (clean, typed, standardized, indexed)
   ===================================================================== */
USE EcommerceDW;
GO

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
