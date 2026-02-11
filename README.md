# Android-Apps-CI-CD-Pipeline
Android Apps Ci/CD Pipeline is a centralized CI/CD solution providing reusable GitHub Actions workflows for Android projects. This repository contains a complete pipeline implementation including build automation, unit testing, Jacoco coverage analysis, and automated PR reporting.

## Features

- 🔄 **Reusable Workflow**: Single workflow definition that can be called from multiple Android projects
- 🏗️ **Automated Build**: Configurable Gradle builds with support for multiple flavors and build variants
- ✅ **Testing Pipeline**: Automated unit test execution with detailed reporting
- 🐛 **Test Failure Analysis**: Automatic parsing and detailed reporting of test failures in GitHub Actions summary
- 📊 **Coverage Analysis**: Jacoco-based code coverage with aggregated and per-module reports
- 📈 **Coverage Comparison**: Automatic comparison between PR coverage and base branch baseline
- 💬 **PR Commenting**: Automated detailed coverage reports posted directly to pull requests
- 🎯 **Highly Configurable**: Parameterized inputs for Java version, Gradle tasks, build variants, and timeouts
- ⚡ **Optimized Performance**: Gradle caching, parallel execution, and configuration cache enabled

## Usage

### Basic Usage

In your Android project repository, create or update `.github/workflows/android.yml`:

```yaml
name: Android CI/CD

on:
  push:
    branches: [ "main", "develop" ]
  pull_request:
    branches: [ "main", "develop" ]
    types: [opened, synchronize, reopened]

concurrency:
  group: ${{ github.workflow }}-${{ github.ref }}
  cancel-in-progress: true

jobs:
  call-pipeline:
    uses: https://github.com/fcascan/Android-Apps-CI-CD-Pipeline/.github/workflows/android.yml@main
    permissions:
      contents: write
      pull-requests: write
      checks: write
    secrets:
      GRADLE_CACHE_KEY: ${{ secrets.GRADLE_CACHE_KEY }}
```

### Advanced Usage with Custom Parameters

```yaml
jobs:
  call-pipeline:
    uses: https://github.com/fcascan/Android-Apps-CI-CD-Pipeline/.github/workflows/android.yml@main
    with:
      java-version: '17'
      java-distribution: 'corretto'
      gradle-tasks: 'assembleD7Debug testD7DebugUnitTest'
      jacoco-variant: 'D7Debug'
      timeout-minutes: 40
      android-sdk-platform: 'platforms;android-33'
      android-build-tools: 'build-tools;33.0.2'
      calling-workflow-name: 'android.yml'
    permissions:
      contents: write
      pull-requests: write
      checks: write
    secrets:
      GRADLE_CACHE_KEY: ${{ secrets.GRADLE_CACHE_KEY }}
```

## Input Parameters

| Parameter | Description | Default | Required |
|-----------|-------------|---------|----------|
| `java-version` | Java version to use | `17` | No |
| `java-distribution` | Java distribution (corretto, temurin, etc.) | `corretto` | No |
| `gradle-tasks` | Gradle tasks to execute | `assembleD7Debug testD7DebugUnitTest` | No |
| `jacoco-variant` | Build variant for Jacoco coverage | `D7Debug` | No |
| `timeout-minutes` | Job timeout in minutes | `40` | No |
| `android-sdk-platform` | Android SDK platform version | `platforms;android-33` | No |
| `android-build-tools` | Android build tools version | `build-tools;33.0.2` | No |
| `calling-workflow-name` | Name of the calling workflow file | `android.yml` | No |

## Secrets

| Secret | Description | Required |
|--------|-------------|----------|
| `GRADLE_CACHE_KEY` | Gradle cache encryption key | No |
| `PIPELINE_ACCESS_TOKEN` | Token to access Android Apps Ci/CD Pipeline repository | No |

## Required Permissions

Your workflow **must** include these permissions for the pipeline to function correctly:

```yaml
permissions:
  contents: write        # Required: To commit coverage baselines to your repository
  pull-requests: write   # Required: To post coverage comments on PRs
  checks: write          # Required: To update check status
```

**Why `contents: write` is needed:**
- After merging to `main` or `develop`, the pipeline commits the coverage baseline to your project repository
- The baseline is stored at `.coverage-baselines/{branch}-baseline.csv` in **your repository**
- This allows future PRs to compare against the baseline automatically

## Coverage Comparison Feature

The pipeline automatically tracks and compares code coverage between branches:

### Workflow Behavior

The pipeline behaves differently depending on the event type:

#### Pull Request Events
- Runs build, tests, and coverage analysis
- Fetches baseline coverage from target branch
- Compares PR coverage against baseline
- Posts detailed coverage report as PR comment
- Shows coverage changes (↑ increase / ↓ decrease)

#### Push to `main` or `develop`
- Runs build, tests, and coverage analysis
- Commits coverage report as **baseline file** to `.coverage-baselines/` folder
- Uses `[skip ci]` flag to prevent infinite loops
- No comparison or PR comment (not applicable)
- Baseline is used for future PR comparisons

> **Note**: When you merge a PR, the pipeline runs on the base branch to generate and commit the updated baseline. This ensures future PRs have an accurate reference point for coverage comparison. The baseline is stored permanently in your repository.

### How It Works

1. **Base Branch Coverage Storage**: When commits are pushed to `main` or `develop`, the coverage reports are automatically committed to the repository:
    - **Aggregated baseline**: `.coverage-baselines/{branch}-baseline.csv` (for overall comparison)
    - **Per-module baseline**: `.coverage-baselines/{branch}-modules.json` (for per-module comparison)

2. **PR Coverage Comparison**: When a PR is created:
    - The pipeline fetches both baseline files from the target branch
    - Compares the PR coverage against the baselines (overall and per-module)
    - Shows coverage changes (increase/decrease) in the PR comment
    - Displays the comparison in the GitHub Actions summary
    - **Blocks PR merge if coverage decreased beyond 1% threshold**

3. **Coverage Protection**:
    - ❌ **PR is blocked** if any coverage metric (Instructions, Branches, Lines, Methods) decreases by **more than 1%**
    - ✅ **PR can be merged** if coverage changes are within ±1% threshold
    - ➖ Changes within ±1% are considered acceptable variance
    - Clear error messages guide developers on how to fix coverage issues
    - Ensures code quality standards are enforced automatically

4. **Coverage Indicators**:
    - 🟢 Coverage increased by 1% or more
    - 🔴 Coverage decreased by more than 1% (PR will be blocked)
    - ➖ Coverage change within ±1% threshold (acceptable)

### Accessing the Coverage Baseline

The coverage baseline is stored directly in **your project repository** for easy access:

#### Location:

Each project using this pipeline will have its own baselines:

```
your-project-repo/
├── .coverage-baselines/
│   ├── main-baseline.csv       # Aggregated baseline for main branch
│   ├── main-modules.json       # Per-module baseline for main branch
│   ├── develop-baseline.csv    # Aggregated baseline for develop branch
│   └── develop-modules.json    # Per-module baseline for develop branch
├── .github/
│   └── workflows/
│       └── android.yml         # Your workflow calling Android Apps Ci/CD Pipeline
├── src/
└── ... (your project code)
```

**Important**: The `.coverage-baselines/` folder is created **in your project repository**, not in the Android Apps Ci/CD Pipeline repository. This means:
- Each project has its own independent baselines
- Baselines are specific to your project's code
- Multiple projects can use the same pipeline without conflicts
- Both aggregated (CSV) and per-module (JSON) baselines are stored for comprehensive comparison

### Per-Module Coverage

The pipeline generates comprehensive coverage reports including:
- **Overall Project Coverage**: Combined coverage across all modules with change tracking
- **Per-Module Coverage**: Individual coverage metrics for each module with change tracking
    - Instructions coverage (most accurate metric)
    - Branch coverage (decision points)
    - Line coverage
    - Method coverage
    - Class coverage
    - Changes column: Shows how each module's coverage changed compared to the baseline

The **Changes** column in the Per-Module Coverage table shows instruction coverage changes for each module:
- 🟢 **+X%**: Module coverage improved by 1% or more
- 🔴 **-X%**: Module coverage decreased by 1% or more
- ➖ **±X%**: Module coverage change is within ±1% (minimal change)
- **N/A**: No baseline available for this module (first PR or new module)


### Example PR Comment

When a PR is created, you'll see a detailed comment with:
- **Unified Coverage Table**: Shows Base, Current, Change, Covered, and Total in a single view (when baseline exists)
- **Per-Module Breakdown**: Individual coverage for each module with color-coded indicators
- **Coverage Protection Status**: Clear indication if the PR is blocked due to coverage decrease
- **Detailed Explanations**: Expandable section explaining each metric

#### Sample Coverage Table (with baseline comparison):

| Metric | Base | Current | Change | Covered | Total |
|--------|------|---------|--------|---------|-------|
| 📊 Instructions | 14.10% | **15.25%** | 🟢 +1.15% | 23,000 | 150,975 |
| 🔀 Branches | 6.60% | **6.35%** | ➖ -0.25% | 741 | 11,663 |
| 📝 Lines | 12.70% | **11.50%** | 🔴 -1.20% | 3,235 | 28,134 |
| 🔧 Methods | 11.30% | **12.10%** | ➖ +0.80% | 701 | 5,794 |

In this example:
- 🟢 Instructions increased by 1.15% (good)
- ➖ Branches decreased by 0.25% (within ±1% threshold, acceptable)
- 🔴 Lines decreased by 1.20% (beyond -1% threshold, **PR would be blocked**)
- ➖ Methods increased by 0.80% (within threshold, shown as neutral)

#### Sample Per-Module Coverage Table:

| Module | Instructions | Branches | Lines | Methods | Classes | Changes |
|--------|--------------|----------|-------|---------|---------|---------|
| 🟢 **data** | 85.23% | 78.50% | 84.10% | 88.45% | 92.00% | 🟢 +2.15% |
| 🟡 **domain** | 68.45% | 62.30% | 67.20% | 70.10% | 75.50% | ➖ +0.45% |
| 🟠 **presentation** | 45.10% | 38.20% | 44.50% | 48.30% | 52.00% | 🔴 -1.30% |
| 🔴 **app** | 32.50% | 28.10% | 31.80% | 35.20% | 38.00% | ➖ -0.85% |

This table shows:
- Color indicators based on overall coverage level
- Individual metrics for each module
- **Changes column** showing how each module's coverage evolved compared to baseline
- Easy identification of which modules need more test coverage

## Debugging

### Log Prefixes

The pipeline uses tagged log messages for easy debugging. Search for these prefixes in GitHub Actions logs:

| Prefix | Script/Step | Description |
|--------|-------------|-------------|
| `[TEST-REPORT]` | `report-test-failures.sh` | Test failure analysis and detailed error reporting |
| `[POST-COVERAGE]` | `post-coverage-comment.js` | PR comment generation and module coverage parsing |
| `[COMPARE-COVERAGE]` | `compare-coverage.sh` | Coverage comparison between base branch and PR |
| `[GENERATE-SUMMARY]` | `generate-coverage-summary.sh` | GitHub Actions step summary generation |
| `[CHANGED-FILES]` | `analyze-changed-files-coverage.sh` | Analyzing coverage for files modified in PR |
| `[FETCH-BASELINE]` | Workflow step | Fetching baseline coverage (aggregated and per-module) from base branch |
| `[COMMIT-BASELINE]` | Workflow step | Committing coverage baselines (aggregated CSV and per-module JSON) to repository |
| `[COVERAGE-CHECK]` | Workflow step | Checking if coverage decreased and blocking PR if needed |
| `[WORKFLOW]` | Workflow step | General workflow status messages |

### Test Failure Reporting

When tests fail during the pipeline execution, the workflow automatically:

1. **Captures all test failures** from Gradle test result XML files
2. **Parses failure details** including:
    - Test class and method names
    - Failure messages
    - Stack traces
    - Error types
3. **Generates a comprehensive report** in the GitHub Actions summary with:
    - Overall test statistics (total, passed, failed, errors, skipped)
    - Per-module breakdown showing which modules have failing tests
    - Detailed failure information for each failed test
    - Links to full HTML reports in artifacts
4. **Uploads test artifacts** including:
    - Test result XML files
    - Full HTML reports for offline viewing

## Requirements

Your Android project must have:
- Gradle wrapper (`gradlew`)
- Jacoco configured for coverage reports
- Standard Android project structure
