#!/usr/bin/env bash
# Script to generate GraalVM native-image configuration using the tracing agent
# Run this with various copybara commands to capture all reflection/resource usage
#
# Prerequisites:
#   - GraalVM JDK 21+ with native-image installed
#   - Bazel
#
# Usage:
#   ./scripts/generate-graalvm-config.sh [--run-tests] [--merge]
#
# Options:
#   --run-tests  Run with test copy.bara.sky files to capture more code paths
#   --merge      Merge with existing config instead of overwriting

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
CONFIG_DIR="$ROOT_DIR/graalvm"
OUTPUT_DIR="$ROOT_DIR/graalvm-agent-output"
MERGE_MODE=false
RUN_TESTS=false

# Parse arguments
for arg in "$@"; do
    case $arg in
        --merge)
            MERGE_MODE=true
            ;;
        --run-tests)
            RUN_TESTS=true
            ;;
        --help|-h)
            echo "Usage: $0 [--run-tests] [--merge]"
            echo ""
            echo "Options:"
            echo "  --run-tests  Run with test scenarios to capture more code paths"
            echo "  --merge      Merge with existing config instead of overwriting"
            exit 0
            ;;
    esac
done

echo "=== GraalVM Native Image Config Generator ==="
echo ""

# Check for GraalVM
if ! command -v native-image &> /dev/null; then
    echo "Warning: native-image not found in PATH"
    echo "Install GraalVM with: brew install --cask graalvm-jdk"
    echo "Or download from: https://www.graalvm.org/downloads/"
    echo ""
fi

echo "Building copybara_deploy.jar..."
cd "$ROOT_DIR"
bazel build //java/com/google/copybara:copybara_deploy.jar

JAR_PATH="$ROOT_DIR/bazel-bin/java/com/google/copybara/copybara_deploy.jar"

if [ ! -f "$JAR_PATH" ]; then
    echo "Error: JAR not found at $JAR_PATH"
    exit 1
fi

mkdir -p "$OUTPUT_DIR"

# Determine agent mode
if [ "$MERGE_MODE" = true ] && [ -d "$OUTPUT_DIR" ] && [ -f "$OUTPUT_DIR/reflect-config.json" ]; then
    AGENT_ARG="config-merge-dir=$OUTPUT_DIR"
    echo "Mode: Merging with existing config"
else
    AGENT_ARG="config-output-dir=$OUTPUT_DIR"
    echo "Mode: Creating new config (will overwrite)"
fi

echo ""
echo "Output directory: $OUTPUT_DIR"
echo ""

# Function to run copybara with tracing agent
run_with_agent() {
    local description="$1"
    shift
    echo ">>> Running: $description"
    java -agentlib:native-image-agent=$AGENT_ARG \
        -jar "$JAR_PATH" \
        "$@" 2>&1 || true
    echo ""
    # Switch to merge mode after first run
    AGENT_ARG="config-merge-dir=$OUTPUT_DIR"
}

if [ "$RUN_TESTS" = true ]; then
    echo "=== Running test scenarios ==="
    echo ""

    # Create a minimal test copy.bara.sky
    TEST_DIR=$(mktemp -d)
    cat > "$TEST_DIR/copy.bara.sky" << 'EOF'
core.workflow(
    name = "default",
    origin = git.origin(
        url = "https://github.com/example/source",
        ref = "main",
    ),
    destination = git.destination(
        url = "https://github.com/example/dest",
    ),
    authoring = authoring.pass_thru("Example <example@example.com>"),
    transformations = [
        core.replace(
            before = "foo",
            after = "bar",
        ),
    ],
)
EOF

    # Run help commands to capture CLI parsing paths
    run_with_agent "copybara help" help || true
    run_with_agent "copybara --help" --help || true
    run_with_agent "copybara version" version || true

    # Run validate to capture config parsing paths
    run_with_agent "copybara validate" validate "$TEST_DIR/copy.bara.sky" || true

    # Run info to capture more code paths
    run_with_agent "copybara info" info "$TEST_DIR/copy.bara.sky" || true

    # Cleanup
    rm -rf "$TEST_DIR"

    echo "=== Test scenarios completed ==="
else
    echo "To capture reflection metadata, run copybara commands with the tracing agent:"
    echo ""
    echo "  # First run (creates new config):"
    echo "  java -agentlib:native-image-agent=config-output-dir=$OUTPUT_DIR \\"
    echo "    -jar $JAR_PATH \\"
    echo "    validate /path/to/copy.bara.sky"
    echo ""
    echo "  # Subsequent runs (merges with existing):"
    echo "  java -agentlib:native-image-agent=config-merge-dir=$OUTPUT_DIR \\"
    echo "    -jar $JAR_PATH \\"
    echo "    migrate /path/to/copy.bara.sky --dry-run"
    echo ""
    echo "Or run with --run-tests to auto-generate from test scenarios:"
    echo "  $0 --run-tests"
fi

echo ""
echo "=== Generated config files ==="
ls -la "$OUTPUT_DIR/"*.json 2>/dev/null || echo "No config files generated yet"

echo ""
echo "=== Next steps ==="
echo ""
echo "1. Review generated configs in: $OUTPUT_DIR/"
echo ""
echo "2. Compare with existing configs:"
echo "   diff $OUTPUT_DIR/reflect-config.json $CONFIG_DIR/reflect-config.json"
echo ""
echo "3. Copy to graalvm/ directory (after review):"
echo "   cp $OUTPUT_DIR/reflect-config.json $CONFIG_DIR/"
echo "   cp $OUTPUT_DIR/resource-config.json $CONFIG_DIR/"
echo "   cp $OUTPUT_DIR/jni-config.json $CONFIG_DIR/"
echo "   cp $OUTPUT_DIR/proxy-config.json $CONFIG_DIR/"
echo ""
echo "4. Test native image build:"
echo "   bazel build //graalvm:copybara-native"
echo ""
