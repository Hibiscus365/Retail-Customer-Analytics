-- Replace /path/to/mysql-uploads/ with the server import directory before running.
USE retail_analytics;

LOAD DATA INFILE
'/path/to/mysql-uploads/campaign_desc.csv'
INTO TABLE campaign_desc
CHARACTER SET utf8mb4
FIELDS TERMINATED BY ','
OPTIONALLY ENCLOSED BY '"'
ESCAPED BY '"'
LINES TERMINATED BY '\n'
IGNORE 1 LINES
(description, campaign, start_day, end_day);

SHOW WARNINGS;

SELECT COUNT(*) AS total_rows
FROM campaign_desc;

SELECT *
FROM campaign_desc
LIMIT 10;

SELECT COUNT(DISTINCT campaign) AS unique_campaigns
FROM campaign_desc;

LOAD DATA INFILE
'/path/to/mysql-uploads/campaign_table.csv'
INTO TABLE campaign_table
CHARACTER SET utf8mb4
FIELDS TERMINATED BY ','
OPTIONALLY ENCLOSED BY '"'
ESCAPED BY '"'
LINES TERMINATED BY '\n'
IGNORE 1 LINES
(description, household_key, campaign);

SHOW WARNINGS LIMIT 20;

LOAD DATA INFILE
'/path/to/mysql-uploads/hh_demographic.csv'
INTO TABLE hh_demographic
CHARACTER SET utf8mb4
FIELDS TERMINATED BY ','
OPTIONALLY ENCLOSED BY '"'
ESCAPED BY '"'
LINES TERMINATED BY '\n'
IGNORE 1 LINES
(
    age_desc,
    marital_status_code,
    income_desc,
    homeowner_desc,
    hh_comp_desc,
    household_size_desc,
    kid_category_desc,
    household_key
);

SHOW WARNINGS LIMIT 20;

LOAD DATA INFILE
'/path/to/mysql-uploads/coupon_redempt.csv'
INTO TABLE coupon_redempt
CHARACTER SET utf8mb4
FIELDS TERMINATED BY ','
OPTIONALLY ENCLOSED BY '"'
ESCAPED BY '"'
LINES TERMINATED BY '\n'
IGNORE 1 LINES
(household_key, `day`, coupon_upc, campaign);

SHOW WARNINGS LIMIT 20;

LOAD DATA INFILE
'/path/to/mysql-uploads/coupon.csv'
INTO TABLE coupon
CHARACTER SET utf8mb4
FIELDS TERMINATED BY ','
OPTIONALLY ENCLOSED BY '"'
ESCAPED BY '"'
LINES TERMINATED BY '\n'
IGNORE 1 LINES
(coupon_upc, product_id, campaign);

SHOW WARNINGS LIMIT 20;

LOAD DATA INFILE
'/path/to/mysql-uploads/product.csv'
INTO TABLE product
CHARACTER SET utf8mb4
FIELDS TERMINATED BY ','
OPTIONALLY ENCLOSED BY '"'
ESCAPED BY '"'
LINES TERMINATED BY '\n'
IGNORE 1 LINES
(
    product_id,
    manufacturer,
    department,
    brand,
    commodity_desc,
    sub_commodity_desc,
    curr_size_of_product
);

SHOW WARNINGS LIMIT 20;

LOAD DATA INFILE
'/path/to/mysql-uploads/transaction_data.csv'
INTO TABLE transaction_data
CHARACTER SET utf8mb4
FIELDS TERMINATED BY ','
OPTIONALLY ENCLOSED BY '"'
ESCAPED BY '"'
LINES TERMINATED BY '\n'
IGNORE 1 LINES
(
    household_key,
    basket_id,
    `day`,
    product_id,
    quantity,
    sales_value,
    store_id,
    retail_disc,
    trans_time,
    week_no,
    coupon_disc,
    coupon_match_disc
);

SHOW WARNINGS LIMIT 20;

LOAD DATA INFILE
'/path/to/mysql-uploads/causal_data.csv'
INTO TABLE causal_data
CHARACTER SET utf8mb4
FIELDS TERMINATED BY ','
OPTIONALLY ENCLOSED BY '"'
ESCAPED BY '"'
LINES TERMINATED BY '\n'
IGNORE 1 LINES
(
    product_id,
    store_id,
    week_no,
    display,
    mailer
);

SHOW WARNINGS LIMIT 20;
