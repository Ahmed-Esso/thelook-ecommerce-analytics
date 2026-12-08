/* =====================================================================
   PART 2 - BRONZE LAYER (raw copy, every column is text)
   ===================================================================== */
USE EcommerceDW;
GO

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
