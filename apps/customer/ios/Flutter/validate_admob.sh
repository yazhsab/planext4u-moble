#!/bin/sh
set -eu
case "${CONFIGURATION:-}" in
  Release-production|Profile-production)
    case "${P4U_ADMOB_APP_ID:-}" in
      ca-app-pub-3940256099942544*) echo "error: Google sample advertising IDs cannot ship in production." >&2; exit 1 ;;
    esac
    case "${P4U_ADMOB_APP_ID:-}" in
      *[!a-z0-9~_-]*) echo "error: Invalid production advertising app identifier." >&2; exit 1 ;;
    esac
    if ! printf '%s' "${P4U_ADMOB_APP_ID:-}" | /usr/bin/grep -Eq '^ca-app-pub-[0-9]{16}~[0-9]{10}$' ||
       [ "${P4U_ADMOB_APPROVED:-}" != YES ] ||
       [ "${P4U_ADMOB_APPROVED_APP_ID:-}" != "${P4U_ADMOB_APP_ID:-}" ]; then
      echo "error: Production advertising requires an approved native AdMob app ID from protected CI." >&2
      exit 1
    fi
    ;;
esac
