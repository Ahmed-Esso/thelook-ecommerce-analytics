/* =====================================================================
   PART 4 - GOLD LAYER (star schema as views)
   Key -1 in dim_user = "Guest / Unknown" for anonymous web sessions.
   ===================================================================== */
USE EcommerceDW;
GO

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
