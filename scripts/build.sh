#!/bin/zsh
set -eu
cd "$(dirname "$0")/../Application"
export DEVECO_SDK_HOME="${DEVECO_SDK_HOME:-/Applications/DevEco-Studio.app/Contents/sdk}"
export JAVA_HOME="${JAVA_HOME:-/Applications/DevEco-Studio.app/Contents/jbr}"
export PATH="/Applications/DevEco-Studio.app/Contents/tools/node/bin:$PATH"
node /Applications/DevEco-Studio.app/Contents/tools/hvigor/bin/hvigorw.js --mode module -p product=default -p module=entry@default assembleHap --no-daemon
