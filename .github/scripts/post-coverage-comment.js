/**
 * Post detailed coverage report as PR comment
 * This script parses Jacoco coverage reports and posts them as a PR comment
 */

const fs = require('fs');
const path = require('path');

async function postCoverageComment(github, context) {
  console.log('='.repeat(80));
  console.log('[POST-COVERAGE] Starting coverage comment generation');
  console.log('[POST-COVERAGE] Timestamp:', new Date().toISOString());
  console.log('='.repeat(80));

  // Parse aggregated coverage
  const csvPath = 'build/reports/jacoco/aggregated/jacocoAggregatedReport.csv';
  console.log('[POST-COVERAGE] Looking for aggregated report at:', csvPath);

  if (!fs.existsSync(csvPath)) {
    console.error('[POST-COVERAGE] ERROR: Aggregated report not found at', csvPath);
    return;
  }

  console.log('[POST-COVERAGE] ✓ Aggregated report found');


  const csv = fs.readFileSync(csvPath, 'utf8');
  const lines = csv.split('\n').slice(1).filter(line => line.trim());
  console.log('[POST-COVERAGE] Parsing aggregated coverage from', lines.length, 'data rows');

  let instMissed = 0, instCovered = 0;
  let branchMissed = 0, branchCovered = 0;
  let lineMissed = 0, lineCovered = 0;
  let methodMissed = 0, methodCovered = 0;

  lines.forEach(line => {
    const cols = line.split(',');
    if (cols.length >= 13) {
      instMissed += parseInt(cols[3]) || 0;
      instCovered += parseInt(cols[4]) || 0;
      branchMissed += parseInt(cols[5]) || 0;
      branchCovered += parseInt(cols[6]) || 0;
      lineMissed += parseInt(cols[7]) || 0;
      lineCovered += parseInt(cols[8]) || 0;
      methodMissed += parseInt(cols[11]) || 0;
      methodCovered += parseInt(cols[12]) || 0;
    }
  });

  const instTotal = instMissed + instCovered;
  const branchTotal = branchMissed + branchCovered;
  const lineTotal = lineMissed + lineCovered;
  const methodTotal = methodMissed + methodCovered;

  console.log('[POST-COVERAGE] Overall coverage totals:');
  console.log('[POST-COVERAGE]   Instructions:', instCovered, '/', instTotal);
  console.log('[POST-COVERAGE]   Branches:', branchCovered, '/', branchTotal);
  console.log('[POST-COVERAGE]   Lines:', lineCovered, '/', lineTotal);
  console.log('[POST-COVERAGE]   Methods:', methodCovered, '/', methodTotal);

  // Calculate percentages with 2 decimal places, rounded up
  const instPct = instTotal > 0 ? (Math.ceil((instCovered / instTotal) * 10000) / 100).toFixed(2) : '0.00';
  const branchPct = branchTotal > 0 ? (Math.ceil((branchCovered / branchTotal) * 10000) / 100).toFixed(2) : '0.00';
  const linePct = lineTotal > 0 ? (Math.ceil((lineCovered / lineTotal) * 10000) / 100).toFixed(2) : '0.00';
  const methodPct = methodTotal > 0 ? (Math.ceil((methodCovered / methodTotal) * 10000) / 100).toFixed(2) : '0.00';

  console.log('[POST-COVERAGE] Overall coverage percentages:');
  console.log('[POST-COVERAGE]   Instructions:', instPct + '%');
  console.log('[POST-COVERAGE]   Branches:', branchPct + '%');
  console.log('[POST-COVERAGE]   Lines:', linePct + '%');
  console.log('[POST-COVERAGE]   Methods:', methodPct + '%');

  // Parse per-module coverage
  const { readdirSync, statSync } = require('fs');

  console.log('[POST-COVERAGE] Starting module coverage search...');

  // Function to find all CSV files recursively
  function findCsvFiles(dir, fileList = []) {
    try {
      const files = readdirSync(dir);
      files.forEach(file => {
        const filePath = path.join(dir, file);
        try {
          if (statSync(filePath).isDirectory()) {
            if (file !== 'node_modules' && file !== '.git' && file !== 'aggregated' && file !== '.ci-scripts' && file !== 'base-coverage-temp') {
              findCsvFiles(filePath, fileList);
            }
          } else if (file.startsWith('jacoco') && file.endsWith('.csv') && filePath.includes('jacoco') && !filePath.includes('aggregated')) {
            console.log('[POST-COVERAGE]   Found CSV:', filePath);
            fileList.push(filePath);
          }
        } catch (err) {
          console.log('[POST-COVERAGE]   Warning: Could not access', filePath, '-', err.message);
          // Skip files that can't be accessed
        }
      });
    } catch (err) {
      console.log('[POST-COVERAGE] Warning: Could not read directory', dir + ':', err.message);
    }
    return fileList;
  }

  const moduleReports = findCsvFiles('.');
  console.log('[POST-COVERAGE] Module search completed');
  console.log('[POST-COVERAGE] Found', moduleReports.length, 'module report(s)');

  if (moduleReports.length === 0) {
    console.warn('[POST-COVERAGE] WARNING: No module reports found!');
    console.log('[POST-COVERAGE] This might indicate:');
    console.log('[POST-COVERAGE]   - Jacoco reports were not generated');
    console.log('[POST-COVERAGE]   - Reports are in an unexpected location');
    console.log('[POST-COVERAGE]   - Coverage task did not run successfully');
  }

  // Load base module coverage if available
  let baseModuleCoverage = {};
  const baseModuleFile = 'base-modules-coverage.json';
  console.log('[POST-COVERAGE] Checking for base module coverage...');
  console.log('[POST-COVERAGE]   Looking for:', baseModuleFile);

  if (fs.existsSync(baseModuleFile)) {
    try {
      const baseModuleData = fs.readFileSync(baseModuleFile, 'utf8');
      baseModuleCoverage = JSON.parse(baseModuleData);
      const moduleCount = Object.keys(baseModuleCoverage).length;
      console.log('[POST-COVERAGE]   ✓ Base module coverage loaded');
      console.log('[POST-COVERAGE]   Found', moduleCount, 'module(s) in baseline');
    } catch (err) {
      console.warn('[POST-COVERAGE]   ⚠️ Error loading base module coverage:', err.message);
      baseModuleCoverage = {};
    }
  } else {
    console.log('[POST-COVERAGE]   ℹ️ No base module coverage found (expected for first PR)');
  }

  let moduleTable = '';
  let moduleCount = 0;

  console.log('[POST-COVERAGE] Processing module reports...');

  moduleReports.forEach(csvFile => {
    console.log('[POST-COVERAGE] --------------------------------------------------');
    console.log('[POST-COVERAGE] Processing:', csvFile);

    if (!fs.existsSync(csvFile)) {
      console.warn('[POST-COVERAGE]   ERROR: File does not exist (skipping)');
      return;
    }

    // Extract module name from path
    // Handle both ./module/build/... and module/build/... patterns
    const normalizedPath = csvFile.replace(/\\/g, '/');
    const pathParts = normalizedPath.split('/');

    // Find the module name (the directory before 'build')
    let moduleName = null;
    for (let i = 0; i < pathParts.length; i++) {
      if (pathParts[i] === 'build' && i > 0) {
        moduleName = pathParts[i - 1];
        break;
      }
    }

    if (!moduleName || moduleName === 'build' || moduleName === '.' || moduleName === '') {
      console.log('[POST-COVERAGE]   Skipping: invalid module name "' + moduleName + '"');
      return;
    }

    console.log('[POST-COVERAGE]   Module name:', moduleName);

    const content = fs.readFileSync(csvFile, 'utf8');
    const lines = content.split('\n').filter(line => line.trim());

    // Skip header and aggregate all data lines
    if (lines.length < 2) {
      console.log('[POST-COVERAGE]   Skipping: not enough data lines (found ' + lines.length + ')');
      return;
    }

    console.log('[POST-COVERAGE]   CSV has', lines.length, 'lines (including header)');
    console.log('[POST-COVERAGE]   First data line sample:', lines[1].substring(0, 100) + '...');

    let mInstMissed = 0, mInstCovered = 0;
    let mBranchMissed = 0, mBranchCovered = 0;
    let mLineMissed = 0, mLineCovered = 0;
    let mMethodMissed = 0, mMethodCovered = 0;
    let mClassMissed = 0, mClassCovered = 0;

    let validRows = 0;
    let skippedRows = 0;

    // Sum all data rows (skip header at index 0)
    for (let i = 1; i < lines.length; i++) {
      const dataLine = lines[i];
      if (!dataLine || !dataLine.trim()) {
        skippedRows++;
        continue;
      }

      const cols = dataLine.split(',');

      // Debug first row to see column structure
      if (i === 1) {
        console.log('[POST-COVERAGE]   First row column count:', cols.length);
        console.log('[POST-COVERAGE]   Column indices [3-8,11-12]:',
          cols[3], cols[4], cols[5], cols[6], cols[7], cols[8], '...', cols[11], cols[12]);
      }

      // Jacoco CSV format: GROUP,PACKAGE,CLASS,INSTRUCTION_MISSED,INSTRUCTION_COVERED,BRANCH_MISSED,BRANCH_COVERED,LINE_MISSED,LINE_COVERED,COMPLEXITY_MISSED,COMPLEXITY_COVERED,METHOD_MISSED,METHOD_COVERED
      // Module reports have 13 columns (indices 0-12), CLASS_MISSED and CLASS_COVERED are only in aggregated reports
      // We need at least 13 columns to read METHOD_COVERED (index 12)
      if (cols.length < 13) {
        if (i === 1) {
          console.log('[POST-COVERAGE]   Skipping: not enough columns (need 13, found', cols.length + ')');
        }
        skippedRows++;
        continue;
      }

      const im = parseInt(cols[3]);
      const ic = parseInt(cols[4]);
      const bm = parseInt(cols[5]);
      const bc = parseInt(cols[6]);
      const lm = parseInt(cols[7]);
      const lc = parseInt(cols[8]);
      const mm = parseInt(cols[11]);
      const mc = parseInt(cols[12]);

      // CLASS columns may not exist in module reports, default to 0
      const clm = cols.length >= 15 ? parseInt(cols[13]) : 0;
      const clc = cols.length >= 15 ? parseInt(cols[14]) : 0;

      // Only add if core values are valid numbers (class columns are optional)
      if (!isNaN(im) && !isNaN(ic) && !isNaN(bm) && !isNaN(bc) &&
          !isNaN(lm) && !isNaN(lc) && !isNaN(mm) && !isNaN(mc)) {
        mInstMissed += im;
        mInstCovered += ic;
        mBranchMissed += bm;
        mBranchCovered += bc;
        mLineMissed += lm;
        mLineCovered += lc;
        mMethodMissed += mm;
        mMethodCovered += mc;

        // Add class counts only if they're valid numbers
        if (!isNaN(clm) && !isNaN(clc)) {
          mClassMissed += clm;
          mClassCovered += clc;
        }

        validRows++;
      } else {
        if (i === 1) {
          console.log('[POST-COVERAGE]   Skipping row: invalid number(s) -',
            'im:', im, 'ic:', ic, 'bm:', bm, 'bc:', bc, 'lm:', lm, 'lc:', lc, 'mm:', mm, 'mc:', mc);
        }
        skippedRows++;
      }
    }

    console.log('[POST-COVERAGE]   Parsed', validRows, 'valid data rows,', skippedRows, 'skipped');

    const mInstTotal = mInstMissed + mInstCovered;
    const mBranchTotal = mBranchMissed + mBranchCovered;
    const mLineTotal = mLineMissed + mLineCovered;
    const mMethodTotal = mMethodMissed + mMethodCovered;
    const mClassTotal = mClassMissed + mClassCovered;

    console.log('[POST-COVERAGE]   Aggregated totals:');
    console.log('[POST-COVERAGE]     Instructions:', mInstCovered, '/', mInstTotal);
    console.log('[POST-COVERAGE]     Branches:', mBranchCovered, '/', mBranchTotal);
    console.log('[POST-COVERAGE]     Lines:', mLineCovered, '/', mLineTotal);

    // Skip if no coverage data
    if (mInstTotal === 0 && mLineTotal === 0) {
      console.log('[POST-COVERAGE]   Skipping: no coverage data (all totals are 0)');
      return;
    }

    // Calculate percentages with 2 decimal places, rounded up
    const mInstPct = mInstTotal > 0 ? (Math.ceil((mInstCovered / mInstTotal) * 10000) / 100).toFixed(2) : '0.00';
    const mBranchPct = mBranchTotal > 0 ? (Math.ceil((mBranchCovered / mBranchTotal) * 10000) / 100).toFixed(2) : '0.00';
    const mLinePct = mLineTotal > 0 ? (Math.ceil((mLineCovered / mLineTotal) * 10000) / 100).toFixed(2) : '0.00';
    const mMethodPct = mMethodTotal > 0 ? (Math.ceil((mMethodCovered / mMethodTotal) * 10000) / 100).toFixed(2) : '0.00';
    const mClassPct = mClassTotal > 0 ? (Math.ceil((mClassCovered / mClassTotal) * 10000) / 100).toFixed(2) : '0.00';

    const indicator = parseFloat(mInstPct) >= 80 ? '🟢' : parseFloat(mInstPct) >= 60 ? '🟡' : parseFloat(mInstPct) >= 40 ? '🟠' : '🔴';

    // Check if we have base coverage for this module
    let changeColumn = 'N/A';

    if (baseModuleCoverage[moduleName]) {
      const baseInst = baseModuleCoverage[moduleName].inst || 0;
      const instDiff = parseFloat(mInstPct) - baseInst;
      const threshold = 1.0;

      console.log('[POST-COVERAGE]   Comparing with baseline:');
      console.log('[POST-COVERAGE]     Base instruction coverage:', baseInst.toFixed(2) + '%');
      console.log('[POST-COVERAGE]     Current instruction coverage:', mInstPct + '%');
      console.log('[POST-COVERAGE]     Difference:', (instDiff > 0 ? '+' : '') + instDiff.toFixed(2) + '%');

      if (instDiff >= threshold) {
        changeColumn = `🟢 +${instDiff.toFixed(2)}%`;
      } else if (instDiff <= -threshold) {
        changeColumn = `🔴 ${instDiff.toFixed(2)}%`;
      } else {
        changeColumn = `➖ ${instDiff >= 0 ? '+' : ''}${instDiff.toFixed(2)}%`;
      }
    } else {
      console.log('[POST-COVERAGE]   No baseline found for this module');
    }

    moduleTable += `| ${indicator} **${moduleName}** | ${mInstPct}% | ${mBranchPct}% | ${mLinePct}% | ${mMethodPct}% | ${mClassPct}% | ${changeColumn} |\n`;
    moduleCount++;
    console.log('[POST-COVERAGE]   ✓ Added to report with', mInstPct + '% instruction coverage, change:', changeColumn);
  });

  console.log('[POST-COVERAGE] --------------------------------------------------');
  console.log('[POST-COVERAGE] Module processing completed:', moduleCount, 'module(s) added to report');

  // Add fallback message if no modules found
  if (moduleCount === 0) {
    console.warn('[POST-COVERAGE] WARNING: No modules added, using fallback message');
    moduleTable = '| ⚠️ | No module coverage data found | - | - | - | - | - |\n';
  }

  // Check if we have base coverage for comparison
  const hasBaseCoverage = process.env.HAS_BASE_COVERAGE === 'true';
  console.log('[POST-COVERAGE] Checking for base coverage comparison...');
  console.log('[POST-COVERAGE]   HAS_BASE_COVERAGE env var:', process.env.HAS_BASE_COVERAGE);
  console.log('[POST-COVERAGE]   Base coverage available:', hasBaseCoverage);

  let coverageSection = '';

  if (hasBaseCoverage) {
    console.log('[POST-COVERAGE] Base coverage found, generating comparison table');
    const baseInst = parseFloat(process.env.BASE_INST || '0').toFixed(2);
    const baseBranch = parseFloat(process.env.BASE_BRANCH || '0').toFixed(2);
    const baseLine = parseFloat(process.env.BASE_LINE || '0').toFixed(2);
    const baseMethod = parseFloat(process.env.BASE_METHOD || '0').toFixed(2);
    const instDiff = parseFloat(process.env.INST_DIFF || '0');
    const branchDiff = parseFloat(process.env.BRANCH_DIFF || '0');
    const lineDiff = parseFloat(process.env.LINE_DIFF || '0');
    const methodDiff = parseFloat(process.env.METHOD_DIFF || '0');

    console.log('[POST-COVERAGE]   Base coverage values:');
    console.log('[POST-COVERAGE]     Instructions:', baseInst + '%');
    console.log('[POST-COVERAGE]     Branches:', baseBranch + '%');
    console.log('[POST-COVERAGE]     Lines:', baseLine + '%');
    console.log('[POST-COVERAGE]     Methods:', baseMethod + '%');
    console.log('[POST-COVERAGE]   Coverage differences:');
    console.log('[POST-COVERAGE]     Instructions:', (instDiff > 0 ? '+' : '') + instDiff.toFixed(2) + '%');
    console.log('[POST-COVERAGE]     Branches:', (branchDiff > 0 ? '+' : '') + branchDiff.toFixed(2) + '%');
    console.log('[POST-COVERAGE]     Lines:', (lineDiff > 0 ? '+' : '') + lineDiff.toFixed(2) + '%');
    console.log('[POST-COVERAGE]     Methods:', (methodDiff > 0 ? '+' : '') + methodDiff.toFixed(2) + '%');

    const formatDiff = (diff) => {
      const formatted = diff.toFixed(2);
      const threshold = 1.0;

      if (diff >= threshold) return `🟢 +${formatted}%`;
      if (diff <= -threshold) return `🔴 ${formatted}%`;
      return `➖ ${formatted}%`;
    };

    coverageSection = `### 🌍 Overall Project Coverage (All Code)

| Metric | Base | Current | Change | Covered | Total |
|--------|------|---------|--------|---------|-------|
| 📊 Instructions | ${baseInst}% | **${instPct}%** | ${formatDiff(instDiff)} | ${instCovered.toLocaleString()} | ${instTotal.toLocaleString()} |
| 🔀 Branches | ${baseBranch}% | **${branchPct}%** | ${formatDiff(branchDiff)} | ${branchCovered.toLocaleString()} | ${branchTotal.toLocaleString()} |
| 📝 Lines | ${baseLine}% | **${linePct}%** | ${formatDiff(lineDiff)} | ${lineCovered.toLocaleString()} | ${lineTotal.toLocaleString()} |
| 🔧 Methods | ${baseMethod}% | **${methodPct}%** | ${formatDiff(methodDiff)} | ${methodCovered.toLocaleString()} | ${methodTotal.toLocaleString()} |

`;
  } else {
    console.log('[POST-COVERAGE] No base coverage found, showing current coverage only');
    coverageSection = `### 🌍 Overall Project Coverage (All Code)

| Metric | Coverage |
|--------|----------|
| 📊 **Instructions** | **${instPct}%** (${instCovered.toLocaleString()}/${instTotal.toLocaleString()}) |
| 🔀 **Branches** | **${branchPct}%** (${branchCovered.toLocaleString()}/${branchTotal.toLocaleString()}) |
| 📝 **Lines** | **${linePct}%** (${lineCovered.toLocaleString()}/${lineTotal.toLocaleString()}) |
| 🔧 **Methods** | **${methodPct}%** (${methodCovered.toLocaleString()}/${methodTotal.toLocaleString()}) |

`;
  }

  // Parse changed files coverage if available
  const hasChangedFiles = process.env.HAS_CHANGED_FILES === 'true';
  const changedFilesCoverageData = process.env.CHANGED_FILES_COVERAGE_DATA || '';

  let changedFilesSection = '';

  if (hasChangedFiles && changedFilesCoverageData && fs.existsSync(changedFilesCoverageData)) {
    console.log('[POST-COVERAGE] Processing changed files coverage...');
    console.log('[POST-COVERAGE]   Coverage data file:', changedFilesCoverageData);

    const changedFilesData = fs.readFileSync(changedFilesCoverageData, 'utf8');
    const changedFilesLines = changedFilesData.split('\n').filter(line => line.trim());

    console.log('[POST-COVERAGE]   Found', changedFilesLines.length, 'changed file(s)');

    if (changedFilesLines.length > 0) {
      let changedFilesTable = '';

      changedFilesLines.forEach(line => {
        const parts = line.split('|');
        if (parts.length !== 7) return;

        const [module, className, instPct, branchPct, linePct, methodPct, filepath] = parts;

        // Determine indicator
        let indicator = '⚪';
        let displayInst = instPct;

        if (instPct !== 'N/A') {
          const instVal = parseFloat(instPct);
          if (instVal >= 80) indicator = '🟢';
          else if (instVal >= 60) indicator = '🟡';
          else if (instVal >= 40) indicator = '🟠';
          else indicator = '🔴';
          displayInst = `${instPct}%`;
        }

        const displayBranch = branchPct === 'N/A' ? 'N/A' : `${branchPct}%`;

        changedFilesTable += `| ${indicator} **${module}** | \`${className}.kt\` | ${displayInst} | ${displayBranch} | ${linePct}% | ${methodPct}% |\n`;
      });

      changedFilesSection = `
### 🔍 Coverage of Changed Files (This PR)

| Module | File | Instructions | Branches | Lines | Methods |
|--------|------|--------------|----------|-------|---------|
${changedFilesTable}

`;

      console.log('[POST-COVERAGE]   ✓ Changed files section created with', changedFilesLines.length, 'file(s)');
    } else {
      console.log('[POST-COVERAGE]   No changed files data to display');
      changedFilesSection = `
### 🔍 Coverage of Changed Files (This PR)

> No Kotlin source files were modified in this PR, or coverage data is not available.

`;
    }
  } else {
    console.log('[POST-COVERAGE] No changed files coverage data available');
    changedFilesSection = `
### 🔍 Coverage of Changed Files (This PR)

> No Kotlin source files were modified in this PR, or coverage data is not available.

`;
  }

  const comment = `## 📊 Code Coverage Report

${coverageSection}
### 📦 Per-Module Coverage

| Module | Instructions | Branches | Lines | Methods | Classes | Changes |
|--------|--------------|----------|-------|---------|---------|---------|
${moduleTable}

${changedFilesSection}
<details>
<summary>📖 Coverage Metrics Explained & Detailed Reports</summary>

### Coverage Metrics

- **Instructions**: Individual bytecode instructions (most accurate)
- **Branches**: Decision points (if/else, switch, loops)
- **Lines**: Source code lines executed
- **Methods**: Functions/methods with at least one instruction executed
- **Classes**: Classes with at least one method executed

**Coverage Levels:** 🟢 ≥80% | 🟡 ≥60% | 🟠 ≥40% | 🔴 <40% | ⚪ No coverage data

**Coverage Change Indicators:** 🟢 +X% (≥1% improvement) | 🔴 -X% (≥1% decrease) | ➖ ±X% (<1% change)

### 📁 Detailed Reports

- 📊 Aggregated HTML Report: \`build/reports/jacoco/aggregated/html/index.html\`
- 📦 Per-Module Reports: \`*/build/reports/jacoco/*/html/index.html\`
- 📈 CSV Data: \`*/build/reports/jacoco/*/*.csv\`

</details>`;

  // Find existing comment and update or create new
  console.log('[POST-COVERAGE] Checking for existing coverage comments...');
  console.log('[POST-COVERAGE]   Owner:', context.repo.owner);
  console.log('[POST-COVERAGE]   Repo:', context.repo.repo);
  console.log('[POST-COVERAGE]   PR/Issue number:', context.issue.number);

  const { data: comments } = await github.rest.issues.listComments({
    owner: context.repo.owner,
    repo: context.repo.repo,
    issue_number: context.issue.number,
  });

  console.log('[POST-COVERAGE] Found', comments.length, 'existing comment(s) on PR');

  const botComment = comments.find(comment =>
    comment.user.type === 'Bot' && comment.body.includes('📊 Code Coverage Report')
  );

  if (botComment) {
    console.log('[POST-COVERAGE] Found existing coverage comment (ID:', botComment.id + ')');
    console.log('[POST-COVERAGE] Updating existing comment...');
    await github.rest.issues.updateComment({
      owner: context.repo.owner,
      repo: context.repo.repo,
      comment_id: botComment.id,
      body: comment
    });
    console.log('[POST-COVERAGE] ✓ Coverage comment updated successfully');
  } else {
    console.log('[POST-COVERAGE] No existing coverage comment found');
    console.log('[POST-COVERAGE] Creating new comment...');
    await github.rest.issues.createComment({
      owner: context.repo.owner,
      repo: context.repo.repo,
      issue_number: context.issue.number,
      body: comment
    });
    console.log('[POST-COVERAGE] ✓ Coverage comment created successfully');
  }

  console.log('='.repeat(80));
  console.log('[POST-COVERAGE] Coverage comment generation completed successfully');
  console.log('='.repeat(80));
}

module.exports = { postCoverageComment };
