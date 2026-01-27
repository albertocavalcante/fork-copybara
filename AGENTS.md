# Agent Guidelines

Guidelines for AI agents (Claude, Copilot, etc.) working on this repository.

## Tagging Convention

When creating tags to trigger CI builds, use the following format:

```
v{YYYYMMDD}-{author}.{branch}.{seq}
```

### Components

| Component | Description | Example |
|-----------|-------------|---------|
| `YYYYMMDD` | Date in ISO format | `20260127` |
| `author` | The human owner's name or `ci` for automated builds | `alberto`, `ci` |
| `branch` | Branch name or feature being built | `native-image`, `main`, `fix-logging` |
| `seq` | Sequential number for same-day builds (optional) | `1`, `2`, `3` |

**IMPORTANT:** Always use the human owner's name (e.g., `alberto`) as the author. Never use AI model names like "claude", "copilot", "agent", etc. The human is responsible for the release, not the AI assistant.

### Examples

```bash
# Release from native-image branch
v20260127-alberto.native-image.1

# CI automated weekly build
v20260127-ci.main

# Second build on same day
v20260127-alberto.native-image.2

# Fix for logging issue
v20260127-alberto.fix-logging.1
```

### Creating Tags

```bash
# Create and push a tag
git tag v20260127-alberto.native-image.1
git push origin v20260127-alberto.native-image.1

# Delete a tag (if needed)
git tag -d v20260127-alberto.native-image.1
git push origin --delete v20260127-alberto.native-image.1
```

### Production Releases

For production releases (merged to main, stable), use the simple format:

```
v{YYYYMMDD}
```

Example: `v20260127`

### Prerelease Tags

Releases are automatically marked as **prerelease** if the version contains:
- `-test`
- `-rc`
- `-alpha`
- `-beta`

Regular tags like `v20260127-alberto.native-image.1` are NOT prereleases - they are full releases.

### Homebrew Tap Automation

The CI workflow automatically updates the homebrew-tap formula when a release is created. This requires the Eukia GitHub App to be configured with:
- `EUKIA_APP_ID` (repository variable)
- `EUKIA_APP_PRIVATE_KEY` (repository secret)

If the app is not configured, manually update `Formula/copybara.rb` in the homebrew-tap repo.

## Native Image Builds

### Reflection Config Updates

When updating `graalvm/reflect-config.json`:

1. **Identify the issue** - Check error messages for missing classes
2. **Add reflection entries** - Include all constructors/methods needed
3. **Test locally** (if GraalVM installed):
   ```bash
   bazel build //graalvm:copybara-native
   ```
4. **Or trigger CI** - Create a tag to build on all platforms

### Using the Tracing Agent

To discover missing reflection entries:

```bash
# Run with test scenarios
./scripts/generate-graalvm-config.sh --run-tests

# Merge with existing config
./scripts/generate-graalvm-config.sh --run-tests --merge
```

### Common Missing Classes

If you see these errors, add the corresponding entries to `reflect-config.json`:

| Error | Missing Class |
|-------|---------------|
| `ClassNotFoundException: java.util.logging.FileHandler` | `java.util.logging.FileHandler` |
| `JCommander validator instantiation` | Validator classes in `com.google.copybara.jcommander.*` |
| `NoValueValidator` | `com.beust.jcommander.validators.NoValueValidator` |

## Homebrew Tap Updates

After a successful native image build:

1. Get the new SHA256 checksums from the release artifacts
2. Update `Formula/copybara.rb` in `homebrew-tap` repo:
   ```ruby
   version "20260127-alberto.native-image.1"
   # Update sha256 for each platform
   ```
3. Test installation:
   ```bash
   brew reinstall albertocavalcante/tap/copybara
   copybara --help
   ```

## File Locations

| Purpose | Path |
|---------|------|
| Native image configs | `graalvm/` |
| Reflection config | `graalvm/reflect-config.json` |
| CI workflow | `.github/workflows/native-release.yaml` |
| Config generator script | `scripts/generate-graalvm-config.sh` |
| Bazel native image rules | `graalvm/BUILD` |
