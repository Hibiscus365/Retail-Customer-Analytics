-- MySQL 8. Run after building the two sales tables in retail_analytics.
-- Aggregate each grain first to avoid counting a basket once per line.
WITH line_totals AS (
  SELECT COUNT(*) AS transaction_lines,
         COUNT(DISTINCT household_key) AS households,
         ROUND(SUM(sales_value), 2) AS line_sales
  FROM retail_analytics.dwd_transaction
), basket_totals AS (
  SELECT COUNT(*) AS basket_rows,
         COUNT(DISTINCT basket_id) AS distinct_baskets,
         ROUND(SUM(order_sales), 2) AS basket_sales,
         SUM(CASE WHEN order_sales = 0 THEN 1 ELSE 0 END) AS zero_sales_baskets
  FROM retail_analytics.dws_basket
)
SELECT l.*, b.*,
       ROUND(b.basket_sales / NULLIF(b.basket_rows, 0), 2) AS average_basket_value,
       l.line_sales - b.basket_sales AS sales_gap
FROM line_totals l CROSS JOIN basket_totals b;
