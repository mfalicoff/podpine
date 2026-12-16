#!/bin/sh
# sentry_flutter uses Sentry's static library, which Xcode links into its own
# Sentry.framework while archiving. Xcode writes no dSYM for that binary, so
# App Store Connect warns "The archive did not include a dSYM for the
# Sentry.framework". Sentry ships the library stripped, so this dSYM carries
# little debug info, but it has the matching UUID, which is all Apple checks.
set -eu

# A read-only Flutter SDK (such as one from the Nix store) gives the copied
# Flutter.framework.dSYM read-only folders. Xcode then cannot delete them
# when it cleans before the next archive ("Runner couldn't be removed").
for dsym in \
  "${BUILT_PRODUCTS_DIR:-/nonexistent}"/*.framework.dSYM \
  "${DWARF_DSYM_FOLDER_PATH:-/nonexistent}"/*.framework.dSYM; do
  if [ -e "$dsym" ]; then chmod -R u+w "$dsym"; fi
done

[ "${DEBUG_INFORMATION_FORMAT:-}" = "dwarf-with-dsym" ] || exit 0

for binary in \
  "${TARGET_BUILD_DIR}/${FRAMEWORKS_FOLDER_PATH}/Sentry.framework/Sentry" \
  "${BUILT_PRODUCTS_DIR}/PackageFrameworks/Sentry.framework/Sentry"; do
  if [ -f "$binary" ]; then
    dsym="${DWARF_DSYM_FOLDER_PATH}/Sentry.framework.dSYM"
    rm -rf "$dsym"
    # Expected: "no debug symbols in executable"; anything else is shown.
    xcrun dsymutil "$binary" -o "$dsym" 2>&1 | grep -v "no debug symbols" || true
    exit 0
  fi
done

echo "note: Sentry.framework not found; skipping its dSYM."
