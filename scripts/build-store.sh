#!/bin/zsh
# Build the release-mode App Pack (.app) used for AppGallery submission.
# Upload the unsigned .app; AppGallery re-signs it during submission.
set -eu
cd "$(dirname "$0")/../Application"
export DEVECO_SDK_HOME="${DEVECO_SDK_HOME:-/Applications/DevEco-Studio.app/Contents/sdk}"
export JAVA_HOME="${JAVA_HOME:-/Applications/DevEco-Studio.app/Contents/jbr}"
export PATH="/Applications/DevEco-Studio.app/Contents/tools/node/bin:$PATH"
node /Applications/DevEco-Studio.app/Contents/tools/hvigor/bin/hvigorw.js --mode project -p product=default -p buildMode=release assembleApp --no-daemon
