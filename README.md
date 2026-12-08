# TheLook E-Commerce — End-to-End SQL Data Warehouse & Power BI Analytics

An end-to-end **SQL Server Data Warehouse** (Medallion Architecture: `Bronze → Silver → Gold`) and **Power BI** analytics solution built on the **theLook eCommerce** dataset (**3.36M+ raw rows** across 7 tables), featuring a **Fact Constellation (Galaxy) Schema**, **24 lean DAX measures**, and a custom **Vintage Neo-Brutalist** Power BI report (`PBIP` + `PBIX`).

---

## Dashboard Previews

### Page 1 — Executive Sales Overview
> Tracks gross vs. kept/lost revenue (**$10.83M** total, **$8.13M** kept, **$2.70M** cancelled/returned), **125.2K** unique orders, **26.7%** web-to-purchase conversion rate, **80.0K** active buyers, monthly seasonality, Top 5 product categories, and buyer age demographics.

![Executive Sales Overview](docs/images/exec_overview.png)

### Page 2 — Operations, Profitability & Web Funnel
> Deep-dives into **$4.22M** net profit (**51.9%** profit margin), **10.0%** return rate, **308.9K** unsold stock units (**63.0%** of inventory / **$8.85M** tied-up capital), Top 4 vs. Bottom 4 category profit margins (**62.1%** to **39.6%**), 5-stage clickstream conversion funnel (**681.8K** sessions), unsold capital by US distribution hub, and order fulfillment status breakdown.

![Operations & Web Funnel](docs/images/ops_funnel.png)

---

## Data Model — Fact Constellation (Galaxy) Schema

![Power BI Data Model](docs/images/data_model.png)

- **Schema Type:** **Fact Constellation (Galaxy) Schema** — **4 Fact tables** sharing **6 Conformed Dimensions** via **15 active `1:*` single-direction relationships** (zero snowflaking, zero ambiguous diamond paths, zero `(Blank)` slicer artifacts).
- **Fact Tables & Grain:**
  - `gold.fact_sales` — **181,759 rows** (1 row per order line item)
  - `gold.fact_returns` — **18,232 rows** (1 row per returned item)
  - `gold.fact_inventory` — **490,705 rows** (1 row per physical inventory unit)
  - `gold.fact_web_sessions` — **681,759 rows** (1 row per session, aggregated from **2.43M** raw clickstream events via Conditional Aggregation)
- **Conformed Dimensions:** `dim_date` (generated dynamically via Tally CTE, 2018–2024), `dim_product`, `dim_user` (includes `-1` `'Guest / Unknown'` member for 1.12M anonymous web events), `dim_distribution_center`, `dim_order_status`, `dim_web_channel`.
- **Helper Tables:** `_Measures` (display-folder container for all 24 DAX measures) and `Web Funnel Stage` (disconnected table driving the 5-stage funnel via `SWITCH(SELECTEDVALUE(...))`).

---

## Architecture — Medallion Data Warehouse (`EcommerceDW`)

```mermaid
flowchart LR
    CSV["7 Raw CSVs<br/>3.36M Rows"] --> B["Bronze Layer<br/>NVARCHAR Staging<br/>BULK INSERT (UTF-8)"]
    B --> S["Silver Layer<br/>Typed Tables + Indexes<br/>Cleaning & Standardization"]
    S --> G["Gold Layer<br/>6 Dim Views + 4 Fact Views<br/>Galaxy Schema"]
    G --> PBI["Power BI Semantic Model<br/>TMDL + 24 DAX Measures<br/>PBIR Neo-Brutalist Report"]
```

### Real Data Quality Fixes Resolved in Silver (`sql/03_silver_layer.sql`)
1. **Multilingual Country Standardization:** Unified `Brasil → Brazil`, `Deutschland → Germany`, and `España → Spain` (`LIKE N'Espa_a'`), yielding 14 clean countries.
2. **UTC Timestamp Parsing:** Parsed ISO-8601 microsecond timestamps with `+00:00` offsets via `TRY_CAST(... AS DATETIMEOFFSET)` → `DATETIME2(0)`.
3. **Decimal-String Foreign Keys:** Converted `events.user_id` values formatted as `'35092.0'` via `DECIMAL(18,0) → INT` and mapped `1.12M` guest `NULL`s to `-1` (`Guest / Unknown`).
4. **Dynamic Date Dimension:** Generated `silver.dates` (2,557 days, 2018–2024) using a set-based Tally CTE (`sys.all_objects CROSS JOIN sys.all_objects`) with `YYYYMMDD` integer keys.
5. **Performance & Validation:** Added a covering index on `silver.events(session_id) INCLUDE (...)` for sub-second clickstream aggregation, plus automated reconciliation checks in `sql/05_validation.sql` (`0` grain duplicates, `0` orphan FKs, `$0.00` revenue reconciliation diff).

---

## DAX Measure Architecture (24 Lean Measures)

All measures live in [`TheLookDashboard.SemanticModel/definition/tables/_Measures.tmdl`](TheLookDashboard.SemanticModel/definition/tables/_Measures.tmdl) organized into 3 clean display folders — eliminating redundant arrow/subtitle/color measures by using **Custom Format Strings** (`"▲ +0.0%;▼ -0.0%;0.0%"`, `"↑;↓;–"`) and **Rule-based Conditional Formatting**:

| Display Folder | Count | Measures |
|---|---|---|
| `01 Core KPIs` | 13 | `Total Revenue`, `Kept Revenue`, `Lost Revenue`, `Net Profit`, `Profit Margin %`, `Total Orders`, `Active Users`, `Web Sessions`, `Purchase Sessions`, `Conversion Rate`, `Return Rate %`, `Unsold Stock Units`, `Unsold Stock Value` |
| `02 Comparisons` | 7 | `Revenue YoY %`, `Orders YoY %`, `Users YoY %`, `Conversion vs Avg`, `Margin vs Avg`, `Return vs Avg`, `Unsold Share %` |
| `03 Chart Measures` | 4 | `Top 5 Category Sales`, `Top 5 Hub Unsold Value`, `Selected Category Margin %`, `Funnel Stage Sessions` |

---

## Repository Structure

```text
├── sql/
│   ├── 01_init_database.sql        # Create EcommerceDW + bronze/silver/gold schemas
│   ├── 02_bronze_layer.sql         # Raw staging tables + reusable bronze.bulk_load procedure
│   ├── 03_silver_layer.sql         # Cleaning, standardization, Tally dim_date, indexes
│   ├── 04_gold_layer.sql           # 6 Dimension views + 4 Fact views (Galaxy Schema)
│   ├── 05_validation.sql           # Automated row count, grain, FK & financial reconciliation
│   └── EcommerceDW_Full.sql        # Single end-to-end deployment script (Parts 1–5)
├── TheLookDashboard.pbip           # Power BI Project entry point (Git-friendly)
├── TheLookDashboard.pbix           # Standalone Power BI Desktop workbook
├── TheLookDashboard.Report/        # PBIR report definition, custom theme & SVG canvases
├── TheLookDashboard.SemanticModel/ # TMDL tables, relationships & 24 DAX measures
└── docs/images/                    # Power BI dashboard & data model previews
```

---

## How to Run Locally

1. **Download the Dataset:** Get the 7 CSV files (`distribution_centers.csv`, `events.csv`, `inventory_items.csv`, `order_items.csv`, `orders.csv`, `products.csv`, `users.csv`) from [theLook eCommerce on Kaggle](https://www.kaggle.com/datasets/mustafakeser4/looker-ecommerce-bigquery-dataset) (Google BigQuery public dataset) and place them in your local data folder.
2. **Build the SQL Data Warehouse:** Update `@folder` in `sql/02_bronze_layer.sql` (or `sql/EcommerceDW_Full.sql`) to your CSV path and execute on SQL Server:
   ```powershell
   sqlcmd -S "YOUR_SERVER_NAME" -E -C -i "sql/EcommerceDW_Full.sql"
   ```
3. **Open the Power BI Report:** Open `TheLookDashboard.pbip` (or `TheLookDashboard.pbix`) in Power BI Desktop and point the SQL Server data source to your local instance (`EcommerceDW`).
