USE retail_analytics;

-- DWD coupon mapping优惠券表去重

CREATE OR REPLACE VIEW dwd_coupon AS

SELECT DISTINCT
    coupon_upc,
    product_id,
    campaign
FROM coupon;

-- 验证去重结果
SELECT
    (SELECT COUNT(*) FROM coupon) AS original_rows,
    (SELECT COUNT(*) FROM dwd_coupon) AS cleaned_rows,
    (SELECT COUNT(*) FROM coupon)
        - (SELECT COUNT(*) FROM dwd_coupon)
        AS removed_duplicates;

-- 商品信息标准化
-- DWD product dimension

CREATE OR REPLACE VIEW dwd_product AS

SELECT
    product_id,
    manufacturer,

    COALESCE(
        NULLIF(TRIM(department), ''),
        'Unknown'
    ) AS department,

    brand,

    CASE
        WHEN commodity_desc IS NULL
            OR TRIM(commodity_desc) = ''
            OR UPPER(TRIM(commodity_desc)) IN (
                'NO COMMODITY DESCRIPTION',
                'UNKNOWN'
            )
        THEN 'Unknown'
        ELSE TRIM(commodity_desc)
    END AS commodity_desc,

    CASE
        WHEN sub_commodity_desc IS NULL
            OR TRIM(sub_commodity_desc) = ''
            OR UPPER(TRIM(sub_commodity_desc)) IN (
                'NO SUBCOMMODITY DESCRIPTION',
                'UNKNOWN'
            )
        THEN 'Unknown'
        ELSE TRIM(sub_commodity_desc)
    END AS sub_commodity_desc,

    NULLIF(
        TRIM(curr_size_of_product),
        ''
    ) AS curr_size_of_product

FROM product;

-- 验证清洗结果
SELECT
    COUNT(*) AS total_products,
    SUM(department = 'Unknown') AS unknown_department,
    SUM(commodity_desc = 'Unknown') AS unknown_commodity,
    SUM(sub_commodity_desc = 'Unknown')
        AS unknown_sub_commodity,
    SUM(curr_size_of_product IS NULL)
        AS missing_product_size
FROM dwd_product;

-- 核心交易表清洗及异常标记,不直接删除任何交易记录,通过 Feature Engineering（特征工程）为交易数据增加质量标记
CREATE OR REPLACE VIEW dwd_transaction AS

SELECT
    t.*,

    CASE
        WHEN t.quantity = 0
        THEN 1 ELSE 0
    END AS is_zero_quantity,

    CASE
        WHEN t.sales_value = 0
        THEN 1 ELSE 0
    END AS is_zero_sales,

    CASE
        WHEN t.retail_disc > 0
        THEN 1 ELSE 0
    END AS is_positive_retail_disc,

    CASE
        WHEN t.quantity >= 1000
        THEN 1 ELSE 0
    END AS is_high_quantity,

    CASE
        WHEN p.department = 'KIOSK-GAS'
            OR p.commodity_desc = 'FUEL'
            OR p.sub_commodity_desc LIKE 'GASOLINE%'
        THEN 1 ELSE 0
    END AS is_identified_fuel_related,

    CASE
        WHEN p.product_id IS NULL
        THEN 1 ELSE 0
    END AS is_unmatched_product,

    CASE
        WHEN t.quantity = 0 AND t.sales_value = 0
            THEN 'Zero quantity and zero sales'

        WHEN t.quantity = 0 AND t.sales_value > 0
            THEN 'Zero quantity with sales'

        WHEN t.quantity > 0 AND t.sales_value = 0
            THEN 'Positive quantity with zero sales'

        WHEN t.quantity > 0 AND t.sales_value > 0
            THEN 'Regular transaction'

        ELSE 'Other'
    END AS transaction_type

FROM transaction_data AS t

LEFT JOIN dwd_product AS p
    ON t.product_id = p.product_id;

-- 验证核心交易表清洗结果
SELECT
    COUNT(*) AS total_rows,
    SUM(is_zero_quantity) AS zero_quantity,
    SUM(is_zero_sales) AS zero_sales,
    SUM(is_positive_retail_disc)
        AS positive_discount,
    SUM(is_high_quantity) AS high_quantity,
    SUM(is_identified_fuel_related)
        AS fuel_related_rows,
    SUM(is_unmatched_product)
        AS unmatched_product_rows,
    SUM(sales_value) AS total_sales
FROM dwd_transaction;

-- 清洗前后的数据一致性验证
SELECT
    'ODS' AS data_layer,
    COUNT(*) AS total_rows,
    SUM(sales_value) AS total_sales,
    SUM(retail_disc) AS total_retail_disc,
    SUM(coupon_disc) AS total_coupon_disc,
    SUM(coupon_match_disc) AS total_coupon_match_disc
FROM transaction_data

UNION ALL

SELECT
    'DWD',
    COUNT(*),
    SUM(sales_value),
    SUM(retail_disc),
    SUM(coupon_disc),
    SUM(coupon_match_disc)
FROM dwd_transaction;
