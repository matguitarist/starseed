#!/bin/zsh
# Shoots the app's pages in light and dark, on sample data, into /tmp/Starseed-shots.
# APP_SNAPSHOT_PAGES=installed,settings tools/snap.sh shoots only those; APP_LANGUAGE=fr shoots them in French.
set -eu
cd "${0:A:h:h}"
app=${APP:-dist/Starseed.app}
store=/tmp/Starseed-snap.json
shots=${APP_SNAPSHOT:-/tmp/Starseed-shots}
tools/make_test_home.py ${store:r}-home
APP_STORE=$store APP_SNAPSHOT=$shots "$app/Contents/MacOS/Starseed" -AppleLanguages "(${APP_LANGUAGE:-en})" \
    -ApplePersistenceIgnoreState YES
