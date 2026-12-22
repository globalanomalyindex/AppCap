#!/bin/sh
# PROTOTYPE, throwaway. macOS, with Node 22 or later, Xcode's command line tools and Google Chrome.
#   ./run.sh             builds it, then runs every check that needs no website and opens no window (about four minutes)
#   ./run.sh visible     real windows on your screen for half a minute, once nobody has used the computer for 45 seconds
#   ./run.sh apps        four public web apps
#   ./run.sh idle        leaves the connection alone for six minutes, then uses it
#   ./run.sh passwords   tries to get a typed password into the data in some 50 ways (loads React and Vue from the web)
#   ./run.sh GROUP...    any group of test.mjs. visible, browsers and versions need Chrome for Testing, as installed by Playwright
set -e
cd "$(dirname "$0")"; node build.mjs
if [ "$1" = passwords ]; then shift; node passwords.mjs "$@"; elif [ $# -gt 0 ]; then node test.mjs "$@"; else node test.mjs page first link renew trap private bar permissions speed; node same.mjs; node passwords.mjs ways where during events same record; fi
