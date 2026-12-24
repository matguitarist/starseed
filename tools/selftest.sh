#!/bin/zsh
# Runs the app's self-test on sample data in /tmp. Exit code 0 when every check passed.
# APP_LANGUAGE=fr tools/selftest.sh runs it in French. APP=<path> tests another copy of the app.
set -eu
cd "${0:A:h:h}"
app=${APP:-dist/Starseed.app}
store=/tmp/Starseed-self.json
tools/make_test_home.py ${store:r}-home
APP_STORE=$store "$app/Contents/MacOS/Starseed" -AppleLanguages "(${APP_LANGUAGE:-en})" \
    -ApplePersistenceIgnoreState YES --selftest
