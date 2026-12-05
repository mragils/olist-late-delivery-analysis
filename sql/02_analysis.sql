-- 02_analysis.sql

-- 1. Overall
CREATE OR REPLACE TABLE overall AS
SELECT
    COUNT(*) AS orders,
    SUM(is_late::INT) AS late,
    ROUND(100.0 * AVG(is_late::INT), 2) AS late_pct,
    ROUND(AVG(review_score), 2) AS avg_review,
    SUM(is_low::INT) AS low,
    ROUND(100.0 * AVG(is_low::INT), 2) AS low_pct,
    SUM((is_low AND is_late)::INT) AS low_from_late,
    ROUND(100.0 * AVG(is_low::INT) FILTER (WHERE is_late), 2) AS low_pct_late,
    ROUND(100.0 * AVG(is_low::INT) FILTER (WHERE NOT is_late), 2) AS low_pct_ontime,
    ROUND(AVG(is_low::INT) FILTER (WHERE is_late) / AVG(is_low::INT) FILTER (WHERE NOT is_late), 1) AS low_ratio
FROM orders_n;

SELECT * FROM overall;
-- Result: 6,381 of 95,824 orders are late (6.66%) and 12,272 are low reviews, 3,982 of them from late orders.

-- 2. Late rate and average review by month (months with 500+ orders)
CREATE OR REPLACE TABLE monthly AS
SELECT
    month,
    COUNT(*) AS orders,
    SUM(is_late::INT) AS late,
    ROUND(100.0 * AVG(is_late::INT), 2) AS late_pct,
    ROUND(AVG(review_score), 2) AS avg_review,
    ROUND(100.0 * AVG(is_late::INT), 2) >= 10 AS is_peak
FROM orders_n
GROUP BY month
HAVING COUNT(*) >= 500
ORDER BY month;

SELECT * FROM monthly;

SELECT * FROM monthly WHERE is_peak;
-- Result: 3 peak months with 10%+ late: 2017-11 (12.3%), 2018-02 (14.0%), 2018-03 (18.7%).

-- 3. Review by days late
CREATE OR REPLACE TABLE late_bucket AS
SELECT
    CASE
        WHEN days_late <= 0 THEN '1 On time or early'
        WHEN days_late <= 3 THEN '2 Late 1 to 3 days'
        WHEN days_late <= 7 THEN '3 Late 4 to 7 days'
        ELSE '4 Late 8+ days'
    END AS bucket,
    COUNT(*) AS orders,
    ROUND(AVG(review_score), 2) AS avg_review,
    SUM(is_low::INT) AS low,
    ROUND(100.0 * AVG(is_low::INT), 2) AS low_pct
FROM orders_n
GROUP BY 1
ORDER BY 1;

SELECT * FROM late_bucket;
-- Result: low reviews are 9.3% on time, then 32.1%, 67.6% and 79.3% as the delay grows.

-- 4. Late rate by customer state (all 27 states, with full names for maps)
-- A slow state has 300+ orders and a late rate of 10% or more.
CREATE OR REPLACE TABLE state AS
WITH names (customer_state, state_name, macro_region) AS (
    VALUES
        ('AC', 'Acre', 'North'), ('AL', 'Alagoas', 'North-east'), ('AM', 'Amazonas', 'North'),
        ('AP', 'Amapá', 'North'), ('BA', 'Bahia', 'North-east'), ('CE', 'Ceará', 'North-east'),
        ('DF', 'Distrito Federal', 'Centre-West'), ('ES', 'Espírito Santo', 'South-east'), ('GO', 'Goiás', 'Centre-West'),
        ('MA', 'Maranhão', 'North-east'), ('MG', 'Minas Gerais', 'South-east'), ('MS', 'Mato Grosso do Sul', 'Centre-West'),
        ('MT', 'Mato Grosso', 'Centre-West'), ('PA', 'Pará', 'North'), ('PB', 'Paraíba', 'North-east'),
        ('PE', 'Pernambuco', 'North-east'), ('PI', 'Piauí', 'North-east'), ('PR', 'Paraná', 'South'),
        ('RJ', 'Rio de Janeiro', 'South-east'), ('RN', 'Rio Grande do Norte', 'North-east'), ('RO', 'Rondônia', 'North'),
        ('RR', 'Roraima', 'North'), ('RS', 'Rio Grande do Sul', 'South'), ('SC', 'Santa Catarina', 'South'),
        ('SE', 'Sergipe', 'North-east'), ('SP', 'São Paulo', 'South-east'), ('TO', 'Tocantins', 'North')
)
SELECT
    *,
    late_pct >= 10 AND orders >= 300 AS is_slow
FROM (
    SELECT
        customer_state,
        state_name,
        macro_region,
        COUNT(*) AS orders,
        SUM(is_late::INT) AS late,
        ROUND(100.0 * AVG(is_late::INT), 2) AS late_pct,
        ROUND(MEDIAN(days_total)) AS median_days,
        ROUND(AVG(review_score), 2) AS avg_review
    FROM orders_n
    JOIN names USING (customer_state)
    GROUP BY 1, 2, 3
)
ORDER BY orders DESC;

SELECT
    customer_state,
    macro_region,
    orders,
    late_pct
FROM state
WHERE is_slow
ORDER BY late_pct DESC;
-- Result: 10 slow states, the top 3 are AL 20.8%, MA 17.1% and SE 15.0%, all in the north-east.

-- 5. Seller and customer in the same state or not (orders with one seller)
CREATE OR REPLACE TABLE region AS
SELECT
    seller_state = customer_state AS same_state,
    COUNT(*) AS orders,
    SUM(is_late::INT) AS late,
    ROUND(100.0 * AVG(is_late::INT), 2) AS late_pct,
    ROUND(MEDIAN(days_total)) AS median_days,
    ROUND(100.0 * AVG(is_low::INT), 2) AS low_pct
FROM orders_n
WHERE seller_id IS NOT NULL
GROUP BY 1;

SELECT * FROM region;
-- Result: same state 4.5% late (median 7 days), another state 8.0% late (median 13 days).

-- 6. Peak months and slow states together
CREATE OR REPLACE TABLE peak_slow AS
SELECT
    m.is_peak,
    st.is_slow AS slow_state,
    COUNT(*) AS orders,
    SUM(o.is_late::INT) AS late,
    ROUND(100.0 * AVG(o.is_late::INT), 2) AS late_pct,
    ROUND(ROUND(100.0 * AVG(o.is_late::INT), 2) / MIN(ROUND(100.0 * AVG(o.is_late::INT), 2)) OVER (), 1) AS times_base
FROM orders_n o
JOIN monthly m USING (month)
JOIN state st USING (customer_state)
GROUP BY 1, 2
ORDER BY 1, 2;

SELECT * FROM peak_slow;
-- Result: late rate is 3.5% in other states off-peak and 29.3% in slow states at peak (8.5 times).

-- 7. Are a few sellers to blame? One row per seller with 30+ orders, then grouped by late rate
CREATE OR REPLACE TABLE seller AS
SELECT
    seller_id,
    ANY_VALUE(seller_state) AS seller_state,
    COUNT(*) AS orders,
    SUM(is_late::INT) AS late,
    ROUND(100.0 * AVG(is_late::INT), 1) AS late_pct
FROM orders_n
WHERE seller_id IS NOT NULL
GROUP BY 1
HAVING COUNT(*) >= 30
ORDER BY orders DESC, seller_id;

CREATE OR REPLACE TABLE seller_group AS
SELECT
    CASE
        WHEN 100.0 * late / orders < 5 THEN '1 Under 5%'
        WHEN 100.0 * late / orders < 10 THEN '2 5 to 10%'
        WHEN 100.0 * late / orders < 20 THEN '3 10 to 20%'
        ELSE '4 20% or more'
    END AS seller_late_rate,
    COUNT(*) AS sellers,
    SUM(orders) AS orders,
    SUM(late) AS late
FROM seller
GROUP BY 1
ORDER BY 1;

SELECT * FROM seller_group;
-- Result: only 11 of 614 sellers are late 20%+, and they cause 133 of 5,308 late orders.

-- 8. Does the review penalty hold in every category? (10 largest categories)
CREATE OR REPLACE TABLE category_check AS
SELECT
    category,
    COUNT(*) AS orders,
    SUM(is_late::INT) AS late,
    ROUND(100.0 * AVG(is_low::INT) FILTER (WHERE NOT is_late), 2) AS low_pct_ontime,
    ROUND(100.0 * AVG(is_low::INT) FILTER (WHERE is_late), 2) AS low_pct_late,
    ROUND(AVG(is_low::INT) FILTER (WHERE is_late) / AVG(is_low::INT) FILTER (WHERE NOT is_late), 1) AS times_ontime
FROM orders_n
WHERE category IS NOT NULL
GROUP BY 1
ORDER BY orders DESC
LIMIT 10;

SELECT * FROM category_check;
-- Result: low reviews are 7% to 12% on time and 56% to 68% when late, in all 10 categories.

-- 9. Do late deliveries make customers buy again less?
CREATE OR REPLACE TABLE repeat_check AS
WITH max_month AS (
    SELECT MAX(month) AS last_month
    FROM orders_n
),
customer_orders AS (
    SELECT
        customer_unique_id,
        COUNT(*) AS orders
    FROM orders_n
    GROUP BY 1
),
first_order AS (
    SELECT
        o.customer_unique_id,
        o.is_late,
        o.month,
        DATE_DIFF(
            'month',
            (o.month || '-01')::DATE,
            (m.last_month || '-01')::DATE
        ) AS months_window,
        ROW_NUMBER() OVER (
            PARTITION BY o.customer_unique_id
            ORDER BY o.month, o.order_id
        ) AS rn
    FROM orders_n o
    CROSS JOIN max_month m
)
SELECT
    f.is_late,
    COUNT(*) AS customers,
    SUM((c.orders > 1)::INT) AS came_back,
    ROUND(100.0 * AVG((c.orders > 1)::INT), 2) AS back_pct
FROM first_order f
JOIN customer_orders c USING (customer_unique_id)
WHERE f.rn = 1 AND f.months_window >= 6
GROUP BY 1
ORDER BY 1;

SELECT * FROM repeat_check;
-- Result: 4.02% came back after an on-time first order, 3.01% after a late one.

-- 10. What-if sizing: low reviews avoided (inputs come from the tables above)
CREATE OR REPLACE TABLE sizing AS
WITH rates AS (
    SELECT
        MAX(late_pct) FILTER (WHERE is_peak AND NOT slow_state) AS pk_other,
        MAX(late_pct) FILTER (WHERE is_peak AND slow_state) AS pk_slow,
        MAX(late_pct) FILTER (WHERE NOT is_peak AND NOT slow_state) AS off_other,
        MAX(late_pct) FILTER (WHERE NOT is_peak AND slow_state) AS off_slow,
        MAX(orders) FILTER (WHERE is_peak AND NOT slow_state) AS n_pk_other,
        MAX(orders) FILTER (WHERE is_peak AND slow_state) AS n_pk_slow,
        MAX(orders) FILTER (WHERE NOT is_peak AND slow_state) AS n_off_slow
    FROM peak_slow
),
gap_all AS (
    SELECT low_pct_late - low_pct_ontime AS gap_all
    FROM overall
),
gap_13 AS (
    SELECT
        MAX(low_pct) FILTER (WHERE bucket LIKE '2%') - MAX(low_pct) FILTER (WHERE bucket LIKE '1%') AS gap_13
    FROM late_bucket
)
SELECT
    -- priority 1: peak-month late orders above the off-peak rate of the same state group
    ROUND(n_pk_other * (pk_other - off_other) / 100 + n_pk_slow * (pk_slow - off_slow) / 100) AS excess_peak,
    -- priority 2: slow-state late orders off-peak above the other states' off-peak rate
    ROUND(n_off_slow * (off_slow - off_other) / 100) AS excess_slow,
    -- priority 3: orders 1 to 3 days late in peak months or slow states
    (SELECT COUNT(*)
     FROM orders_n o
     JOIN monthly m USING (month)
     JOIN state st USING (customer_state)
     WHERE o.days_late BETWEEN 1 AND 3 AND (m.is_peak OR st.is_slow)) AS late_13,
    ROUND(gap_all, 2) AS gap_all,
    ROUND(gap_13, 2) AS gap_13
FROM rates, gap_all, gap_13;

SELECT * FROM sizing;
-- Result: 2,186 and 690 extra late orders, 1,091 orders 1 to 3 days late, gaps of 53.13 and 22.86 points.

CREATE OR REPLACE TABLE avoided AS
SELECT
    ROUND(excess_peak * 0.5 * gap_all / 100) AS peak_season,
    ROUND(excess_slow * 0.5 * gap_all / 100) AS slow_states,
    ROUND(late_13 * 0.5 * gap_13 / 100) AS estimates,
    ROUND((SELECT late FROM seller_group WHERE seller_late_rate LIKE '4%') * gap_all / 100) AS drop_sellers
FROM sizing;

CREATE OR REPLACE TABLE avoided_pct AS
SELECT
    ROUND(100.0 * peak_season / low, 1) AS peak_season,
    ROUND(100.0 * slow_states / low, 1) AS slow_states,
    ROUND(100.0 * estimates / low, 1) AS estimates,
    ROUND(100.0 * drop_sellers / low, 1) AS drop_sellers
FROM avoided, overall;

SELECT * FROM avoided;

SELECT * FROM avoided_pct;
-- Result: 581, 183 and 125 low reviews avoided (4.7%, 1.5%, 1.0% of all), and 71 (0.6%) from drop_sellers.

-- 11. Totals used in the text and the targets (peak months, slow states)
CREATE OR REPLACE TABLE summary AS
WITH peak AS (
    SELECT
        SUM(orders) FILTER (WHERE is_peak) AS peak_orders,
        SUM(late) FILTER (WHERE is_peak) AS peak_late,
        SUM(orders) FILTER (WHERE NOT is_peak) AS off_orders,
        SUM(late) FILTER (WHERE NOT is_peak) AS off_late
    FROM monthly
),
slow AS (
    SELECT
        SUM(orders) FILTER (WHERE is_slow) AS slow_orders,
        SUM(late) FILTER (WHERE is_slow) AS slow_late
    FROM state
),
rates AS (
    SELECT
        100.0 * SUM(late) FILTER (WHERE slow_state) / SUM(orders) FILTER (WHERE slow_state) AS slow_late_pct,
        100.0 * SUM(late) FILTER (WHERE NOT slow_state) / SUM(orders) FILTER (WHERE NOT slow_state) AS other_late_pct
    FROM peak_slow
)
SELECT
    peak_orders,
    peak_late,
    ROUND(100.0 * peak_late / peak_orders, 2) AS peak_late_pct,
    ROUND(100.0 * off_late / off_orders, 2) AS off_late_pct,
    slow_orders,
    slow_late,
    ROUND(slow_late_pct, 2) AS slow_late_pct,
    ROUND(other_late_pct, 2) AS other_late_pct
FROM peak, slow, rates;

SELECT * FROM summary;
-- Result: peak months have 20,692 orders and 15.0% late, slow states have 22,038 orders and 12.2% late.

-- 12. The 100 squares for the waffle chart (one square per 1% of orders, is_low = got 1 or 2 stars)
CREATE OR REPLACE TABLE waffle AS
SELECT
    g.grp,
    i AS n,
    i % 10 AS col,
    i // 10 AS row,
    i < ROUND(CASE WHEN g.grp = 'Late' THEN low_pct_late ELSE low_pct_ontime END) AS is_low
FROM
    range(100) AS t(i),
    (VALUES ('On time'), ('Late')) AS g(grp),
    overall;

SELECT grp, SUM(is_low::INT) AS low_squares FROM waffle GROUP BY 1;
-- Result: 9 of 100 squares are low reviews for on-time orders, 62 of 100 for late orders.