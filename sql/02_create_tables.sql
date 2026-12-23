USE retail_analytics;

CREATE TABLE IF NOT EXISTS product (
    product_id BIGINT,
    manufacturer INT,
    department VARCHAR(100),
    brand VARCHAR(50),
    commodity_desc VARCHAR(150),
    sub_commodity_desc VARCHAR(150),
    curr_size_of_product VARCHAR(100)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS hh_demographic (
    age_desc VARCHAR(30),
    marital_status_code VARCHAR(10),
    income_desc VARCHAR(50),
    homeowner_desc VARCHAR(100),
    hh_comp_desc VARCHAR(100),
    household_size_desc VARCHAR(20),
    kid_category_desc VARCHAR(30),
    household_key INT
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS campaign_desc (
    description VARCHAR(20),
    campaign INT,
    start_day INT,
    end_day INT
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS campaign_table (
    description VARCHAR(20),
    household_key INT,
    campaign INT
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS coupon (
    coupon_upc VARCHAR(30),
    product_id BIGINT,
    campaign INT
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS coupon_redempt (
    household_key INT,
    `day` INT,
    coupon_upc VARCHAR(30),
    campaign INT
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS transaction_data (
    household_key INT,
    basket_id BIGINT,
    `day` INT,
    product_id BIGINT,
    quantity DECIMAL(18,4),
    sales_value DECIMAL(18,4),
    store_id INT,
    retail_disc DECIMAL(18,4),
    trans_time VARCHAR(8),
    week_no INT,
    coupon_disc DECIMAL(18,4),
    coupon_match_disc DECIMAL(18,4)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS causal_data (
    product_id BIGINT,
    store_id INT,
    week_no INT,
    display VARCHAR(20),
    mailer VARCHAR(20)
) ENGINE=InnoDB;

SHOW TABLES;
