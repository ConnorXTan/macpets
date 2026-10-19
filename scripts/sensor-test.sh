#!/bin/zsh
# Grading a sensor test someone saved from Settings → Account → Help (a
# .lstrace): the recording goes through the same petting rules the app
# uses, and each step prints with how much of it the pet was petted.
#
#   scripts/sensor-test.sh "Mac Pets sensor test Mac14,2 2026-10-20.lstrace"
#
# See docs/DEVICE_TESTING.md for what the steps are and what to look for.
set -euo pipefail

if [[ $# -ne 1 || ! -f $1 ]]; then
  echo "usage: scripts/sensor-test.sh <recording.lstrace>" >&2
  exit 2
fi
trace=${1:A}
cd "${0:A:h}/.."
MACPETS_TRACE=$trace swift test --filter SensorTestTests/testATestersRecording 2>&1 \
  | sed -n -E '/^Sensor test: /,/(updates a second|Too dark)/p'
