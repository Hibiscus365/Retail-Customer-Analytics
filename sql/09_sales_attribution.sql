-- 销售额波动归因分析
-- 建立销售额归因视图
USE retail_analytics;

-- Sales growth driver analysis
-- 连环替代法销售额归因

CREATE OR REPLACE VIEW ads_weekly_sales_attribution AS

WITH metrics AS (
    SELECT
        week_no,
        weekly_sales,
        prev_week_sales,
        active_households,
        prev_active_households,

        CAST(basket_count AS DECIMAL(28,12))
            / NULLIF(active_households, 0)
            AS current_frequency,

        CAST(prev_basket_count AS DECIMAL(28,12))
            / NULLIF(prev_active_households, 0)
            AS previous_frequency,

        CAST(weekly_sales AS DECIMAL(28,12))
            / NULLIF(basket_count, 0)
            AS current_aov,

        CAST(prev_week_sales AS DECIMAL(28,12))
            / NULLIF(prev_basket_count, 0)
            AS previous_aov

    FROM ads_weekly_performance

    WHERE is_comparable = 1
)

SELECT
    week_no,
    weekly_sales,
    prev_week_sales,

    weekly_sales - prev_week_sales
        AS total_sales_change,

    ROUND(
        (active_households - prev_active_households)
        * previous_frequency
        * previous_aov, 2
    ) AS household_effect,

    ROUND(
        active_households
        * (current_frequency - previous_frequency)
        * previous_aov, 2
    ) AS frequency_effect,

    ROUND(
        active_households
        * current_frequency
        * (current_aov - previous_aov), 2
    ) AS aov_effect

FROM metrics;

-- 验证归因模型准确性
SELECT
    week_no,
    total_sales_change,
    household_effect,
    frequency_effect,
    aov_effect,

    ROUND(
        household_effect
        + frequency_effect
        + aov_effect, 2
    ) AS explained_change,

    ROUND(
        total_sales_change
        - household_effect
        - frequency_effect
        - aov_effect, 2
    ) AS residual

FROM ads_weekly_sales_attribution
ORDER BY week_no;

-- 再进行全量归因残差检查
SELECT
    COUNT(*) AS total_comparisons,

    MAX(
        ABS(
            total_sales_change
            - household_effect
            - frequency_effect
            - aov_effect
        )
    ) AS max_absolute_residual,

    SUM(
        ABS(
            total_sales_change
            - household_effect
            - frequency_effect
            - aov_effect
        ) > 0.02
    ) AS failed_comparisons

FROM ads_weekly_sales_attribution;

-- 分析销售下降贡献最大的10周
SELECT
    week_no,
    prev_week_sales,
    weekly_sales,
    total_sales_change,
    household_effect,
    frequency_effect,
    aov_effect

FROM ads_weekly_sales_attribution

WHERE week_no > 20

ORDER BY total_sales_change ASC
LIMIT 10;

-- 分析销售增长贡献最大的10周
SELECT
    week_no,
    prev_week_sales,
    weekly_sales,
    total_sales_change,
    household_effect,
    frequency_effect,
    aov_effect

FROM ads_weekly_sales_attribution

WHERE week_no > 20

ORDER BY total_sales_change DESC
LIMIT 10;
