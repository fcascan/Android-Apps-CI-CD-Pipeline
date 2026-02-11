#!/bin/bash
#
# Analyze coverage for changed files in the PR
# This script extracts coverage information for files modified in the current PR
#

set -e

echo "================================================================================"
echo "[CHANGED-FILES] Starting changed files coverage analysis"
echo "[CHANGED-FILES] Timestamp: $(date -u +"%Y-%m-%d %H:%M:%S UTC")"
echo "================================================================================"

# Only run for pull requests
if [ "$GITHUB_EVENT_NAME" != "pull_request" ]; then
  echo "[CHANGED-FILES] Not a pull request, skipping changed files analysis"
  exit 0
fi

# Get the list of changed .kt files (excluding test files)
echo "[CHANGED-FILES] Fetching list of changed files..."
echo "[CHANGED-FILES]   Base ref: $GITHUB_BASE_REF"
echo "[CHANGED-FILES]   Head ref: $GITHUB_HEAD_REF"

# Fetch the base branch to ensure we have it
git fetch origin "$GITHUB_BASE_REF" --depth=1 || true

# Get changed .kt files in src/main (exclude test files)
CHANGED_FILES=$(git diff --name-only "origin/$GITHUB_BASE_REF"...HEAD | grep "\.kt$" | grep "src/main" || echo "")

if [ -z "$CHANGED_FILES" ]; then
  echo "[CHANGED-FILES] No Kotlin source files changed in this PR"
  echo "CHANGED_FILES_COUNT=0" >> $GITHUB_ENV
  echo "HAS_CHANGED_FILES=false" >> $GITHUB_ENV
  exit 0
fi

echo "[CHANGED-FILES] Found changed Kotlin files:"
echo "$CHANGED_FILES" | while read -r file; do
  echo "[CHANGED-FILES]   - $file"
done

CHANGED_FILES_COUNT=$(echo "$CHANGED_FILES" | wc -l)
echo "[CHANGED-FILES] Total changed files: $CHANGED_FILES_COUNT"

# Export for later use
echo "CHANGED_FILES_COUNT=$CHANGED_FILES_COUNT" >> $GITHUB_ENV
echo "HAS_CHANGED_FILES=true" >> $GITHUB_ENV

# Create a temporary file to store changed files coverage data
CHANGED_FILES_COVERAGE=$(mktemp)
echo "[CHANGED-FILES] Temporary coverage file: $CHANGED_FILES_COVERAGE"

echo "[CHANGED-FILES] --------------------------------------------------"
echo "[CHANGED-FILES] Analyzing coverage for each changed file..."

# Process each changed file
echo "$CHANGED_FILES" | while read -r file; do
  if [ -z "$file" ]; then
    continue
  fi

  echo "[CHANGED-FILES]   Processing: $file"

  # Extract module name and package/class info from file path
  # Path format: module/src/main/kotlin/com/package/ClassName.kt or module/src/main/java/com/package/ClassName.kt

  # Get module name (first directory)
  module=$(echo "$file" | cut -d'/' -f1)

  # Get the package path (everything between src/main/kotlin or java and the filename)
  if echo "$file" | grep -q "src/main/kotlin/"; then
    package_path=$(echo "$file" | sed 's|.*/src/main/kotlin/||' | sed 's|/[^/]*\.kt$||')
  elif echo "$file" | grep -q "src/main/java/"; then
    package_path=$(echo "$file" | sed 's|.*/src/main/java/||' | sed 's|/[^/]*\.kt$||')
  else
    echo "[CHANGED-FILES]     Skipping: not in src/main/kotlin or src/main/java"
    continue
  fi

  # Convert path to package notation
  package=$(echo "$package_path" | tr '/' '.')

  # Get class name (filename without extension)
  class=$(basename "$file" .kt)

  echo "[CHANGED-FILES]     Module: $module"
  echo "[CHANGED-FILES]     Package: $package"
  echo "[CHANGED-FILES]     Class: $class"

  # Find the corresponding Jacoco CSV file for this module
  module_csv=$(find "$module/build/reports/jacoco" -name "jacoco*.csv" -type f ! -path "*/aggregated/*" 2>/dev/null | head -1)

  if [ -z "$module_csv" ] || [ ! -f "$module_csv" ]; then
    echo "[CHANGED-FILES]     ⚠️ No coverage report found for module: $module"
    # Add to output with N/A values
    echo "$module|$class|N/A|N/A|N/A|N/A|$file" >> "$CHANGED_FILES_COVERAGE"
    continue
  fi

  echo "[CHANGED-FILES]     Coverage report: $module_csv"

  # Search for the class in the CSV file
  # CSV format: GROUP,PACKAGE,CLASS,INSTRUCTION_MISSED,INSTRUCTION_COVERED,BRANCH_MISSED,BRANCH_COVERED,LINE_MISSED,LINE_COVERED,...
  class_coverage=$(grep ",$package,$class," "$module_csv" 2>/dev/null || echo "")

  if [ -z "$class_coverage" ]; then
    # Try without package (some reports use different formats)
    class_coverage=$(grep ",$class," "$module_csv" 2>/dev/null | head -1 || echo "")
  fi

  if [ -z "$class_coverage" ]; then
    echo "[CHANGED-FILES]     ⚠️ Class not found in coverage report (might be new file)"
    # Add to output with 0% coverage (new file with no tests)
    echo "$module|$class|0.00|0.00|0.00|0.00|$file" >> "$CHANGED_FILES_COVERAGE"
    continue
  fi

  # Extract coverage metrics
  inst_missed=$(echo "$class_coverage" | cut -d',' -f4)
  inst_covered=$(echo "$class_coverage" | cut -d',' -f5)
  branch_missed=$(echo "$class_coverage" | cut -d',' -f6)
  branch_covered=$(echo "$class_coverage" | cut -d',' -f7)
  line_missed=$(echo "$class_coverage" | cut -d',' -f8)
  line_covered=$(echo "$class_coverage" | cut -d',' -f9)
  method_missed=$(echo "$class_coverage" | cut -d',' -f12)
  method_covered=$(echo "$class_coverage" | cut -d',' -f13)

  # Calculate percentages
  inst_total=$((inst_missed + inst_covered))
  branch_total=$((branch_missed + branch_covered))
  line_total=$((line_missed + line_covered))
  method_total=$((method_missed + method_covered))

  if [ $inst_total -gt 0 ]; then
    inst_pct=$(awk "BEGIN {printf \"%.2f\", (($inst_covered / $inst_total) * 100)}")
  else
    inst_pct="0.00"
  fi

  if [ $branch_total -gt 0 ]; then
    branch_pct=$(awk "BEGIN {printf \"%.2f\", (($branch_covered / $branch_total) * 100)}")
  else
    branch_pct="N/A"
  fi

  if [ $line_total -gt 0 ]; then
    line_pct=$(awk "BEGIN {printf \"%.2f\", (($line_covered / $line_total) * 100)}")
  else
    line_pct="0.00"
  fi

  if [ $method_total -gt 0 ]; then
    method_pct=$(awk "BEGIN {printf \"%.2f\", (($method_covered / $method_total) * 100)}")
  else
    method_pct="0.00"
  fi

  echo "[CHANGED-FILES]     Coverage: Inst=${inst_pct}%, Lines=${line_pct}%, Methods=${method_pct}%"

  # Store the results
  echo "$module|$class|$inst_pct|$branch_pct|$line_pct|$method_pct|$file" >> "$CHANGED_FILES_COVERAGE"
done

# Check if we have any coverage data
if [ ! -f "$CHANGED_FILES_COVERAGE" ] || [ ! -s "$CHANGED_FILES_COVERAGE" ]; then
  echo "[CHANGED-FILES] No coverage data collected"
  rm -f "$CHANGED_FILES_COVERAGE"
  exit 0
fi

# Sort by module and class name
sort "$CHANGED_FILES_COVERAGE" -t'|' -k1,1 -k2,2 -o "$CHANGED_FILES_COVERAGE"

echo "[CHANGED-FILES] --------------------------------------------------"
echo "[CHANGED-FILES] Coverage data collected for $(wc -l < "$CHANGED_FILES_COVERAGE") file(s)"

# Export the file path for use in other scripts
echo "CHANGED_FILES_COVERAGE_DATA=$CHANGED_FILES_COVERAGE" >> $GITHUB_ENV

echo "================================================================================"
echo "[CHANGED-FILES] Changed files coverage analysis completed successfully"
echo "================================================================================"
