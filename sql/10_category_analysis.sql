-- 商品品类贡献度分析
-- 商品部门销售贡献度
USE retail_analytics;

-- Department sales contribution
-- 商品部门销售额贡献分析

CREATE OR REPLACE VIEW ads_department_performance AS

WITH department_sales AS (
    SELECT
        p.department,

        SUM(t.sales_value) AS total_sales,

        COUNT(DISTINCT t.basket_id)
            AS basket_count,

        COUNT(DISTINCT t.household_key)
            AS household_count,

        COUNT(DISTINCT t.product_id)
            AS product_count

    FROM transaction_data AS t

    LEFT JOIN dwd_product AS p
        ON t.product_id = p.product_id

    GROUP BY p.department
)

SELECT
    *,

    ROUND(
        total_sales
        / NULLIF(SUM(total_sales) OVER (), 0)
        * 100, 2
    ) AS sales_contribution_pct,

    DENSE_RANK() OVER (
        ORDER BY total_sales DESC
    ) AS sales_rank

FROM department_sales;

-- 查看结果
SELECT *
FROM ads_department_performance
ORDER BY sales_rank;

-- 商品品类销售贡献度及帕累托分析
-- Category performance and Pareto analysis
-- 商品品类销售贡献及累计贡献率

CREATE OR REPLACE VIEW ads_category_performance AS

WITH category_sales AS (
    SELECT
        p.department,
        p.commodity_desc,

        SUM(t.sales_value) AS total_sales,

        COUNT(DISTINCT t.basket_id)
            AS basket_count,

        COUNT(DISTINCT t.household_key)
            AS household_count,

        COUNT(DISTINCT t.product_id)
            AS product_count

    FROM transaction_data AS t

    LEFT JOIN dwd_product AS p
        ON t.product_id = p.product_id

    GROUP BY
        p.department,
        p.commodity_desc
)

SELECT
    *,

    ROW_NUMBER() OVER (
        ORDER BY total_sales DESC,
            department,
            commodity_desc
    ) AS sales_rank,

    ROUND(
        total_sales
        / NULLIF(SUM(total_sales) OVER (), 0)
        * 100, 4
    ) AS sales_contribution_pct,

    SUM(total_sales) OVER (
        ORDER BY total_sales DESC,
            department,
            commodity_desc
        ROWS BETWEEN UNBOUNDED PRECEDING
            AND CURRENT ROW
    )
    / NULLIF(SUM(total_sales) OVER (), 0)
    * 100 AS cumulative_sales_pct

FROM category_sales;

-- 查看销售额最高的20个品类
SELECT *
FROM ads_category_performance
ORDER BY sales_rank
LIMIT 20;

-- 计算销售集中度
-- 不只查看 Top 20 品类，还需要分析销售额是否集中于少数核心品类
SELECT
    COUNT(*) AS total_categories,

    SUM(total_sales) AS total_sales,

    ROUND(
        SUM(
            CASE WHEN sales_rank <= 5
                THEN total_sales
                ELSE 0
            END
        ) / NULLIF(SUM(total_sales), 0)
        * 100, 2
    ) AS top5_sales_pct,

    ROUND(
        SUM(
            CASE WHEN sales_rank <= 10
                THEN total_sales
                ELSE 0
            END
        ) / NULLIF(SUM(total_sales), 0)
        * 100, 2
    ) AS top10_sales_pct,

    ROUND(
        SUM(
            CASE WHEN sales_rank <= 20
                THEN total_sales
                ELSE 0
            END
        ) / NULLIF(SUM(total_sales), 0)
        * 100, 2
    ) AS top20_sales_pct,

    MIN(
        CASE WHEN cumulative_sales_pct >= 80
            THEN sales_rank
        END
    ) AS categories_for_80pct_sales

FROM ads_category_performance;

-- 确认94-97，98-101周的数据覆盖情况
SELECT
    week_no,
    observed_days,
    weekly_sales,
    basket_count,
    active_households
FROM dws_weekly_sales
WHERE week_no BETWEEN 94 AND 101
ORDER BY week_no;

-- 计算两个周期的整体经营指标
WITH period_metrics AS (
    SELECT
        CASE
            WHEN week_no BETWEEN 94 AND 97
                THEN 'Previous'
            ELSE 'Current'
        END AS period_name,

        SUM(order_sales) AS total_sales,

        COUNT(*) AS basket_count,

        COUNT(DISTINCT household_key)
            AS active_households

    FROM dws_basket

    WHERE week_no BETWEEN 94 AND 101

    GROUP BY period_name
)

SELECT
    *,

    ROUND(
        total_sales / NULLIF(basket_count, 0),
        2
    ) AS aov,

    ROUND(
        CAST(basket_count AS DECIMAL(20,8))
        / NULLIF(active_households, 0),
        2
    ) AS purchase_frequency

FROM period_metrics

ORDER BY FIELD(period_name, 'Previous', 'Current');

-- 建立品类增长贡献视图
-- Category sales growth contribution
-- 品类销售变化贡献分析

CREATE OR REPLACE VIEW ads_category_growth AS

WITH category_period AS (
    SELECT
        p.department,
        p.commodity_desc,

        SUM(
            CASE
                WHEN t.week_no BETWEEN 94 AND 97
                THEN t.sales_value
                ELSE 0
            END
        ) AS previous_sales,

        SUM(
            CASE
                WHEN t.week_no BETWEEN 98 AND 101
                THEN t.sales_value
                ELSE 0
            END
        ) AS current_sales

    FROM transaction_data AS t

    LEFT JOIN dwd_product AS p
        ON t.product_id = p.product_id

    WHERE t.week_no BETWEEN 94 AND 101

    GROUP BY
        p.department,
        p.commodity_desc
)

SELECT
    *,

    current_sales - previous_sales
        AS sales_change,

    ROUND(
        (current_sales - previous_sales)
        / NULLIF(previous_sales, 0)
        * 100, 2
    ) AS growth_pct,

    ROUND(
        (current_sales - previous_sales)
        / NULLIF(SUM(previous_sales) OVER (), 0)
        * 100, 4
    ) AS growth_contribution_pp

FROM category_period;

-- 销售额增长贡献最大的15个品类
SELECT *
FROM ads_category_growth
ORDER BY sales_change DESC
LIMIT 15;

-- 销售额下降贡献最大的15个品类
SELECT *
FROM ads_category_growth
ORDER BY sales_change ASC
LIMIT 15;

-- 验证品类贡献分析
SELECT
    SUM(previous_sales) AS previous_total_sales,

    SUM(current_sales) AS current_total_sales,

    SUM(sales_change) AS total_sales_change,

    ROUND(
        SUM(sales_change)
        / NULLIF(SUM(previous_sales), 0)
        * 100, 2
    ) AS overall_growth_pct,

    ROUND(
        SUM(growth_contribution_pp),
        2
    ) AS explained_growth_pct

FROM ads_category_growth;
