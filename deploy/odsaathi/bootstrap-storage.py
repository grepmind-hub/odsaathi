"""Provision private buckets and an API-only MinIO account via private stdin."""
import json
from pathlib import Path
import subprocess

env = dict(line.split('=', 1) for line in Path('/opt/odsaathi/secrets/deployment.env').read_text().splitlines() if '=' in line)
policy = {'Version':'2012-10-17','Statement':[
    {'Effect':'Allow','Action':['s3:GetBucketLocation','s3:ListBucket','s3:ListBucketMultipartUploads'],
     'Resource':['arn:aws:s3:::odsaathi-media','arn:aws:s3:::odsaathi-private-billing']},
    {'Effect':'Allow','Action':['s3:GetObject','s3:PutObject','s3:DeleteObject','s3:AbortMultipartUpload','s3:ListMultipartUploadParts'],
     'Resource':['arn:aws:s3:::odsaathi-media/*','arn:aws:s3:::odsaathi-private-billing/*']} ]}
key, secret = env['S3_APP_ACCESS_KEY'], env['S3_APP_SECRET_KEY']
assert all(c in '0123456789abcdef' for c in key + secret)
script = """set -eu
umask 077
export MC_CONFIG_DIR=$(mktemp -d)
trap 'rm -rf "$MC_CONFIG_DIR"' EXIT
export MC_HOST_bootstrap="http://$MINIO_ROOT_USER:$MINIO_ROOT_PASSWORD@127.0.0.1:9000"
mc mb --ignore-existing bootstrap/odsaathi-media >/dev/null
mc mb --ignore-existing bootstrap/odsaathi-private-billing >/dev/null
cat > "$MC_CONFIG_DIR/api-policy.json" <<'POLICY'
""" + json.dumps(policy) + "\nPOLICY\n" + f"""
mc admin policy create bootstrap odsaathi-api-storage "$MC_CONFIG_DIR/api-policy.json" >/dev/null
mc admin user add bootstrap '{key}' '{secret}' >/dev/null
mc admin policy attach bootstrap odsaathi-api-storage --user '{key}' >/dev/null
export MC_HOST_verify='http://{key}:{secret}@127.0.0.1:9000'
mc stat verify/odsaathi-media >/dev/null
mc stat verify/odsaathi-private-billing >/dev/null
mc anonymous get bootstrap/odsaathi-media
mc anonymous get bootstrap/odsaathi-private-billing
"""
result = subprocess.run(['docker','exec','-i','odsaathi-minio','/bin/sh','-s'],
                        input=script.encode(), stdout=subprocess.PIPE, stderr=subprocess.PIPE)
if result.returncode:
    raise RuntimeError('Private MinIO provisioning/check failed; inspect locally with credential redaction')
print(result.stdout.decode())
print('Two private buckets ready; restricted API account can access both; no root credentials in API')
