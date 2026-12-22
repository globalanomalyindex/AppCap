#!/bin/sh
# PROTOTYPE, throwaway. macOS, with Node 22 or later, Xcode's command line tools and Google Chrome.
#   ./run.sh             builds it, then runs every check that needs no website and opens no window (about three minutes)
#   ./run.sh visible     real windows on your screen for half a minute, once nobody has used the computer for 45 seconds
#   ./run.sh apps        four public web apps
#   ./run.sh idle        leaves the connection alone for six minutes, then uses it
#   ./run.sh GROUP...    any group of test.mjs. visible, browsers and versions need Chrome for Testing, as installed by Playwright
set -e
cd "$(dirname "$0")"; node build.mjs
if [ $# -gt 0 ]; then node test.mjs "$@"; else node test.mjs page link renew trap private password bar permissions speed; node same.mjs; fi
