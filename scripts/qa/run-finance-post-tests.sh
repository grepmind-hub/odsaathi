#!/usr/bin/env bash
set -euo pipefail
run_file="$(ls -t /home/abashyaka/.cache/abashyaka/qa-otp-runs/*.env | head -1)"
set -a
source "$run_file"
set +a
cd /mnt/d/abashyaka-hub
node scripts/qa/test-finance-post-authorization.mjs
