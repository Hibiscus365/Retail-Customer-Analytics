USE retail_analytics;

SHOW TABLES;

SELECT 'campaign_desc' AS table_name, COUNT(*) AS total_rows
FROM campaign_desc
UNION ALL
SELECT 'campaign_table', COUNT(*) FROM campaign_table
UNION ALL
SELECT 'hh_demographic', COUNT(*) FROM hh_demographic
UNION ALL
SELECT 'coupon_redempt', COUNT(*) FROM coupon_redempt
UNION ALL
SELECT 'coupon', COUNT(*) FROM coupon
UNION ALL
SELECT 'product', COUNT(*) FROM product
UNION ALL
SELECT 'transaction_data', COUNT(*) FROM transaction_data
UNION ALL
SELECT 'causal_data', COUNT(*) FROM causal_data;

SELECT
    COUNT(*) AS total_transactions,
    COUNT(DISTINCT household_key) AS total_households,
    COUNT(DISTINCT basket_id) AS total_baskets,
    COUNT(DISTINCT product_id) AS total_products,
    COUNT(DISTINCT store_id) AS total_stores,
    MIN(`day`) AS first_day,
    MAX(`day`) AS last_day,
    MIN(week_no) AS first_week,
    MAX(week_no) AS last_week
FROM transaction_data;

SELECT
    description AS campaign_type,
    COUNT(*) AS campaign_count,
    MIN(start_day) AS earliest_start_day,
    MAX(end_day) AS latest_end_day,
    AVG(end_day - start_day + 1) AS avg_duration
FROM campaign_desc
GROUP BY description;

-- Primary key uniqueness check

SELECT
    'product' AS table_name,
    COUNT(*) AS total_rows,
    COUNT(DISTINCT product_id) AS unique_keys,
    SUM(product_id IS NULL) AS null_keys
FROM product

UNION ALL

SELECT
    'hh_demographic',
    COUNT(*),
    COUNT(DISTINCT household_key),
    SUM(household_key IS NULL)
FROM hh_demographic

UNION ALL

SELECT
    'campaign_desc',
    COUNT(*),
    COUNT(DISTINCT campaign),
    SUM(campaign IS NULL)
FROM campaign_desc;

-- Composite key uniqueness check

SELECT
    'campaign_table' AS table_name,
    COUNT(*) AS total_rows,
    COUNT(DISTINCT household_key, campaign) AS unique_keys,
    SUM(household_key IS NULL OR campaign IS NULL) AS null_keys
FROM campaign_table

UNION ALL

SELECT
    'coupon',
    COUNT(*),
    COUNT(DISTINCT coupon_upc, product_id, campaign),
    SUM(coupon_upc IS NULL OR product_id IS NULL
        OR campaign IS NULL)
FROM coupon

UNION ALL

SELECT
    'coupon_redempt',
    COUNT(*),
    COUNT(DISTINCT household_key, `day`, coupon_upc, campaign),
    SUM(household_key IS NULL OR `day` IS NULL
        OR coupon_upc IS NULL OR campaign IS NULL)
FROM coupon_redempt;

SELECT
    COUNT(*) AS total_rows,
    COUNT(DISTINCT basket_id) AS unique_baskets,
    COUNT(DISTINCT basket_id, product_id) AS unique_basket_products,
    SUM(basket_id IS NULL OR product_id IS NULL) AS null_keys
FROM transaction_data;

SELECT
    basket_id,
    product_id,
    COUNT(*) AS record_count
FROM transaction_data
GROUP BY basket_id, product_id
HAVING COUNT(*) > 1
ORDER BY record_count DESC
LIMIT 20;

-- Missing value assessment 检查核心交易表缺失值

SELECT
    SUM(household_key IS NULL) AS household_key_missing,
    SUM(basket_id IS NULL) AS basket_id_missing,
    SUM(`day` IS NULL) AS day_missing,
    SUM(product_id IS NULL) AS product_id_missing,
    SUM(quantity IS NULL) AS quantity_missing,
    SUM(sales_value IS NULL) AS sales_value_missing,
    SUM(store_id IS NULL) AS store_id_missing,
    SUM(retail_disc IS NULL) AS retail_disc_missing,
    SUM(trans_time IS NULL OR TRIM(trans_time) = '') AS trans_time_missing,
    SUM(week_no IS NULL) AS week_no_missing,
    SUM(coupon_disc IS NULL) AS coupon_disc_missing,
    SUM(coupon_match_disc IS NULL) AS coupon_match_disc_missing
FROM transaction_data;

-- Missing value assessment 检查商品表缺失值
SELECT
    COUNT(*) AS total_products,
    SUM(product_id IS NULL) AS product_id_missing,
    SUM(manufacturer IS NULL) AS manufacturer_missing,
    SUM(department IS NULL OR TRIM(department) = '')
        AS department_missing,
    SUM(brand IS NULL OR TRIM(brand) = '')
        AS brand_missing,
    SUM(commodity_desc IS NULL OR TRIM(commodity_desc) = '')
        AS commodity_missing,
    SUM(sub_commodity_desc IS NULL OR TRIM(sub_commodity_desc) = '')
        AS sub_commodity_missing,
    SUM(curr_size_of_product IS NULL
        OR TRIM(curr_size_of_product) = '')
        AS product_size_missing
FROM product;

-- 检查商品表中表示未知品类的特殊值
SELECT
    commodity_desc,
    COUNT(*) AS product_count
FROM product
WHERE commodity_desc LIKE '%NO COMMODITY%'
    OR commodity_desc LIKE '%UNKNOWN%'
GROUP BY commodity_desc;

-- Transaction value validity check检查交易金额及数量异常

SELECT
    MIN(quantity) AS min_quantity,
    MAX(quantity) AS max_quantity,
    SUM(quantity = 0) AS zero_quantity,
    SUM(quantity < 0) AS negative_quantity,

    MIN(sales_value) AS min_sales,
    MAX(sales_value) AS max_sales,
    SUM(sales_value = 0) AS zero_sales,
    SUM(sales_value < 0) AS negative_sales,

    MIN(retail_disc) AS min_retail_disc,
    MAX(retail_disc) AS max_retail_disc,

    MIN(coupon_disc) AS min_coupon_disc,
    MAX(coupon_disc) AS max_coupon_disc,

    MIN(coupon_match_disc) AS min_coupon_match_disc,
    MAX(coupon_match_disc) AS max_coupon_match_disc
FROM transaction_data;

-- Coupon duplicate records

SELECT
    coupon_upc,
    product_id,
    campaign,
    COUNT(*) AS record_count
FROM coupon
GROUP BY
    coupon_upc,
    product_id,
    campaign
HAVING COUNT(*) > 1
ORDER BY record_count DESC
LIMIT 20;

SELECT
    COUNT(*) AS duplicate_groups,
    SUM(record_count - 1) AS redundant_rows,
    MAX(record_count) AS max_repetitions
FROM (
    SELECT
        coupon_upc,
        product_id,
        campaign,
        COUNT(*) AS record_count
    FROM coupon
    GROUP BY
        coupon_upc,
        product_id,
        campaign
    HAVING COUNT(*) > 1
) AS duplicates;

-- Extreme purchase quantity inspection

SELECT
    t.household_key,
    t.basket_id,
    t.product_id,
    p.department,
    p.commodity_desc,
    p.sub_commodity_desc,
    p.curr_size_of_product,
    t.quantity,
    t.sales_value,
    t.retail_disc
FROM transaction_data AS t
LEFT JOIN product AS p
    ON t.product_id = p.product_id
ORDER BY t.quantity DESC
LIMIT 20;

SELECT
    p.department,
    p.commodity_desc,
    COUNT(*) AS record_count,
    MIN(t.quantity) AS min_quantity,
    MAX(t.quantity) AS max_quantity,
    AVG(t.quantity) AS avg_quantity
FROM transaction_data AS t
LEFT JOIN product AS p
    ON t.product_id = p.product_id
WHERE t.quantity >= 1000
GROUP BY
    p.department,
    p.commodity_desc
ORDER BY record_count DESC;

-- 检查零数量与零销售额的关系,判断零金额交易是否与优惠券、折扣或其他特殊交易有关
SELECT
    CASE
        WHEN quantity = 0 AND sales_value = 0
            THEN 'Zero quantity and zero sales'

        WHEN quantity = 0 AND sales_value > 0
            THEN 'Zero quantity with sales'

        WHEN quantity > 0 AND sales_value = 0
            THEN 'Positive quantity with zero sales'

        ELSE 'Other'
    END AS transaction_type,

    COUNT(*) AS record_count,
    SUM(sales_value) AS total_sales,
    SUM(retail_disc) AS total_retail_discount,
    SUM(coupon_disc) AS total_coupon_discount

FROM transaction_data
GROUP BY transaction_type;

-- 查看零数量但存在销售额的具体记录
SELECT
    t.*,
    p.department,
    p.commodity_desc
FROM transaction_data AS t
LEFT JOIN product AS p
    ON t.product_id = p.product_id
WHERE t.quantity = 0
    AND t.sales_value > 0
LIMIT 20;

-- 检查正数零售折扣
SELECT
    COUNT(*) AS positive_discount_rows,
    SUM(retail_disc) AS total_positive_discount,
    MIN(retail_disc) AS min_positive_discount,
    MAX(retail_disc) AS max_positive_discount
FROM transaction_data
WHERE retail_disc > 0;

SELECT
    t.*,
    p.department,
    p.commodity_desc
FROM transaction_data AS t
LEFT JOIN product AS p
    ON t.product_id = p.product_id
WHERE t.retail_disc > 0
ORDER BY t.retail_disc DESC
LIMIT 20;

-- 补充检查购物篮一致性
SELECT
    basket_id,
    COUNT(DISTINCT household_key) AS household_count,
    COUNT(DISTINCT store_id) AS store_count,
    COUNT(DISTINCT `day`) AS day_count
FROM transaction_data
GROUP BY basket_id
HAVING household_count > 1
    OR store_count > 1
    OR day_count > 1
LIMIT 20;

-- 检查不同业务表之间能否正确关联，尤其要防止 JOIN 导致销售额重复计算或者消费者数据丢失

SELECT
    COUNT(*) AS total_transaction_products,
    SUM(p.product_id IS NOT NULL) AS matched_products,
    SUM(p.product_id IS NULL) AS unmatched_products
FROM (
    SELECT DISTINCT product_id
    FROM transaction_data
) AS t
LEFT JOIN product AS p
    ON t.product_id = p.product_id;

-- 检查家庭人口统计画像覆盖率

SELECT
    COUNT(*) AS total_households,
    COUNT(h.household_key) AS matched_households,
    COUNT(*) - COUNT(h.household_key)
        AS unmatched_households,
    ROUND(
        COUNT(h.household_key) * 100.0 / COUNT(*),
        2
    ) AS coverage_pct
FROM (
    SELECT DISTINCT household_key
    FROM transaction_data
) AS t
LEFT JOIN hh_demographic AS h
    ON t.household_key = h.household_key;

-- 检查营销活动关联完整性
SELECT
    'campaign_table -> campaign_desc' AS relationship,
    COUNT(*) AS unmatched_rows
FROM campaign_table AS ct
WHERE NOT EXISTS (
    SELECT 1
    FROM campaign_desc AS cd
    WHERE ct.campaign = cd.campaign
)

UNION ALL

SELECT
    'coupon -> campaign_desc',
    COUNT(*)
FROM coupon AS c
WHERE NOT EXISTS (
    SELECT 1
    FROM campaign_desc AS cd
    WHERE c.campaign = cd.campaign
)

UNION ALL

SELECT
    'coupon_redempt -> campaign_desc',
    COUNT(*)
FROM coupon_redempt AS cr
WHERE NOT EXISTS (
    SELECT 1
    FROM campaign_desc AS cd
    WHERE cr.campaign = cd.campaign
)

UNION ALL

SELECT
    'coupon_redempt -> campaign_table',
    COUNT(*)
FROM coupon_redempt AS cr
WHERE NOT EXISTS (
    SELECT 1
    FROM campaign_table AS ct
    WHERE cr.household_key = ct.household_key
        AND cr.campaign = ct.campaign
);

-- 检查优惠券核销与优惠券信息的关联

SELECT
    COUNT(*) AS unmatched_redemptions
FROM coupon_redempt AS cr
WHERE NOT EXISTS (
    SELECT 1
    FROM coupon AS c
    WHERE cr.coupon_upc = c.coupon_upc
        AND cr.campaign = c.campaign
);

-- 检查营销活动时间窗口
SELECT
    campaign,
    description,
    start_day,
    end_day,
    end_day - start_day + 1 AS duration_days,
    CASE
        WHEN end_day > 711
            THEN 'Incomplete'
        ELSE 'Complete'
    END AS campaign_window_status
FROM campaign_desc
ORDER BY end_day DESC;
