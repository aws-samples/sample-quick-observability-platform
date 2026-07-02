# Roster Snapshot Lambda Function

## Overview

This Lambda function captures the full Amazon Quick licensed-user roster and writes it to the S3 data lake. The roster is the **denominator** for adoption/activation-rate metrics: the observability logs only contain users who generated activity, so on their own they cannot answer *"who has a license but never used Quick?"* This function fills that gap.

## Functionality

- Enumerates every namespace via Quick Sight `ListNamespaces` (falls back to `default`)
- Lists all users per namespace via Quick Sight `ListUsers` (paginated)
- Writes one gzip-compressed JSON Lines object per run to `cloudwatch-logs/quick-users/`, partitioned by ingest date (`year=/month=/day=`)
- Each row records `user_arn`, `user_name`, `email`, `role`, `identity_type`, `active`, `namespace`, and the snapshot `timestamp`

Downstream, the `quick_users` Athena table + `quick_users_current` view collapse snapshots to the latest row per user, and the `user_adoption` view `LEFT JOIN`s the roster against chat/agent-hours activity to surface unused licenses and adoption rate.

## Handler

- **File**: `index.py`
- **Function**: `lambda_handler(event, context)`
- **Runtime**: Python 3.14
- **Timeout**: 300 seconds
- **Memory**: 256 MB

## Environment Variables

| Variable | Description | Example |
|----------|-------------|---------|
| `DATA_LAKE_BUCKET` | S3 data lake bucket to write the roster to | `quickobserve-datalake-123456789012` |
| `IDENTITY_REGION` | Region of the Amazon Quick subscription (where `ListUsers` is served) | `us-east-1` |
| `ROSTER_PREFIX` | S3 prefix for roster objects (no trailing slash) | `cloudwatch-logs/quick-users` |

## Trigger

Invoked on a daily schedule by an EventBridge rule (`{stack-name}-RosterSnapshot`). It can also be invoked manually to backfill a snapshot immediately after deployment.

## IAM

The Lambda role is granted `quicksight:ListUsers` and `quicksight:ListNamespaces` (resource-scoped to the account's Quick Sight user/namespace ARNs), plus `s3:PutObject` on the roster prefix and `kms:GenerateDataKey`/`kms:Decrypt` on the data lake key.

## Deployment

Deployed automatically by the CDK `PipelineStack` alongside the transform functions.

## Monitoring

- **CloudWatch Logs**: `/aws/lambda/{stack-name}-RosterSnapshot`
- **Metrics**: Invocations, Duration, Errors

## Related Resources

- [Amazon Quick Sight ListUsers](https://docs.aws.amazon.com/quicksight/latest/APIReference/API_ListUsers.html)
- [EventBridge scheduled rules](https://docs.aws.amazon.com/eventbridge/latest/userguide/eb-create-rule-schedule.html)
