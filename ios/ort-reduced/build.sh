#!/bin/bash
set -euo pipefail
script_dir="$(cd "$(dirname "$0")" && pwd)"
exec "${ORT_REDUCED_PYTHON:-python3}" "${script_dir}/build.py" "$@"
