-- Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
-- SPDX-License-Identifier: MIT-0
-- Quick user roster snapshots written by the RosterSnapshot Lambda.
-- Each run appends one object listing every licensed Amazon Quick user, so
-- this table holds a full history of daily roster snapshots. The
-- quick_users_current view collapses it to the latest snapshot per user.
CREATE EXTERNAL TABLE IF NOT EXISTS ${DATABASE}.quick_users (
  timestamp STRING,
  account_id STRING,
  namespace STRING,
  user_arn STRING,
  user_name STRING,
  email STRING,
  role STRING,
  identity_type STRING,
  active BOOLEAN,
  principal_id STRING
)
PARTITIONED BY (
  year INT,
  month INT,
  day INT
)
ROW FORMAT SERDE 'org.openx.data.jsonserde.JsonSerDe'
LOCATION 's3://${BUCKET}/cloudwatch-logs/quick-users/'
TBLPROPERTIES (
  'projection.enabled' = 'true',
  'projection.year.type' = 'integer',
  'projection.year.range' = '2024,2030',
  'projection.month.type' = 'integer',
  'projection.month.range' = '1,12',
  'projection.month.digits' = '2',
  'projection.day.type' = 'integer',
  'projection.day.range' = '1,31',
  'projection.day.digits' = '2',
  'storage.location.template' = 's3://${BUCKET}/cloudwatch-logs/quick-users/year=${year}/month=${month}/day=${day}'
);
