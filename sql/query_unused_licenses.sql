-- Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
-- SPDX-License-Identifier: MIT-0
-- ============================================================================
-- Period-scoped unused-license report — "who did NOT use Amazon Quick in a
-- given window (e.g. last month)?"
--
-- The user_adoption view answers overall adoption (ever active vs never). To
-- answer a specific period, activity must be filtered to the window BEFORE the
-- roster join, because a user inactive last month may still be "Active" overall.
--
-- This is an ad-hoc query (run it in Athena), not a view, so the reporting
-- window can be supplied per run. Replace the two date literals below, or wire
-- them to your query tool's parameters.
--
-- Usage: set the window, then run against your Athena database (${DATABASE}).
--   period_start — inclusive start of the reporting window
--   period_end   — exclusive end of the reporting window
-- Example values below report on the calendar month of June 2026.
-- ============================================================================
WITH params AS (
    SELECT
        TIMESTAMP '2026-06-01 00:00:00' AS period_start,
        TIMESTAMP '2026-07-01 00:00:00' AS period_end
),
activity_in_window AS (
    SELECT user_id AS user_arn, event_time FROM ${DATABASE}.chat_activity
    UNION ALL
    SELECT user_id AS user_arn, event_time FROM ${DATABASE}.agent_hours_usage
),
active_users AS (
    SELECT DISTINCT a.user_arn
    FROM activity_in_window a, params p
    WHERE a.event_time >= p.period_start
      AND a.event_time < p.period_end
      AND a.user_arn IS NOT NULL
)
SELECT
    r.user_name,
    r.email,
    r.role,
    r.identity_type,
    r.namespace,
    r.last_activity_time AS last_activity_ever
FROM ${DATABASE}.user_adoption r
LEFT JOIN active_users au ON r.user_arn = au.user_arn
WHERE au.user_arn IS NULL          -- no activity within the reporting window
ORDER BY r.last_activity_time ASC NULLS FIRST, r.user_name;
