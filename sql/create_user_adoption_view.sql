-- Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
-- SPDX-License-Identifier: MIT-0
-- User Adoption view
-- Joins the full licensed-user roster (quick_users_current) against activity
-- so every licensed user appears exactly once — including users who have
-- never used Amazon Quick (the unused-license population that activity logs
-- alone cannot surface).
--
-- One row per licensed user with:
--   * chat_sessions / total_hours    — activity volume (0 when never used)
--   * first_activity_time / last_activity_time — activity span (NULL if never used)
--   * event_time                     — alias of last_activity_time for the
--                                      dashboard date filter (NULL rows are
--                                      kept via NullOption = ALL_VALUES)
--   * adoption_status                — 'Active' or 'Never Used'
--   * is_active                      — 1/0 flag; AVERAGE(is_active) = adoption rate
--
-- NOTE: This models overall adoption (has the user ever been active?). For
-- period-scoped "who did not use Quick last month?", see
-- sql/query_unused_licenses.sql, which filters activity to the window before
-- the join.
CREATE OR REPLACE VIEW ${DATABASE}.user_adoption AS
WITH activity AS (
    SELECT
        user_id AS user_arn,
        conversation_id,
        CAST(NULL AS DOUBLE) AS agent_hours,
        event_time
    FROM ${DATABASE}.chat_activity
    UNION ALL
    SELECT
        user_id AS user_arn,
        CAST(NULL AS VARCHAR) AS conversation_id,
        hours AS agent_hours,
        event_time
    FROM ${DATABASE}.agent_hours_usage
),
activity_agg AS (
    SELECT
        user_arn,
        COUNT(DISTINCT conversation_id) AS chat_sessions,
        COALESCE(SUM(agent_hours), 0) AS total_hours,
        MIN(event_time) AS first_activity_time,
        MAX(event_time) AS last_activity_time
    FROM activity
    WHERE user_arn IS NOT NULL
    GROUP BY user_arn
)
SELECT
    r.user_arn,
    r.user_name,
    r.email,
    r.role,
    r.identity_type,
    r.namespace,
    COALESCE(a.chat_sessions, 0) AS chat_sessions,
    COALESCE(a.total_hours, 0) AS total_hours,
    a.first_activity_time,
    a.last_activity_time,
    a.last_activity_time AS event_time,
    CASE WHEN a.user_arn IS NOT NULL THEN 'Active' ELSE 'Never Used' END AS adoption_status,
    CASE WHEN a.user_arn IS NOT NULL THEN 1 ELSE 0 END AS is_active,
    r.account_id
FROM ${DATABASE}.quick_users_current r
LEFT JOIN activity_agg a ON r.user_arn = a.user_arn;
