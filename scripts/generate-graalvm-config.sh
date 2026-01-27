#!/usr/bin/env bash
# Script to generate GraalVM native-image configuration using the tracing agent
# Run this with various copybara commands to capture all reflection/resource usage

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
CONFIG_DIR="$ROOT_DIR/graalvm"
OUTPUT_DIR="$ROOT_DIR/graalvm-agent-output"

echo "Building copybara_deploy.jar..."
cd "$ROOT_DIR"
bazel build //java/com/google/copybara:copybara_deploy.jar

JAR_PATH="$ROOT_DIR/bazel-bin/java/com/google/copybara/copybara_deploy.jar"

if [ ! -f "$JAR_PATH" ]; then
    echo "Error: JAR not found at $JAR_PATH"
    exit 1
fi

mkdir -p "$OUTPUT_DIR"

echo "Running copybara with tracing agent..."
echo "You should run this with your actual copy.bara.sky files to capture all code paths."
echo ""

# Example invocation - users should customize this
# java -agentlib:native-image-agent=config-output-dir="$OUTPUT_DIR" \
#   -jar "$JAR_PATH" \
#   migrate copy.bara.sky --dry-run

echo "To generate configs, run commands like:"
echo ""
echo "  java -agentlib:native-image-agent=config-output-dir=$OUTPUT_DIR \\"
echo "    -jar $JAR_PATH \\"
echo "    migrate /path/to/copy.bara.sky --dry-run"
echo ""
echo "  java -agentlib:native-image-agent=config-merge-dir=$OUTPUT_DIR \\"
echo "    -jar $JAR_PATH \\"
echo "    validate /path/to/another/copy.bara.sky"
echo ""
echo "After running multiple commands, copy the generated configs:"
echo ""
echo "  cp $OUTPUT_DIR/reflect-config.json $CONFIG_DIR/"
echo "  cp $OUTPUT_DIR/resource-config.json $CONFIG_DIR/"
echo "  cp $OUTPUT_DIR/jni-config.json $CONFIG_DIR/"
echo "  cp $OUTPUT_DIR/proxy-config.json $CONFIG_DIR/"
echo ""
echo "Note: Use config-merge-dir for subsequent runs to merge configs."
