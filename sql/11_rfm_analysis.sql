USE retail_analytics;

-- Household RFM feature engineering
-- 家庭消费特征构建

CREATE OR REPLACE VIEW dws_household_rfm AS

SELECT
    household_key,

    711 AS reference_day,

    MIN(order_day) AS first_purchase_day,

    MAX(order_day) AS last_purchase_day,

    711 - MAX(order_day) AS recency,

    711 - MIN(order_day) + 1
        AS observed_history_days,

    -- 最近90天
    SUM(
        CASE WHEN order_day BETWEEN 622 AND 711
            THEN 1 ELSE 0
        END
    ) AS frequency_90d,

    SUM(
        CASE WHEN order_day BETWEEN 622 AND 711
            THEN order_sales ELSE 0
        END
    ) AS monetary_90d,

    -- 最近180天
    SUM(
        CASE WHEN order_day BETWEEN 532 AND 711
            THEN 1 ELSE 0
        END
    ) AS frequency_180d,

    SUM(
        CASE WHEN order_day BETWEEN 532 AND 711
            THEN order_sales ELSE 0
        END
    ) AS monetary_180d,

    -- 最近365天
    SUM(
        CASE WHEN order_day BETWEEN 347 AND 711
            THEN 1 ELSE 0
        END
    ) AS frequency_365d,

    SUM(
        CASE WHEN order_day BETWEEN 347 AND 711
            THEN order_sales ELSE 0
        END
    ) AS monetary_365d,

    -- 全历史消费特征
    COUNT(*) AS lifetime_frequency,

    SUM(order_sales) AS lifetime_monetary

FROM dws_basket

WHERE order_sales > 0
    AND order_day <= 711

GROUP BY household_key;

-- 验证 RFM 数据
SELECT *
FROM dws_household_rfm
ORDER BY household_key
LIMIT 20;

-- 检查数据完整性
SELECT
    COUNT(*) AS total_households,

    COUNT(DISTINCT household_key)
        AS unique_households,

    SUM(recency IS NULL) AS missing_recency,

    MIN(recency) AS min_recency,

    MAX(recency) AS max_recency,

    ROUND(AVG(recency), 2) AS avg_recency,

    SUM(lifetime_frequency)
        AS total_positive_baskets,

    SUM(lifetime_monetary)
        AS total_monetary

FROM dws_household_rfm;

-- 比较三个历史特征窗口
SELECT
    '90 days' AS analysis_window,

    SUM(frequency_90d > 0) AS active_households,

    SUM(frequency_90d = 0) AS inactive_households,

    ROUND(AVG(frequency_90d), 2)
        AS avg_frequency,

    ROUND(AVG(monetary_90d), 2)
        AS avg_monetary,

    SUM(monetary_90d) AS total_monetary

FROM dws_household_rfm

UNION ALL

SELECT
    '180 days',
    SUM(frequency_180d > 0),
    SUM(frequency_180d = 0),
    ROUND(AVG(frequency_180d), 2),
    ROUND(AVG(monetary_180d), 2),
    SUM(monetary_180d)

FROM dws_household_rfm

UNION ALL

SELECT
    '365 days',
    SUM(frequency_365d > 0),
    SUM(frequency_365d = 0),
    ROUND(AVG(frequency_365d), 2),
    ROUND(AVG(monetary_365d), 2),
    SUM(monetary_365d)

FROM dws_household_rfm;

-- 检查家庭历史观察窗口
SELECT
    COUNT(*) AS total_households,

    SUM(observed_history_days >= 90)
        AS history_at_least_90d,

    SUM(observed_history_days >= 180)
        AS history_at_least_180d,

    SUM(observed_history_days >= 365)
        AS history_at_least_365d,

    SUM(frequency_365d = 0)
        AS inactive_365d

FROM dws_household_rfm;

-- 将 MySQL 数据导出为 CSV
USE retail_analytics;

SELECT *
FROM dws_household_rfm
ORDER BY household_key;

-- 检查零销售额购物篮的业务特征

SELECT
    COUNT(*) AS zero_sales_baskets,

    COUNT(DISTINCT household_key)
        AS affected_households,

    SUM(has_coupon)
        AS coupon_baskets,

    SUM(product_line_count)
        AS transaction_lines,

    SUM(retail_discount)
        AS total_retail_discount,

    SUM(coupon_discount)
        AS total_coupon_discount,

    SUM(coupon_match_discount)
        AS total_coupon_match_discount

FROM dws_basket

WHERE order_sales = 0;
