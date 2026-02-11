#!/bin/bash
#
# Compare coverage between base branch and current PR
# This script compares Jacoco coverage reports and shows the difference
#

set -e

echo "================================================================================"
echo "[COMPARE-COVERAGE] Starting coverage comparison"
echo "[COMPARE-COVERAGE] Timestamp: $(date -u +"%Y-%m-%d %H:%M:%S UTC")"
echo "================================================================================"

BASE_COVERAGE_FILE="base-coverage.csv"
CURRENT_COVERAGE_FILE="build/reports/jacoco/aggregated/jacocoAggregatedReport.csv"

echo "[COMPARE-COVERAGE] Configuration:"
echo "[COMPARE-COVERAGE]   Base coverage file: $BASE_COVERAGE_FILE"
echo "[COMPARE-COVERAGE]   Current coverage file: $CURRENT_COVERAGE_FILE"

# Function to calculate coverage percentage
calculate_coverage() {
  local csv_file=$1
  echo "[COMPARE-COVERAGE] Calculating coverage for: $csv_file" >&2

  if [ ! -f "$csv_file" ]; then
    echo "[COMPARE-COVERAGE]   ERROR: File not found, returning zeros" >&2
    echo "0.0|0.0|0.0|0.0"
    return
  fi

  echo "[COMPARE-COVERAGE]   ✓ File found, parsing CSV data..." >&2

  local inst_missed=$(tail -n +2 "$csv_file" | awk -F',' '{sum+=$4} END {print sum}')
  local inst_covered=$(tail -n +2 "$csv_file" | awk -F',' '{sum+=$5} END {print sum}')
  local branch_missed=$(tail -n +2 "$csv_file" | awk -F',' '{sum+=$6} END {print sum}')
  local branch_covered=$(tail -n +2 "$csv_file" | awk -F',' '{sum+=$7} END {print sum}')
  local line_missed=$(tail -n +2 "$csv_file" | awk -F',' '{sum+=$8} END {print sum}')
  local line_covered=$(tail -n +2 "$csv_file" | awk -F',' '{sum+=$9} END {print sum}')
  local method_missed=$(tail -n +2 "$csv_file" | awk -F',' '{sum+=$12} END {print sum}')
  local method_covered=$(tail -n +2 "$csv_file" | awk -F',' '{sum+=$13} END {print sum}')

  local inst_total=$((inst_missed + inst_covered))
  local branch_total=$((branch_missed + branch_covered))
  local line_total=$((line_missed + line_covered))
  local method_total=$((method_missed + method_covered))

  local inst_pct="0.0"
  local branch_pct="0.0"
  local line_pct="0.0"
  local method_pct="0.0"

  if [ $inst_total -gt 0 ]; then
    inst_pct=$(awk "BEGIN {printf \"%.2f\", (($inst_covered / $inst_total) * 100)}")
  fi

  if [ $branch_total -gt 0 ]; then
    branch_pct=$(awk "BEGIN {printf \"%.2f\", (($branch_covered / $branch_total) * 100)}")
  fi

  if [ $line_total -gt 0 ]; then
    line_pct=$(awk "BEGIN {printf \"%.2f\", (($line_covered / $line_total) * 100)}")
  fi

  if [ $method_total -gt 0 ]; then
    method_pct=$(awk "BEGIN {printf \"%.2f\", (($method_covered / $method_total) * 100)}")
  fi

  echo "[COMPARE-COVERAGE]   Results:" >&2
  echo "[COMPARE-COVERAGE]     Instructions: ${inst_pct}% (${inst_covered}/${inst_total})" >&2
  echo "[COMPARE-COVERAGE]     Branches: ${branch_pct}% (${branch_covered}/${branch_total})" >&2
  echo "[COMPARE-COVERAGE]     Lines: ${line_pct}% (${line_covered}/${line_total})" >&2
  echo "[COMPARE-COVERAGE]     Methods: ${method_pct}% (${method_covered}/${method_total})" >&2

  echo "${inst_pct}|${branch_pct}|${line_pct}|${method_pct}"
}

# Function to format diff with emoji
format_diff() {
  local diff=$1
  local threshold=1.0

  if (( $(echo "$diff >= $threshold" | bc -l) )); then
    echo "🟢 +${diff}%"
  elif (( $(echo "$diff <= -$threshold" | bc -l) )); then
    echo "🔴 ${diff}%"
  else
    echo "➖ ${diff}%"
  fi
}

# Get current coverage
echo "[COMPARE-COVERAGE] --------------------------------------------------"
echo "[COMPARE-COVERAGE] Calculating current PR coverage..."
current_coverage=$(calculate_coverage "$CURRENT_COVERAGE_FILE")
current_inst=$(echo "$current_coverage" | cut -d'|' -f1)
current_branch=$(echo "$current_coverage" | cut -d'|' -f2)
current_line=$(echo "$current_coverage" | cut -d'|' -f3)
current_method=$(echo "$current_coverage" | cut -d'|' -f4)

echo "[COMPARE-COVERAGE] Current PR coverage:"
echo "[COMPARE-COVERAGE]   Instructions: ${current_inst}%"
echo "[COMPARE-COVERAGE]   Branches: ${current_branch}%"
echo "[COMPARE-COVERAGE]   Lines: ${current_line}%"
echo "[COMPARE-COVERAGE]   Methods: ${current_method}%"

# Check if we have base coverage
echo "[COMPARE-COVERAGE] --------------------------------------------------"
echo "[COMPARE-COVERAGE] Checking for base branch coverage..."
echo "[COMPARE-COVERAGE]   Looking for: $BASE_COVERAGE_FILE"

if [ -f "$BASE_COVERAGE_FILE" ]; then
  echo "[COMPARE-COVERAGE]   ✓ Base coverage file found"
  echo "[COMPARE-COVERAGE] Calculating base branch coverage..."
  base_coverage=$(calculate_coverage "$BASE_COVERAGE_FILE")
  base_inst=$(echo "$base_coverage" | cut -d'|' -f1)
  base_branch=$(echo "$base_coverage" | cut -d'|' -f2)
  base_line=$(echo "$base_coverage" | cut -d'|' -f3)
  base_method=$(echo "$base_coverage" | cut -d'|' -f4)

  echo "[COMPARE-COVERAGE] Base branch coverage:"
  echo "[COMPARE-COVERAGE]   Instructions: ${base_inst}%"
  echo "[COMPARE-COVERAGE]   Branches: ${base_branch}%"
  echo "[COMPARE-COVERAGE]   Lines: ${base_line}%"
  echo "[COMPARE-COVERAGE]   Methods: ${base_method}%"

  # Calculate differences
  echo "[COMPARE-COVERAGE] Calculating coverage differences..."
  inst_diff=$(awk "BEGIN {printf \"%.2f\", ($current_inst - $base_inst)}")
  branch_diff=$(awk "BEGIN {printf \"%.2f\", ($current_branch - $base_branch)}")
  line_diff=$(awk "BEGIN {printf \"%.2f\", ($current_line - $base_line)}")
  method_diff=$(awk "BEGIN {printf \"%.2f\", ($current_method - $base_method)}")

  echo "[COMPARE-COVERAGE] Coverage differences (current - base):"
  echo "[COMPARE-COVERAGE]   Instructions: ${inst_diff}%"
  echo "[COMPARE-COVERAGE]   Branches: ${branch_diff}%"
  echo "[COMPARE-COVERAGE]   Lines: ${line_diff}%"
  echo "[COMPARE-COVERAGE]   Methods: ${method_diff}%"

  # Check if any coverage metric decreased beyond threshold (1%)
  echo "[COMPARE-COVERAGE] Checking for coverage decrease (threshold: 1%)..."
  COVERAGE_DECREASED="false"
  THRESHOLD="-1.0"

  if (( $(echo "$inst_diff < $THRESHOLD" | bc -l) )) || \
     (( $(echo "$branch_diff < $THRESHOLD" | bc -l) )) || \
     (( $(echo "$line_diff < $THRESHOLD" | bc -l) )) || \
     (( $(echo "$method_diff < $THRESHOLD" | bc -l) )); then
    COVERAGE_DECREASED="true"
    echo "[COMPARE-COVERAGE]   ⚠️ Coverage decreased beyond threshold detected!"
    echo "[COMPARE-COVERAGE]   Threshold: ${THRESHOLD}%"
  else
    echo "[COMPARE-COVERAGE]   ✓ Coverage within acceptable range"
    if (( $(echo "$inst_diff < 0" | bc -l) )) || \
       (( $(echo "$branch_diff < 0" | bc -l) )) || \
       (( $(echo "$line_diff < 0" | bc -l) )) || \
       (( $(echo "$method_diff < 0" | bc -l) )); then
      echo "[COMPARE-COVERAGE]   ℹ️ Minor decrease detected (within ±1% threshold)"
    fi
  fi

  # Export for use in PR comment and summary
  echo "[COMPARE-COVERAGE] Exporting base coverage to GITHUB_ENV..."
  echo "BASE_INST=$base_inst" >> $GITHUB_ENV
  echo "BASE_BRANCH=$base_branch" >> $GITHUB_ENV
  echo "BASE_LINE=$base_line" >> $GITHUB_ENV
  echo "BASE_METHOD=$base_method" >> $GITHUB_ENV
  echo "INST_DIFF=$inst_diff" >> $GITHUB_ENV
  echo "BRANCH_DIFF=$branch_diff" >> $GITHUB_ENV
  echo "LINE_DIFF=$line_diff" >> $GITHUB_ENV
  echo "METHOD_DIFF=$method_diff" >> $GITHUB_ENV
  echo "HAS_BASE_COVERAGE=true" >> $GITHUB_ENV
  echo "COVERAGE_DECREASED=$COVERAGE_DECREASED" >> $GITHUB_ENV
  echo "[COMPARE-COVERAGE]   ✓ Base coverage variables exported"
else
  echo "[COMPARE-COVERAGE]   ⚠️ Base coverage file not found"
  echo "[COMPARE-COVERAGE]   This is expected for:"
  echo "[COMPARE-COVERAGE]     - First run on this branch"
  echo "[COMPARE-COVERAGE]     - Base branch has no coverage baseline yet"
  echo "[COMPARE-COVERAGE]     - Coverage artifact expired (>30 days)"
  echo "HAS_BASE_COVERAGE=false" >> $GITHUB_ENV
  echo "COVERAGE_DECREASED=false" >> $GITHUB_ENV
fi

# Export current coverage
echo "[COMPARE-COVERAGE] Exporting current coverage to GITHUB_ENV..."
echo "CURRENT_INST=$current_inst" >> $GITHUB_ENV
echo "CURRENT_BRANCH=$current_branch" >> $GITHUB_ENV
echo "CURRENT_LINE=$current_line" >> $GITHUB_ENV
echo "CURRENT_METHOD=$current_method" >> $GITHUB_ENV
echo "[COMPARE-COVERAGE]   ✓ Current coverage variables exported"

echo "================================================================================"
echo "[COMPARE-COVERAGE] Coverage comparison completed successfully"
echo "================================================================================"
