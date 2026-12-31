#!/usr/bin/env bash
# Turns the tail of each failed step's log into a GitHub annotation, so failures are readable
# from the Checks tab without downloading logs.
for log in "$RUNNER_TEMP"/qart-logs/*.log; do
  [ -f "$log" ] || continue
  body=$(tail -n 80 "$log" | tail -c 3500)
  body=${body//'%'/'%25'}
  body=${body//$'\r'/'%0D'}
  body=${body//$'\n'/'%0A'}
  echo "::error title=$(basename "$log" .log)::$body"
done
