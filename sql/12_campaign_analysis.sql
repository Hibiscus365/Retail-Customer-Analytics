-- Step 27: Campaign and Coupon Data Foundation
-- 27.0 Campaign Data Structure Inspection

USE retail_analytics;

-- 检查营销相关数据表是否存在

SELECT
    table_name,
    table_type
FROM information_schema.tables
WHERE table_schema = 'retail_analytics'
    AND table_name IN (
        'campaign_desc',
        'campaign_table',
        'coupon',
        'coupon_redempt',
        'causal_data',
        'dws_basket',
        'dwd_household'
    )
ORDER BY table_name;

-- 接下来检查具体字段
-- 检查营销相关数据表的字段结构

SELECT
    table_name,
    ordinal_position,
    column_name,
    column_type,
    is_nullable,
    column_key
FROM information_schema.columns
WHERE table_schema = 'retail_analytics'
    AND table_name IN (
        'campaign_desc',
        'campaign_table',
        'coupon',
        'coupon_redempt',
        'causal_data'
    )
ORDER BY
    table_name,
    ordinal_position;

-- 检查营销相关数据表的实际记录数

SELECT
    'campaign_desc' AS table_name,
    COUNT(*) AS row_count
FROM campaign_desc

UNION ALL

SELECT
    'campaign_table',
    COUNT(*)
FROM campaign_table

UNION ALL

SELECT
    'coupon',
    COUNT(*)
FROM coupon

UNION ALL

SELECT
    'coupon_redempt',
    COUNT(*)
FROM coupon_redempt

UNION ALL

SELECT
    'causal_data',
    COUNT(*)
FROM causal_data;

-- =====================================================
-- 27.1 Campaign Data Quality Assessment
-- =====================================================

-- 27.1.1 Campaign Definition Completeness
-- 检查营销活动定义表的字段完整性

SELECT
    COUNT(*) AS total_rows,
    COUNT(DISTINCT campaign) AS unique_campaigns,

    SUM(campaign IS NULL) AS missing_campaign,

    SUM(description IS NULL) AS missing_description,

    SUM(
        description IS NOT NULL
        AND TRIM(description) = ''
    ) AS blank_description,

    SUM(start_day IS NULL) AS missing_start_day,

    SUM(end_day IS NULL) AS missing_end_day

FROM campaign_desc;

-- 27.1.2 Campaign Assignment Completeness
-- 检查家庭活动分配数据的字段完整性

SELECT
    COUNT(*) AS total_rows,

    COUNT(DISTINCT household_key) AS unique_households,

    COUNT(DISTINCT campaign) AS unique_campaigns,

    COUNT(
        DISTINCT household_key, campaign
    ) AS unique_assignments,

    SUM(household_key IS NULL) AS missing_household,

    SUM(campaign IS NULL) AS missing_campaign,

    SUM(description IS NULL) AS missing_description,

    SUM(
        description IS NOT NULL
        AND TRIM(description) = ''
    ) AS blank_description

FROM campaign_table;

-- 27.1.3 Duplicate Record Check
-- 检查重复的营销活动定义

SELECT
    campaign,
    COUNT(*) AS duplicate_count
FROM campaign_desc
GROUP BY campaign
HAVING COUNT(*) > 1;

-- 检查重复的家庭活动分配记录

SELECT
    household_key,
    campaign,
    COUNT(*) AS duplicate_count
FROM campaign_table
GROUP BY
    household_key,
    campaign
HAVING COUNT(*) > 1;

-- 27.1.4 Campaign Type Distribution
-- 检查不同类型营销活动的数量及占比

SELECT
    description AS campaign_type,

    COUNT(*) AS campaign_count,

    ROUND(
        COUNT(*) * 100.0 /
        (SELECT COUNT(*) FROM campaign_desc),
        2
    ) AS campaign_pct

FROM campaign_desc
GROUP BY description
ORDER BY campaign_count DESC;

-- 检查不同类型营销活动的家庭分配情况

SELECT
    description AS campaign_type,

    COUNT(DISTINCT campaign) AS campaign_count,

    COUNT(*) AS assignment_count,

    COUNT(DISTINCT household_key) AS unique_households,

    ROUND(
        COUNT(*) * 100.0 /
        (SELECT COUNT(*) FROM campaign_table),
        2
    ) AS assignment_pct

FROM campaign_table
GROUP BY description
ORDER BY assignment_count DESC;

-- 27.1.5 Referential Integrity Check
-- 检查没有对应活动定义的家庭分配记录

SELECT
    ct.campaign,

    COUNT(*) AS orphan_assignment_count

FROM campaign_table AS ct

LEFT JOIN campaign_desc AS cd
    ON ct.campaign = cd.campaign

WHERE cd.campaign IS NULL

GROUP BY ct.campaign;

-- 检查营销活动中的家庭是否存在于家庭基础视图

SELECT
    ct.household_key,

    COUNT(*) AS orphan_assignment_count

FROM campaign_table AS ct

LEFT JOIN dwd_household AS dh
    ON ct.household_key = dh.household_key

WHERE dh.household_key IS NULL

GROUP BY ct.household_key;

-- 检查没有家庭分配记录的营销活动

SELECT
    cd.campaign,
    cd.description,
    cd.start_day,
    cd.end_day

FROM campaign_desc AS cd

LEFT JOIN campaign_table AS ct
    ON cd.campaign = ct.campaign

WHERE ct.campaign IS NULL

ORDER BY cd.campaign;

-- 27.1.6 Campaign Type Consistency Check
-- 检查两张表中相同活动的类型是否一致

SELECT
    ct.campaign,

    ct.description AS assignment_campaign_type,

    cd.description AS definition_campaign_type,

    COUNT(*) AS mismatch_count

FROM campaign_table AS ct

INNER JOIN campaign_desc AS cd
    ON ct.campaign = cd.campaign

WHERE NOT (
    ct.description <=> cd.description
)

GROUP BY
    ct.campaign,
    ct.description,
    cd.description

ORDER BY
    ct.campaign;

-- =====================================================
-- 27.2 Campaign Time Window Validation
-- =====================================================

-- 27.2.1 Transaction Observation Period
-- 检查购物篮数据的实际观察时间范围

SELECT
    MIN(order_day) AS observation_start_day,

    MAX(order_day) AS observation_end_day,

    MAX(order_day) - MIN(order_day) + 1
        AS observation_span_days,

    COUNT(DISTINCT order_day)
        AS observed_transaction_days,

    MAX(order_day) - MIN(order_day) + 1
        - COUNT(DISTINCT order_day)
        AS missing_transaction_days,

    SUM(order_day IS NULL)
        AS missing_order_day,

    COUNT(*) AS total_baskets

FROM dws_basket;

-- 27.2.2 Campaign Date Validity Check
-- 检查活动时间窗口有效性

WITH observation_period AS (

    SELECT
        MIN(order_day) AS observation_start_day,
        MAX(order_day) AS observation_end_day

    FROM dws_basket

)

SELECT
    COUNT(*) AS total_campaigns,

    MIN(cd.start_day) AS earliest_campaign_start,

    MAX(cd.end_day) AS latest_campaign_end,

    SUM(
        cd.start_day IS NULL
        OR cd.end_day IS NULL
    ) AS missing_date_campaigns,

    SUM(
        cd.start_day > cd.end_day
    ) AS reversed_date_campaigns,

    SUM(
        cd.start_day <= 0
        OR cd.end_day <= 0
    ) AS non_positive_date_campaigns,

    SUM(
        cd.start_day < op.observation_start_day
    ) AS starts_before_observation,

    SUM(
        cd.end_day > op.observation_end_day
    ) AS ends_after_observation

FROM campaign_desc AS cd

CROSS JOIN observation_period AS op;

-- 27.2.3 Campaign Duration Calculation
-- 计算每个营销活动的持续时间

SELECT
    campaign,

    description AS campaign_type,

    start_day,

    end_day,

    end_day - start_day + 1
        AS campaign_duration_days

FROM campaign_desc

ORDER BY
    start_day,
    campaign;

-- 27.2.4 Campaign Duration by Type
-- 分析不同活动类型的持续时间

WITH campaign_duration AS (

    SELECT
        campaign,

        description AS campaign_type,

        end_day - start_day + 1
            AS duration_days

    FROM campaign_desc

    WHERE start_day IS NOT NULL
        AND end_day IS NOT NULL
        AND start_day > 0
        AND end_day >= start_day

)

SELECT
    campaign_type,

    COUNT(*) AS campaign_count,

    MIN(duration_days) AS min_duration_days,

    MAX(duration_days) AS max_duration_days,

    ROUND(
        AVG(duration_days),
        2
    ) AS avg_duration_days,

    ROUND(
        STDDEV_POP(duration_days),
        2
    ) AS std_duration_days,

    SUM(duration_days)
        AS total_campaign_days

FROM campaign_duration

GROUP BY campaign_type

ORDER BY avg_duration_days DESC;

-- 27.2.5 Campaign Analysis Window Construction
-- 27.2.5.2 构建活动前、中、后的分析时间窗口

SELECT
    campaign,

    description AS campaign_type,

    start_day - 28 AS pre_start_day,

    start_day - 1 AS pre_end_day,

    28 AS pre_duration_days,

    start_day AS during_start_day,

    end_day AS during_end_day,

    end_day - start_day + 1
        AS during_duration_days,

    end_day + 1 AS post_start_day,

    end_day + 28 AS post_end_day,

    28 AS post_duration_days

FROM campaign_desc

ORDER BY
    start_day,
    campaign;

-- 27.2.5.3 Campaign Window Completeness
-- 检查每个活动的分析窗口是否具有完整观察日

WITH observation_days AS (

    SELECT DISTINCT
        order_day

    FROM dws_basket

    WHERE order_day IS NOT NULL

),

window_coverage AS (

    SELECT
        cd.campaign,

        cd.description AS campaign_type,

        cd.start_day,

        cd.end_day,

        cd.end_day - cd.start_day + 1
            AS campaign_duration_days,

        COUNT(
            CASE
                WHEN od.order_day BETWEEN
                    cd.start_day - 28
                    AND cd.start_day - 1
                THEN 1
            END
        ) AS pre_observed_days,

        COUNT(
            CASE
                WHEN od.order_day BETWEEN
                    cd.start_day
                    AND cd.end_day
                THEN 1
            END
        ) AS during_observed_days,

        COUNT(
            CASE
                WHEN od.order_day BETWEEN
                    cd.end_day + 1
                    AND cd.end_day + 28
                THEN 1
            END
        ) AS post_observed_days

    FROM campaign_desc AS cd

    CROSS JOIN observation_days AS od

    GROUP BY
        cd.campaign,
        cd.description,
        cd.start_day,
        cd.end_day

)

SELECT
    *,

    CASE
        WHEN pre_observed_days = 28
        THEN 1 ELSE 0
    END AS has_complete_pre_window,

    CASE
        WHEN during_observed_days = campaign_duration_days
        THEN 1 ELSE 0
    END AS has_complete_during_window,

    CASE
        WHEN post_observed_days = 28
        THEN 1 ELSE 0
    END AS has_complete_post_window,

    CASE
        WHEN pre_observed_days = 28
            AND during_observed_days = campaign_duration_days
            AND post_observed_days = 28
        THEN 1 ELSE 0
    END AS has_complete_analysis_window

FROM window_coverage

ORDER BY
    start_day,
    campaign;

-- 27.2.6 Campaign Time Overlap Detection
-- 27.2.6.1 检查存在时间重叠的营销活动

SELECT
    a.campaign AS campaign_a,

    a.description AS campaign_type_a,

    a.start_day AS start_day_a,

    a.end_day AS end_day_a,

    b.campaign AS campaign_b,

    b.description AS campaign_type_b,

    b.start_day AS start_day_b,

    b.end_day AS end_day_b,

    GREATEST(
        a.start_day,
        b.start_day
    ) AS overlap_start_day,

    LEAST(
        a.end_day,
        b.end_day
    ) AS overlap_end_day,

    LEAST(a.end_day, b.end_day)
        - GREATEST(a.start_day, b.start_day)
        + 1 AS overlap_days

FROM campaign_desc AS a

INNER JOIN campaign_desc AS b
    ON a.campaign < b.campaign

    AND a.start_day <= b.end_day

    AND b.start_day <= a.end_day

ORDER BY
    overlap_days DESC,
    campaign_a,
    campaign_b;

-- 27.2.6.2 Campaign Overlap Summary
-- 汇总活动时间重叠情况

WITH campaign_pairs AS (

    SELECT
        a.campaign AS campaign_a,

        b.campaign AS campaign_b,

        CASE
            WHEN a.start_day <= b.end_day
                AND b.start_day <= a.end_day
            THEN 1
            ELSE 0
        END AS is_overlapping,

        GREATEST(
            0,

            LEAST(a.end_day, b.end_day)
                - GREATEST(a.start_day, b.start_day)
                + 1

        ) AS overlap_days

    FROM campaign_desc AS a

    INNER JOIN campaign_desc AS b
        ON a.campaign < b.campaign

)

SELECT
    COUNT(*) AS total_campaign_pairs,

    SUM(is_overlapping)
        AS overlapping_pairs,

    SUM(1 - is_overlapping)
        AS non_overlapping_pairs,

    ROUND(
        AVG(is_overlapping) * 100,
        2
    ) AS overlapping_pair_pct,

    ROUND(
        AVG(
            CASE
                WHEN is_overlapping = 1
                THEN overlap_days
            END
        ),
        2
    ) AS avg_overlap_days,

    MAX(overlap_days)
        AS max_overlap_days

FROM campaign_pairs;

-- =====================================================
-- 27.3 Campaign Assignment and Coverage Analysis
-- =====================================================

-- 27.3.1 Overall Campaign Assignment Coverage
-- 计算全量家庭的营销活动分配覆盖率

WITH household_assignment AS (

    SELECT
        household_key,

        COUNT(DISTINCT campaign) AS campaign_count

    FROM campaign_table

    GROUP BY household_key

),

household_coverage AS (

    SELECT
        dh.household_key,

        COALESCE(ha.campaign_count, 0)
            AS campaign_count

    FROM dwd_household AS dh

    LEFT JOIN household_assignment AS ha
        ON dh.household_key = ha.household_key

)

SELECT
    COUNT(*) AS total_households,

    SUM(campaign_count > 0)
        AS assigned_households,

    SUM(campaign_count = 0)
        AS unassigned_households,

    ROUND(
        AVG(campaign_count > 0) * 100,
        2
    ) AS assignment_coverage_pct,

    SUM(campaign_count)
        AS total_assignments,

    ROUND(
        AVG(campaign_count),
        2
    ) AS avg_campaigns_all_households,

    ROUND(
        AVG(NULLIF(campaign_count, 0)),
        2
    ) AS avg_campaigns_assigned_households,

    MAX(campaign_count)
        AS max_campaigns_per_household

FROM household_coverage;

-- 27.3.2 Individual Campaign Coverage
-- 计算单个营销活动的家庭分配规模及排名

WITH campaign_coverage AS (

    SELECT
        cd.campaign,

        cd.description AS campaign_type,

        cd.start_day,

        cd.end_day,

        cd.end_day - cd.start_day + 1
            AS campaign_duration_days,

        COUNT(DISTINCT ct.household_key)
            AS assigned_households

    FROM campaign_desc AS cd

    LEFT JOIN campaign_table AS ct
        ON cd.campaign = ct.campaign

    GROUP BY
        cd.campaign,
        cd.description,
        cd.start_day,
        cd.end_day

),

population AS (

    SELECT
        COUNT(DISTINCT household_key)
            AS total_households

    FROM dwd_household

)

SELECT
    cc.*,

    ROUND(
        cc.assigned_households * 100.0
        / NULLIF(p.total_households, 0),
        2
    ) AS household_coverage_pct,

    ROUND(
        cc.assigned_households * 100.0
        / NULLIF(SUM(cc.assigned_households) OVER (), 0),
        2
    ) AS assignment_contribution_pct,

    DENSE_RANK() OVER (
        ORDER BY cc.assigned_households DESC
    ) AS overall_coverage_rank,

    DENSE_RANK() OVER (
        PARTITION BY cc.campaign_type
        ORDER BY cc.assigned_households DESC
    ) AS within_type_rank

FROM campaign_coverage AS cc

CROSS JOIN population AS p

ORDER BY
    overall_coverage_rank,
    campaign;

-- 27.3.3 Household Campaign Assignment Frequency
-- 27.3.3.1 检查家庭活动分配次数的完整分布

WITH household_assignment AS (

    SELECT
        household_key,

        COUNT(DISTINCT campaign) AS campaign_count

    FROM campaign_table

    GROUP BY household_key

),

household_frequency AS (

    SELECT
        dh.household_key,

        COALESCE(ha.campaign_count, 0)
            AS campaign_count

    FROM dwd_household AS dh

    LEFT JOIN household_assignment AS ha
        ON dh.household_key = ha.household_key

),

frequency_distribution AS (

    SELECT
        campaign_count,

        COUNT(*) AS household_count

    FROM household_frequency

    GROUP BY campaign_count

)

SELECT
    campaign_count,

    household_count,

    ROUND(
        household_count * 100.0
        / SUM(household_count) OVER (),
        2
    ) AS household_pct,

    campaign_count * household_count
        AS assignment_count,

    ROUND(
        SUM(household_count) OVER (
            ORDER BY campaign_count
            ROWS BETWEEN UNBOUNDED PRECEDING
                AND CURRENT ROW
        ) * 100.0
        / SUM(household_count) OVER (),
        2
    ) AS cumulative_household_pct

FROM frequency_distribution

ORDER BY campaign_count;

-- 27.3.3.2 Household Assignment Frequency Tiers
-- 构建家庭营销活动分配频次分层

WITH household_assignment AS (

    SELECT
        household_key,

        COUNT(DISTINCT campaign) AS campaign_count

    FROM campaign_table

    GROUP BY household_key

),

household_frequency AS (

    SELECT
        dh.household_key,

        COALESCE(ha.campaign_count, 0)
            AS campaign_count

    FROM dwd_household AS dh

    LEFT JOIN household_assignment AS ha
        ON dh.household_key = ha.household_key

),

frequency_tier AS (

    SELECT
        household_key,

        campaign_count,

        CASE
            WHEN campaign_count = 0 THEN 0
            WHEN campaign_count <= 2 THEN 1
            WHEN campaign_count <= 5 THEN 2
            WHEN campaign_count <= 10 THEN 3
            ELSE 4
        END AS tier_order,

        CASE
            WHEN campaign_count = 0
                THEN 'No Assignment'
            WHEN campaign_count <= 2
                THEN 'Low Frequency'
            WHEN campaign_count <= 5
                THEN 'Medium Frequency'
            WHEN campaign_count <= 10
                THEN 'High Frequency'
            ELSE 'Very High Frequency'
        END AS assignment_tier

    FROM household_frequency

)

SELECT
    tier_order,

    assignment_tier,

    COUNT(*) AS household_count,

    ROUND(
        COUNT(*) * 100.0
        / SUM(COUNT(*)) OVER (),
        2
    ) AS household_pct,

    SUM(campaign_count)
        AS total_assignments,

    ROUND(
        AVG(campaign_count),
        2
    ) AS avg_campaign_count,

    ROUND(
        SUM(campaign_count) * 100.0
        / NULLIF(SUM(SUM(campaign_count)) OVER (), 0),
        2
    ) AS assignment_contribution_pct

FROM frequency_tier

GROUP BY
    tier_order,
    assignment_tier

ORDER BY tier_order;

-- 27.3.4 Cross-type Campaign Coverage
-- 检查家庭在不同营销活动类型之间的覆盖组合

WITH household_type_flags AS (

    SELECT
        household_key,

        MAX(
            CASE WHEN description = 'TypeA'
                THEN 1 ELSE 0 END
        ) AS has_type_a,

        MAX(
            CASE WHEN description = 'TypeB'
                THEN 1 ELSE 0 END
        ) AS has_type_b,

        MAX(
            CASE WHEN description = 'TypeC'
                THEN 1 ELSE 0 END
        ) AS has_type_c

    FROM campaign_table

    GROUP BY household_key

),

household_type_coverage AS (

    SELECT
        dh.household_key,

        COALESCE(ht.has_type_a, 0) AS has_type_a,

        COALESCE(ht.has_type_b, 0) AS has_type_b,

        COALESCE(ht.has_type_c, 0) AS has_type_c

    FROM dwd_household AS dh

    LEFT JOIN household_type_flags AS ht
        ON dh.household_key = ht.household_key

),

type_combination AS (

    SELECT
        *,

        has_type_a + has_type_b + has_type_c
            AS campaign_type_count,

        CASE
            WHEN has_type_a + has_type_b + has_type_c = 0
                THEN 'None'

            ELSE CONCAT_WS(
                ' + ',
                IF(has_type_a = 1, 'TypeA', NULL),
                IF(has_type_b = 1, 'TypeB', NULL),
                IF(has_type_c = 1, 'TypeC', NULL)
            )
        END AS campaign_type_combination

    FROM household_type_coverage

)

SELECT
    campaign_type_combination,

    has_type_a,

    has_type_b,

    has_type_c,

    campaign_type_count,

    COUNT(*) AS household_count,

    ROUND(
        COUNT(*) * 100.0
        / SUM(COUNT(*)) OVER (),
        2
    ) AS household_pct

FROM type_combination

GROUP BY
    campaign_type_combination,
    has_type_a,
    has_type_b,
    has_type_c,
    campaign_type_count

ORDER BY
    campaign_type_count,
    household_count DESC;

-- 27.3.5 Overlapping Campaign Household Analysis
-- 27.3.5.1 计算重叠活动的共同分配家庭数量

WITH overlapping_campaigns AS (

    SELECT
        a.campaign AS campaign_a,

        a.description AS campaign_type_a,

        b.campaign AS campaign_b,

        b.description AS campaign_type_b,

        GREATEST(a.start_day, b.start_day)
            AS overlap_start_day,

        LEAST(a.end_day, b.end_day)
            AS overlap_end_day,

        LEAST(a.end_day, b.end_day)
            - GREATEST(a.start_day, b.start_day)
            + 1 AS overlap_days

    FROM campaign_desc AS a

    INNER JOIN campaign_desc AS b
        ON a.campaign < b.campaign

        AND a.start_day <= b.end_day

        AND b.start_day <= a.end_day

),

campaign_size AS (

    SELECT
        campaign,

        COUNT(DISTINCT household_key)
            AS assigned_households

    FROM campaign_table

    GROUP BY campaign

),

shared_households AS (

    SELECT
        a.campaign AS campaign_a,

        b.campaign AS campaign_b,

        COUNT(DISTINCT a.household_key)
            AS shared_household_count

    FROM campaign_table AS a

    INNER JOIN campaign_table AS b
        ON a.household_key = b.household_key

        AND a.campaign < b.campaign

    INNER JOIN overlapping_campaigns AS oc
        ON a.campaign = oc.campaign_a

        AND b.campaign = oc.campaign_b

    GROUP BY
        a.campaign,
        b.campaign

)

SELECT
    oc.*,

    sa.assigned_households
        AS households_a,

    sb.assigned_households
        AS households_b,

    COALESCE(sh.shared_household_count, 0)
        AS shared_household_count,

    ROUND(
        COALESCE(sh.shared_household_count, 0) * 100.0
        / NULLIF(sa.assigned_households, 0),
        2
    ) AS overlap_pct_a,

    ROUND(
        COALESCE(sh.shared_household_count, 0) * 100.0
        / NULLIF(sb.assigned_households, 0),
        2
    ) AS overlap_pct_b,

    ROUND(
        COALESCE(sh.shared_household_count, 0) * 100.0
        / NULLIF(
            sa.assigned_households
            + sb.assigned_households
            - COALESCE(sh.shared_household_count, 0),
            0
        ),
        2
    ) AS jaccard_overlap_pct

FROM overlapping_campaigns AS oc

INNER JOIN campaign_size AS sa
    ON oc.campaign_a = sa.campaign

INNER JOIN campaign_size AS sb
    ON oc.campaign_b = sb.campaign

LEFT JOIN shared_households AS sh
    ON oc.campaign_a = sh.campaign_a

    AND oc.campaign_b = sh.campaign_b

ORDER BY
    shared_household_count DESC,
    overlap_days DESC,
    campaign_a,
    campaign_b;

-- 27.3.6 Household-level Concurrent Campaign Assignment
-- 统计存在时间重叠的共同营销分配记录

WITH household_overlap_pairs AS (

    SELECT
        a.household_key,

        a.campaign AS campaign_a,

        b.campaign AS campaign_b,

        GREATEST(
            0,
            LEAST(ca.end_day, cb.end_day, 711)
                - GREATEST(ca.start_day, cb.start_day, 1)
                + 1
        ) AS observed_overlap_days

    FROM campaign_table AS a

    INNER JOIN campaign_table AS b
        ON a.household_key = b.household_key

        AND a.campaign < b.campaign

    INNER JOIN campaign_desc AS ca
        ON a.campaign = ca.campaign

    INNER JOIN campaign_desc AS cb
        ON b.campaign = cb.campaign

    WHERE GREATEST(ca.start_day, cb.start_day, 1)
        <= LEAST(ca.end_day, cb.end_day, 711)

),

household_overlap AS (

    SELECT
        household_key,

        COUNT(*) AS overlapping_pair_count

    FROM household_overlap_pairs

    GROUP BY household_key

),

affected_assignments AS (

    SELECT
        household_key,
        campaign_a AS campaign

    FROM household_overlap_pairs

    UNION

    SELECT
        household_key,
        campaign_b AS campaign

    FROM household_overlap_pairs

),

overlap_campaign_pairs AS (

    SELECT DISTINCT
        campaign_a,
        campaign_b

    FROM household_overlap_pairs

)

SELECT
    (SELECT COUNT(DISTINCT household_key)
        FROM dwd_household)
        AS total_households,

    (SELECT COUNT(DISTINCT household_key)
        FROM campaign_table)
        AS assigned_households,

    (SELECT COUNT(*)
        FROM household_overlap)
        AS households_with_overlap,

    (SELECT COUNT(DISTINCT household_key)
        FROM campaign_table)
        - (SELECT COUNT(*) FROM household_overlap)
        AS assigned_households_without_overlap,

    ROUND(
        (SELECT COUNT(*) FROM household_overlap) * 100.0
        / (SELECT COUNT(DISTINCT household_key)
            FROM dwd_household),
        2
    ) AS overlap_pct_all_households,

    ROUND(
        (SELECT COUNT(*) FROM household_overlap) * 100.0
        / (SELECT COUNT(DISTINCT household_key)
            FROM campaign_table),
        2
    ) AS overlap_pct_assigned_households,

    (SELECT COUNT(*)
        FROM overlap_campaign_pairs)
        AS campaign_pairs_with_shared_households,

    (SELECT COUNT(*)
        FROM household_overlap_pairs)
        AS household_campaign_pair_count,

    (SELECT COUNT(*)
        FROM affected_assignments)
        AS assignments_with_overlap,

    ROUND(
        (SELECT COUNT(*) FROM affected_assignments) * 100.0
        / (SELECT COUNT(*) FROM campaign_table),
        2
    ) AS assignment_overlap_pct,

    (SELECT MAX(overlapping_pair_count)
        FROM household_overlap)
        AS max_overlap_pairs_per_household;

-- =====================================================
-- 27.4 Coupon Data Quality Assessment
-- =====================================================

-- 27.4.1 Coupon Data Completeness
-- 检查优惠券数据的规模及字段完整性

SELECT
    COUNT(*) AS total_rows,

    COUNT(DISTINCT coupon_upc)
        AS unique_coupon_upcs,

    COUNT(DISTINCT product_id)
        AS unique_products,

    COUNT(DISTINCT campaign)
        AS unique_campaigns,

    SUM(coupon_upc IS NULL)
        AS missing_coupon_upc,

    SUM(
        coupon_upc IS NOT NULL
        AND TRIM(coupon_upc) = ''
    ) AS blank_coupon_upc,

    SUM(product_id IS NULL)
        AS missing_product_id,

    SUM(campaign IS NULL)
        AS missing_campaign

FROM coupon;

-- 27.4.2 Coupon Mapping Duplicate Check
-- 27.4.2.1 检查优惠券商品映射记录唯一性

SELECT
    COUNT(*) AS total_rows,

    COUNT(
        DISTINCT campaign,
        coupon_upc,
        product_id
    ) AS unique_mapping_rows,

    COUNT(*) - COUNT(
        DISTINCT campaign,
        coupon_upc,
        product_id
    ) AS row_count_difference

FROM coupon;

-- 27.4.2.2 检查具体的重复优惠券商品映射

SELECT
    campaign,

    coupon_upc,

    product_id,

    COUNT(*) AS duplicate_count

FROM coupon

GROUP BY
    campaign,
    coupon_upc,
    product_id

HAVING COUNT(*) > 1

ORDER BY
    duplicate_count DESC,
    campaign,
    coupon_upc,
    product_id;

-- 27.4.3 Coupon Identifier and Data Granularity
-- 27.4.3.1 比较不同粒度下的唯一记录数量

SELECT
    COUNT(*) AS total_mapping_rows,

    COUNT(DISTINCT coupon_upc)
        AS unique_coupon_upcs,

    COUNT(
        DISTINCT campaign,
        coupon_upc
    ) AS unique_campaign_coupons,

    COUNT(
        DISTINCT campaign,
        coupon_upc,
        product_id
    ) AS unique_campaign_coupon_products

FROM coupon;

-- 27.4.3.2 检查同一优惠券编号是否用于多个活动

SELECT
    coupon_upc,

    COUNT(DISTINCT campaign)
        AS campaign_count,

    COUNT(DISTINCT product_id)
        AS unique_products,

    COUNT(*) AS mapping_count,

    GROUP_CONCAT(
        DISTINCT campaign
        ORDER BY campaign
        SEPARATOR ', '
    ) AS campaign_list

FROM coupon

GROUP BY coupon_upc

HAVING COUNT(DISTINCT campaign) > 1

ORDER BY
    campaign_count DESC,
    mapping_count DESC,
    coupon_upc;

-- 27.4.3.3 汇总优惠券编号跨活动复用情况

WITH coupon_campaign_count AS (

    SELECT
        coupon_upc,

        COUNT(DISTINCT campaign)
            AS campaign_count

    FROM coupon

    WHERE coupon_upc IS NOT NULL
        AND TRIM(coupon_upc) <> ''

    GROUP BY coupon_upc

)

SELECT
    COUNT(*) AS unique_coupon_upcs,

    SUM(campaign_count = 1)
        AS single_campaign_coupons,

    SUM(campaign_count > 1)
        AS multi_campaign_coupons,

    ROUND(
        AVG(campaign_count > 1) * 100,
        2
    ) AS multi_campaign_coupon_pct,

    MAX(campaign_count)
        AS max_campaigns_per_coupon

FROM coupon_campaign_count;

-- 27.4.4 Coupon Product Coverage Analysis
-- 27.4.4.1 统计每张活动优惠券的适用商品数量

WITH coupon_product_count AS (

    SELECT
        campaign,

        coupon_upc,

        COUNT(DISTINCT product_id)
            AS product_count

    FROM coupon

    GROUP BY
        campaign,
        coupon_upc

)

SELECT
    COUNT(*) AS total_campaign_coupons,

    SUM(product_count = 0)
        AS coupons_without_products,

    SUM(product_count = 1)
        AS single_product_coupons,

    SUM(product_count > 1)
        AS multi_product_coupons,

    ROUND(
        AVG(product_count > 1) * 100,
        2
    ) AS multi_product_coupon_pct,

    MIN(product_count)
        AS min_products_per_coupon,

    MAX(product_count)
        AS max_products_per_coupon,

    ROUND(
        AVG(product_count),
        2
    ) AS avg_products_per_coupon,

    SUM(product_count)
        AS total_unique_mappings

FROM coupon_product_count;

-- 27.4.4.2 Coupon Product Coverage Distribution
-- 检查优惠券适用商品数量的分布情况

WITH coupon_product_count AS (

    SELECT
        campaign,

        coupon_upc,

        COUNT(DISTINCT product_id)
            AS product_count

    FROM coupon

    GROUP BY
        campaign,
        coupon_upc

),

coverage_tier AS (

    SELECT
        *,

        CASE
            WHEN product_count = 0 THEN 0
            WHEN product_count = 1 THEN 1
            WHEN product_count <= 5 THEN 2
            WHEN product_count <= 20 THEN 3
            WHEN product_count <= 50 THEN 4
            WHEN product_count <= 100 THEN 5
            ELSE 6
        END AS tier_order,

        CASE
            WHEN product_count = 0
                THEN 'No Product'
            WHEN product_count = 1
                THEN 'Single Product'
            WHEN product_count <= 5
                THEN '2-5 Products'
            WHEN product_count <= 20
                THEN '6-20 Products'
            WHEN product_count <= 50
                THEN '21-50 Products'
            WHEN product_count <= 100
                THEN '51-100 Products'
            ELSE '101+ Products'
        END AS product_coverage_tier

    FROM coupon_product_count

)

SELECT
    tier_order,

    product_coverage_tier,

    COUNT(*) AS coupon_count,

    ROUND(
        COUNT(*) * 100.0
        / SUM(COUNT(*)) OVER (),
        2
    ) AS coupon_pct,

    SUM(product_count)
        AS total_product_mappings,

    ROUND(
        AVG(product_count),
        2
    ) AS avg_product_count

FROM coverage_tier

GROUP BY
    tier_order,
    product_coverage_tier

ORDER BY tier_order;

-- 27.4.4.3 Top 10 Coupons by Product Coverage
-- 检查适用商品数量最多的10张活动优惠券

SELECT
    campaign,

    coupon_upc,

    COUNT(DISTINCT product_id)
        AS product_count

FROM coupon

GROUP BY
    campaign,
    coupon_upc

ORDER BY
    product_count DESC,
    campaign,
    coupon_upc

LIMIT 10;

-- 27.4.5 Coupon Referential Integrity Check
-- 27.4.5.1 检查缺少活动定义的优惠券映射

SELECT
    c.campaign,

    COUNT(*) AS orphan_mapping_count,

    COUNT(DISTINCT c.coupon_upc)
        AS orphan_coupon_count

FROM coupon AS c

WHERE c.campaign IS NOT NULL

    AND NOT EXISTS (

        SELECT 1

        FROM campaign_desc AS cd

        WHERE cd.campaign = c.campaign

    )

GROUP BY c.campaign

ORDER BY orphan_mapping_count DESC;

-- 27.4.5.2 检查优惠券映射中无法关联的商品

SELECT
    COUNT(*) AS orphan_mapping_count,

    COUNT(DISTINCT c.product_id)
        AS orphan_product_count,

    COUNT(
        DISTINCT c.campaign,
        c.coupon_upc
    ) AS affected_coupon_count

FROM coupon AS c

WHERE c.product_id IS NOT NULL

    AND NOT EXISTS (

        SELECT 1

        FROM product AS p

        WHERE p.product_id = c.product_id

    );

-- 27.4.5.3 定位缺少商品信息的优惠券映射

SELECT
    c.product_id,

    COUNT(*) AS mapping_count,

    COUNT(DISTINCT c.campaign)
        AS affected_campaigns,

    COUNT(
        DISTINCT c.campaign,
        c.coupon_upc
    ) AS affected_coupons

FROM coupon AS c

WHERE c.product_id IS NOT NULL

    AND NOT EXISTS (

        SELECT 1

        FROM product AS p

        WHERE p.product_id = c.product_id

    )

GROUP BY c.product_id

ORDER BY
    mapping_count DESC,
    c.product_id;

-- 27.4.6 Campaign Coupon Configuration Analysis
-- 27.4.6.1 检查每个营销活动的优惠券配置规模

WITH campaign_coupon_summary AS (

    SELECT
        campaign,

        COUNT(DISTINCT coupon_upc)
            AS coupon_count,

        COUNT(DISTINCT product_id)
            AS unique_product_count,

        COUNT(*)
            AS raw_mapping_count,

        COUNT(
            DISTINCT coupon_upc,
            product_id
        ) AS unique_mapping_count

    FROM coupon

    GROUP BY campaign

)

SELECT
    cd.campaign,

    cd.description AS campaign_type,

    cd.start_day,

    cd.end_day,

    COALESCE(cc.coupon_count, 0)
        AS coupon_count,

    COALESCE(cc.unique_product_count, 0)
        AS unique_product_count,

    COALESCE(cc.raw_mapping_count, 0)
        AS raw_mapping_count,

    COALESCE(cc.unique_mapping_count, 0)
        AS unique_mapping_count,

    ROUND(
        cc.unique_mapping_count * 1.0
        / NULLIF(cc.coupon_count, 0),
        2
    ) AS avg_products_per_coupon,

    DENSE_RANK() OVER (

        ORDER BY
            COALESCE(cc.coupon_count, 0) DESC

    ) AS coupon_count_rank

FROM campaign_desc AS cd

LEFT JOIN campaign_coupon_summary AS cc
    ON cd.campaign = cc.campaign

ORDER BY
    coupon_count_rank,
    cd.campaign;

-- 27.4.6.2 Coupon Configuration by Campaign Type
-- 对比不同活动类型的优惠券配置规模

WITH campaign_coupon_summary AS (

    SELECT
        campaign,

        COUNT(DISTINCT coupon_upc)
            AS coupon_count,

        COUNT(
            DISTINCT coupon_upc,
            product_id
        ) AS mapping_count

    FROM coupon

    GROUP BY campaign

)

SELECT
    cd.description AS campaign_type,

    COUNT(*) AS campaign_count,

    SUM(
        COALESCE(cc.coupon_count, 0) > 0
    ) AS campaigns_with_coupons,

    SUM(
        COALESCE(cc.coupon_count, 0) = 0
    ) AS campaigns_without_coupons,

    SUM(
        COALESCE(cc.coupon_count, 0)
    ) AS total_campaign_coupons,

    SUM(
        COALESCE(cc.mapping_count, 0)
    ) AS total_unique_mappings,

    ROUND(
        AVG(COALESCE(cc.coupon_count, 0)),
        2
    ) AS avg_coupons_per_campaign,

    ROUND(
        SUM(COALESCE(cc.mapping_count, 0)) * 1.0
        / NULLIF(
            SUM(COALESCE(cc.coupon_count, 0)),
            0
        ),
        2
    ) AS avg_products_per_coupon

FROM campaign_desc AS cd

LEFT JOIN campaign_coupon_summary AS cc
    ON cd.campaign = cc.campaign

GROUP BY cd.description

ORDER BY total_campaign_coupons DESC;

-- 27.4.7 Coupon Deduplication Policy
-- 验证优惠券商品映射去重后的数据规模

WITH clean_coupon_mapping AS (

    SELECT DISTINCT
        campaign,
        coupon_upc,
        product_id

    FROM coupon

)

SELECT
    COUNT(*) AS clean_mapping_count,

    COUNT(DISTINCT coupon_upc)
        AS unique_coupon_upcs,

    COUNT(DISTINCT campaign, coupon_upc)
        AS unique_campaign_coupons,

    COUNT(DISTINCT product_id)
        AS unique_products,

    COUNT(DISTINCT campaign)
        AS unique_campaigns,

    (SELECT COUNT(*) FROM coupon) - COUNT(*)
        AS removed_duplicate_rows,

    ROUND(
        (
            (SELECT COUNT(*) FROM coupon) - COUNT(*)
        ) * 100.0
        / (SELECT COUNT(*) FROM coupon),
        2
    ) AS duplicate_row_pct

FROM clean_coupon_mapping;

-- =====================================================
-- 27.5 Coupon Redemption Data Quality Assessment
-- =====================================================

-- 27.5.1 Coupon Redemption Data Completeness
-- 检查优惠券核销数据规模及字段完整性

SELECT
    COUNT(*) AS total_redemption_records,

    COUNT(DISTINCT household_key)
        AS unique_redeeming_households,

    COUNT(DISTINCT coupon_upc)
        AS unique_redeemed_coupon_upcs,

    COUNT(DISTINCT campaign, coupon_upc)
        AS unique_redeemed_campaign_coupons,

    COUNT(DISTINCT campaign)
        AS unique_campaigns,

    COUNT(DISTINCT `day`)
        AS unique_redemption_days,

    MIN(`day`) AS earliest_redemption_day,

    MAX(`day`) AS latest_redemption_day,

    SUM(household_key IS NULL)
        AS missing_household,

    SUM(`day` IS NULL)
        AS missing_redemption_day,

    SUM(coupon_upc IS NULL)
        AS missing_coupon_upc,

    SUM(
        coupon_upc IS NOT NULL
        AND TRIM(coupon_upc) = ''
    ) AS blank_coupon_upc,

    SUM(campaign IS NULL)
        AS missing_campaign

FROM coupon_redempt;

-- 27.5.2 Redemption Record Duplicate Check
-- 27.5.2.1 检查不同数据粒度的核销记录数量

SELECT
    COUNT(*) AS total_redemption_records,

    COUNT(DISTINCT household_key)
        AS unique_redeeming_households,

    COUNT(DISTINCT household_key, campaign)
        AS unique_household_campaigns,

    COUNT(
        DISTINCT household_key,
        campaign,
        coupon_upc
    ) AS unique_household_campaign_coupons,

    COUNT(
        DISTINCT household_key,
        `day`,
        coupon_upc,
        campaign
    ) AS unique_redemption_records,

    COUNT(*) - COUNT(
        DISTINCT household_key,
        `day`,
        coupon_upc,
        campaign
    ) AS duplicate_row_difference

FROM coupon_redempt;

-- 27.5.2.2 检查相同粒度下的重复核销记录

SELECT
    household_key,

    `day`,

    campaign,

    coupon_upc,

    COUNT(*) AS duplicate_count

FROM coupon_redempt

GROUP BY
    household_key,
    `day`,
    campaign,
    coupon_upc

HAVING COUNT(*) > 1

ORDER BY duplicate_count DESC;

-- 27.5.3 Redemption Referential Integrity Check
-- 27.5.3.1 检查核销记录的跨表关联完整性

WITH redemption_validation AS (

    SELECT
        cr.*,

        EXISTS (
            SELECT 1
            FROM dwd_household AS dh
            WHERE dh.household_key = cr.household_key
        ) AS has_household,

        EXISTS (
            SELECT 1
            FROM campaign_desc AS cd
            WHERE cd.campaign = cr.campaign
        ) AS has_campaign,

        EXISTS (
            SELECT 1
            FROM coupon AS c
            WHERE c.campaign = cr.campaign
                AND c.coupon_upc = cr.coupon_upc
        ) AS has_campaign_coupon,

        EXISTS (
            SELECT 1
            FROM campaign_table AS ct
            WHERE ct.household_key = cr.household_key
                AND ct.campaign = cr.campaign
        ) AS has_campaign_assignment

    FROM coupon_redempt AS cr

)

SELECT
    COUNT(*) AS total_redemption_records,

    SUM(has_household = 0)
        AS unmatched_household_records,

    SUM(has_campaign = 0)
        AS unmatched_campaign_records,

    SUM(has_campaign_coupon = 0)
        AS unmatched_coupon_records,

    SUM(has_campaign_assignment = 0)
        AS unmatched_assignment_records,

    SUM(
        has_household = 1
        AND has_campaign = 1
        AND has_campaign_coupon = 1
        AND has_campaign_assignment = 1
    ) AS fully_matched_records

FROM redemption_validation;

-- 27.5.3.2 定位无法完整匹配的核销记录

WITH redemption_validation AS (

    SELECT
        cr.*,

        EXISTS (
            SELECT 1
            FROM dwd_household AS dh
            WHERE dh.household_key = cr.household_key
        ) AS has_household,

        EXISTS (
            SELECT 1
            FROM campaign_desc AS cd
            WHERE cd.campaign = cr.campaign
        ) AS has_campaign,

        EXISTS (
            SELECT 1
            FROM coupon AS c
            WHERE c.campaign = cr.campaign
                AND c.coupon_upc = cr.coupon_upc
        ) AS has_campaign_coupon,

        EXISTS (
            SELECT 1
            FROM campaign_table AS ct
            WHERE ct.household_key = cr.household_key
                AND ct.campaign = cr.campaign
        ) AS has_campaign_assignment

    FROM coupon_redempt AS cr

)

SELECT
    *

FROM redemption_validation

WHERE has_household = 0
    OR has_campaign = 0
    OR has_campaign_coupon = 0
    OR has_campaign_assignment = 0

ORDER BY
    campaign,
    household_key,
    `day`,
    coupon_upc;

-- 27.5.4 Redemption Time Window Validation
-- 27.5.4.1 汇总核销时间窗口有效性

WITH redemption_time_check AS (

    SELECT
        cr.household_key,

        cr.campaign,

        cr.coupon_upc,

        cr.`day` AS redemption_day,

        cd.start_day,

        cd.end_day,

        CASE
            WHEN cd.campaign IS NULL
                THEN 'Missing Campaign'

            WHEN cr.`day` IS NULL
                THEN 'Missing Redemption Day'

            WHEN cr.`day` < cd.start_day
                THEN 'Before Campaign'

            WHEN cr.`day` > cd.end_day
                THEN 'After Campaign'

            ELSE 'Within Campaign'

        END AS redemption_time_status

    FROM coupon_redempt AS cr

    LEFT JOIN campaign_desc AS cd
        ON cr.campaign = cd.campaign

)

SELECT
    COUNT(*) AS total_redemption_records,

    SUM(redemption_time_status = 'Missing Campaign')
        AS missing_campaign_records,

    SUM(redemption_time_status = 'Missing Redemption Day')
        AS missing_day_records,

    SUM(redemption_time_status = 'Before Campaign')
        AS before_campaign_records,

    SUM(redemption_time_status = 'Within Campaign')
        AS within_campaign_records,

    SUM(redemption_time_status = 'After Campaign')
        AS after_campaign_records,

    SUM(
        redemption_day < 1
        OR redemption_day > 711
    ) AS outside_observation_records,

    ROUND(
        AVG(
            redemption_time_status = 'Within Campaign'
        ) * 100,
        2
    ) AS within_campaign_pct

FROM redemption_time_check;

-- 27.5.4.2 检查活动窗口外的具体核销记录

SELECT
    cr.household_key,

    cr.campaign,

    cd.description AS campaign_type,

    cr.coupon_upc,

    cr.`day` AS redemption_day,

    cd.start_day,

    cd.end_day,

    CASE
        WHEN cr.`day` < cd.start_day
            THEN 'Before Campaign'

        WHEN cr.`day` > cd.end_day
            THEN 'After Campaign'

        ELSE 'Within Campaign'

    END AS redemption_time_status,

    CASE
        WHEN cr.`day` < cd.start_day
            THEN cd.start_day - cr.`day`

        WHEN cr.`day` > cd.end_day
            THEN cr.`day` - cd.end_day

        ELSE 0

    END AS days_outside_campaign,

    CASE
        WHEN cr.`day` BETWEEN 1 AND 711
            THEN 1 ELSE 0
    END AS is_within_observation

FROM coupon_redempt AS cr

INNER JOIN campaign_desc AS cd
    ON cr.campaign = cd.campaign

WHERE cr.`day` < cd.start_day
    OR cr.`day` > cd.end_day
    OR cr.`day` NOT BETWEEN 1 AND 711

ORDER BY
    days_outside_campaign DESC,
    cr.campaign,
    cr.household_key;

-- 27.5.5 Repeated Household Coupon Redemption
-- 27.5.5.1 检查同一家庭在同一活动中的重复核销行为

WITH household_coupon_redemption AS (

    SELECT
        household_key,

        campaign,

        coupon_upc,

        COUNT(*) AS redemption_count,

        COUNT(DISTINCT `day`)
            AS redemption_day_count

    FROM coupon_redempt

    GROUP BY
        household_key,
        campaign,
        coupon_upc

)

SELECT
    COUNT(*) AS unique_household_campaign_coupons,

    SUM(redemption_count = 1)
        AS single_redemption_combinations,

    SUM(redemption_count > 1)
        AS repeated_redemption_combinations,

    SUM(redemption_count)
        AS total_redemption_records,

    SUM(redemption_count - 1)
        AS additional_redemption_records,

    COUNT(
        DISTINCT CASE
            WHEN redemption_count > 1
            THEN household_key
        END
    ) AS households_with_repeated_redemptions,

    MAX(redemption_count)
        AS max_redemptions_per_combination,

    ROUND(
        AVG(redemption_count > 1) * 100,
        2
    ) AS repeated_redemption_pct

FROM household_coupon_redemption;

-- 27.5.5.2 查看重复核销次数较多的组合

SELECT
    household_key,

    campaign,

    coupon_upc,

    COUNT(*) AS redemption_count,

    COUNT(DISTINCT `day`)
        AS redemption_day_count,

    MIN(`day`) AS first_redemption_day,

    MAX(`day`) AS last_redemption_day,

    MAX(`day`) - MIN(`day`)
        AS redemption_span_days

FROM coupon_redempt

GROUP BY
    household_key,
    campaign,
    coupon_upc

HAVING COUNT(*) > 1

ORDER BY
    redemption_count DESC,
    household_key,
    campaign,
    coupon_upc

LIMIT 20;

-- 27.5.6 Campaign Redemption Overview
-- 27.5.6.1 单个营销活动的核销概况

WITH campaign_redemption_summary AS (

    SELECT
        campaign,

        COUNT(*) AS redemption_records,

        COUNT(DISTINCT household_key)
            AS redeeming_households,

        COUNT(DISTINCT coupon_upc)
            AS redeemed_coupon_count,

        COUNT(DISTINCT household_key, coupon_upc)
            AS household_coupon_combinations,

        MIN(`day`) AS first_redemption_day,

        MAX(`day`) AS last_redemption_day

    FROM coupon_redempt

    GROUP BY campaign

)

SELECT
    cd.campaign,

    cd.description AS campaign_type,

    cd.start_day,

    cd.end_day,

    COALESCE(cr.redemption_records, 0)
        AS redemption_records,

    COALESCE(cr.redeeming_households, 0)
        AS redeeming_households,

    COALESCE(cr.redeemed_coupon_count, 0)
        AS redeemed_coupon_count,

    COALESCE(cr.household_coupon_combinations, 0)
        AS household_coupon_combinations,

    ROUND(
        cr.redemption_records * 1.0
        / NULLIF(cr.redeeming_households, 0),
        2
    ) AS avg_redemptions_per_redeeming_household,

    cr.first_redemption_day,

    cr.last_redemption_day,

    DENSE_RANK() OVER (
        ORDER BY
            COALESCE(cr.redemption_records, 0) DESC
    ) AS redemption_count_rank

FROM campaign_desc AS cd

LEFT JOIN campaign_redemption_summary AS cr
    ON cd.campaign = cr.campaign

ORDER BY
    redemption_count_rank,
    cd.campaign;

-- 27.5.6.2 Redemption Overview by Campaign Type
-- 对比不同类型活动的核销行为

SELECT
    cd.description AS campaign_type,

    COUNT(DISTINCT cd.campaign)
        AS total_campaigns,

    COUNT(DISTINCT cr.campaign)
        AS campaigns_with_redemptions,

    COUNT(DISTINCT cd.campaign)
        - COUNT(DISTINCT cr.campaign)
        AS campaigns_without_redemptions,

    COUNT(cr.household_key)
        AS redemption_records,

    COUNT(DISTINCT cr.household_key)
        AS unique_redeeming_households,

    COUNT(
        DISTINCT cr.campaign,
        cr.coupon_upc
    ) AS redeemed_campaign_coupons,

    COUNT(
        DISTINCT cr.household_key,
        cr.campaign
    ) AS redeeming_household_campaigns,

    ROUND(
        COUNT(cr.household_key) * 1.0
        / NULLIF(COUNT(DISTINCT cd.campaign), 0),
        2
    ) AS avg_redemptions_per_campaign,

    ROUND(
        COUNT(cr.household_key) * 100.0
        / NULLIF(
            SUM(COUNT(cr.household_key)) OVER (),
            0
        ),
        2
    ) AS redemption_contribution_pct

FROM campaign_desc AS cd

LEFT JOIN coupon_redempt AS cr
    ON cd.campaign = cr.campaign

GROUP BY cd.description

ORDER BY redemption_records DESC;

-- =====================================================
-- 27.6 Marketing Data Relationship Validation
-- =====================================================

-- 27.6.1 Transaction and Discount Structure Validation
-- 27.6.1.1 检查交易数据及购物篮数据的字段结构

SELECT
    table_name,

    ordinal_position,

    column_name,

    column_type,

    is_nullable,

    column_key

FROM information_schema.columns

WHERE table_schema = 'retail_analytics'

    AND table_name IN (
        'transaction_data',
        'dws_basket'
    )

ORDER BY
    table_name,
    ordinal_position;

-- 27.6.1.2 检查交易明细优惠券折扣金额及符号

SELECT
    COUNT(*) AS total_transaction_lines,

    SUM(coupon_disc IS NULL)
        AS missing_coupon_disc,

    SUM(coupon_disc < 0)
        AS negative_coupon_disc_lines,

    SUM(coupon_disc = 0)
        AS zero_coupon_disc_lines,

    SUM(coupon_disc > 0)
        AS positive_coupon_disc_lines,

    SUM(coupon_match_disc IS NULL)
        AS missing_coupon_match_disc,

    SUM(coupon_match_disc < 0)
        AS negative_coupon_match_lines,

    SUM(coupon_match_disc > 0)
        AS positive_coupon_match_lines,

    SUM(
        coupon_disc < 0
        AND coupon_match_disc < 0
    ) AS both_discount_lines,

    SUM(
        coupon_disc = 0
        AND coupon_match_disc < 0
    ) AS match_discount_only_lines,

    ROUND(SUM(coupon_disc), 2)
        AS total_coupon_discount,

    ROUND(SUM(coupon_match_disc), 2)
        AS total_coupon_match_discount

FROM transaction_data;

-- 27.6.1.3 检查购物篮层面的优惠券指标

SELECT
    COUNT(*) AS total_baskets,

    SUM(has_coupon = 1)
        AS coupon_baskets,

    SUM(coupon_discount < 0)
        AS direct_coupon_discount_baskets,

    SUM(coupon_match_discount < 0)
        AS coupon_match_discount_baskets,

    SUM(
        coupon_discount < 0
        AND coupon_match_discount < 0
    ) AS both_discount_baskets,

    SUM(
        coupon_discount = 0
        AND coupon_match_discount < 0
    ) AS match_discount_only_baskets,

    SUM(
        order_sales = 0
        AND has_coupon = 1
    ) AS zero_sales_coupon_baskets,

    ROUND(SUM(order_sales), 2)
        AS total_sales,

    ROUND(SUM(coupon_discount), 2)
        AS total_coupon_discount,

    ROUND(SUM(coupon_match_discount), 2)
        AS total_coupon_match_discount

FROM dws_basket;

-- 27.6.2 Redemption-to-Basket Candidate Matching
-- 构建核销记录与购物篮的候选匹配证据

DROP TEMPORARY TABLE IF EXISTS
    tmp_redemption_basket_evidence;

CREATE TEMPORARY TABLE tmp_redemption_basket_evidence AS

WITH clean_coupon_mapping AS (

    SELECT DISTINCT
        campaign,

        coupon_upc,

        product_id

    FROM coupon

)

SELECT
    cr.household_key,

    cr.campaign,

    cr.coupon_upc,

    cr.`day` AS redemption_day,

    b.basket_id,

    COALESCE(b.has_coupon, 0)
        AS basket_has_coupon,

    COUNT(t.basket_id)
        AS transaction_line_count,

    COUNT(
        DISTINCT CASE
            WHEN cm.product_id IS NOT NULL
            THEN t.product_id
        END
    ) AS eligible_product_count,

    MAX(
        CASE
            WHEN t.coupon_disc < 0
            THEN 1 ELSE 0
        END
    ) AS has_direct_coupon_discount,

    MAX(
        CASE
            WHEN cm.product_id IS NOT NULL
            THEN 1 ELSE 0
        END
    ) AS has_eligible_product,

    MAX(
        CASE
            WHEN cm.product_id IS NOT NULL
                AND t.coupon_disc < 0
            THEN 1 ELSE 0
        END
    ) AS has_eligible_coupon_discount,

    MAX(
        CASE
            WHEN cm.product_id IS NOT NULL
                AND t.coupon_match_disc < 0
            THEN 1 ELSE 0
        END
    ) AS has_eligible_match_discount,

    SUM(
        CASE
            WHEN cm.product_id IS NOT NULL
                AND t.coupon_disc < 0
            THEN 1 ELSE 0
        END
    ) AS eligible_discount_line_count

FROM coupon_redempt AS cr

LEFT JOIN dws_basket AS b
    ON cr.household_key = b.household_key

    AND cr.`day` = b.order_day

LEFT JOIN transaction_data AS t
    ON b.basket_id = t.basket_id

    AND b.household_key = t.household_key

    AND b.order_day = t.`day`

LEFT JOIN clean_coupon_mapping AS cm
    ON cr.campaign = cm.campaign

    AND cr.coupon_upc = cm.coupon_upc

    AND t.product_id = cm.product_id

GROUP BY
    cr.household_key,
    cr.campaign,
    cr.coupon_upc,
    cr.`day`,
    b.basket_id,
    b.has_coupon;

-- 27.6.2.3 检查候选匹配表的数据规模

SELECT
    COUNT(*) AS candidate_table_rows,

    COUNT(
        DISTINCT household_key,
        campaign,
        coupon_upc,
        redemption_day
    ) AS unique_redemption_records,

    COUNT(
        DISTINCT household_key,
        campaign,
        coupon_upc,
        redemption_day,
        basket_id
    ) AS unique_redemption_basket_pairs,

    SUM(basket_id IS NULL)
        AS records_without_basket,

    SUM(
        basket_id IS NOT NULL
        AND transaction_line_count = 0
    ) AS baskets_without_transaction_lines,

    SUM(has_eligible_product = 1)
        AS eligible_basket_pairs,

    SUM(has_eligible_coupon_discount = 1)
        AS strong_candidate_pairs

FROM tmp_redemption_basket_evidence;

-- 27.6.3 Redemption-level Matching Evidence
-- 27.6.3.1 将候选购物篮聚合至核销记录粒度

DROP TEMPORARY TABLE IF EXISTS
    tmp_redemption_match_detail;

CREATE TEMPORARY TABLE tmp_redemption_match_detail AS

SELECT
    household_key,

    campaign,

    coupon_upc,

    redemption_day,

    COUNT(basket_id)
        AS same_day_basket_count,

    SUM(basket_has_coupon = 1)
        AS coupon_basket_count,

    SUM(has_direct_coupon_discount = 1)
        AS direct_discount_basket_count,

    SUM(has_eligible_product = 1)
        AS eligible_basket_count,

    SUM(has_eligible_match_discount = 1)
        AS eligible_match_discount_basket_count,

    SUM(has_eligible_coupon_discount = 1)
        AS strong_candidate_basket_count,

    SUM(eligible_discount_line_count)
        AS strong_candidate_line_count,

    CASE
        WHEN SUM(has_eligible_coupon_discount = 1) = 1

        THEN MAX(
            CASE
                WHEN has_eligible_coupon_discount = 1
                THEN basket_id
            END
        )

        ELSE NULL

    END AS unique_candidate_basket_id

FROM tmp_redemption_basket_evidence

GROUP BY
    household_key,
    campaign,
    coupon_upc,
    redemption_day;

-- 27.6.3.2 检查核销记录粒度是否正确

SELECT
    COUNT(*) AS total_rows,

    COUNT(
        DISTINCT household_key,
        campaign,
        coupon_upc,
        redemption_day
    ) AS unique_redemption_records,

    COUNT(DISTINCT household_key)
        AS unique_households,

    COUNT(DISTINCT campaign)
        AS unique_campaigns,

    COUNT(DISTINCT campaign, coupon_upc)
        AS unique_campaign_coupons,

    COUNT(*) - COUNT(
        DISTINCT household_key,
        campaign,
        coupon_upc,
        redemption_day
    ) AS duplicate_records

FROM tmp_redemption_match_detail;

-- 27.6.4 Redemption Matching Quality Assessment
-- 27.6.4.1 汇总不同证据等级的匹配覆盖情况

SELECT
    COUNT(*) AS total_redemption_records,

    SUM(same_day_basket_count > 0)
        AS same_day_matched_records,

    ROUND(
        AVG(same_day_basket_count > 0) * 100,
        2
    ) AS same_day_match_pct,

    SUM(coupon_basket_count > 0)
        AS coupon_basket_matched_records,

    SUM(eligible_basket_count > 0)
        AS eligible_product_matched_records,

    ROUND(
        AVG(eligible_basket_count > 0) * 100,
        2
    ) AS eligible_product_match_pct,

    SUM(strong_candidate_basket_count > 0)
        AS strong_candidate_records,

    ROUND(
        AVG(strong_candidate_basket_count > 0) * 100,
        2
    ) AS strong_candidate_pct,

    SUM(strong_candidate_basket_count = 1)
        AS unique_candidate_records,

    SUM(strong_candidate_basket_count > 1)
        AS multiple_candidate_records,

    SUM(
        strong_candidate_basket_count = 1
        AND strong_candidate_line_count = 1
    ) AS single_basket_single_line_records,

    MAX(same_day_basket_count)
        AS max_same_day_baskets,

    MAX(strong_candidate_basket_count)
        AS max_strong_candidate_baskets

FROM tmp_redemption_match_detail;

-- 27.6.4.2 Redemption Matching Status Distribution
-- 构建互斥的核销匹配状态

WITH match_status AS (

    SELECT
        *,

        CASE
            WHEN same_day_basket_count = 0
                THEN 'No Same-day Basket'

            WHEN eligible_basket_count = 0
                THEN 'No Eligible Product'

            WHEN strong_candidate_basket_count = 0
                THEN 'Eligible Product Only'

            WHEN strong_candidate_basket_count = 1
                THEN 'Unique Strong Candidate'

            ELSE 'Multiple Strong Candidates'

        END AS redemption_match_status

    FROM tmp_redemption_match_detail

)

SELECT
    redemption_match_status,

    COUNT(*) AS redemption_records,

    COUNT(DISTINCT household_key)
        AS unique_households,

    ROUND(
        COUNT(*) * 100.0
        / SUM(COUNT(*)) OVER (),
        2
    ) AS redemption_pct

FROM match_status

GROUP BY redemption_match_status

ORDER BY redemption_records DESC;

-- 27.6.4.3 Matching Quality by Campaign Type
-- 分析不同营销活动类型的交易匹配质量

SELECT
    cd.description AS campaign_type,

    COUNT(*) AS redemption_records,

    SUM(md.same_day_basket_count > 0)
        AS same_day_matched_records,

    ROUND(
        AVG(md.same_day_basket_count > 0) * 100,
        2
    ) AS same_day_match_pct,

    SUM(md.eligible_basket_count > 0)
        AS eligible_product_matched_records,

    ROUND(
        AVG(md.eligible_basket_count > 0) * 100,
        2
    ) AS eligible_product_match_pct,

    SUM(md.strong_candidate_basket_count > 0)
        AS strong_candidate_records,

    ROUND(
        AVG(md.strong_candidate_basket_count > 0) * 100,
        2
    ) AS strong_candidate_pct,

    SUM(md.strong_candidate_basket_count = 1)
        AS unique_candidate_records,

    SUM(md.strong_candidate_basket_count > 1)
        AS multiple_candidate_records

FROM tmp_redemption_match_detail AS md

INNER JOIN campaign_desc AS cd
    ON md.campaign = cd.campaign

GROUP BY cd.description

ORDER BY redemption_records DESC;

-- 27.6.5 Shared Candidate Basket Validation
-- 27.6.5.1 检查较强候选购物篮关联的核销记录数量

WITH basket_candidate_count AS (

    SELECT
        basket_id,

        COUNT(*) AS candidate_redemption_count,

        COUNT(DISTINCT campaign)
            AS candidate_campaign_count

    FROM tmp_redemption_basket_evidence

    WHERE has_eligible_coupon_discount = 1
        AND basket_id IS NOT NULL

    GROUP BY basket_id

)

SELECT
    COUNT(*) AS unique_candidate_baskets,

    SUM(candidate_redemption_count = 1)
        AS single_redemption_candidate_baskets,

    SUM(candidate_redemption_count > 1)
        AS shared_candidate_baskets,

    SUM(candidate_campaign_count > 1)
        AS multi_campaign_candidate_baskets,

    SUM(candidate_redemption_count)
        AS total_candidate_links,

    MAX(candidate_redemption_count)
        AS max_redemptions_per_basket,

    MAX(candidate_campaign_count)
        AS max_campaigns_per_basket

FROM basket_candidate_count;

-- 27.6.5.2 检查唯一较强候选购物篮的共享情况

WITH unique_basket_count AS (

    SELECT
        unique_candidate_basket_id,

        COUNT(*) AS redemption_count,

        COUNT(DISTINCT campaign)
            AS campaign_count

    FROM tmp_redemption_match_detail

    WHERE strong_candidate_basket_count = 1
        AND unique_candidate_basket_id IS NOT NULL

    GROUP BY unique_candidate_basket_id

)

SELECT
    COUNT(*) AS unique_basket_count,

    SUM(redemption_count)
        AS linked_redemption_records,

    SUM(redemption_count = 1)
        AS single_redemption_baskets,

    SUM(redemption_count > 1)
        AS multiple_redemption_baskets,

    SUM(campaign_count > 1)
        AS multiple_campaign_baskets,

    MAX(redemption_count)
        AS max_redemptions_per_basket

FROM unique_basket_count;

-- 27.6.6 Matching Detail Export
-- 27.6.6.1 导出全部核销记录的交易匹配明细

SELECT
    md.household_key,

    md.campaign,

    cd.description AS campaign_type,

    md.coupon_upc,

    md.redemption_day,

    md.same_day_basket_count,

    md.coupon_basket_count,

    md.direct_discount_basket_count,

    md.eligible_basket_count,

    md.eligible_match_discount_basket_count,

    md.strong_candidate_basket_count,

    md.strong_candidate_line_count,

    md.unique_candidate_basket_id,

    CASE
        WHEN md.same_day_basket_count = 0
            THEN 'No Same-day Basket'

        WHEN md.eligible_basket_count = 0
            THEN 'No Eligible Product'

        WHEN md.strong_candidate_basket_count = 0
            THEN 'Eligible Product Only'

        WHEN md.strong_candidate_basket_count = 1
            THEN 'Unique Strong Candidate'

        ELSE 'Multiple Strong Candidates'

    END AS redemption_match_status

FROM tmp_redemption_match_detail AS md

INNER JOIN campaign_desc AS cd
    ON md.campaign = cd.campaign

ORDER BY
    md.household_key,
    md.campaign,
    md.redemption_day,
    md.coupon_upc;

-- 27.6.6.2 定位没有较强交易匹配证据的记录

SELECT
    md.*,

    cd.description AS campaign_type,

    cd.start_day,

    cd.end_day

FROM tmp_redemption_match_detail AS md

INNER JOIN campaign_desc AS cd
    ON md.campaign = cd.campaign

WHERE md.strong_candidate_basket_count = 0

ORDER BY
    md.same_day_basket_count,

    md.eligible_basket_count,

    md.campaign,

    md.household_key,

    md.redemption_day;

-- =====================================================
-- 27.7 Marketing Analytical Data Modeling
-- =====================================================

-- 27.7.0 检查目标数据模型是否已经存在

SELECT
    table_name,
    table_type

FROM information_schema.tables

WHERE table_schema = 'retail_analytics'

    AND table_name IN (
        'dim_campaign',
        'dwd_coupon_product',
        'dim_campaign_coupon',
        'dwd_redemption_basket_evidence',
        'dwd_coupon_redemption',
        'dws_household_campaign'
    );

-- 27.7.1 Campaign Dimension
-- 创建营销活动维度及分析时间窗口

CREATE VIEW dim_campaign AS

WITH campaign_window AS (

    SELECT
        campaign,

        description AS campaign_type,

        start_day,

        end_day,

        end_day - start_day + 1
            AS campaign_duration_days,

        start_day - 28 AS pre_start_day,

        start_day - 1 AS pre_end_day,

        start_day AS during_start_day,

        end_day AS during_end_day,

        end_day + 1 AS post_start_day,

        end_day + 28 AS post_end_day,

        28 AS pre_duration_days,

        end_day - start_day + 1
            AS during_duration_days,

        28 AS post_duration_days

    FROM campaign_desc

),

window_coverage AS (

    SELECT
        *,

        GREATEST(
            0,
            LEAST(pre_end_day, 711)
                - GREATEST(pre_start_day, 1) + 1
        ) AS pre_observed_days,

        GREATEST(
            0,
            LEAST(during_end_day, 711)
                - GREATEST(during_start_day, 1) + 1
        ) AS during_observed_days,

        GREATEST(
            0,
            LEAST(post_end_day, 711)
                - GREATEST(post_start_day, 1) + 1
        ) AS post_observed_days

    FROM campaign_window

)

SELECT
    *,

    CASE
        WHEN pre_observed_days = pre_duration_days
        THEN 1 ELSE 0
    END AS has_complete_pre_window,

    CASE
        WHEN during_observed_days = during_duration_days
        THEN 1 ELSE 0
    END AS has_complete_during_window,

    CASE
        WHEN post_observed_days = post_duration_days
        THEN 1 ELSE 0
    END AS has_complete_post_window,

    CASE
        WHEN pre_observed_days = pre_duration_days
            AND during_observed_days = during_duration_days
            AND post_observed_days = post_duration_days
        THEN 1 ELSE 0
    END AS has_complete_analysis_window

FROM window_coverage;

-- 27.7.1.3 验证营销活动维度

SELECT
    COUNT(*) AS total_campaigns,

    COUNT(DISTINCT campaign)
        AS unique_campaigns,

    SUM(has_complete_pre_window)
        AS complete_pre_campaigns,

    SUM(has_complete_during_window)
        AS complete_during_campaigns,

    SUM(has_complete_post_window)
        AS complete_post_campaigns,

    SUM(has_complete_analysis_window)
        AS complete_analysis_campaigns

FROM dim_campaign;

SELECT
    campaign,
    campaign_type,
    start_day,
    end_day,
    pre_observed_days,
    during_observed_days,
    post_observed_days,
    has_complete_analysis_window

FROM dim_campaign

WHERE has_complete_analysis_window = 0

ORDER BY campaign;

-- 27.7.2 Coupon Product Mapping
-- 创建去重后的优惠券商品映射视图

CREATE VIEW dwd_coupon_product AS

SELECT DISTINCT
    campaign,

    coupon_upc,

    product_id

FROM coupon;

SELECT
    COUNT(*) AS mapping_count,

    COUNT(
        DISTINCT campaign,
        coupon_upc,
        product_id
    ) AS unique_mapping_count,

    COUNT(DISTINCT campaign)
        AS unique_campaigns,

    COUNT(DISTINCT coupon_upc)
        AS unique_coupon_upcs,

    COUNT(DISTINCT product_id)
        AS unique_products,

    COUNT(*) - COUNT(
        DISTINCT campaign,
        coupon_upc,
        product_id
    ) AS duplicate_mapping_count

FROM dwd_coupon_product;

-- 27.7.3 Campaign Coupon Dimension
-- 创建活动优惠券粒度的维度视图

CREATE VIEW dim_campaign_coupon AS

WITH coupon_configuration AS (

    SELECT
        campaign,

        coupon_upc,

        COUNT(*) AS eligible_product_count

    FROM dwd_coupon_product

    GROUP BY
        campaign,
        coupon_upc

),

coupon_reuse AS (

    SELECT
        coupon_upc,

        COUNT(DISTINCT campaign)
            AS coupon_campaign_count

    FROM dwd_coupon_product

    GROUP BY coupon_upc

)

SELECT
    cc.campaign,

    dc.campaign_type,

    cc.coupon_upc,

    cc.eligible_product_count,

    cr.coupon_campaign_count,

    CASE
        WHEN cr.coupon_campaign_count > 1
        THEN 1 ELSE 0
    END AS is_cross_campaign_coupon,

    CASE
        WHEN cc.eligible_product_count = 1
            THEN 'Single Product'

        WHEN cc.eligible_product_count <= 5
            THEN '2-5 Products'

        WHEN cc.eligible_product_count <= 20
            THEN '6-20 Products'

        WHEN cc.eligible_product_count <= 50
            THEN '21-50 Products'

        WHEN cc.eligible_product_count <= 100
            THEN '51-100 Products'

        ELSE '101+ Products'

    END AS product_coverage_tier

FROM coupon_configuration AS cc

INNER JOIN dim_campaign AS dc
    ON cc.campaign = dc.campaign

INNER JOIN coupon_reuse AS cr
    ON cc.coupon_upc = cr.coupon_upc;

SELECT
    COUNT(*) AS total_campaign_coupons,

    COUNT(DISTINCT campaign, coupon_upc)
        AS unique_campaign_coupons,

    COUNT(DISTINCT coupon_upc)
        AS unique_coupon_upcs,

    COUNT(
        DISTINCT CASE
            WHEN is_cross_campaign_coupon = 1
            THEN coupon_upc
        END
    ) AS cross_campaign_coupon_upcs,

    SUM(eligible_product_count)
        AS total_product_mappings,

    MIN(eligible_product_count)
        AS min_product_count,

    MAX(eligible_product_count)
        AS max_product_count,

    ROUND(
        AVG(eligible_product_count),
        2
    ) AS avg_product_count

FROM dim_campaign_coupon;

-- 27.7.4 Redemption Basket Evidence Model
-- 创建永久核销购物篮候选证据视图

CREATE VIEW dwd_redemption_basket_evidence AS

SELECT
    cr.household_key,

    cr.campaign,

    cr.coupon_upc,

    cr.`day` AS redemption_day,

    b.basket_id,

    COALESCE(b.has_coupon, 0)
        AS basket_has_coupon,

    COUNT(t.basket_id)
        AS transaction_line_count,

    COUNT(
        DISTINCT CASE
            WHEN cm.product_id IS NOT NULL
            THEN t.product_id
        END
    ) AS eligible_product_count,

    MAX(
        CASE
            WHEN t.coupon_disc < 0
            THEN 1 ELSE 0
        END
    ) AS has_direct_coupon_discount,

    MAX(
        CASE
            WHEN cm.product_id IS NOT NULL
            THEN 1 ELSE 0
        END
    ) AS has_eligible_product,

    MAX(
        CASE
            WHEN cm.product_id IS NOT NULL
                AND t.coupon_disc < 0
            THEN 1 ELSE 0
        END
    ) AS has_eligible_coupon_discount,

    MAX(
        CASE
            WHEN cm.product_id IS NOT NULL
                AND t.coupon_match_disc < 0
            THEN 1 ELSE 0
        END
    ) AS has_eligible_match_discount,

    SUM(
        CASE
            WHEN cm.product_id IS NOT NULL
                AND t.coupon_disc < 0
            THEN 1 ELSE 0
        END
    ) AS eligible_discount_line_count

FROM coupon_redempt AS cr

LEFT JOIN dws_basket AS b
    ON cr.household_key = b.household_key
    AND cr.`day` = b.order_day

LEFT JOIN transaction_data AS t
    ON b.basket_id = t.basket_id
    AND b.household_key = t.household_key
    AND b.order_day = t.`day`

LEFT JOIN dwd_coupon_product AS cm
    ON cr.campaign = cm.campaign
    AND cr.coupon_upc = cm.coupon_upc
    AND t.product_id = cm.product_id

GROUP BY
    cr.household_key,
    cr.campaign,
    cr.coupon_upc,
    cr.`day`,
    b.basket_id,
    b.has_coupon;

SELECT
    COUNT(*) AS evidence_rows,

    COUNT(
        DISTINCT household_key,
        campaign,
        coupon_upc,
        redemption_day
    ) AS unique_redemption_records,

    COUNT(
        DISTINCT household_key,
        campaign,
        coupon_upc,
        redemption_day,
        basket_id
    ) AS unique_candidate_pairs,

    SUM(basket_id IS NULL)
        AS records_without_basket,

    SUM(has_eligible_product = 1)
        AS eligible_candidate_pairs,

    SUM(has_eligible_coupon_discount = 1)
        AS strong_candidate_pairs

FROM dwd_redemption_basket_evidence;

-- 27.7.5 Coupon Redemption Fact Model
-- 创建核销记录粒度的事实视图

CREATE VIEW dwd_coupon_redemption AS

WITH redemption_evidence AS (

    SELECT
        household_key,

        campaign,

        coupon_upc,

        redemption_day,

        COUNT(basket_id)
            AS same_day_basket_count,

        SUM(basket_has_coupon = 1)
            AS coupon_basket_count,

        SUM(has_direct_coupon_discount = 1)
            AS direct_discount_basket_count,

        SUM(has_eligible_product = 1)
            AS eligible_basket_count,

        SUM(has_eligible_match_discount = 1)
            AS eligible_match_discount_basket_count,

        SUM(has_eligible_coupon_discount = 1)
            AS strong_candidate_basket_count,

        SUM(eligible_discount_line_count)
            AS strong_candidate_line_count,

        CASE
            WHEN SUM(has_eligible_coupon_discount = 1) = 1

            THEN MAX(
                CASE
                    WHEN has_eligible_coupon_discount = 1
                    THEN basket_id
                END
            )

            ELSE NULL

        END AS unique_candidate_basket_id

    FROM dwd_redemption_basket_evidence

    GROUP BY
        household_key,
        campaign,
        coupon_upc,
        redemption_day

)

SELECT
    re.household_key,

    re.campaign,

    dc.campaign_type,

    re.coupon_upc,

    re.redemption_day,

    dc.start_day,

    dc.end_day,

    dcc.eligible_product_count,

    dcc.product_coverage_tier,

    dcc.is_cross_campaign_coupon,

    re.same_day_basket_count,

    re.coupon_basket_count,

    re.direct_discount_basket_count,

    re.eligible_basket_count,

    re.eligible_match_discount_basket_count,

    re.strong_candidate_basket_count,

    re.strong_candidate_line_count,

    re.unique_candidate_basket_id,

    CASE
        WHEN re.redemption_day BETWEEN
            dc.start_day AND dc.end_day
        THEN 1 ELSE 0
    END AS is_within_campaign,

    CASE
        WHEN re.redemption_day BETWEEN 1 AND 711
        THEN 1 ELSE 0
    END AS is_within_observation,

    CASE
        WHEN re.same_day_basket_count = 0
            THEN 'No Same-day Basket'

        WHEN re.eligible_basket_count = 0
            THEN 'No Eligible Product'

        WHEN re.strong_candidate_basket_count = 0
            THEN 'Eligible Product Only'

        WHEN re.strong_candidate_basket_count = 1
            THEN 'Unique Strong Candidate'

        ELSE 'Multiple Strong Candidates'

    END AS redemption_match_status

FROM redemption_evidence AS re

LEFT JOIN dim_campaign AS dc
    ON re.campaign = dc.campaign

LEFT JOIN dim_campaign_coupon AS dcc
    ON re.campaign = dcc.campaign
    AND re.coupon_upc = dcc.coupon_upc;

SELECT
    COUNT(*) AS total_redemption_records,

    COUNT(
        DISTINCT household_key,
        campaign,
        coupon_upc,
        redemption_day
    ) AS unique_redemption_records,

    COUNT(DISTINCT household_key)
        AS redeeming_households,

    COUNT(DISTINCT household_key, campaign)
        AS redeeming_household_campaigns,

    COUNT(DISTINCT campaign, coupon_upc)
        AS redeemed_campaign_coupons,

    SUM(is_within_campaign = 1)
        AS within_campaign_records,

    SUM(is_within_observation = 1)
        AS within_observation_records,

    SUM(campaign_type IS NULL)
        AS missing_campaign_dimension,

    SUM(eligible_product_count IS NULL)
        AS missing_coupon_dimension,

    SUM(strong_candidate_basket_count > 0)
        AS strong_candidate_records,

    COUNT(unique_candidate_basket_id)
        AS unique_candidate_records

FROM dwd_coupon_redemption;

SELECT
    redemption_match_status,

    COUNT(*) AS redemption_records,

    ROUND(
        COUNT(*) * 100.0
        / SUM(COUNT(*)) OVER (),
        2
    ) AS redemption_pct

FROM dwd_coupon_redemption

GROUP BY redemption_match_status

ORDER BY redemption_records DESC;

-- 27.7.6 Household Campaign Analytical Dataset
-- 创建家庭活动粒度的营销分析宽表

CREATE VIEW dws_household_campaign AS

WITH household_campaign_redemption AS (

    SELECT
        household_key,

        campaign,

        COUNT(*) AS redemption_count,

        COUNT(DISTINCT coupon_upc)
            AS unique_redeemed_coupon_count,

        SUM(strong_candidate_basket_count > 0)
            AS strong_candidate_redemption_count,

        COUNT(DISTINCT unique_candidate_basket_id)
            AS unique_candidate_basket_count

    FROM dwd_coupon_redemption

    WHERE is_within_campaign = 1
        AND is_within_observation = 1

    GROUP BY
        household_key,
        campaign

),

household_campaign_overlap AS (

    SELECT
        a.household_key,

        a.campaign,

        COUNT(DISTINCT b.campaign)
            AS overlapping_campaign_count

    FROM campaign_table AS a

    INNER JOIN dim_campaign AS ca
        ON a.campaign = ca.campaign

    INNER JOIN campaign_table AS b
        ON a.household_key = b.household_key
        AND a.campaign <> b.campaign

    INNER JOIN dim_campaign AS cb
        ON b.campaign = cb.campaign

    WHERE ca.start_day <= cb.end_day
        AND cb.start_day <= ca.end_day

    GROUP BY
        a.household_key,
        a.campaign

),

household_campaign_sales AS (

    SELECT
        ct.household_key,

        ct.campaign,

        COUNT(
            CASE
                WHEN b.order_day BETWEEN
                    dc.pre_start_day AND dc.pre_end_day
                THEN b.basket_id
            END
        ) AS pre_basket_count,

        COUNT(
            CASE
                WHEN b.order_day BETWEEN
                    dc.during_start_day AND dc.during_end_day
                THEN b.basket_id
            END
        ) AS during_basket_count,

        COUNT(
            CASE
                WHEN b.order_day BETWEEN
                    dc.post_start_day AND dc.post_end_day
                THEN b.basket_id
            END
        ) AS post_basket_count,

        SUM(
            CASE
                WHEN b.order_day BETWEEN
                    dc.pre_start_day AND dc.pre_end_day
                THEN b.order_sales
                ELSE 0
            END
        ) AS pre_sales,

        SUM(
            CASE
                WHEN b.order_day BETWEEN
                    dc.during_start_day AND dc.during_end_day
                THEN b.order_sales
                ELSE 0
            END
        ) AS during_sales,

        SUM(
            CASE
                WHEN b.order_day BETWEEN
                    dc.post_start_day AND dc.post_end_day
                THEN b.order_sales
                ELSE 0
            END
        ) AS post_sales,

        SUM(
            CASE
                WHEN b.order_day BETWEEN
                    dc.during_start_day AND dc.during_end_day

                    AND b.has_coupon = 1

                THEN 1 ELSE 0
            END
        ) AS during_coupon_basket_count,

        SUM(
            CASE
                WHEN b.order_day BETWEEN
                    dc.during_start_day AND dc.during_end_day

                THEN b.coupon_discount
                ELSE 0
            END
        ) AS during_all_coupon_discount,

        SUM(
            CASE
                WHEN b.order_day BETWEEN
                    dc.during_start_day AND dc.during_end_day

                THEN b.coupon_match_discount
                ELSE 0
            END
        ) AS during_all_coupon_match_discount

    FROM campaign_table AS ct

    INNER JOIN dim_campaign AS dc
        ON ct.campaign = dc.campaign

    LEFT JOIN dws_basket AS b
        ON ct.household_key = b.household_key

        AND b.order_day BETWEEN
            dc.pre_start_day AND dc.post_end_day

        AND b.order_day BETWEEN 1 AND 711

    GROUP BY
        ct.household_key,
        ct.campaign

)

SELECT
    ct.household_key,

    ct.campaign,

    dc.campaign_type,

    dc.start_day,

    dc.end_day,

    dc.campaign_duration_days,

    dc.pre_start_day,

    dc.pre_end_day,

    dc.during_start_day,

    dc.during_end_day,

    dc.post_start_day,

    dc.post_end_day,

    dc.pre_observed_days,

    dc.during_observed_days,

    dc.post_observed_days,

    dc.has_complete_pre_window,

    dc.has_complete_during_window,

    dc.has_complete_post_window,

    dc.has_complete_analysis_window,

    COALESCE(hco.overlapping_campaign_count, 0)
        AS overlapping_campaign_count,

    CASE
        WHEN COALESCE(hco.overlapping_campaign_count, 0) > 0
        THEN 1 ELSE 0
    END AS has_overlapping_campaign,

    COALESCE(hcr.redemption_count, 0)
        AS redemption_count,

    COALESCE(hcr.unique_redeemed_coupon_count, 0)
        AS unique_redeemed_coupon_count,

    CASE
        WHEN COALESCE(hcr.redemption_count, 0) > 0
        THEN 1 ELSE 0
    END AS has_redeemed,

    COALESCE(hcr.strong_candidate_redemption_count, 0)
        AS strong_candidate_redemption_count,

    COALESCE(hcr.unique_candidate_basket_count, 0)
        AS unique_candidate_basket_count,

    CASE
        WHEN dc.pre_observed_days > 0
        THEN COALESCE(hcs.pre_basket_count, 0)
        ELSE NULL
    END AS pre_basket_count,

    CASE
        WHEN dc.during_observed_days > 0
        THEN COALESCE(hcs.during_basket_count, 0)
        ELSE NULL
    END AS during_basket_count,

    CASE
        WHEN dc.post_observed_days > 0
        THEN COALESCE(hcs.post_basket_count, 0)
        ELSE NULL
    END AS post_basket_count,

    CASE
        WHEN dc.pre_observed_days > 0
        THEN COALESCE(hcs.pre_sales, 0)
        ELSE NULL
    END AS pre_sales,

    CASE
        WHEN dc.during_observed_days > 0
        THEN COALESCE(hcs.during_sales, 0)
        ELSE NULL
    END AS during_sales,

    CASE
        WHEN dc.post_observed_days > 0
        THEN COALESCE(hcs.post_sales, 0)
        ELSE NULL
    END AS post_sales,

    hcs.during_coupon_basket_count,

    hcs.during_all_coupon_discount,

    hcs.during_all_coupon_match_discount

FROM campaign_table AS ct

INNER JOIN dim_campaign AS dc
    ON ct.campaign = dc.campaign

LEFT JOIN household_campaign_redemption AS hcr
    ON ct.household_key = hcr.household_key
    AND ct.campaign = hcr.campaign

LEFT JOIN household_campaign_overlap AS hco
    ON ct.household_key = hco.household_key
    AND ct.campaign = hco.campaign

LEFT JOIN household_campaign_sales AS hcs
    ON ct.household_key = hcs.household_key
    AND ct.campaign = hcs.campaign;

-- 27.7.6.3 验证家庭活动分析宽表

SELECT
    COUNT(*) AS total_assignments,

    COUNT(DISTINCT household_key, campaign)
        AS unique_assignments,

    COUNT(DISTINCT household_key)
        AS assigned_households,

    COUNT(DISTINCT campaign)
        AS unique_campaigns,

    SUM(has_redeemed)
        AS redeeming_assignments,

    SUM(has_redeemed = 0)
        AS non_redeeming_assignments,

    SUM(redemption_count)
        AS total_redemption_records,

    SUM(unique_redeemed_coupon_count)
        AS household_campaign_coupon_count,

    SUM(strong_candidate_redemption_count)
        AS strong_candidate_redemption_records,

    SUM(has_overlapping_campaign)
        AS overlapping_assignments,

    COUNT(
        DISTINCT CASE
            WHEN has_overlapping_campaign = 1
            THEN household_key
        END
    ) AS overlapping_households,

    SUM(post_sales IS NULL)
        AS unobserved_post_assignments

FROM dws_household_campaign;

-- 27.7.6.4 检查消费行为窗口数据质量

SELECT
    COUNT(*) AS total_assignments,

    SUM(pre_sales IS NULL)
        AS missing_pre_sales,

    SUM(during_sales IS NULL)
        AS missing_during_sales,

    SUM(post_sales IS NULL)
        AS missing_post_sales,

    SUM(
        post_observed_days = 0
        AND post_sales IS NOT NULL
    ) AS unobserved_post_with_sales,

    SUM(
        post_observed_days > 0
        AND post_sales IS NULL
    ) AS observed_post_without_sales_value,

    SUM(
        has_redeemed = 1
        AND during_basket_count = 0
    ) AS redeeming_without_during_basket,

    SUM(
        pre_sales < 0
        OR during_sales < 0
        OR post_sales < 0
    ) AS negative_sales_assignments

FROM dws_household_campaign;

-- 27.7.7 Marketing Model Overview
-- 检查已建立的营销分析数据模型

SELECT
    table_name,

    table_type

FROM information_schema.tables

WHERE table_schema = 'retail_analytics'

    AND table_name IN (
        'dim_campaign',
        'dwd_coupon_product',
        'dim_campaign_coupon',
        'dwd_redemption_basket_evidence',
        'dwd_coupon_redemption',
        'dws_household_campaign'
    )

ORDER BY table_name;

SELECT
    'dim_campaign' AS model_name,
    COUNT(*) AS row_count

FROM dim_campaign

UNION ALL

SELECT
    'dwd_coupon_product',
    COUNT(*)

FROM dwd_coupon_product

UNION ALL

SELECT
    'dim_campaign_coupon',
    COUNT(*)

FROM dim_campaign_coupon

UNION ALL

SELECT
    'dwd_redemption_basket_evidence',
    COUNT(*)

FROM dwd_redemption_basket_evidence

UNION ALL

SELECT
    'dwd_coupon_redemption',
    COUNT(*)

FROM dwd_coupon_redemption

UNION ALL

SELECT
    'dws_household_campaign',
    COUNT(*)

FROM dws_household_campaign;

-- =====================================================
-- 27.8 Marketing Data Reconciliation and Dataset Export
-- =====================================================

-- 27.8.1 Cross-layer Key Reconciliation
-- 27.8.1.1 家庭活动分配记录双向对账

SELECT
    'Missing assignments in analytical model'
        AS validation_item,

    COUNT(*) AS mismatch_count

FROM campaign_table AS ct

WHERE NOT EXISTS (

    SELECT 1

    FROM dws_household_campaign AS hc

    WHERE ct.household_key = hc.household_key

        AND ct.campaign = hc.campaign

)

UNION ALL

SELECT
    'Unexpected assignments in analytical model',

    COUNT(*)

FROM dws_household_campaign AS hc

WHERE NOT EXISTS (

    SELECT 1

    FROM campaign_table AS ct

    WHERE hc.household_key = ct.household_key

        AND hc.campaign = ct.campaign

);

-- 27.8.1.2 优惠券核销事实记录双向对账

SELECT
    'Missing redemption records'
        AS validation_item,

    COUNT(*) AS mismatch_count

FROM coupon_redempt AS cr

WHERE NOT EXISTS (

    SELECT 1

    FROM dwd_coupon_redemption AS dr

    WHERE cr.household_key = dr.household_key

        AND cr.campaign = dr.campaign

        AND cr.coupon_upc = dr.coupon_upc

        AND cr.`day` = dr.redemption_day

)

UNION ALL

SELECT
    'Unexpected redemption records',

    COUNT(*)

FROM dwd_coupon_redemption AS dr

WHERE NOT EXISTS (

    SELECT 1

    FROM coupon_redempt AS cr

    WHERE dr.household_key = cr.household_key

        AND dr.campaign = cr.campaign

        AND dr.coupon_upc = cr.coupon_upc

        AND dr.redemption_day = cr.`day`

);

-- 27.8.1.3 优惠券商品映射双向对账

WITH source_mapping AS (

    SELECT DISTINCT
        campaign,
        coupon_upc,
        product_id

    FROM coupon

)

SELECT
    'Missing coupon product mappings'
        AS validation_item,

    COUNT(*) AS mismatch_count

FROM source_mapping AS sm

WHERE NOT EXISTS (

    SELECT 1

    FROM dwd_coupon_product AS cp

    WHERE sm.campaign = cp.campaign

        AND sm.coupon_upc = cp.coupon_upc

        AND sm.product_id = cp.product_id

)

UNION ALL

SELECT
    'Unexpected coupon product mappings',

    COUNT(*)

FROM dwd_coupon_product AS cp

WHERE NOT EXISTS (

    SELECT 1

    FROM source_mapping AS sm

    WHERE cp.campaign = sm.campaign

        AND cp.coupon_upc = sm.coupon_upc

        AND cp.product_id = sm.product_id

);

-- 27.8.2 Campaign-level Metric Reconciliation
-- 27.8.2.1 对比原始数据与分析宽表的活动级指标

WITH source_assignment AS (

    SELECT
        campaign,

        COUNT(*) AS assigned_households

    FROM campaign_table

    GROUP BY campaign

),

source_redemption AS (

    SELECT
        campaign,

        COUNT(*) AS redemption_records,

        COUNT(DISTINCT household_key)
            AS redeeming_households,

        COUNT(DISTINCT household_key, coupon_upc)
            AS household_coupon_combinations

    FROM coupon_redempt

    GROUP BY campaign

),

model_summary AS (

    SELECT
        campaign,

        COUNT(*) AS assigned_households,

        SUM(redemption_count)
            AS redemption_records,

        SUM(has_redeemed)
            AS redeeming_households,

        SUM(unique_redeemed_coupon_count)
            AS household_coupon_combinations

    FROM dws_household_campaign

    GROUP BY campaign

)

SELECT
    dc.campaign,

    dc.campaign_type,

    COALESCE(sa.assigned_households, 0)
        AS source_assigned_households,

    COALESCE(ms.assigned_households, 0)
        AS model_assigned_households,

    COALESCE(sr.redemption_records, 0)
        AS source_redemption_records,

    COALESCE(ms.redemption_records, 0)
        AS model_redemption_records,

    COALESCE(sr.redeeming_households, 0)
        AS source_redeeming_households,

    COALESCE(ms.redeeming_households, 0)
        AS model_redeeming_households,

    COALESCE(sr.household_coupon_combinations, 0)
        AS source_household_coupon_combinations,

    COALESCE(ms.household_coupon_combinations, 0)
        AS model_household_coupon_combinations,

    CASE

        WHEN COALESCE(sa.assigned_households, 0)
                = COALESCE(ms.assigned_households, 0)

            AND COALESCE(sr.redemption_records, 0)
                = COALESCE(ms.redemption_records, 0)

            AND COALESCE(sr.redeeming_households, 0)
                = COALESCE(ms.redeeming_households, 0)

            AND COALESCE(sr.household_coupon_combinations, 0)
                = COALESCE(ms.household_coupon_combinations, 0)

        THEN 'Passed'

        ELSE 'Failed'

    END AS reconciliation_status

FROM dim_campaign AS dc

LEFT JOIN source_assignment AS sa
    ON dc.campaign = sa.campaign

LEFT JOIN source_redemption AS sr
    ON dc.campaign = sr.campaign

LEFT JOIN model_summary AS ms
    ON dc.campaign = ms.campaign

ORDER BY dc.campaign;

-- 27.8.3 Sales Window Reconciliation
-- 27.8.3.1 基于家庭每日消费重新验证活动窗口消费数据

WITH household_daily_sales AS (

    SELECT
        household_key,

        order_day,

        COUNT(*) AS daily_basket_count,

        SUM(order_sales) AS daily_sales,

        SUM(has_coupon = 1)
            AS daily_coupon_basket_count,

        SUM(coupon_discount)
            AS daily_coupon_discount,

        SUM(coupon_match_discount)
            AS daily_coupon_match_discount

    FROM dws_basket

    WHERE order_day BETWEEN 1 AND 711

    GROUP BY
        household_key,
        order_day

),

independent_sales AS (

    SELECT
        ct.household_key,

        ct.campaign,

        SUM(

            CASE

                WHEN ds.order_day BETWEEN
                    cd.start_day - 28 AND cd.start_day - 1

                THEN ds.daily_sales

                ELSE 0

            END

        ) AS pre_sales,

        SUM(

            CASE

                WHEN ds.order_day BETWEEN
                    cd.start_day AND cd.end_day

                THEN ds.daily_sales

                ELSE 0

            END

        ) AS during_sales,

        CASE

            WHEN cd.end_day >= 711 THEN NULL

            ELSE SUM(

                CASE

                    WHEN ds.order_day BETWEEN
                        cd.end_day + 1 AND cd.end_day + 28

                    THEN ds.daily_sales

                    ELSE 0

                END

            )

        END AS post_sales,

        SUM(

            CASE

                WHEN ds.order_day BETWEEN
                    cd.start_day - 28 AND cd.start_day - 1

                THEN ds.daily_basket_count

                ELSE 0

            END

        ) AS pre_basket_count,

        SUM(

            CASE

                WHEN ds.order_day BETWEEN
                    cd.start_day AND cd.end_day

                THEN ds.daily_basket_count

                ELSE 0

            END

        ) AS during_basket_count,

        CASE

            WHEN cd.end_day >= 711 THEN NULL

            ELSE SUM(

                CASE

                    WHEN ds.order_day BETWEEN
                        cd.end_day + 1 AND cd.end_day + 28

                    THEN ds.daily_basket_count

                    ELSE 0

                END

            )

        END AS post_basket_count,

        SUM(

            CASE

                WHEN ds.order_day BETWEEN
                    cd.start_day AND cd.end_day

                THEN ds.daily_coupon_basket_count

                ELSE 0

            END

        ) AS during_coupon_basket_count,

        SUM(

            CASE

                WHEN ds.order_day BETWEEN
                    cd.start_day AND cd.end_day

                THEN ds.daily_coupon_discount

                ELSE 0

            END

        ) AS during_all_coupon_discount,

        SUM(

            CASE

                WHEN ds.order_day BETWEEN
                    cd.start_day AND cd.end_day

                THEN ds.daily_coupon_match_discount

                ELSE 0

            END

        ) AS during_all_coupon_match_discount

    FROM campaign_table AS ct

    INNER JOIN campaign_desc AS cd
        ON ct.campaign = cd.campaign

    LEFT JOIN household_daily_sales AS ds
        ON ct.household_key = ds.household_key

        AND ds.order_day BETWEEN
            cd.start_day - 28 AND cd.end_day + 28

    GROUP BY
        ct.household_key,
        ct.campaign,
        cd.end_day

)

SELECT
    COUNT(*) AS compared_assignments,

    SUM(

        NOT (s.pre_sales <=> hc.pre_sales)

    ) AS pre_sales_mismatches,

    SUM(

        NOT (s.during_sales <=> hc.during_sales)

    ) AS during_sales_mismatches,

    SUM(

        NOT (s.post_sales <=> hc.post_sales)

    ) AS post_sales_mismatches,

    SUM(

        NOT (s.pre_basket_count <=> hc.pre_basket_count)

    ) AS pre_basket_mismatches,

    SUM(

        NOT (s.during_basket_count <=> hc.during_basket_count)

    ) AS during_basket_mismatches,

    SUM(

        NOT (s.post_basket_count <=> hc.post_basket_count)

    ) AS post_basket_mismatches,

    SUM(

        NOT (
            s.during_coupon_basket_count
                <=> hc.during_coupon_basket_count
        )

    ) AS coupon_basket_mismatches,

    SUM(

        NOT (
            s.during_all_coupon_discount
                <=> hc.during_all_coupon_discount
        )

    ) AS coupon_discount_mismatches,

    SUM(

        NOT (
            s.during_all_coupon_match_discount
                <=> hc.during_all_coupon_match_discount
        )

    ) AS coupon_match_discount_mismatches

FROM independent_sales AS s

INNER JOIN dws_household_campaign AS hc
    ON s.household_key = hc.household_key

    AND s.campaign = hc.campaign;

-- 27.8.4 Final Data Quality Validation
-- 27.8.4.1 检查家庭活动宽表的业务逻辑一致性

SELECT
    COUNT(*) AS total_assignments,

    SUM(

        has_redeemed <> (redemption_count > 0)

    ) AS redemption_flag_errors,

    SUM(

        unique_redeemed_coupon_count > redemption_count

    ) AS redeemed_coupon_count_errors,

    SUM(

        strong_candidate_redemption_count > redemption_count

    ) AS strong_candidate_count_errors,

    SUM(

        unique_candidate_basket_count
            > strong_candidate_redemption_count

    ) AS candidate_basket_count_errors,

    SUM(

        has_overlapping_campaign
            <> (overlapping_campaign_count > 0)

    ) AS overlap_flag_errors,

    SUM(

        during_coupon_basket_count > during_basket_count

    ) AS coupon_basket_count_errors,

    SUM(

        COALESCE(pre_sales < 0, 0)

        OR COALESCE(during_sales < 0, 0)

        OR COALESCE(post_sales < 0, 0)

    ) AS negative_sales_errors,

    SUM(

        during_all_coupon_discount > 0

        OR during_all_coupon_match_discount > 0

    ) AS discount_sign_errors

FROM dws_household_campaign;

-- 27.8.4.2 验证观察窗口与消费指标缺失状态

SELECT
    COUNT(*) AS total_assignments,

    SUM(

        (pre_observed_days = 0)
            <> (pre_sales IS NULL)

    ) AS pre_sales_null_errors,

    SUM(

        (during_observed_days = 0)
            <> (during_sales IS NULL)

    ) AS during_sales_null_errors,

    SUM(

        (post_observed_days = 0)
            <> (post_sales IS NULL)

    ) AS post_sales_null_errors,

    SUM(

        (pre_observed_days = 0)
            <> (pre_basket_count IS NULL)

    ) AS pre_basket_null_errors,

    SUM(

        (during_observed_days = 0)
            <> (during_basket_count IS NULL)

    ) AS during_basket_null_errors,

    SUM(

        (post_observed_days = 0)
            <> (post_basket_count IS NULL)

    ) AS post_basket_null_errors

FROM dws_household_campaign;

-- 27.8.4.3 确定不同营销分析场景的样本规模

SELECT
    COUNT(*) AS total_assignments,

    COUNT(DISTINCT household_key)
        AS assigned_households,

    SUM(has_complete_pre_window)
        AS complete_pre_assignments,

    SUM(has_complete_during_window)
        AS complete_during_assignments,

    SUM(has_complete_post_window)
        AS complete_post_assignments,

    SUM(

        has_complete_pre_window = 1

        AND has_complete_during_window = 1

    ) AS complete_pre_during_assignments,

    SUM(has_complete_analysis_window)
        AS complete_analysis_assignments,

    SUM(

        has_complete_analysis_window = 1

        AND has_overlapping_campaign = 0

    ) AS complete_without_during_overlap_assignments,

    SUM(

        has_complete_analysis_window = 1

        AND has_overlapping_campaign = 1

    ) AS complete_with_during_overlap_assignments

FROM dws_household_campaign;

-- 27.8.5 Marketing Dataset Export
-- 27.8.5.2 导出营销活动维度

SELECT
    *

FROM dim_campaign

ORDER BY campaign;

-- 27.8.5.3 导出去重后的优惠券商品映射

SELECT
    *

FROM dwd_coupon_product

ORDER BY
    campaign,
    coupon_upc,
    product_id;

-- 27.8.5.4 导出活动优惠券维度

SELECT
    *

FROM dim_campaign_coupon

ORDER BY
    campaign,
    coupon_upc;

-- 27.8.5.5 导出核销购物篮匹配证据

SELECT
    *

FROM dwd_redemption_basket_evidence

ORDER BY
    household_key,
    campaign,
    coupon_upc,
    redemption_day,
    basket_id;

-- 27.8.5.6 导出优惠券核销事实数据

SELECT
    *

FROM dwd_coupon_redemption

ORDER BY
    household_key,
    campaign,
    coupon_upc,
    redemption_day;

-- 27.8.5.7 导出家庭活动级分析数据集

SELECT
    *

FROM dws_household_campaign

ORDER BY
    household_key,
    campaign;
