-- Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
-- SPDX-License-Identifier: MIT-0
-- Quick Users Current view
-- Collapses the append-only quick_users snapshot history to the single most
-- recent row per user, so the roster reflects the current licensed population.
-- user_name is derived from the ARN tail to match the user_name produced by
-- the activity views (chat_activity, agent_hours_usage), guaranteeing the
-- adoption join lines up on identical values.
CREATE OR REPLACE VIEW ${DATABASE}.quick_users_current AS
SELECT
    user_arn,
    CASE WHEN user_arn LIKE '%/%' THEN ELEMENT_AT(SPLIT(user_arn, '/'), -1) ELSE user_arn END AS user_name,
    raw_user_name,
    email,
    role,
    identity_type,
    namespace,
    active,
    CAST(from_iso8601_timestamp(snapshot_ts) AS timestamp) AS snapshot_time,
    account_id
FROM (
    SELECT
        user_arn,
        user_name AS raw_user_name,
        email,
        role,
        identity_type,
        namespace,
        active,
        timestamp AS snapshot_ts,
        account_id,
        ROW_NUMBER() OVER (
            PARTITION BY user_arn
            ORDER BY timestamp DESC
        ) AS rn
    FROM ${DATABASE}.quick_users
    WHERE timestamp IS NOT NULL AND user_arn IS NOT NULL
)
WHERE rn = 1;
