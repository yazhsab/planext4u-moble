#!/bin/sh
set -eu

case "${CONFIGURATION:-}" in
  *-development) flavor=development ;;
  *-staging) flavor=staging ;;
  Release-production) flavor=production ;;
  *) exit 0 ;;
esac

config="${PROJECT_DIR:?}/Runner/Firebase/$flavor/GoogleService-Info.plist"
# The existing protected production workflow writes this legacy location.
if [ "$flavor" = production ] && [ ! -f "$config" ]; then
  config="$PROJECT_DIR/Runner/GoogleService-Info.plist"
fi
resource="${TARGET_BUILD_DIR:?}/${UNLOCALIZED_RESOURCES_FOLDER_PATH:?}/GoogleService-Info.plist"
if [ ! -f "$config" ]; then
  rm -f "$resource"
  case "${CONFIGURATION:-}:${PLATFORM_NAME:-}:${CODE_SIGNING_ALLOWED:-YES}" in
    Release-staging:iphoneos:YES|Release-production:iphoneos:YES) required=1 ;;
    *) required=${P4U_REQUIRE_FIREBASE:-0} ;;
  esac
  if [ "$required" = 1 ]; then
    echo "error: The $flavor iOS build requires its protected Firebase configuration." >&2
    exit 1
  fi
  exit 0
fi

bundle_id=$(/usr/bin/plutil -extract BUNDLE_ID raw "$config" 2>/dev/null) || bundle_id=
if [ -z "$bundle_id" ] || [ "$bundle_id" != "${PRODUCT_BUNDLE_IDENTIFIER:?}" ]; then
  echo "error: The Firebase configuration must match the $flavor bundle identifier." >&2
  exit 1
fi
app_id=$(/usr/bin/plutil -extract GOOGLE_APP_ID raw "$config" 2>/dev/null) || app_id=
if ! printf '%s' "$app_id" | /usr/bin/grep -Eq '^1:[0-9]+:ios:[0-9a-f]+$'; then
  echo "error: The Firebase configuration does not contain a valid iOS app ID." >&2
  exit 1
fi
info="$TARGET_BUILD_DIR/${INFOPLIST_PATH:?}"
if [ ! -f "$info" ]; then
  echo "error: Xcode must generate Info.plist before Firebase configuration is bundled." >&2
  exit 1
fi
# The first URL type belongs to the role's existing deep link. Keep the
# provider callbacks in a separate entry and replace it on incremental builds.
buddy=/usr/libexec/PlistBuddy
"$buddy" -c 'Delete :CFBundleURLTypes:1' "$info" >/dev/null 2>&1 || :
"$buddy" -c 'Add :CFBundleURLTypes:1 dict' "$info"
"$buddy" -c 'Add :CFBundleURLTypes:1:CFBundleURLSchemes array' "$info"
callback="app-$(printf '%s' "$app_id" | /usr/bin/tr ':' '-')"
"$buddy" -c "Add :CFBundleURLTypes:1:CFBundleURLSchemes:0 string $callback" "$info"

case "$bundle_id" in
  net.planext4u.customer*)
    client=$(/usr/bin/plutil -extract CLIENT_ID raw "$config" 2>/dev/null) || client=
    reversed=$(/usr/bin/plutil -extract REVERSED_CLIENT_ID raw "$config" 2>/dev/null) || reversed=
    if ! printf '%s' "$client" | /usr/bin/grep -Eq '^[A-Za-z0-9-]+\.apps\.googleusercontent\.com$' ||
       ! printf '%s' "$reversed" | /usr/bin/grep -Eq '^com\.googleusercontent\.apps\.[A-Za-z0-9-]+$' ||
       [ "$reversed" != "com.googleusercontent.apps.${client%.apps.googleusercontent.com}" ]; then
      echo "error: Customer Firebase configuration is missing matching Google OAuth client IDs." >&2
      exit 1
    fi
    "$buddy" -c 'Delete :GIDClientID' "$info" >/dev/null 2>&1 || :
    "$buddy" -c "Add :GIDClientID string $client" "$info"
    "$buddy" -c "Add :CFBundleURLTypes:1:CFBundleURLSchemes:1 string $reversed" "$info"
    ;;
esac

/usr/bin/install -m 0644 "$config" "$resource"
