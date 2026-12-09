DROP PROCEDURE IF EXISTS silver.load_silver;

DELIMITER $$

CREATE PROCEDURE silver.load_silver()
BEGIN
    DECLARE v_start_time       DATETIME;
    DECLARE v_end_time         DATETIME;
    DECLARE v_batch_start_time DATETIME;
    DECLARE v_batch_end_time   DATETIME;
    DECLARE v_old_sql_mode     VARCHAR(1024);

    -- Error handler: MySQL equivalent of T-SQL BEGIN TRY / BEGIN CATCH.
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1
            @errno  = MYSQL_ERRNO,
            @errmsg = MESSAGE_TEXT;
        SET SESSION sql_mode = v_old_sql_mode;   -- restore mode even on failure
        SELECT '==========================================' AS msg;
        SELECT 'ERROR OCCURRED DURING LOADING SILVER LAYER'  AS msg;
        SELECT CONCAT('Error ', @errno, ': ', @errmsg)       AS msg;
        SELECT '==========================================' AS msg;
    END;

    SET v_old_sql_mode = @@session.sql_mode;
    SET SESSION sql_mode = REPLACE(REPLACE(@@session.sql_mode, 'NO_ZERO_DATE', ''), 'NO_ZERO_IN_DATE', '');

    SET v_batch_start_time = NOW();
    SELECT '================================================' AS msg;
    SELECT 'Loading Silver Layer'                             AS msg;
    SELECT '================================================' AS msg;

    SELECT '------------------------------------------------' AS msg;
    SELECT 'Loading CRM Tables'                               AS msg;
    SELECT '------------------------------------------------' AS msg;

    -- -------------------------------------------------------------------------
    -- silver.crm_cust_info
    -- -------------------------------------------------------------------------
    SET v_start_time = NOW();
    SELECT '>> Truncating Table: silver.crm_cust_info'    AS msg;
    TRUNCATE TABLE silver.crm_cust_info;
    SELECT '>> Inserting Data Into: silver.crm_cust_info' AS msg;

    INSERT INTO silver.crm_cust_info (
        cst_id, cst_key, cst_firstname, cst_lastname,
        cst_marital_status, cst_gndr, cst_create_date
    )
    SELECT
        cst_id,
        cst_key,
        TRIM(cst_firstname) AS cst_firstname,
        TRIM(cst_lastname)  AS cst_lastname,
        CASE
            WHEN UPPER(TRIM(cst_marital_status)) = 'S' THEN 'Single'
            WHEN UPPER(TRIM(cst_marital_status)) = 'M' THEN 'Married'
            ELSE 'n/a'
        END AS cst_marital_status,
        CASE
            WHEN UPPER(TRIM(cst_gndr)) = 'F' THEN 'Female'
            WHEN UPPER(TRIM(cst_gndr)) = 'M' THEN 'Male'
            ELSE 'n/a'
        END AS cst_gndr,
        IF(CAST(cst_create_date AS CHAR) LIKE '0000-00-00%', NULL, cst_create_date) AS cst_create_date
    FROM (
        SELECT *,
            ROW_NUMBER() OVER (PARTITION BY cst_id ORDER BY cst_create_date DESC) AS flag_last
        FROM bronze.crm_cust_info
        WHERE cst_id IS NOT NULL
    ) t
    WHERE flag_last = 1;

    SET v_end_time = NOW();
    SELECT CONCAT('>> Load Duration: ', TIMESTAMPDIFF(SECOND, v_start_time, v_end_time), ' seconds') AS msg;

    -- -------------------------------------------------------------------------
    -- silver.crm_prd_info
    -- -------------------------------------------------------------------------
    SET v_start_time = NOW();
    SELECT '>> Truncating Table: silver.crm_prd_info'    AS msg;
    TRUNCATE TABLE silver.crm_prd_info;
    SELECT '>> Inserting Data Into: silver.crm_prd_info' AS msg;

    INSERT INTO silver.crm_prd_info (
        prd_id, cat_id, prd_key, prd_nm, prd_cost, prd_line, prd_start_dt, prd_end_dt
    )
    SELECT
        prd_id,
        REPLACE(SUBSTRING(prd_key, 1, 5), '-', '_') AS cat_id,
        SUBSTRING(prd_key, 7)                       AS prd_key,
        prd_nm,
        COALESCE(prd_cost, 0)                       AS prd_cost,
        CASE
            WHEN UPPER(TRIM(prd_line)) = 'M' THEN 'Mountain'
            WHEN UPPER(TRIM(prd_line)) = 'R' THEN 'Road'
            WHEN UPPER(TRIM(prd_line)) = 'S' THEN 'Other Sales'
            WHEN UPPER(TRIM(prd_line)) = 'T' THEN 'Touring'
            ELSE 'n/a'
        END AS prd_line,
        IF(CAST(prd_start_dt AS CHAR) LIKE '0000-00-00%', NULL, CAST(prd_start_dt AS DATE)) AS prd_start_dt,
        CAST(
            DATE_SUB(
                LEAD(IF(CAST(prd_start_dt AS CHAR) LIKE '0000-00-00%', NULL, CAST(prd_start_dt AS DATE)))
                    OVER (PARTITION BY prd_key ORDER BY prd_start_dt),
                INTERVAL 1 DAY
            ) AS DATE
        ) AS prd_end_dt
    FROM bronze.crm_prd_info;

    SET v_end_time = NOW();
    SELECT CONCAT('>> Load Duration: ', TIMESTAMPDIFF(SECOND, v_start_time, v_end_time), ' seconds') AS msg;

    -- -------------------------------------------------------------------------
    -- silver.crm_sales_details
    -- -------------------------------------------------------------------------
    SET v_start_time = NOW();
    SELECT '>> Truncating Table: silver.crm_sales_details'    AS msg;
    TRUNCATE TABLE silver.crm_sales_details;
    SELECT '>> Inserting Data Into: silver.crm_sales_details' AS msg;

    INSERT INTO silver.crm_sales_details (
        sls_ord_num, sls_prd_key, sls_cust_id,
        sls_order_dt, sls_ship_dt, sls_due_dt,
        sls_sales, sls_quantity, sls_price
    )
    SELECT
        sls_ord_num,
        sls_prd_key,
        sls_cust_id,
        CASE
            WHEN sls_order_dt = 0 OR CHAR_LENGTH(sls_order_dt) != 8 THEN NULL
            ELSE STR_TO_DATE(sls_order_dt, '%Y%m%d')
        END AS sls_order_dt,
        CASE
            WHEN sls_ship_dt = 0 OR CHAR_LENGTH(sls_ship_dt) != 8 THEN NULL
            ELSE STR_TO_DATE(sls_ship_dt, '%Y%m%d')
        END AS sls_ship_dt,
        CASE
            WHEN sls_due_dt = 0 OR CHAR_LENGTH(sls_due_dt) != 8 THEN NULL
            ELSE STR_TO_DATE(sls_due_dt, '%Y%m%d')
        END AS sls_due_dt,
        CASE
            WHEN sls_sales IS NULL OR sls_sales <= 0
                 OR sls_sales != sls_quantity * ABS(sls_price)
                THEN sls_quantity * ABS(sls_price)
            ELSE sls_sales
        END AS sls_sales,
        sls_quantity,
        CASE
            WHEN sls_price IS NULL OR sls_price <= 0
                THEN sls_sales / NULLIF(sls_quantity, 0)
            ELSE sls_price
        END AS sls_price
    FROM bronze.crm_sales_details;

    SET v_end_time = NOW();
    SELECT CONCAT('>> Load Duration: ', TIMESTAMPDIFF(SECOND, v_start_time, v_end_time), ' seconds') AS msg;

    SELECT '------------------------------------------------' AS msg;
    SELECT 'Loading ERP Tables'                               AS msg;
    SELECT '------------------------------------------------' AS msg;

    -- -------------------------------------------------------------------------
    -- silver.erp_cust_az12
    -- -------------------------------------------------------------------------
    SET v_start_time = NOW();
    SELECT '>> Truncating Table: silver.erp_cust_az12'    AS msg;
    TRUNCATE TABLE silver.erp_cust_az12;
    SELECT '>> Inserting Data Into: silver.erp_cust_az12' AS msg;

    INSERT INTO silver.erp_cust_az12 ( cid, bdate, gen )
    SELECT
        CASE
            WHEN cid LIKE 'NAS%' THEN SUBSTRING(cid, 4)
            ELSE cid
        END AS cid,
        CASE
            WHEN CAST(bdate AS CHAR) LIKE '0000-00-00%' THEN NULL
            WHEN bdate > CURDATE()                      THEN NULL
            ELSE bdate
        END AS bdate,
        CASE
            WHEN UPPER(TRIM(gen)) IN ('F', 'FEMALE') THEN 'Female'
            WHEN UPPER(TRIM(gen)) IN ('M', 'MALE')   THEN 'Male'
            ELSE 'n/a'
        END AS gen
    FROM bronze.erp_cust_az12;

    SET v_end_time = NOW();
    SELECT CONCAT('>> Load Duration: ', TIMESTAMPDIFF(SECOND, v_start_time, v_end_time), ' seconds') AS msg;

    -- -------------------------------------------------------------------------
    -- silver.erp_loc_a101
    -- -------------------------------------------------------------------------
    SET v_start_time = NOW();
    SELECT '>> Truncating Table: silver.erp_loc_a101'    AS msg;
    TRUNCATE TABLE silver.erp_loc_a101;
    SELECT '>> Inserting Data Into: silver.erp_loc_a101' AS msg;

    INSERT INTO silver.erp_loc_a101 ( cid, cntry )
    SELECT
        REPLACE(cid, '-', '') AS cid,
        CASE
            WHEN TRIM(cntry) = 'DE'            THEN 'Germany'
            WHEN TRIM(cntry) IN ('US', 'USA')  THEN 'United States'
            WHEN TRIM(cntry) = '' OR cntry IS NULL THEN 'n/a'
            ELSE TRIM(cntry)
        END AS cntry
    FROM bronze.erp_loc_a101;

    SET v_end_time = NOW();
    SELECT CONCAT('>> Load Duration: ', TIMESTAMPDIFF(SECOND, v_start_time, v_end_time), ' seconds') AS msg;

    -- -------------------------------------------------------------------------
    -- silver.erp_px_cat_g1v2
    -- -------------------------------------------------------------------------
    SET v_start_time = NOW();
    SELECT '>> Truncating Table: silver.erp_px_cat_g1v2'    AS msg;
    TRUNCATE TABLE silver.erp_px_cat_g1v2;
    SELECT '>> Inserting Data Into: silver.erp_px_cat_g1v2' AS msg;

    INSERT INTO silver.erp_px_cat_g1v2 ( id, cat, subcat, maintenance )
    SELECT id, cat, subcat, maintenance
    FROM bronze.erp_px_cat_g1v2;

    SET v_end_time = NOW();
    SELECT CONCAT('>> Load Duration: ', TIMESTAMPDIFF(SECOND, v_start_time, v_end_time), ' seconds') AS msg;

    -- Restore the caller's original SQL mode.
    SET SESSION sql_mode = v_old_sql_mode;

    SET v_batch_end_time = NOW();
    SELECT '==========================================' AS msg;
    SELECT 'Loading Silver Layer is Completed'           AS msg;
    SELECT CONCAT('   - Total Load Duration: ',
                  TIMESTAMPDIFF(SECOND, v_batch_start_time, v_batch_end_time),
                  ' seconds') AS msg;
    SELECT '==========================================' AS msg;
END$$

DELIMITER ;

call silver.load_silver();


SELECT * FROM silver.crm_cust_info;

SELECT * FROM silver.crm_prd_info; 


SELECT * FROM silver.crm_sales_details;

SELECT * FROM silver.erp_cust_az12;

SELECT  * FROM silver.erp_loc_a101;

SELECT * FROM silver.erp_px_cat_g1v2;