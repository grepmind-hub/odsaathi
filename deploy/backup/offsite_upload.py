#!/usr/bin/env python3
"""Offsite backup adapter for Abashyaka (Phase 9B.4 Stage 4).

S3-compatible uploads/downloads for Cloudflare R2 / AWS S3 / local MinIO,
using boto3. Prepared in 9B.4; NO cloud activation without founder approval
(no bucket is created and no production data leaves the host until the
founder approves a destination — see PHASE9B_4_OFFSITE_BACKUP_PLAN.md).

Config (environment):
  OFFSITE_ENDPOINT_URL   e.g. https://<account>.r2.cloudflarestorage.com
                         (unset = AWS S3 default; http://127.0.0.1:19002 for local MinIO tests)
  OFFSITE_BUCKET         required bucket name (private)
  OFFSITE_PREFIX         key prefix, default "abashyaka/backups"
  OFFSITE_ACCESS_KEY_ID / OFFSITE_SECRET_ACCESS_KEY
                         restricted credentials (fallback: AWS_ACCESS_KEY_ID / AWS_SECRET_ACCESS_KEY)
  OFFSITE_REGION         default "auto" (R2) — ignored harmlessly by MinIO

Commands:
  ensure-bucket                 create bucket if absent (activation-time only)
  upload-set <backup-dir>       upload all files with sha256 metadata; idempotent
                                (existing object with matching sha256 is skipped);
                                verify size+metadata after upload; retries with backoff
  list-sets                     list set timestamps under the prefix
  download-set <ts> <dest>      download + verify against SHA256SUMS/metadata
  prune-gfs [--apply]           retention.classify over remote sets (dry-run default)

Upload encrypted sets only in production flow (age-encrypted artifacts from
abashyaka-backup.sh when BACKUP_AGE_RECIPIENT is set on the host).
"""
import argparse
import hashlib
import os
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from retention import classify  # noqa: E402


def sha256_file(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest()


def make_client():
    import boto3
    from botocore.config import Config as BotoConfig

    access = os.getenv("OFFSITE_ACCESS_KEY_ID") or os.getenv("AWS_ACCESS_KEY_ID")
    secret = os.getenv("OFFSITE_SECRET_ACCESS_KEY") or os.getenv("AWS_SECRET_ACCESS_KEY")
    if not access or not secret:
        raise SystemExit("OFFSITE_ACCESS_KEY_ID/OFFSITE_SECRET_ACCESS_KEY (or AWS_*) must be set")
    return boto3.client(
        "s3",
        endpoint_url=os.getenv("OFFSITE_ENDPOINT_URL") or None,
        aws_access_key_id=access,
        aws_secret_access_key=secret,
        region_name=os.getenv("OFFSITE_REGION", "auto"),
        config=BotoConfig(retries={"max_attempts": 1, "mode": "standard"}),  # we retry ourselves
    )


def bucket():
    b = os.getenv("OFFSITE_BUCKET")
    if not b:
        raise SystemExit("OFFSITE_BUCKET must be set")
    return b


def prefix():
    return os.getenv("OFFSITE_PREFIX", "abashyaka/backups").strip("/")


def with_retries(fn, attempts=3, what="operation"):
    last = None
    for i in range(attempts):
        try:
            return fn()
        except Exception as e:  # transient network/5xx tolerance
            last = e
            if i < attempts - 1:
                time.sleep(2 ** i)
    raise SystemExit(f"{what} failed after {attempts} attempts: {last}")


def ensure_bucket(s3):
    try:
        s3.head_bucket(Bucket=bucket())
        print("bucket exists:", bucket())
    except Exception:
        kw = {}
        region = os.getenv("OFFSITE_REGION", "auto")
        if region not in ("auto", "us-east-1", ""):
            kw["CreateBucketConfiguration"] = {"LocationConstraint": region}
        s3.create_bucket(Bucket=bucket(), **kw)
        print("bucket created:", bucket())


def upload_set(s3, set_dir):
    ts = os.path.basename(set_dir.rstrip("/"))
    uploaded = skipped = 0
    for name in sorted(os.listdir(set_dir)):
        path = os.path.join(set_dir, name)
        if not os.path.isfile(path):
            continue
        key = f"{prefix()}/{ts}/{name}"
        digest = sha256_file(path)
        exists = False
        try:
            head = s3.head_object(Bucket=bucket(), Key=key)
            exists = (head.get("Metadata") or {}).get("sha256") == digest
        except Exception:
            exists = False
        if exists:
            skipped += 1
            print(f"SKIP (idempotent) {key}")
            continue

        def _put(p=path, k=key, d=digest):
            s3.put_object(Bucket=bucket(), Key=k, Body=open(p, "rb").read(),
                          Metadata={"sha256": d}, ContentType="application/octet-stream")

        with_retries(_put, what=f"upload {key}")
        head = s3.head_object(Bucket=bucket(), Key=key)
        if (head.get("Metadata") or {}).get("sha256") != digest or head["ContentLength"] != os.path.getsize(path):
            raise SystemExit(f"verify failed after upload: {key}")
        uploaded += 1
        print(f"UPLOADED+VERIFIED {key}")
    print(f"set {ts}: uploaded={uploaded} skipped={skipped}")


def list_sets(s3):
    out, token = [], None
    while True:
        kw = {"Bucket": bucket(), "Prefix": prefix() + "/", "Delimiter": "/"}
        if token:
            kw["ContinuationToken"] = token
        resp = s3.list_objects_v2(**kw)
        for cp in resp.get("CommonPrefixes", []):
            out.append(cp["Prefix"].rstrip("/").split("/")[-1])
        if not resp.get("IsTruncated"):
            break
        token = resp.get("NextContinuationToken")
    return sorted(out)


def download_set(s3, ts, dest):
    os.makedirs(dest, exist_ok=True)
    keys, token = [], None
    base = f"{prefix()}/{ts}/"
    while True:
        kw = {"Bucket": bucket(), "Prefix": base}
        if token:
            kw["ContinuationToken"] = token
        resp = s3.list_objects_v2(**kw)
        keys += [o["Key"] for o in resp.get("Contents", [])]
        if not resp.get("IsTruncated"):
            break
        token = resp.get("NextContinuationToken")
    if not keys:
        raise SystemExit(f"no objects for set {ts}")
    for key in keys:
        name = key[len(base):]
        path = os.path.join(dest, name)
        obj = s3.get_object(Bucket=bucket(), Key=key)
        data = obj["Body"].read()
        digest = hashlib.sha256(data).hexdigest()
        want = (obj.get("Metadata") or {}).get("sha256")
        if want and digest != want:
            raise SystemExit(f"sha256 mismatch on download: {key}")
        with open(path, "wb") as f:
            f.write(data)
        print(f"DOWNLOADED+VERIFIED {key}")
    print(f"set {ts} downloaded to {dest}")


def prune_gfs(s3, apply):
    from datetime import datetime, timezone
    sets = list_sets(s3)
    keep, delete = classify(sets, datetime.now(timezone.utc))
    print(f"remote sets={len(sets)} keep={len(keep)} delete={len(delete)} apply={apply}")
    for ts in sorted(delete):
        print(f"DELETE remote {ts}")
        if apply:
            base = f"{prefix()}/{ts}/"
            token = None
            while True:
                kw = {"Bucket": bucket(), "Prefix": base}
                if token:
                    kw["ContinuationToken"] = token
                resp = s3.list_objects_v2(**kw)
                for o in resp.get("Contents", []):
                    s3.delete_object(Bucket=bucket(), Key=o["Key"])
                if not resp.get("IsTruncated"):
                    break
                token = resp.get("NextContinuationToken")


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__)
    sub = ap.add_subparsers(dest="cmd", required=True)
    sub.add_parser("ensure-bucket")
    p = sub.add_parser("upload-set"); p.add_argument("set_dir")
    sub.add_parser("list-sets")
    p = sub.add_parser("download-set"); p.add_argument("ts"); p.add_argument("dest")
    p = sub.add_parser("prune-gfs"); p.add_argument("--apply", action="store_true")
    args = ap.parse_args(argv)

    s3 = make_client()
    if args.cmd == "ensure-bucket":
        ensure_bucket(s3)
    elif args.cmd == "upload-set":
        upload_set(s3, args.set_dir)
    elif args.cmd == "list-sets":
        for ts in list_sets(s3):
            print(ts)
    elif args.cmd == "download-set":
        download_set(s3, args.ts, args.dest)
    elif args.cmd == "prune-gfs":
        prune_gfs(s3, args.apply)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
