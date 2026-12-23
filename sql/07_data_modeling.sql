-- 建立订单级汇总表
-- 首先补充检查购物篮与周次的一致性
USE retail_analytics;

SELECT
    basket_id,
    COUNT(DISTINCT week_no) AS week_count
FROM transaction_data
GROUP BY basket_id
HAVING COUNT(DISTINCT week_no) > 1
    OR COUNT(week_no) <> COUNT(*)
LIMIT 20;

-- 创建订单级汇总表
CREATE TABLE dws_basket
ENGINE = InnoDB
AS

SELECT
    basket_id,

    MIN(household_key) AS household_key,
    MIN(store_id) AS store_id,
    MIN(`day`) AS order_day,
    MIN(week_no) AS week_no,

    COUNT(*) AS product_line_count,
    COUNT(DISTINCT product_id) AS distinct_products,

    SUM(sales_value) AS order_sales,

    SUM(retail_disc) AS retail_discount,
    SUM(coupon_disc) AS coupon_discount,
    SUM(coupon_match_disc) AS coupon_match_discount,

    MAX(is_identified_fuel_related) AS has_fuel,

    MAX(quantity > 0) AS has_positive_quantity,
    MAX(sales_value > 0) AS has_positive_sales,

    MAX(coupon_disc < 0) AS has_coupon

FROM dwd_transaction

GROUP BY basket_id;

-- 为新表增加主键和索引
ALTER TABLE dws_basket
ADD PRIMARY KEY (basket_id),
ADD INDEX idx_basket_household_day (
    household_key, order_day
),
ADD INDEX idx_basket_week (week_no);

-- 验证订单汇总结果
SELECT
    COUNT(*) AS total_baskets,

    COUNT(DISTINCT household_key)
        AS total_households,

    SUM(product_line_count)
        AS total_transaction_lines,

    SUM(order_sales)
        AS total_sales,

    SUM(retail_discount)
        AS total_retail_discount,

    SUM(coupon_discount)
        AS total_coupon_discount,

    SUM(coupon_match_discount)
        AS total_coupon_match_discount

FROM dws_basket;

-- 建立家庭级汇总视图
CREATE OR REPLACE VIEW dws_household AS

SELECT
    household_key,

    MIN(order_day) AS first_purchase_day,
    MAX(order_day) AS last_purchase_day,

    COUNT(*) AS total_baskets,

    SUM(has_positive_sales) AS paid_baskets,

    COUNT(DISTINCT order_day)
        AS shopping_days,

    COUNT(DISTINCT store_id)
        AS visited_stores,

    SUM(order_sales) AS total_sales,

    ROUND(AVG(order_sales), 2)
        AS avg_basket_value,

    SUM(retail_discount)
        AS total_retail_discount,

    SUM(coupon_discount)
        AS total_coupon_discount,

    SUM(coupon_match_discount)
        AS total_coupon_match_discount,

    SUM(has_coupon)
        AS coupon_baskets,

    SUM(has_fuel)
        AS fuel_baskets

FROM dws_basket

GROUP BY household_key;

-- 验证
SELECT
    COUNT(*) AS total_households,
    SUM(total_baskets) AS total_baskets,
    SUM(total_sales) AS total_sales
FROM dws_household;

-- 建立家庭画像视图
CREATE OR REPLACE VIEW dwd_household AS

SELECT
    h.household_key,

    d.age_desc,
    d.marital_status_code,
    d.income_desc,
    d.homeowner_desc,
    d.hh_comp_desc,
    d.household_size_desc,
    d.kid_category_desc,

    CASE
        WHEN d.household_key IS NOT NULL
        THEN 1 ELSE 0
    END AS has_demographic

FROM dws_household AS h

LEFT JOIN hh_demographic AS d
    ON h.household_key = d.household_key;

-- 验证
SELECT
    COUNT(*) AS total_households,

    SUM(has_demographic)
        AS households_with_demographic,

    SUM(has_demographic = 0)
        AS households_without_demographic

FROM dwd_household;
