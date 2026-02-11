#!/bin/bash
#
# Generate Coverage Summary Report for GitHub Actions
# This script parses Jacoco coverage reports and generates a formatted summary
#

set -e

echo "================================================================================"
echo "[GENERATE-SUMMARY] Starting coverage summary generation"
echo "[GENERATE-SUMMARY] Timestamp: $(date -u +"%Y-%m-%d %H:%M:%S UTC")"
echo "================================================================================"

echo "## 📊 Coverage Report Summary" >> $GITHUB_STEP_SUMMARY
echo "" >> $GITHUB_STEP_SUMMARY

# Parse aggregated coverage
AGGREGATED_CSV="build/reports/jacoco/aggregated/jacocoAggregatedReport.csv"
echo "[GENERATE-SUMMARY] Looking for aggregated report at: $AGGREGATED_CSV"

if [ -f "$AGGREGATED_CSV" ]; then
  echo "[GENERATE-SUMMARY]   ✓ Aggregated report found"
  echo "### 🌍 Overall Project Coverage (All Code)" >> $GITHUB_STEP_SUMMARY
  echo "" >> $GITHUB_STEP_SUMMARY

  # Sum all rows except header (first line) using awk
  # CSV format: GROUP,PACKAGE,CLASS,INSTRUCTION_MISSED,INSTRUCTION_COVERED,BRANCH_MISSED,BRANCH_COVERED,LINE_MISSED,LINE_COVERED,COMPLEXITY_MISSED,COMPLEXITY_COVERED,METHOD_MISSED,METHOD_COVERED
  echo "[GENERATE-SUMMARY] Parsing aggregated coverage CSV..."
  inst_missed=$(tail -n +2 "$AGGREGATED_CSV" | awk -F',' '{sum+=$4} END {print sum}')
  inst_covered=$(tail -n +2 "$AGGREGATED_CSV" | awk -F',' '{sum+=$5} END {print sum}')
  branch_missed=$(tail -n +2 "$AGGREGATED_CSV" | awk -F',' '{sum+=$6} END {print sum}')
  branch_covered=$(tail -n +2 "$AGGREGATED_CSV" | awk -F',' '{sum+=$7} END {print sum}')
  line_missed=$(tail -n +2 "$AGGREGATED_CSV" | awk -F',' '{sum+=$8} END {print sum}')
  line_covered=$(tail -n +2 "$AGGREGATED_CSV" | awk -F',' '{sum+=$9} END {print sum}')
  method_missed=$(tail -n +2 "$AGGREGATED_CSV" | awk -F',' '{sum+=$12} END {print sum}')
  method_covered=$(tail -n +2 "$AGGREGATED_CSV" | awk -F',' '{sum+=$13} END {print sum}')

  inst_total=$((inst_missed + inst_covered))
  branch_total=$((branch_missed + branch_covered))
  line_total=$((line_missed + line_covered))
  method_total=$((method_missed + method_covered))

  echo "[GENERATE-SUMMARY] Aggregated totals:"
  echo "[GENERATE-SUMMARY]   Instructions: $inst_covered / $inst_total"
  echo "[GENERATE-SUMMARY]   Branches: $branch_covered / $branch_total"
  echo "[GENERATE-SUMMARY]   Lines: $line_covered / $line_total"
  echo "[GENERATE-SUMMARY]   Methods: $method_covered / $method_total"

  # Calculate percentages with 2 decimal places, rounded up using awk
  if [ $inst_total -gt 0 ]; then
    inst_pct=$(awk "BEGIN {printf \"%.2f\", (($inst_covered / $inst_total) * 100 + 0.005)}")
  else
    inst_pct="0.00"
  fi

  if [ $branch_total -gt 0 ]; then
    branch_pct=$(awk "BEGIN {printf \"%.2f\", (($branch_covered / $branch_total) * 100 + 0.005)}")
  else
    branch_pct="0.00"
  fi

  if [ $line_total -gt 0 ]; then
    line_pct=$(awk "BEGIN {printf \"%.2f\", (($line_covered / $line_total) * 100 + 0.005)}")
  else
    line_pct="0.00"
  fi

  if [ $method_total -gt 0 ]; then
    method_pct=$(awk "BEGIN {printf \"%.2f\", (($method_covered / $method_total) * 100 + 0.005)}")
  else
    method_pct="0.00"
  fi

  echo "[GENERATE-SUMMARY] Aggregated percentages:"
  echo "[GENERATE-SUMMARY]   Instructions: ${inst_pct}%"
  echo "[GENERATE-SUMMARY]   Branches: ${branch_pct}%"
  echo "[GENERATE-SUMMARY]   Lines: ${line_pct}%"
  echo "[GENERATE-SUMMARY]   Methods: ${method_pct}%"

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

  echo "[GENERATE-SUMMARY] Writing overall coverage to step summary..."

  # Check if we have base coverage for comparison
  if [ ! -z "$HAS_BASE_COVERAGE" ] && [ "$HAS_BASE_COVERAGE" = "true" ]; then
    echo "[GENERATE-SUMMARY]   Base coverage available, showing comparison table"
    echo "| Metric | Base | Current | Change | Covered | Total |" >> $GITHUB_STEP_SUMMARY
    echo "|--------|------|---------|--------|---------|-------|" >> $GITHUB_STEP_SUMMARY
    echo "| 📊 Instructions | ${BASE_INST}% | **${inst_pct}%** | $(format_diff $INST_DIFF) | ${inst_covered} | ${inst_total} |" >> $GITHUB_STEP_SUMMARY
    echo "| 🔀 Branches | ${BASE_BRANCH}% | **${branch_pct}%** | $(format_diff $BRANCH_DIFF) | ${branch_covered} | ${branch_total} |" >> $GITHUB_STEP_SUMMARY
    echo "| 📝 Lines | ${BASE_LINE}% | **${line_pct}%** | $(format_diff $LINE_DIFF) | ${line_covered} | ${line_total} |" >> $GITHUB_STEP_SUMMARY
    echo "| 🔧 Methods | ${BASE_METHOD}% | **${method_pct}%** | $(format_diff $METHOD_DIFF) | ${method_covered} | ${method_total} |" >> $GITHUB_STEP_SUMMARY
  else
    echo "[GENERATE-SUMMARY]   No base coverage, showing current coverage only"
    echo "| Metric | Coverage |" >> $GITHUB_STEP_SUMMARY
    echo "|--------|----------|" >> $GITHUB_STEP_SUMMARY
    echo "| 📊 **Instructions** | **${inst_pct}%** (${inst_covered}/${inst_total}) |" >> $GITHUB_STEP_SUMMARY
    echo "| 🔀 **Branches** | **${branch_pct}%** (${branch_covered}/${branch_total}) |" >> $GITHUB_STEP_SUMMARY
    echo "| 📝 **Lines** | **${line_pct}%** (${line_covered}/${line_total}) |" >> $GITHUB_STEP_SUMMARY
    echo "| 🔧 **Methods** | **${method_pct}%** (${method_covered}/${method_total}) |" >> $GITHUB_STEP_SUMMARY
  fi
  echo "" >> $GITHUB_STEP_SUMMARY

  # Debug: Show if coverage is suspiciously low
  echo "[GENERATE-SUMMARY] Validating coverage totals..."
  if [ $inst_total -lt 1000 ]; then
    echo "[GENERATE-SUMMARY]   ⚠️ WARNING: Total instructions ($inst_total) seems unusually low"
    echo "[GENERATE-SUMMARY]   This may indicate aggregation issues"
    echo "> ⚠️ **Note:** Total instructions count (${inst_total}) seems unusually low. This may indicate the aggregated report is not combining all modules correctly." >> $GITHUB_STEP_SUMMARY
    echo "" >> $GITHUB_STEP_SUMMARY
  else
    echo "[GENERATE-SUMMARY]   ✓ Coverage totals look reasonable"
  fi
else
  echo "[GENERATE-SUMMARY]   ⚠️ ERROR: Aggregated report not found"
fi

echo "[GENERATE-SUMMARY] --------------------------------------------------"
echo "[GENERATE-SUMMARY] Starting per-module coverage analysis..."

# Load base module coverage if available
BASE_MODULE_FILE="base-modules-coverage.json"
echo "[GENERATE-SUMMARY] Checking for base module coverage..."
echo "[GENERATE-SUMMARY]   Looking for: $BASE_MODULE_FILE"

if [ -f "$BASE_MODULE_FILE" ]; then
  echo "[GENERATE-SUMMARY]   ✓ Base module coverage found"
  HAS_MODULE_BASELINE="true"
else
  echo "[GENERATE-SUMMARY]   ℹ️ No base module coverage (expected for first PR)"
  HAS_MODULE_BASELINE="false"
fi

echo "### 📦 Per-Module Coverage" >> $GITHUB_STEP_SUMMARY
echo "" >> $GITHUB_STEP_SUMMARY
echo "| Module | Instructions | Branches | Lines | Methods | Classes | Changes |" >> $GITHUB_STEP_SUMMARY
echo "|--------|-------------|----------|-------|---------|---------|---------|" >> $GITHUB_STEP_SUMMARY

# Find all Jacoco CSV reports and parse them
echo "[GENERATE-SUMMARY] Searching for module coverage reports..."
echo "[GENERATE-SUMMARY]   Search pattern: */build/reports/jacoco/*/jacoco*.csv"

# Store all CSV files in a temporary file to avoid subshell issues
temp_csv_list=$(mktemp)
find . -type f -name "jacoco*.csv" -path "*/build/reports/jacoco/*" ! -path "*/aggregated/*" ! -path "*/.ci-scripts/*" ! -path "*/base-coverage-temp/*" | sort > "$temp_csv_list"

csv_count=$(wc -l < "$temp_csv_list")
echo "[GENERATE-SUMMARY] Found $csv_count CSV file(s) to process"

# Create temp file for module table rows
temp_module_table=$(mktemp)
module_count=0

# Process each CSV file
while IFS= read -r csv; do
  echo "[GENERATE-SUMMARY] --------------------------------------------------"
  echo "[GENERATE-SUMMARY] Processing CSV: $csv"

  # Skip empty lines
  if [ -z "$csv" ]; then
    echo "[GENERATE-SUMMARY]   Skipping: empty line"
    continue
  fi

  # Extract module name from path (directory before 'build')
  module=$(echo "$csv" | sed -E 's|^\./([^/]+)/build/.*|\1|' | sed 's|^\.||')

  # Skip if module name is invalid
  if [ -z "$module" ] || [ "$module" = "build" ] || [ "$module" = "." ]; then
    echo "[GENERATE-SUMMARY]   Skipping: invalid module name '$module'"
    continue
  fi

  echo "[GENERATE-SUMMARY]   Module name: $module"

  if [ ! -f "$csv" ]; then
    echo "[GENERATE-SUMMARY]   ERROR: File does not exist (skipping)"
    continue
  fi

  echo "[GENERATE-SUMMARY]   ✓ CSV file exists, parsing..."

  # Use awk to aggregate all data (skip header, sum all rows)
  echo "[GENERATE-SUMMARY]   Aggregating data from all rows..."
  totals=$(tail -n +2 "$csv" | awk -F',' '
    {
      im+=$4; ic+=$5; bm+=$6; bc+=$7; lm+=$8; lc+=$9; mm+=$12; mc+=$13; clm+=$14; clc+=$15
    }
    END {
      print im, ic, bm, bc, lm, lc, mm, mc, clm, clc
    }
  ')

  read inst_missed inst_covered branch_missed branch_covered line_missed line_covered method_missed method_covered class_missed class_covered <<< "$totals"

  inst_total=$((inst_missed + inst_covered))
  branch_total=$((branch_missed + branch_covered))
  line_total=$((line_missed + line_covered))
  method_total=$((method_missed + method_covered))
  class_total=$((class_missed + class_covered))

  echo "[GENERATE-SUMMARY]   Totals: inst=${inst_covered}/${inst_total}, lines=${line_covered}/${line_total}"

  # Skip if no coverage data
  if [ $inst_total -eq 0 ] && [ $line_total -eq 0 ]; then
    echo "[GENERATE-SUMMARY]   Skipping: no coverage data (all totals are 0)"
    continue
  fi

  echo "[GENERATE-SUMMARY]   Calculating percentages..."
  # Calculate percentages with 2 decimal places
  if [ $inst_total -gt 0 ]; then
    inst_pct=$(awk "BEGIN {printf \"%.2f\", (($inst_covered / $inst_total) * 100 + 0.005)}")
  else
    inst_pct="0.00"
  fi

  if [ $branch_total -gt 0 ]; then
    branch_pct=$(awk "BEGIN {printf \"%.2f\", (($branch_covered / $branch_total) * 100 + 0.005)}")
  else
    branch_pct="0.00"
  fi

  if [ $line_total -gt 0 ]; then
    line_pct=$(awk "BEGIN {printf \"%.2f\", (($line_covered / $line_total) * 100 + 0.005)}")
  else
    line_pct="0.00"
  fi

  if [ $method_total -gt 0 ]; then
    method_pct=$(awk "BEGIN {printf \"%.2f\", (($method_covered / $method_total) * 100 + 0.005)}")
  else
    method_pct="0.00"
  fi

  if [ $class_total -gt 0 ]; then
    class_pct=$(awk "BEGIN {printf \"%.2f\", (($class_covered / $class_total) * 100 + 0.005)}")
  else
    class_pct="0.00"
  fi

  # Calculate change if baseline available
  change_column="N/A"
  if [ "$HAS_MODULE_BASELINE" = "true" ]; then
    echo "[GENERATE-SUMMARY]   Checking for baseline coverage of module: $module"
    # Extract baseline coverage for this module using jq if available, otherwise use grep/sed
    if command -v jq &> /dev/null; then
      base_inst_pct=$(jq -r --arg mod "$module" '.[$mod].inst // "N/A"' "$BASE_MODULE_FILE" 2>/dev/null)
    else
      # Fallback to grep/sed if jq is not available
      base_inst_pct=$(grep -oP "\"$module\":\s*\{\s*\"inst\":\s*\K[0-9.]+" "$BASE_MODULE_FILE" 2>/dev/null || echo "N/A")
    fi

    if [ "$base_inst_pct" != "N/A" ] && [ ! -z "$base_inst_pct" ]; then
      echo "[GENERATE-SUMMARY]   Found baseline: ${base_inst_pct}% -> current: ${inst_pct}%"
      inst_diff=$(awk "BEGIN {printf \"%.2f\", ($inst_pct - $base_inst_pct)}")
      threshold=1.0

      # Format diff with emoji
      if (( $(echo "$inst_diff >= $threshold" | bc -l) )); then
        change_column="🟢 +${inst_diff}%"
      elif (( $(echo "$inst_diff <= -$threshold" | bc -l) )); then
        change_column="🔴 ${inst_diff}%"
      else
        if (( $(echo "$inst_diff >= 0" | bc -l) )); then
          change_column="➖ +${inst_diff}%"
        else
          change_column="➖ ${inst_diff}%"
        fi
      fi
      echo "[GENERATE-SUMMARY]   Change: $change_column"
    else
      echo "[GENERATE-SUMMARY]   No baseline found for this module"
    fi
  fi

  # Write to temp file instead of directly to summary
  echo "| $module | ${inst_pct}% | ${branch_pct}% | ${line_pct}% | ${method_pct}% | ${class_pct}% | ${change_column} |" >> "$temp_module_table"
  module_count=$((module_count + 1))
  echo "[GENERATE-SUMMARY]   ✓ Added to report: ${inst_pct}% coverage, change: ${change_column}"
done < "$temp_csv_list"

# Now append all module rows to the summary
if [ $module_count -gt 0 ]; then
  cat "$temp_module_table" >> $GITHUB_STEP_SUMMARY
fi

# Clean up temp files
rm -f "$temp_csv_list" "$temp_module_table"

echo "[GENERATE-SUMMARY] --------------------------------------------------"
echo "[GENERATE-SUMMARY] Module processing completed: $module_count module(s) found"

# Add message if no modules found
if [ $module_count -eq 0 ]; then
  echo "[GENERATE-SUMMARY]   ⚠️ WARNING: No module coverage data found!"
  echo "[GENERATE-SUMMARY]   Possible causes:"
  echo "[GENERATE-SUMMARY]     - Coverage reports were not generated"
  echo "[GENERATE-SUMMARY]     - Reports are in an unexpected location"
  echo "[GENERATE-SUMMARY]     - Gradle coverage task failed"
  echo "| ⚠️ No module coverage data found | - | - | - | - | - | - |" >> $GITHUB_STEP_SUMMARY
fi

echo "" >> $GITHUB_STEP_SUMMARY

# Add Changed Files Coverage section
echo "[GENERATE-SUMMARY] --------------------------------------------------"
echo "[GENERATE-SUMMARY] Adding changed files coverage section..."

echo "### 🔍 Coverage of Changed Files (This PR)" >> $GITHUB_STEP_SUMMARY
echo "" >> $GITHUB_STEP_SUMMARY

if [ ! -z "$HAS_CHANGED_FILES" ] && [ "$HAS_CHANGED_FILES" = "true" ] && [ -f "$CHANGED_FILES_COVERAGE_DATA" ]; then
  echo "[GENERATE-SUMMARY]   Found changed files coverage data"

  # Check if file has any content
  if [ -s "$CHANGED_FILES_COVERAGE_DATA" ]; then
    echo "| Module | File | Instructions | Branches | Lines | Methods |" >> $GITHUB_STEP_SUMMARY
    echo "|--------|------|--------------|----------|-------|---------|" >> $GITHUB_STEP_SUMMARY

    # Read and format each line from the coverage data
    changed_count=0
    while IFS='|' read -r module class inst_pct branch_pct line_pct method_pct filepath; do
      # Determine color indicator based on instruction coverage
      if [ "$inst_pct" = "N/A" ]; then
        indicator="⚪"
        display_inst="N/A"
      else
        inst_val=$(echo "$inst_pct" | awk '{print int($1)}')
        if [ $inst_val -ge 80 ]; then
          indicator="🟢"
        elif [ $inst_val -ge 60 ]; then
          indicator="🟡"
        elif [ $inst_val -ge 40 ]; then
          indicator="🟠"
        else
          indicator="🔴"
        fi
        display_inst="${inst_pct}%"
      fi

      # Format branch percentage
      if [ "$branch_pct" = "N/A" ]; then
        display_branch="N/A"
      else
        display_branch="${branch_pct}%"
      fi

      echo "| ${indicator} **${module}** | \`${class}.kt\` | ${display_inst} | ${display_branch} | ${line_pct}% | ${method_pct}% |" >> $GITHUB_STEP_SUMMARY
      changed_count=$((changed_count + 1))
    done < "$CHANGED_FILES_COVERAGE_DATA"

    echo "" >> $GITHUB_STEP_SUMMARY
    echo "[GENERATE-SUMMARY]   Added $changed_count changed file(s) to report"
  else
    echo "[GENERATE-SUMMARY]   Changed files data file is empty"
    echo "> No Kotlin source files were modified in this PR, or coverage data is not available." >> $GITHUB_STEP_SUMMARY
    echo "" >> $GITHUB_STEP_SUMMARY
  fi
else
  echo "[GENERATE-SUMMARY]   No changed files data available"
  echo "> No Kotlin source files were modified in this PR, or coverage data is not available." >> $GITHUB_STEP_SUMMARY
  echo "" >> $GITHUB_STEP_SUMMARY
fi

echo "" >> $GITHUB_STEP_SUMMARY

echo "<details>" >> $GITHUB_STEP_SUMMARY
echo "<summary>📖 Coverage Metrics Explained & Detailed Reports</summary>" >> $GITHUB_STEP_SUMMARY
echo "" >> $GITHUB_STEP_SUMMARY
echo "### Coverage Metrics" >> $GITHUB_STEP_SUMMARY
echo "" >> $GITHUB_STEP_SUMMARY
echo "- **Instructions**: Individual bytecode instructions (most accurate)" >> $GITHUB_STEP_SUMMARY
echo "- **Branches**: Decision points (if/else, switch, loops)" >> $GITHUB_STEP_SUMMARY
echo "- **Lines**: Source code lines executed" >> $GITHUB_STEP_SUMMARY
echo "- **Methods**: Functions/methods with at least one instruction executed" >> $GITHUB_STEP_SUMMARY
echo "- **Classes**: Classes with at least one method executed" >> $GITHUB_STEP_SUMMARY
echo "" >> $GITHUB_STEP_SUMMARY
echo "**Coverage Levels:** 🟢 ≥80% | 🟡 ≥60% | 🟠 ≥40% | 🔴 <40% | ⚪ No coverage data" >> $GITHUB_STEP_SUMMARY
echo "" >> $GITHUB_STEP_SUMMARY
echo "**Coverage Change Indicators:** 🟢 +X% (≥1% improvement) | 🔴 -X% (≥1% decrease) | ➖ ±X% (<1% change)" >> $GITHUB_STEP_SUMMARY
echo "" >> $GITHUB_STEP_SUMMARY
echo "### 📁 Detailed Reports" >> $GITHUB_STEP_SUMMARY
echo "" >> $GITHUB_STEP_SUMMARY
echo "- 📊 Aggregated HTML Report: \`build/reports/jacoco/aggregated/html/index.html\`" >> $GITHUB_STEP_SUMMARY
echo "- 📦 Per-Module Reports: \`*/build/reports/jacoco/*/html/index.html\`" >> $GITHUB_STEP_SUMMARY
echo "- 📈 CSV Data: \`*/build/reports/jacoco/*/*.csv\`" >> $GITHUB_STEP_SUMMARY
echo "" >> $GITHUB_STEP_SUMMARY
echo "</details>" >> $GITHUB_STEP_SUMMARY

echo "================================================================================"
echo "[GENERATE-SUMMARY] Coverage summary generation completed successfully"
echo "================================================================================"
