use bronze;


DELIMITER //

CREATE PROCEDURE truncate_bronze()
BEGIN
    TRUNCATE TABLE crm_cust_info;
    TRUNCATE TABLE crm_prd_info;
    TRUNCATE TABLE crm_sales_details;
    TRUNCATE TABLE erp_cust_az12;
    TRUNCATE TABLE erp_loc_a101;
    TRUNCATE TABLE erp_px_cat_g1v2;
END //

DELIMITER ;

select * from bronze.crm_cust_info;
-- Step 1: Truncate all Bronze tables
CALL truncate_bronze();

-- Step 2: Load CRM customer information
LOAD DATA LOCAL INFILE
'C:/Users/Zain/Desktop/datawarehouse_project/sql-data-warehouse-project-main/01_datasets/source_crm/cust_info.csv'
INTO TABLE crm_cust_info
FIELDS TERMINATED BY ','
OPTIONALLY ENCLOSED BY '"'
LINES TERMINATED BY '\r\n'
IGNORE 1 ROWS;

-- Step 3: Load CRM product information
LOAD DATA LOCAL INFILE
'C:/Users/Zain/Desktop/datawarehouse_project/sql-data-warehouse-project-main/01_datasets/source_crm/prd_info.csv'
INTO TABLE bronze.crm_prd_info
FIELDS TERMINATED BY ','
OPTIONALLY ENCLOSED BY '"'
LINES TERMINATED BY '\r\n'
IGNORE 1 ROWS;

-- Step 4: Load CRM sales details
LOAD DATA LOCAL INFILE
'C:/Users/Zain/Desktop/datawarehouse_project/sql-data-warehouse-project-main/01_datasets/source_crm/sales_details.csv'
INTO TABLE crm_sales_details
FIELDS TERMINATED BY ','
OPTIONALLY ENCLOSED BY '"'
LINES TERMINATED BY '\r\n'
IGNORE 1 ROWS;

-- Step 5: Load ERP customer information
LOAD DATA LOCAL INFILE
'C:/Users/Zain/Desktop/datawarehouse_project/sql-data-warehouse-project-main/01_datasets/source_erp/CUST_AZ12.csv'
INTO TABLE erp_cust_az12
FIELDS TERMINATED BY ','
OPTIONALLY ENCLOSED BY '"'
LINES TERMINATED BY '\r\n'
IGNORE 1 ROWS;

-- Step 6: Load ERP location information
LOAD DATA LOCAL INFILE
'C:/Users/Zain/Desktop/datawarehouse_project/sql-data-warehouse-project-main/01_datasets/source_erp/LOC_A101.csv'
INTO TABLE erp_loc_a101
FIELDS TERMINATED BY ','
OPTIONALLY ENCLOSED BY '"'
LINES TERMINATED BY '\r\n'
IGNORE 1 ROWS;

-- Step 7: Load ERP product category information
LOAD DATA LOCAL INFILE
'C:/Users/Zain/Desktop/datawarehouse_project/sql-data-warehouse-project-main/01_datasets/source_erp/PX_CAT_G1V2.csv'
INTO TABLE erp_px_cat_g1v2
FIELDS TERMINATED BY ','
OPTIONALLY ENCLOSED BY '"'
LINES TERMINATED BY '\r\n'
IGNORE 1 ROWS;

-------------------------

SELECT 'crm_cust_info' AS table_name,
       COUNT(*) AS total_records
FROM bronze.crm_cust_info

UNION ALL

SELECT 'crm_prd_info', COUNT(*)
FROM bronze.crm_prd_info

UNION ALL

SELECT 'crm_sales_details', COUNT(*)
FROM bronze.crm_sales_details

UNION ALL

SELECT 'erp_cust_az12', COUNT(*)
FROM bronze.erp_cust_az12

UNION ALL

SELECT 'erp_loc_a101', COUNT(*)
FROM bronze.erp_loc_a101

UNION ALL

SELECT 'erp_px_cat_g1v2', COUNT(*)
FROM bronze.erp_px_cat_g1v2;


