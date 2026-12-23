USE retail_analytics;

-- 检查现有索引
SELECT
    table_name,
    index_name,
    column_name,
    seq_in_index,
    non_unique
FROM information_schema.statistics
WHERE table_schema = 'retail_analytics'
ORDER BY
    table_name,
    index_name,
    seq_in_index;

-- 建立维度表主键
-- Product primary key

ALTER TABLE product
ADD PRIMARY KEY (product_id);

-- Household demographic primary key

ALTER TABLE hh_demographic
ADD PRIMARY KEY (household_key);

-- Campaign primary key

ALTER TABLE campaign_desc
ADD PRIMARY KEY (campaign);

-- 建立营销业务表复合主键
-- Campaign assignment primary key

ALTER TABLE campaign_table
ADD PRIMARY KEY (household_key, campaign);

-- Coupon redemption primary key

ALTER TABLE coupon_redempt
ADD PRIMARY KEY (
    household_key,
    `day`,
    coupon_upc,
    campaign
);

-- 建立交易表主键及索引
ALTER TABLE transaction_data
ADD PRIMARY KEY (basket_id, product_id),
ADD INDEX idx_trans_household_day (
    household_key, `day`
),
ADD INDEX idx_trans_product (product_id),
ADD INDEX idx_trans_week (week_no);

-- 建立营销分析辅助索引
CREATE INDEX idx_campaign_id
ON campaign_table (campaign);

CREATE INDEX idx_coupon_campaign_upc
ON coupon (campaign, coupon_upc);

CREATE INDEX idx_redempt_campaign_upc
ON coupon_redempt (campaign, coupon_upc);

-- 验证索引使用情况
EXPLAIN

SELECT
    household_key,
    SUM(sales_value) AS total_sales
FROM transaction_data
WHERE household_key = 1
    AND `day` BETWEEN 100 AND 200
GROUP BY household_key;
