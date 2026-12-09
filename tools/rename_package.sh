#!/usr/bin/env bash
# Usage: tools/rename_package.sh com.yourname.glasscalendar
# Changes the Android namespace/applicationId, moves the Kotlin package, and
# sets the iOS bundle identifier. Run from the project root, BEFORE publishing
# (installing a build with a new id creates a separate app; data does not carry over).
set -euo pipefail
NEW="${1:-}"
OLD="com.example.glass_calendar"
if [[ ! "$NEW" =~ ^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)+$ ]]; then
  echo "Invalid id. Use lowercase letters, digits, underscores and dots, e.g. com.acme.glasscalendar" >&2
  exit 1
fi
[[ "$NEW" == "$OLD" ]] && { echo "Already $OLD"; exit 0; }
[[ -f android/app/build.gradle ]] || { echo "Run from the project root." >&2; exit 1; }

KT=android/app/src/main/kotlin
OLD_DIR="$KT/${OLD//.//}"
NEW_DIR="$KT/${NEW//.//}"
[[ -d "$OLD_DIR" ]] || { echo "Kotlin dir $OLD_DIR not found (already renamed?)" >&2; exit 1; }

mkdir -p "$NEW_DIR"
mv "$OLD_DIR"/*.kt "$NEW_DIR"/
sed -i "s/^package ${OLD//./\\.}/package $NEW/" "$NEW_DIR"/*.kt
sed -i "s/${OLD//./\\.}/$NEW/g" android/app/build.gradle
# Remove now-empty old directories.
d="$OLD_DIR"
while [[ "$d" != "$KT" ]]; do rmdir "$d" 2>/dev/null || break; d="$(dirname "$d")"; done

# iOS bundle id (RunnerTests keeps its suffix).
sed -i "s/com\.example\.glassCalendar/$NEW/g" ios/Runner.xcodeproj/project.pbxproj

echo "Done. Now run: flutter clean && flutter pub get"
echo "Also set up android/key.properties for release signing (see android/app/build.gradle)."
