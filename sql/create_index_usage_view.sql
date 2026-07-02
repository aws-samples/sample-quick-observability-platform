-- Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
-- SPDX-License-Identifier: MIT-0
-- Index Usage view
-- Matches the QuickSight Index Usage dataset Custom SQL
-- Shows per-source storage metrics with human-readable size columns
-- Deduplicates to ONE row per source per day. Amazon Quick emits many log
-- events per source as documents are indexed, and the aggregate totals
-- (size, doc_count) grow across those events within the same day. Grouping
-- by the mutable metrics (as an earlier version did) wrongly split a single
-- source into several rows — e.g. one Space appearing twice because its
-- doc_count changed from 3 to 5 mid-indexing, double-counting its storage in
-- SUM-based visuals. We therefore group ONLY by the stable source identity
-- (source_arn) plus the day, and take the latest/maximum snapshot values.
CREATE OR REPLACE VIEW ${DATABASE}.index_usage AS
SELECT
    MAX(CAST(from_iso8601_timestamp(timestamp) AS timestamp)) AS event_time,
    MAX(CASE WHEN user_arn LIKE '%/%' THEN ELEMENT_AT(SPLIT(user_arn, '/'), -1) ELSE user_arn END) AS user_name,
    MAX(consumed_index_size) AS consumed_index_size,
    ROUND(MAX(consumed_index_size) / 1073741824.0, 4) AS consumed_index_size_gb,
    ROUND(MAX(consumed_index_size) / 1048576.0, 2) AS consumed_index_size_mb,
    MAX(source_type) AS source_type,
    MAX(source_name) AS source_name,
    source_arn,
    MAX(consumed_source_size) AS consumed_source_size,
    ROUND(MAX(consumed_source_size) / 1073741824.0, 4) AS consumed_source_size_gb,
    ROUND(MAX(consumed_source_size) / 1048576.0, 2) AS consumed_source_size_mb,
    MAX(consumed_source_doc_count) AS consumed_source_doc_count,
    MAX(resource_arn) AS resource_arn,
    MAX(account_id) AS account_id,
    year, month, day
FROM ${DATABASE}.index_usage_logs
WHERE timestamp IS NOT NULL
GROUP BY source_arn, year, month, day;
