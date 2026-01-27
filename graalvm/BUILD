# Copyright 2024 Google Inc.
#
# Licensed under the Apache License, Version 2.0 (the "License");
# you may not use this file except in compliance with the License.
# You may obtain a copy of the License at
#
#      http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software
# distributed under the License is distributed on an "AS IS" BASIS,
# WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
# See the License for the specific language governing permissions and
# limitations under the License.

# =============================================================================
# GraalVM Native Image Configuration
# =============================================================================
#
# This directory contains configuration files for building Copybara as a
# native binary using GraalVM Native Image.
#
# BUILD STATUS:
#   - Bazel native_image rules: ENABLED (with Bazel 9 compat patches)
#   - GitHub Actions workflow:  ENABLED (uses native-image CLI directly)
#
# Tracking Issues:
#   - https://github.com/sgammon/rules_graalvm/pull/572 (JavaInfo fix)
#   - https://github.com/sgammon/rules_graalvm/issues/555 (ctx.resolve_tools)
#   - https://github.com/sgammon/rules_graalvm/issues/401 (BCR update)
#
# To build locally:
#   bazel build //graalvm:copybara-native
#
# TODO(native-image): Migrate CI workflow to use Bazel native_image rules
#   instead of invoking native-image CLI directly. This would:
#   - Ensure consistent builds between local and CI
#   - Leverage Bazel's caching for faster builds
#   - Simplify the workflow (no need to download JAR artifact separately)
#   Prerequisites:
#   - Verify rules_graalvm works reliably on all target platforms
#   - Add platform-specific configs (toolchains) for cross-compilation
#   - Test static linking support via Bazel rules
#
# TODO(native-image): Set up automated reflection config regeneration
#   - Add CI job to run tracing agent on test scenarios
#   - Compare generated config with checked-in config
#   - Alert on missing entries (potential runtime failures)
#   See: scripts/generate-graalvm-config.sh
#
# =============================================================================

load("@rules_graalvm//graalvm:defs.bzl", "native_image")

package(default_visibility = ["//visibility:public"])

# Configuration files for GraalVM native-image CLI
exports_files([
    "reflect-config.json",
    "resource-config.json",
    "jni-config.json",
    "proxy-config.json",
])

# Native image binary for Copybara
native_image(
    name = "copybara-native",
    deps = ["//java/com/google/copybara:copybara_main"],
    main_class = "com.google.copybara.Main",
    executable_name = "copybara",
    extra_args = [
        # Allow incomplete classpath (needed for dynamic loading)
        "--allow-incomplete-classpath",
        # Initialize at build time for faster startup
        "--initialize-at-build-time=com.google.common,com.google.protobuf,com.google.gson",
        # Report unsupported elements at runtime instead of failing build
        "--report-unsupported-elements-at-runtime",
        # Enable URL protocols
        "-H:+AddAllCharsets",
        "-H:EnableURLProtocols=http,https",
        # Include resources
        "-H:IncludeResources=.*\\.sky$",
        "-H:IncludeResources=.*\\.proto$",
        "-H:IncludeResources=.*\\.properties$",
        # No fallback to JVM
        "--no-fallback",
        # Reflection config
        "-H:ReflectionConfigurationFiles=$(location :reflect-config.json)",
        "-H:ResourceConfigurationFiles=$(location :resource-config.json)",
        "-H:JNIConfigurationFiles=$(location :jni-config.json)",
        "-H:DynamicProxyConfigurationFiles=$(location :proxy-config.json)",
    ],
    data = [
        ":reflect-config.json",
        ":resource-config.json",
        ":jni-config.json",
        ":proxy-config.json",
    ],
)

# Native image with static linking (Linux only, requires musl)
native_image(
    name = "copybara-native-static",
    deps = ["//java/com/google/copybara:copybara_main"],
    main_class = "com.google.copybara.Main",
    executable_name = "copybara-static",
    extra_args = [
        "--static",
        "--libc=musl",
        "--allow-incomplete-classpath",
        "--initialize-at-build-time=com.google.common,com.google.protobuf,com.google.gson",
        "--report-unsupported-elements-at-runtime",
        "-H:+AddAllCharsets",
        "-H:EnableURLProtocols=http,https",
        "-H:IncludeResources=.*\\.sky$",
        "-H:IncludeResources=.*\\.proto$",
        "-H:IncludeResources=.*\\.properties$",
        "--no-fallback",
        "-H:ReflectionConfigurationFiles=$(location :reflect-config.json)",
        "-H:ResourceConfigurationFiles=$(location :resource-config.json)",
        "-H:JNIConfigurationFiles=$(location :jni-config.json)",
        "-H:DynamicProxyConfigurationFiles=$(location :proxy-config.json)",
    ],
    data = [
        ":reflect-config.json",
        ":resource-config.json",
        ":jni-config.json",
        ":proxy-config.json",
    ],
)
