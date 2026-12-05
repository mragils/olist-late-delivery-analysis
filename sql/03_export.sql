-- 03_export.sql

-- One row with every headline number (KPIs, peak and slow totals, sizing, low reviews avoided)
COPY (
    SELECT *
    FROM overall,
         summary,
         sizing,
         (SELECT peak_season AS avoided_peak_season,
                 slow_states AS avoided_slow_states,
                 estimates AS avoided_estimates,
                 drop_sellers AS avoided_drop_sellers
          FROM avoided),
         (SELECT peak_season AS pct_peak_season,
                 slow_states AS pct_slow_states,
                 estimates AS pct_estimates,
                 drop_sellers AS pct_drop_sellers
          FROM avoided_pct)
) TO 'export/kpi.csv' (HEADER, DELIMITER ',');

-- One row per month, per state, per seller, per category, and per square of the waffle chart
COPY monthly TO 'export/monthly.csv' (HEADER, DELIMITER ',');
COPY state TO 'export/state.csv' (HEADER, DELIMITER ',');
COPY seller TO 'export/seller.csv' (HEADER, DELIMITER ',');
COPY category_check TO 'export/category.csv' (HEADER, DELIMITER ',');
COPY waffle TO 'export/waffle.csv' (HEADER, DELIMITER ',');

-- Small comparison tables stacked into one file: filter on "section" for each chart
COPY (
    SELECT
        'days_late' AS section,
        bucket AS label,
        orders,
        low,
        low_pct,
        avg_review
    FROM late_bucket

    UNION ALL BY NAME
    SELECT
        'peak_slow' AS section,
        CASE WHEN slow_state THEN 'Slow states' ELSE 'Other states' END || ', ' || CASE WHEN is_peak THEN 'peak months' ELSE 'other months' END AS label,
        orders,
        late,
        late_pct,
        times_base
    FROM peak_slow

    UNION ALL BY NAME
    SELECT
        'distance' AS section,
        CASE WHEN same_state THEN 'Seller in the same state' ELSE 'Seller in another state' END AS label,
        orders,
        late,
        late_pct,
        median_days,
        low_pct
    FROM region

    UNION ALL BY NAME
    SELECT
        'come_back' AS section,
        CASE WHEN is_late THEN 'First order late' ELSE 'First order on time' END AS label,
        customers AS orders,
        came_back,
        back_pct
    FROM repeat_check
) TO 'export/segments.csv' (HEADER, DELIMITER ',');