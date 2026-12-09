# Medallion-Data-Warehouse-MySQL-
End-to-end data warehouse on MySQL 8.0 using the Medallion architecture (Bronze, Silver, Gold), with CRM and ERP data modeled into a star schema for analytics.

# Data Warehouse & Analytics Project (MySQL)

A end-to-end **modern data warehouse** built on **MySQL 8.0**, following the
**Medallion Architecture** (Bronze -> Silver -> Gold). The project ingests raw
CRM and ERP data from CSV files, cleanses and standardizes it, and models it
into a star schema that is ready for analytics and reporting.

> This is a MySQL implementation. The original reference design targets SQL
> Server; every component here has been re-engineered for MySQL 8.0 (stored
> procedures, `LOAD DATA`, window functions, strict-mode date handling, views).

---

## Table of Contents

- [Overview](#overview)
- [Data Architecture](#data-architecture)
- [Tech Stack](#tech-stack)
- [Data Flow](#data-flow)
- [Data Model (Star Schema)](#data-model-star-schema)
- [Repository Structure](#repository-structure)
- [ETL Pipeline](#etl-pipeline)
- [How to Run](#how-to-run)
- [MySQL Implementation Notes](#mysql-implementation-notes)
- [Data Quality & Transformations](#data-quality--transformations)
- [Possible Enhancements](#possible-enhancements)
- [License](#license)
- [Contact](#contact)

---

## Overview

The goal is to consolidate sales data from two source systems (CRM and ERP)
into a single warehouse, clean and conform it, and expose business-ready tables
for reporting on **customers**, **products**, and **sales**.

The project demonstrates:

- Medallion architecture (Bronze, Silver, Gold) on MySQL
- Repeatable ETL via stored procedures
- Data cleansing, deduplication, and standardization
- Dimensional modelling (star schema) with surrogate keys
- SQL views as the serving layer

---

## Data Architecture

The warehouse is organized into three layers. Each layer raises the quality and
business-readiness of the data.

```mermaid
flowchart LR
    subgraph SRC["Sources"]
        direction TB
        CRM["CRM System<br/>(CSV files)"]
        ERP["ERP System<br/>(CSV files)"]
    end

    subgraph BRONZE["Bronze Layer"]
        direction TB
        BR["Raw ingestion<br/>Tables loaded as-is from CSV<br/>LOAD DATA LOCAL INFILE"]
    end

    subgraph SILVER["Silver Layer"]
        direction TB
        SL["Cleansing &amp; standardization<br/>Stored-procedure ETL<br/>dedup, trim, normalize, fix dates"]
    end

    subgraph GOLD["Gold Layer"]
        direction TB
        GD["Business-ready star schema<br/>SQL Views<br/>dimensions + fact"]
    end

    subgraph BI["Consumption"]
        direction TB
        RPT["Ad-hoc SQL<br/>BI &amp; reporting"]
    end

    CRM --> BR
    ERP --> BR
    BR --> SL
    SL --> GD
    GD --> RPT
```

| Layer  | Purpose | How it is built | Load type |
|--------|---------|-----------------|-----------|
| **Bronze** | Raw landing zone, 1:1 copy of the source CSVs | `LOAD DATA LOCAL INFILE` into typed tables | Full load, truncate & insert |
| **Silver** | Cleansed, standardized, deduplicated data | `silver.load_silver()` stored procedure | Full load, truncate & insert |
| **Gold**   | Business-ready star schema for analytics | SQL **views** over the silver tables | Logical (no storage) |

---

## Tech Stack

- **Database:** MySQL 8.0
- **Client:** MySQL Workbench
- **Language:** SQL (DDL, stored procedures, views, window functions)
- **Source format:** CSV (CRM + ERP extracts)
- **Modelling:** Medallion architecture + Star schema (Kimball-style)

---

## Data Flow

End-to-end lineage of every table, from source file to gold model.

```mermaid
flowchart LR
    subgraph Sources
        c1[cust_info.csv]
        c2[prd_info.csv]
        c3[sales_details.csv]
        e1[CUST_AZ12.csv]
        e2[LOC_A101.csv]
        e3[PX_CAT_G1V2.csv]
    end

    subgraph Bronze
        bc1[crm_cust_info]
        bc2[crm_prd_info]
        bc3[crm_sales_details]
        be1[erp_cust_az12]
        be2[erp_loc_a101]
        be3[erp_px_cat_g1v2]
    end

    subgraph Silver
        sc1[crm_cust_info]
        sc2[crm_prd_info]
        sc3[crm_sales_details]
        se1[erp_cust_az12]
        se2[erp_loc_a101]
        se3[erp_px_cat_g1v2]
    end

    subgraph Gold
        g1[dim_customers]
        g2[dim_products]
        g3[fact_sales]
    end

    c1 --> bc1 --> sc1
    c2 --> bc2 --> sc2
    c3 --> bc3 --> sc3
    e1 --> be1 --> se1
    e2 --> be2 --> se2
    e3 --> be3 --> se3

    sc1 --> g1
    se1 --> g1
    se2 --> g1
    sc2 --> g2
    se3 --> g2
    sc3 --> g3
    g1 --> g3
    g2 --> g3
```

---

## Data Model (Star Schema)

The gold layer exposes two dimensions and one fact table.

```mermaid
erDiagram
    dim_customers ||--o{ fact_sales : "customer_key"
    dim_products  ||--o{ fact_sales : "product_key"

    dim_customers {
        int     customer_key PK
        int     customer_id
        varchar customer_number
        varchar first_name
        varchar last_name
        varchar country
        varchar marital_status
        varchar gender
        date    birthdate
        date    create_date
    }

    dim_products {
        int     product_key PK
        int     product_id
        varchar product_number
        varchar product_name
        varchar category_id
        varchar category
        varchar subcategory
        varchar maintenance
        int     cost
        varchar product_line
        date    start_date
    }

    fact_sales {
        varchar order_number
        int     product_key FK
        int     customer_key FK
        date    order_date
        date    shipping_date
        date    due_date
        int     sales_amount
        int     quantity
        int     price
    }
```

- **`dim_customers`** - one row per customer, enriched with ERP country and
  birthdate; gender is resolved CRM-first, ERP-fallback.
- **`dim_products`** - current products only (`prd_end_dt IS NULL`), enriched
  with ERP category / subcategory.
- **`fact_sales`** - sales transactions linked to the dimensions via surrogate
  keys (`customer_key`, `product_key`).

---

## Repository Structure

```
sql-data-warehouse-mysql/
├── datasets/                     # Source CSV files
│   ├── source_crm/               #   cust_info, prd_info, sales_details
│   └── source_erp/               #   CUST_AZ12, LOC_A101, PX_CAT_G1V2
│
├── scripts/
│   ├── bronze/
│   │   ├── ddl_bronze.sql         # CREATE bronze tables
│   │   └── load_bronze.sql        # LOAD DATA LOCAL INFILE for each table
│   ├── silver/
│   │   └── silver_complete.sql    # Silver table DDL + load_silver() procedure
│   └── gold/
│       └── gold_views.sql         # dim_customers, dim_products, fact_sales
│
├── tests/                         # Data-quality / validation queries
├── docs/                          # Diagrams and documentation
└── README.md
```

> Adjust the paths above to match your own folder names.

---

## ETL Pipeline

### 1. Bronze - Raw ingestion
Loads each source CSV as-is into a typed table using `LOAD DATA LOCAL INFILE`.
Tables are truncated first so the load is fully repeatable.

### 2. Silver - Cleanse & standardize
The `silver.load_silver()` stored procedure truncates and reloads every silver
table from bronze, applying transformations:

- Trim whitespace from names
- Map coded values to readable labels (`M` -> `Married`, `F` -> `Female`,
  product-line and country codes, etc.)
- Deduplicate customers, keeping the most recent record per `cst_id`
- Convert invalid / zero dates (`0000-00-00`) to `NULL`
- Parse integer-encoded dates (`YYYYMMDD`) into real `DATE` values
- Recalculate sales / price where the source values are missing or inconsistent
- Derive product end dates from the next version's start date

### 3. Gold - Business model
Three SQL views implement the star schema over the silver tables. Views are
logical, so they always reflect the latest silver data with no reload step.

---

## How to Run

Run the scripts in order. Steps 1-3 build the warehouse; step 4 refreshes it.

```sql
-- 1. Create bronze tables, then load the CSVs
--    (enable local_infile first: see MySQL Implementation Notes)
SOURCE scripts/bronze/ddl_bronze.sql;
SOURCE scripts/bronze/load_bronze.sql;

-- 2. Create silver tables + the load procedure, then load silver
SOURCE scripts/silver/silver_complete.sql;
CALL silver.load_silver();

-- 3. Create the gold views
SOURCE scripts/gold/gold_views.sql;

-- 4. Query the gold layer
SELECT * FROM gold.dim_customers;
SELECT * FROM gold.dim_products;
SELECT * FROM gold.fact_sales;
```

To refresh the warehouse with new source data later, reload bronze and rerun
`CALL silver.load_silver();` - the gold views update automatically.

---

## MySQL Implementation Notes

This project was re-engineered from a SQL Server reference design to MySQL 8.0.
The notable differences handled:

| Concern | SQL Server | MySQL 8.0 implementation |
|---------|-----------|--------------------------|
| Bulk load | `BULK INSERT` | `LOAD DATA LOCAL INFILE` (requires `local_infile` on client **and** server) |
| Stored procedure | `CREATE OR ALTER PROCEDURE ... AS` | `DROP` + `CREATE PROCEDURE` with `DELIMITER` |
| Error handling | `BEGIN TRY / BEGIN CATCH` | `DECLARE ... HANDLER FOR SQLEXCEPTION` + `GET DIAGNOSTICS` |
| Variables | `@var` | local `DECLARE` variables (no `@`) |
| Messages | `PRINT` | `SELECT '...' AS msg` |
| Date functions | `GETDATE()`, `DATEDIFF(SECOND,..)`, `ISNULL`, `LEN` | `NOW()`, `TIMESTAMPDIFF(SECOND,..)`, `COALESCE`, `CHAR_LENGTH` |
| Parse yyyymmdd | `CAST(CAST(x AS VARCHAR) AS DATE)` | `STR_TO_DATE(x, '%Y%m%d')` |
| String concat | `'a' + 'b'` | `CONCAT('a','b')` |
| View drop | `IF OBJECT_ID(..,'V') IS NOT NULL DROP VIEW` | `DROP VIEW IF EXISTS` |

**Zero-date handling:** MySQL strict mode rejects `0000-00-00`. The silver
procedure temporarily clears only the `NO_ZERO_DATE` / `NO_ZERO_IN_DATE` flags
for its own session (keeping `STRICT_TRANS_TABLES`), converts every zero-date to
`NULL`, and restores the original `sql_mode` on completion and on error.

**Enabling local_infile** (needed for the bronze load):
```sql
-- Server side
SET GLOBAL local_infile = 1;
```
Client side (MySQL Workbench): Manage Connections -> your connection ->
Advanced -> Others -> add `OPT_LOCAL_INFILE=1`, then reconnect.

---

## Data Quality & Transformations

Examples of cleansing applied in the silver layer:

- **Customers:** trimmed names; `M/S` marital status and `M/F` gender mapped to
  full words; duplicates removed by keeping the latest `cst_create_date`.
- **Products:** category id extracted from the product key; costs defaulted to
  `0` when missing; product-line codes mapped to names; validity end-dates
  derived with a window function (`LEAD`).
- **Sales:** invalid order/ship/due dates set to `NULL`; sales recomputed as
  `quantity * ABS(price)` when inconsistent; price derived from
  `sales / quantity` when invalid.
- **ERP:** `NAS` prefix stripped from customer ids; future birthdates nulled;
  country codes standardized (`DE` -> `Germany`, `US/USA` -> `United States`).

---

## Possible Enhancements

- Incremental / delta loads instead of full truncate-and-reload
- Data-quality test suite (row counts, referential integrity, null checks)
- Orchestration (e.g. a scheduler or a tool like Airflow / n8n)
- A BI dashboard on top of the gold layer
- Slowly Changing Dimensions (Type 2) for product/customer history

---

## License

Released under the MIT License. You are free to use and adapt this project.

<!--
## Acknowledgements
Optional: if you want to credit the original reference design, a neutral line
such as the one below is good practice. Remove this comment block if not needed.

This MySQL implementation was inspired by an open-source data-warehouse
learning project.
-->

---
