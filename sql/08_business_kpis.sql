-- 计算整体经营指标
USE retail_analytics;

SELECT
    SUM(order_sales) AS total_sales,

    COUNT(*) AS total_baskets,

    COUNT(DISTINCT household_key)
        AS active_households,

    ROUND(
        SUM(order_sales) / COUNT(*),
        2
    ) AS avg_basket_value,

    ROUND(
        SUM(order_sales)
        / COUNT(DISTINCT household_key),
        2
    ) AS revenue_per_household,

    ROUND(
        COUNT(*)
        / COUNT(DISTINCT household_key),
        2
    ) AS avg_purchase_frequency,

    SUM(has_positive_sales)
        AS positive_sales_baskets,

    SUM(has_coupon)
        AS coupon_baskets,

    ROUND(
        SUM(has_coupon) * 100.0 / COUNT(*),
        2
    ) AS coupon_basket_pct

FROM dws_basket;

-- 建立周度经营汇总视图
CREATE OR REPLACE VIEW dws_weekly_sales AS

SELECT
    week_no,

    MIN(order_day) AS first_day,
    MAX(order_day) AS last_day,

    COUNT(DISTINCT order_day)
        AS observed_days,

    SUM(order_sales)
        AS weekly_sales,

    COUNT(*) AS basket_count,

    COUNT(DISTINCT household_key)
        AS active_households,

    ROUND(AVG(order_sales), 2)
        AS avg_basket_value,

    SUM(has_coupon)
        AS coupon_baskets,

    SUM(retail_discount)
        AS retail_discount,

    SUM(coupon_discount)
        AS coupon_discount

FROM dws_basket

GROUP BY week_no;

--
SELECT *
FROM dws_weekly_sales
ORDER BY week_no;

-- 先检查首尾周次
SELECT *
FROM dws_weekly_sales
WHERE week_no IN (1, 2, 101, 102)
ORDER BY week_no;

USE retail_analytics;

-- Weekly business performance
-- 周度经营表现及环比增长率

CREATE OR REPLACE VIEW ads_weekly_performance AS

WITH base AS (
    SELECT
        *,
        weekly_sales / NULLIF(basket_count, 0)
            AS aov,

        CAST(basket_count AS DECIMAL(28,12))
            / NULLIF(active_households, 0)
            AS purchase_frequency

    FROM dws_weekly_sales
),

weekly AS (
    SELECT
        *,

        LAG(week_no) OVER w
            AS prev_week,

        LAG(observed_days) OVER w
            AS prev_observed_days,

        LAG(weekly_sales) OVER w
            AS prev_week_sales,

        LAG(basket_count) OVER w
            AS prev_basket_count,

        LAG(active_households) OVER w
            AS prev_active_households,

        LAG(aov) OVER w
            AS prev_aov,

        LAG(purchase_frequency) OVER w
            AS prev_purchase_frequency

    FROM base

    WINDOW w AS (ORDER BY week_no)
),

comparison AS (
    SELECT
        *,

        CASE
            WHEN observed_days = 7
                AND prev_observed_days = 7
                AND week_no = prev_week + 1
            THEN 1 ELSE 0
        END AS is_comparable

    FROM weekly
)

SELECT
    *,

    CASE WHEN is_comparable = 1
        THEN ROUND(
            (weekly_sales - prev_week_sales)
            / NULLIF(prev_week_sales, 0) * 100, 2
        )
    END AS sales_wow_pct,

    CASE WHEN is_comparable = 1
        THEN ROUND(
            (basket_count - prev_basket_count)
            / NULLIF(prev_basket_count, 0) * 100, 2
        )
    END AS basket_wow_pct,

    CASE WHEN is_comparable = 1
        THEN ROUND(
            (active_households - prev_active_households)
            / NULLIF(prev_active_households, 0) * 100, 2
        )
    END AS household_wow_pct,

    CASE WHEN is_comparable = 1
        THEN ROUND(
            (aov - prev_aov)
            / NULLIF(prev_aov, 0) * 100, 2
        )
    END AS aov_wow_pct,

    CASE WHEN is_comparable = 1
        THEN ROUND(
            (purchase_frequency - prev_purchase_frequency)
            / NULLIF(prev_purchase_frequency, 0) * 100, 2
        )
    END AS frequency_wow_pct

FROM comparison;

-- 验证周度经营视图
SELECT
    week_no,
    observed_days,
    weekly_sales,
    prev_week_sales,
    sales_wow_pct,
    basket_wow_pct,
    household_wow_pct,
    aov_wow_pct,
    frequency_wow_pct,
    is_comparable
FROM ads_weekly_performance
ORDER BY week_no;

-- 统计有效的环比比较数量
SELECT
    COUNT(*) AS total_weeks,
    SUM(observed_days = 7) AS complete_weeks,
    SUM(observed_days < 7) AS incomplete_weeks,
    SUM(is_comparable) AS comparable_weeks
FROM ads_weekly_performance;

-- 检查活跃家庭变化趋势
SELECT
    week_no,
    active_households,
    household_wow_pct,

    ROUND(
        AVG(active_households) OVER (
            ORDER BY week_no
            ROWS BETWEEN 3 PRECEDING
                AND CURRENT ROW
        ), 2
    ) AS household_4week_ma

FROM ads_weekly_performance
WHERE observed_days = 7
ORDER BY week_no;

-- 找出销售增长最快与下降最快的周次
-- 销售增长最快的10周
SELECT
    week_no,
    weekly_sales,
    prev_week_sales,

    weekly_sales - prev_week_sales
        AS sales_change,

    sales_wow_pct,
    basket_wow_pct,
    household_wow_pct,
    frequency_wow_pct,
    aov_wow_pct

FROM ads_weekly_performance

WHERE is_comparable = 1
    AND week_no > 20

ORDER BY sales_wow_pct DESC
LIMIT 10;

-- 销售下降最快的10周
SELECT
    week_no,
    weekly_sales,
    prev_week_sales,

    weekly_sales - prev_week_sales
        AS sales_change,

    sales_wow_pct,
    basket_wow_pct,
    household_wow_pct,
    frequency_wow_pct,
    aov_wow_pct

FROM ads_weekly_performance

WHERE is_comparable = 1
    AND week_no > 20

ORDER BY sales_wow_pct ASC
LIMIT 10;

-- Household activity analysis
-- 近期活跃家庭规模分析

WITH household_activity AS (
    SELECT
        household_key,

        MAX(
            CASE WHEN order_sales > 0
                THEN order_day
            END
        ) AS last_purchase_day

    FROM dws_basket
    GROUP BY household_key
),

activity AS (
    SELECT
        household_key,
        711 - last_purchase_day AS recency
    FROM household_activity
)

SELECT
    COUNT(*) AS total_households,

    SUM(CASE WHEN recency < 30
        THEN 1 ELSE 0 END) AS active_30d,

    SUM(CASE WHEN recency < 60
        THEN 1 ELSE 0 END) AS active_60d,

    SUM(CASE WHEN recency < 90
        THEN 1 ELSE 0 END) AS active_90d,

    SUM(CASE WHEN recency < 180
        THEN 1 ELSE 0 END) AS active_180d,

    SUM(CASE WHEN recency >= 90
        THEN 1 ELSE 0 END) AS inactive_90d,

    SUM(recency IS NULL)
        AS no_positive_purchase

FROM activity;
