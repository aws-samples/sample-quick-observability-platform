# Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
# SPDX-License-Identifier: MIT-0
"""
Lambda function that snapshots the Amazon Quick user roster to the S3 data lake.

The observability logs only contain users who generated activity, so they
cannot answer "who has a license but never used Quick?" This function captures
the full licensed-user roster (the denominator for adoption/activation rate) by
calling Quick Sight ListUsers across every namespace, then writes one JSON Lines
object per run into cloudwatch-logs/quick-users/, partitioned by ingest date.

Downstream, the quick_users Athena table + quick_users_current view collapse the
snapshots to the latest per user, and user_adoption LEFT JOINs the roster against
activity to surface unused licenses.
"""
import json
import gzip
import os
from datetime import datetime, timezone

import boto3

# Region where the Amazon Quick (Quick Sight) subscription lives. ListUsers must
# be called against the identity (subscription) region, which may differ from
# the region the Lambda runs in.
IDENTITY_REGION = os.environ.get("IDENTITY_REGION") or os.environ["AWS_REGION"]
DATA_LAKE_BUCKET = os.environ["DATA_LAKE_BUCKET"]
# S3 prefix (no trailing slash); partitioning is appended per run.
ROSTER_PREFIX = os.environ.get("ROSTER_PREFIX", "cloudwatch-logs/quick-users")

s3 = boto3.client("s3")


def _list_namespaces(qs, account_id):
    """Return every namespace name in the account (falls back to 'default')."""
    namespaces = []
    paginator = qs.get_paginator("list_namespaces")
    try:
        for page in paginator.paginate(AwsAccountId=account_id):
            for ns in page.get("Namespaces", []):
                name = ns.get("Name")
                if name:
                    namespaces.append(name)
    except Exception as e:  # noqa: BLE001 - non-fatal, degrade to default namespace
        print(f"list_namespaces failed ({e}); falling back to 'default' namespace")
    return namespaces or ["default"]


def _list_users(qs, account_id, namespace):
    """Yield each user in a namespace, tagged with that namespace."""
    paginator = qs.get_paginator("list_users")
    for page in paginator.paginate(AwsAccountId=account_id, Namespace=namespace):
        for user in page.get("UserList", []):
            yield user, namespace


def lambda_handler(event, context):
    """Snapshot the licensed-user roster to S3 as JSON Lines."""
    account_id = context.invoked_function_arn.split(":")[4]
    qs = boto3.client("quicksight", region_name=IDENTITY_REGION)

    now = datetime.now(timezone.utc)
    snapshot_ts = now.isoformat()

    lines = []
    user_count = 0
    for namespace in _list_namespaces(qs, account_id):
        for user, ns in _list_users(qs, account_id, namespace):
            # Users can be created but not yet activated; skip those without an
            # ARN so the roster only reflects real licensed identities.
            if not user.get("Arn"):
                continue
            lines.append(json.dumps({
                "timestamp": snapshot_ts,
                "account_id": account_id,
                "namespace": ns,
                "user_arn": user.get("Arn"),
                "user_name": user.get("UserName", ""),
                "email": user.get("Email", ""),
                "role": user.get("Role", ""),
                "identity_type": user.get("IdentityType", ""),
                "active": user.get("Active", False),
                "principal_id": user.get("PrincipalId", ""),
            }))
            user_count += 1

    if not lines:
        print("No Quick users returned; nothing to write.")
        return {"users": 0}

    body = gzip.compress(("\n".join(lines) + "\n").encode("utf-8"))
    key = (
        f"{ROSTER_PREFIX}/"
        f"year={now:%Y}/month={now:%m}/day={now:%d}/"
        f"roster-{now:%Y%m%dT%H%M%SZ}.json.gz"
    )
    s3.put_object(
        Bucket=DATA_LAKE_BUCKET,
        Key=key,
        Body=body,
        ContentType="application/json",
        ContentEncoding="gzip",
    )
    print(f"Wrote {user_count} users to s3://{DATA_LAKE_BUCKET}/{key}")
    return {"users": user_count, "key": key}
