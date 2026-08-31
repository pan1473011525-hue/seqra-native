#!/bin/zsh
set -euo pipefail

"/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" \
  --headless=new \
  --disable-gpu \
  --hide-scrollbars \
  --force-device-scale-factor=1 \
  --window-size=1600,1000 \
  --user-data-dir=/tmp/seqra-quiet-workspace-chrome-v2 \
  --screenshot="/Users/monarch/Documents/工作快速排期/design-previews/seqra-quiet-workspace-today-v1.png" \
  "file:///Users/monarch/Documents/工作快速排期/design-previews/seqra-quiet-workspace-today-v1.html"
