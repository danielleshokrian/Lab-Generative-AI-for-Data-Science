-- =====================================================================
-- Scenario 3 — Customer Segmentation (PostgreSQL)
-- Active users (last 30 days) -> top 20% by spend -> preference trends
-- =====================================================================

-- ---------------------------------------------------------------------
-- QUERY A: high-value active customers + their preferences
-- Percentile method: PERCENT_RANK (true top-20%-by-value)
-- ---------------------------------------------------------------------
WITH active_users AS (               -- 1. logged in within last 30 days
    SELECT user_id
    FROM user_activity
    WHERE last_login_date >= CURRENT_DATE - INTERVAL '30 days'
),
user_spend AS (                      -- total spend per active user; keep zero-spend actives
    SELECT a.user_id,
           COALESCE(SUM(t.amount), 0) AS total_spend
    FROM active_users a
    LEFT JOIN transactions t ON t.user_id = a.user_id
    GROUP BY a.user_id
),
ranked AS (                          -- 2. rank by spend
    SELECT user_id,
           total_spend,
           PERCENT_RANK() OVER (ORDER BY total_spend DESC) AS pr
           -- NTILE alternative (equal buckets): NTILE(5) OVER (ORDER BY total_spend DESC) AS quintile
    FROM user_spend
),
high_value AS (
    SELECT user_id, total_spend
    FROM ranked
    WHERE pr <= 0.20                 -- true top 20% by value
    -- with NTILE you would instead write: WHERE quintile = 1
)
SELECT hv.user_id,                   -- 3. join preferences
       ROUND(hv.total_spend, 2)        AS total_spend,
       up.communication_preference,
       up.interface_theme,
       up.notification_settings
FROM high_value hv
JOIN user_preferences up ON up.user_id = hv.user_id
ORDER BY hv.total_spend DESC;


-- ---------------------------------------------------------------------
-- QUERY B: preference-trend summary for the same high-value segment
-- ---------------------------------------------------------------------
WITH active_users AS (
    SELECT user_id
    FROM user_activity
    WHERE last_login_date >= CURRENT_DATE - INTERVAL '30 days'
),
user_spend AS (
    SELECT a.user_id, COALESCE(SUM(t.amount), 0) AS total_spend
    FROM active_users a
    LEFT JOIN transactions t ON t.user_id = a.user_id
    GROUP BY a.user_id
),
ranked AS (
    SELECT user_id, total_spend,
           PERCENT_RANK() OVER (ORDER BY total_spend DESC) AS pr
    FROM user_spend
),
high_value AS (
    SELECT user_id, total_spend FROM ranked WHERE pr <= 0.20
)
SELECT up.communication_preference,
       up.interface_theme,
       COUNT(*)                      AS num_users,
       ROUND(AVG(hv.total_spend), 2) AS avg_spend
FROM high_value hv
JOIN user_preferences up ON up.user_id = hv.user_id
GROUP BY up.communication_preference, up.interface_theme
ORDER BY num_users DESC;


-- ---------------------------------------------------------------------
-- NOTES
-- * NTILE(5) with quintile = 1 is intuitive but forces equal-sized buckets;
--   it mis-slices when spends tie or the row count is not divisible by 5.
--   PERCENT_RANK() <= 0.20 (or CUME_DIST) is a true top-20%-by-value cut.
-- * last_login_date >= CURRENT_DATE - INTERVAL '30 days' stays sargable
--   (index-friendly). Avoid wrapping the column in DATEDIFF()/functions.
-- * LEFT JOIN + COALESCE(...,0) keeps active users with no purchases and
--   makes the zero-spend case a deliberate choice. Switch to INNER JOIN
--   if the business rule requires excluding non-purchasers.
-- * Helpful indexes:
--     CREATE INDEX ON user_activity (last_login_date);
--     CREATE INDEX ON transactions (user_id);
-- =====================================================================
