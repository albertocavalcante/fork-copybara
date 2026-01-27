# Copybara Bazel 9 Migration Guide

This document captures learnings from migrating Copybara to Bazel 9 with bzlmod, and outlines a plan for contributing fixes upstream.

## Table of Contents

- [Overview](#overview)
- [Issues Encountered](#issues-encountered)
- [Fixes Applied](#fixes-applied)
- [Upstream PR Plan](#upstream-pr-plan)
- [Testing Checklist](#testing-checklist)

---

## Overview

Copybara's migration to Bazel 9 required fixes across multiple repositories due to:
- Breaking changes in Bazel 9's provider APIs (JavaInfo, CcInfo, ProtoInfo)
- Deprecated/removed flags (`incompatible_use_toolchain_transition`, `ctx.resolve_tools`)
- Maven dependency version conflicts in bzlmod multi-module resolution
- Missing autoloads for rules (sh_binary from rules_shell)

**Build target:** `//java/com/google/copybara:copybara_deploy.jar`

---

## Issues Encountered

### 1. rules_graalvm - Provider API Changes

**Error:**
```
name 'JavaInfo' is not defined
name 'CcInfo' is not defined
```

**Root Cause:** Bazel 9 requires explicit imports for providers that were previously auto-loaded.

**Fix:** Fork with explicit imports:
```starlark
load("@rules_java//java/common:java_info.bzl", "JavaInfo")
load("@rules_cc//cc/common:cc_info.bzl", "CcInfo")
```

**Tracking:**
- Fork: https://github.com/albertocavalcante/fork-rules_graalvm (branch: bazel9-compat)
- Upstream PR: https://github.com/sgammon/rules_graalvm/pull/572
- Issue: https://github.com/sgammon/rules_graalvm/issues/555 (ctx.resolve_tools)

---

### 2. rules_jvm_external - sh_binary Autoload

**Error:**
```
name 'sh_binary' is not defined (in @maven BUILD file)
```

**Root Cause:** rules_jvm_external 6.5 generates BUILD files using `sh_binary` without loading it. Bazel 9 removed autoloads.

**Fix:** Upgrade to rules_jvm_external 6.9 which:
- Properly loads sh_binary from rules_shell
- Includes vendoring support natively (no patch needed)

```starlark
bazel_dep(name = "rules_jvm_external", version = "6.9")
bazel_dep(name = "rules_shell", version = "0.6.1")
```

---

### 3. io_bazel - Missing error_prone_annotations Dependency

**Error:**
```
error: cannot find symbol
import com.google.errorprone.annotations.Keep;
```

**Root Cause:** io_bazel's starlark annotation processor and logging utility depend on error_prone_annotations but don't declare it in their BUILD files.

**Fix:** Patch `src/main/java/net/starlark/java/annot/BUILD` and `src/main/java/com/google/devtools/build/lib/util/BUILD`:
```starlark
deps = [
    "//third_party:guava",
    "//third_party:error_prone_annotations",  # Added
    "//third_party:jsr305",
],
```

---

### 4. io_bazel - fastutil_file Target Missing

**Error:**
```
no such target '@maven//:it_unimi_dsi_fastutil_file'
```

**Root Cause:** io_bazel's `third_party/BUILD` uses a complex genrule with ProGuard to strip fastutil. This genrule expects a `_file` target that rules_jvm_external 6.9 doesn't generate by default.

**Fix:** Patch `third_party/BUILD` to use simple alias:
```starlark
# Before: Complex genrule with proguard stripping
# After: Simple alias
alias(
    name = "fastutil",
    actual = "@maven//:it_unimi_dsi_fastutil",
)
```

---

### 5. Gson Version Conflict - Missing Strictness Enum

**Error:**
```
error: cannot find symbol
import com.google.gson.Strictness;
```

**Root Cause:** Multiple modules contribute to `@maven`:
- copybara: gson 2.10.1
- grpc-java: gson 2.8.9
- protobuf: gson 2.12.1

Resolution picked 2.8.9 (oldest), but io_bazel requires `Strictness` enum added in 2.11.0.

**Fix:**
1. Update copybara_maven to gson 2.11.0
2. Add `version_conflict_policy = "pinned"` to prefer explicit versions
3. Add `maven.override` to force copybara_maven version:

```starlark
maven.install(
    name = "copybara_maven",
    artifacts = [
        "com.google.code.gson:gson:2.11.0",
        # ...
    ],
    version_conflict_policy = "pinned",
)

maven.override(
    coordinates = "com.google.code.gson:gson",
    target = "@copybara_maven//:com_google_code_gson_gson",
)
```

---

### 6. error_prone_annotations Version Conflict - Missing @Keep

**Error:**
```
error: cannot find symbol
import com.google.errorprone.annotations.Keep;
```

**Root Cause:** Resolution picked error_prone_annotations 2.5.1 (from transitive deps) instead of 2.44.0. The `@Keep` annotation was added in a later version.

**Fix:** Same pattern as gson - explicit version + override:
```starlark
maven.install(
    name = "copybara_maven",
    artifacts = [
        "com.google.errorprone:error_prone_annotations:2.44.0",
    ],
)

maven.override(
    coordinates = "com.google.errorprone:error_prone_annotations",
    target = "@copybara_maven//:com_google_errorprone_error_prone_annotations",
)
```

---

### 7. rules_foreign_cc - Removed Flag

**Error:**
```
incompatible_use_toolchain_transition is not a valid option
```

**Root Cause:** rules_foreign_cc 0.10.1 uses `incompatible_use_toolchain_transition` which was removed in Bazel 8+.

**Fix:** Upgrade to rules_foreign_cc 0.15.1:
```starlark
single_version_override(
    module_name = "rules_foreign_cc",
    version = "0.15.1",
)
```

---

## Fixes Applied

### MODULE.bazel Changes

| Dependency | Before | After | Reason |
|------------|--------|-------|--------|
| bazel_skylib | 1.8.1 | 1.8.2 | Match resolved version |
| rules_cc | 0.2.13 | 0.2.14 | Match resolved version |
| rules_jvm_external | 6.5 | 6.9 | sh_binary fix, native vendoring |
| rules_shell | 0.3.0 | 0.6.1 | Required by rules_jvm_external 6.9 |
| rules_python | 1.4.1 | 1.7.0 | Match resolved version |
| rules_foreign_cc | 0.10.1 | 0.15.1 | Remove deprecated flag |
| gson (copybara_maven) | 2.10.1 | 2.11.0 | Strictness enum |

### Patch: third_party/io_bazel_starlark_annot.patch

Patches applied to io_bazel:
1. Add `error_prone_annotations` to starlark annot deps
2. Add `error_prone_annotations` to logging deps
3. Simplify fastutil to alias (skip proguard stripping)

### .bazelrc Workaround

```
# ctx.resolve_tools deprecated in Bazel 8+ (rules_graalvm issue #555)
build --noincompatible_disallow_ctx_resolve_tools
```

---

## Upstream PR Plan

### Priority 1: Direct Blockers (Required for Bazel 9)

#### PR 1.1: rules_graalvm - Bazel 9 Provider Imports
- **Repo:** https://github.com/sgammon/rules_graalvm
- **Branch:** `bazel9-provider-imports`
- **Changes:**
  - Explicit JavaInfo import from `@rules_java//java/common:java_info.bzl`
  - Explicit CcInfo import from `@rules_cc//cc/common:cc_info.bzl`
  - Move rules_cc from dev_dependency to regular dependency
- **Status:** PR #572 open, needs review
- **Workaround:** git_override to fork

#### PR 1.2: rules_graalvm - ctx.resolve_tools Deprecation
- **Repo:** https://github.com/sgammon/rules_graalvm
- **Branch:** `fix-ctx-resolve-tools`
- **Changes:**
  - Replace `ctx.resolve_tools()` with toolchain resolution
- **Status:** Issue #555 open
- **Workaround:** `--noincompatible_disallow_ctx_resolve_tools`

### Priority 2: Copybara-Specific

#### PR 2.1: Copybara - Bazel 9 bzlmod Migration
- **Repo:** https://github.com/google/copybara
- **Branch:** `bazel9-bzlmod`
- **Changes:**
  - Bump rules_jvm_external to 6.9
  - Bump rules_shell to 0.6.1
  - Bump rules_foreign_cc to 0.15.1
  - Update copybara_maven gson to 2.11.0
  - Add error_prone_annotations to copybara_maven
  - Add maven.override directives for version conflicts
  - Add version_conflict_policy = "pinned"
- **Dependencies:** None (self-contained)

#### PR 2.2: Copybara - io_bazel Patch Updates
- **Repo:** https://github.com/google/copybara
- **Branch:** `io-bazel-deps-fix`
- **Changes:**
  - Patch io_bazel to add error_prone_annotations deps
  - Patch io_bazel to simplify fastutil (skip proguard)
- **Dependencies:** PR 2.1

### Priority 3: Upstream Bazel (Long-term)

#### PR 3.1: Bazel - Add error_prone_annotations to Starlark Annot
- **Repo:** https://github.com/bazelbuild/bazel
- **Branch:** `starlark-annot-error-prone`
- **Changes:**
  - Add error_prone_annotations to `src/main/java/net/starlark/java/annot/BUILD`
  - Add error_prone_annotations to `src/main/java/com/google/devtools/build/lib/util/BUILD`
- **Impact:** Fixes dependency for all consumers of io_bazel
- **Note:** Low priority - patch works for copybara

---

## Testing Checklist

### Local Build Verification

```bash
# Clean build
bazel clean --expunge

# Build deploy jar
bazel build //java/com/google/copybara:copybara_deploy.jar

# Run tests
bazel test //javatests/com/google/copybara/...
```

### CI Verification

- [ ] GitHub Actions workflow passes
- [ ] Native image builds successfully (GraalVM)
- [ ] All platforms tested (linux-x64, linux-arm64, macos-arm64, macos-x64)

### Regression Testing

- [ ] Copybara basic operations work (copy, move, transform)
- [ ] Git integration works
- [ ] All Starlark APIs functional

---

## Appendix: Full Dependency Graph

```
copybara (MODULE.bazel)
├── rules_graalvm (git_override -> fork)
│   ├── rules_java
│   └── rules_cc
├── rules_jvm_external (6.9)
│   └── rules_shell (0.6.1)
├── grpc-java (1.78.0)
│   └── protobuf
├── io_bazel (non_module_dep, patched)
│   └── @maven (shared with copybara)
└── copybara_maven
    ├── gson:2.11.0
    ├── error_prone_annotations:2.44.0
    └── ... (other deps)
```

## References

- [Bazel 9 Release Notes](https://github.com/bazelbuild/bazel/releases/tag/9.0.0)
- [bzlmod Migration Guide](https://bazel.build/external/migration)
- [rules_jvm_external bzlmod docs](https://github.com/bazel-contrib/rules_jvm_external/blob/master/docs/bzlmod.md)
- [Bazel Provider Migration](https://github.com/bazelbuild/bazel/issues/27010)
