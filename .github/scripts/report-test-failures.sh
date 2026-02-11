n #!/bin/bash

echo "================================================================================"
echo "[TEST-REPORT] Analyzing test failures"
echo "[TEST-REPORT] Timestamp: $(date -u '+%Y-%m-%d %H:%M:%S') UTC"
echo "================================================================================"

# Find all test result XML files
TEST_RESULT_FILES=$(find . -type f -name "TEST-*.xml" -path "*/build/test-results/*" ! -path "*/.ci-scripts/*" 2>/dev/null)

if [ -z "$TEST_RESULT_FILES" ]; then
  echo "[TEST-REPORT] ℹ️ No test result files found"
  exit 0
fi

echo "[TEST-REPORT] Found test result files:"
echo "$TEST_RESULT_FILES" | while read -r file; do
  echo "[TEST-REPORT]   - $file"
done

# Initialize counters
TOTAL_FAILURES=0
TOTAL_ERRORS=0
TOTAL_SKIPPED=0
TOTAL_TESTS=0

# Create summary header
echo "" >> $GITHUB_STEP_SUMMARY
echo "---" >> $GITHUB_STEP_SUMMARY
echo "" >> $GITHUB_STEP_SUMMARY
echo "## ❌ Test Failures Report" >> $GITHUB_STEP_SUMMARY
echo "" >> $GITHUB_STEP_SUMMARY

# Create a temporary file to track if failures were found
TEMP_FAILURES_FILE=$(mktemp)
echo "false" > "$TEMP_FAILURES_FILE"

# Create a temporary file to store module details
TEMP_MODULE_DETAILS=$(mktemp)

# Process each test result file
while IFS= read -r xml_file; do
  [ -z "$xml_file" ] && continue

  echo "[TEST-REPORT] Processing: $xml_file"

  # Extract module name
  MODULE_NAME=$(echo "$xml_file" | sed -E 's|^\./([^/]+)/build/.*|\1|' | sed 's|^\.||')

  # Parse XML for test results
  FAILURES=$(grep -o 'failures="[0-9]*"' "$xml_file" | head -1 | grep -o '[0-9]*' || echo "0")
  ERRORS=$(grep -o 'errors="[0-9]*"' "$xml_file" | head -1 | grep -o '[0-9]*' || echo "0")
  SKIPPED=$(grep -o 'skipped="[0-9]*"' "$xml_file" | head -1 | grep -o '[0-9]*' || echo "0")
  TESTS=$(grep -o 'tests="[0-9]*"' "$xml_file" | head -1 | grep -o '[0-9]*' || echo "0")

  echo "[TEST-REPORT]   Module: $MODULE_NAME | Tests: $TESTS | Failures: $FAILURES | Errors: $ERRORS | Skipped: $SKIPPED"

  TOTAL_FAILURES=$((TOTAL_FAILURES + FAILURES))
  TOTAL_ERRORS=$((TOTAL_ERRORS + ERRORS))
  TOTAL_SKIPPED=$((TOTAL_SKIPPED + SKIPPED))
  TOTAL_TESTS=$((TOTAL_TESTS + TESTS))

  # If there are failures or errors, store details for later
  if [ "$FAILURES" -gt 0 ] || [ "$ERRORS" -gt 0 ]; then
    echo "true" > "$TEMP_FAILURES_FILE"

    echo "[TEST-REPORT] ❌ Failures found in module: $MODULE_NAME"
    echo "[TEST-REPORT]   Failures: $FAILURES, Errors: $ERRORS, Tests: $TESTS"

    # Store module summary
    echo "MODULE_START:$MODULE_NAME:$FAILURES:$ERRORS:$TESTS" >> "$TEMP_MODULE_DETAILS"

    # Extract failed test cases and store them
    awk '
      /<testcase/ {
        in_testcase=1
        testcase=$0
        failure=""
        error=""
      }
      in_testcase && /<failure/ {
        failure=$0
        # Continue reading until we find the closing tag
        while (!match($0, /<\/failure>/)) {
          getline
          failure = failure "\n" $0
        }
      }
      in_testcase && /<error/ {
        error=$0
        while (!match($0, /<\/error>/)) {
          getline
          error = error "\n" $0
        }
      }
      /<\/testcase>/ {
        if (failure != "" || error != "") {
          # Extract test name and class
          match(testcase, /name="([^"]*)"/, name_arr)
          match(testcase, /classname="([^"]*)"/, class_arr)

          test_name = name_arr[1]
          class_name = class_arr[1]

          print "##### ❌ `" class_name "." test_name "`"
          print ""

          if (failure != "") {
            # Extract failure message
            match(failure, /message="([^"]*)"/, msg_arr)
            failure_msg = msg_arr[1]

            print "**Failure:** " failure_msg
            print ""

            # Extract failure details (the content between tags)
            match(failure, />([^<]*)/, content_arr)
            if (content_arr[1] != "") {
              print "```"
              print content_arr[1]
              print "```"
              print ""
            }
          }

          if (error != "") {
            match(error, /message="([^"]*)"/, msg_arr)
            error_msg = msg_arr[1]

            print "**Error:** " error_msg
            print ""

            match(error, />([^<]*)/, content_arr)
            if (content_arr[1] != "") {
              print "```"
              print content_arr[1]
              print "```"
              print ""
            }
          }
        }
        in_testcase=0
      }
    ' "$xml_file" >> "$TEMP_MODULE_DETAILS"

    # Find and link to HTML report
    HTML_REPORT=$(echo "$xml_file" | sed 's|/test-results/.*|/reports/tests/|')
    if [ -d "$HTML_REPORT" ]; then
      # Find the variant-specific report directory
      VARIANT_REPORT=$(find "$HTML_REPORT" -type f -name "index.html" | head -1)
      if [ -n "$VARIANT_REPORT" ]; then
        RELATIVE_PATH=$(echo "$VARIANT_REPORT" | sed 's|^\./||')
        echo "[TEST-REPORT]   HTML report available at: $RELATIVE_PATH"
        echo "HTML_REPORT:$RELATIVE_PATH" >> "$TEMP_MODULE_DETAILS"
      fi
    fi

    echo "MODULE_END" >> "$TEMP_MODULE_DETAILS"
  fi
done <<< "$TEST_RESULT_FILES"

# Read the failures flag from temp file
FAILURES_FOUND=$(cat "$TEMP_FAILURES_FILE")

echo "[TEST-REPORT] --------------------------------------------------"
echo "[TEST-REPORT] Total statistics:"
echo "[TEST-REPORT]   Total Tests: $TOTAL_TESTS"
echo "[TEST-REPORT]   Total Failures: $TOTAL_FAILURES"
echo "[TEST-REPORT]   Total Errors: $TOTAL_ERRORS"
echo "[TEST-REPORT]   Total Skipped: $TOTAL_SKIPPED"
echo "[TEST-REPORT] --------------------------------------------------"

# Add overall summary based on actual failures
if [ "$FAILURES_FOUND" = "true" ] && [ $((TOTAL_FAILURES + TOTAL_ERRORS)) -gt 0 ]; then
  # 1. Overall Test Results (first)
  echo "" >> $GITHUB_STEP_SUMMARY
  echo "### 📈 Overall Test Results" >> $GITHUB_STEP_SUMMARY
  echo "" >> $GITHUB_STEP_SUMMARY
  echo "| Metric | Count |" >> $GITHUB_STEP_SUMMARY
  echo "|--------|-------|" >> $GITHUB_STEP_SUMMARY
  echo "| ✅ Total Tests | $TOTAL_TESTS |" >> $GITHUB_STEP_SUMMARY
  echo "| ❌ Failures | $TOTAL_FAILURES |" >> $GITHUB_STEP_SUMMARY
  echo "| 💥 Errors | $TOTAL_ERRORS |" >> $GITHUB_STEP_SUMMARY
  echo "| ⏭️ Skipped | $TOTAL_SKIPPED |" >> $GITHUB_STEP_SUMMARY

  PASSED=$((TOTAL_TESTS - TOTAL_FAILURES - TOTAL_ERRORS - TOTAL_SKIPPED))
  echo "| ✅ Passed | $PASSED |" >> $GITHUB_STEP_SUMMARY
  echo "" >> $GITHUB_STEP_SUMMARY

  # 2. Test Summary (second) - Process stored module details
  echo "### 📊 Test Summary" >> $GITHUB_STEP_SUMMARY
  echo "" >> $GITHUB_STEP_SUMMARY

  # Parse module details and write summaries
  CURRENT_MODULE=""
  while IFS= read -r line; do
    if [[ "$line" =~ ^MODULE_START:(.+):([0-9]+):([0-9]+):([0-9]+)$ ]]; then
      CURRENT_MODULE="${BASH_REMATCH[1]}"
      MODULE_FAILURES="${BASH_REMATCH[2]}"
      MODULE_ERRORS="${BASH_REMATCH[3]}"
      MODULE_TESTS="${BASH_REMATCH[4]}"

      echo "#### 🔴 Module: \`$CURRENT_MODULE\`" >> $GITHUB_STEP_SUMMARY
      echo "" >> $GITHUB_STEP_SUMMARY
      echo "- **Failures:** $MODULE_FAILURES" >> $GITHUB_STEP_SUMMARY
      echo "- **Errors:** $MODULE_ERRORS" >> $GITHUB_STEP_SUMMARY
      echo "- **Total Tests:** $MODULE_TESTS" >> $GITHUB_STEP_SUMMARY
      echo "" >> $GITHUB_STEP_SUMMARY

      # Start details section for this module
      echo "<details>" >> $GITHUB_STEP_SUMMARY
      echo "<summary>💥 Failed Tests Details</summary>" >> $GITHUB_STEP_SUMMARY
      echo "" >> $GITHUB_STEP_SUMMARY
    elif [[ "$line" =~ ^HTML_REPORT:(.+)$ ]]; then
      REPORT_PATH="${BASH_REMATCH[1]}"
      echo "**Full HTML Report:** \`$REPORT_PATH\`" >> $GITHUB_STEP_SUMMARY
      echo "" >> $GITHUB_STEP_SUMMARY
    elif [[ "$line" == "MODULE_END" ]]; then
      # Close details section
      echo "</details>" >> $GITHUB_STEP_SUMMARY
      echo "" >> $GITHUB_STEP_SUMMARY
      CURRENT_MODULE=""
    elif [[ -n "$CURRENT_MODULE" ]] && [[ -n "$line" ]]; then
      # This is test failure detail content
      echo "$line" >> $GITHUB_STEP_SUMMARY
    fi
  done < "$TEMP_MODULE_DETAILS"

  echo "[TEST-REPORT] ================================================================================"
  echo "[TEST-REPORT] ❌ Test failures detected: $TOTAL_FAILURES failures, $TOTAL_ERRORS errors"
  echo "[TEST-REPORT] ================================================================================"
else
  echo "[TEST-REPORT] ✅ No test failures found"
  echo "" >> $GITHUB_STEP_SUMMARY
  echo "### ✅ Test Results" >> $GITHUB_STEP_SUMMARY
  echo "" >> $GITHUB_STEP_SUMMARY
  echo "All tests passed successfully!" >> $GITHUB_STEP_SUMMARY
  echo "" >> $GITHUB_STEP_SUMMARY
  if [ $TOTAL_TESTS -gt 0 ]; then
    echo "- **Total Tests:** $TOTAL_TESTS" >> $GITHUB_STEP_SUMMARY
    echo "- **Passed:** $TOTAL_TESTS" >> $GITHUB_STEP_SUMMARY
    echo "- **Skipped:** $TOTAL_SKIPPED" >> $GITHUB_STEP_SUMMARY
    echo "" >> $GITHUB_STEP_SUMMARY
  fi
fi

echo "================================================================================"

# Clean up
rm -f "$TEMP_FAILURES_FILE"
rm -f "$TEMP_MODULE_DETAILS"

