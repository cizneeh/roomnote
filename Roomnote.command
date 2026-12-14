#!/bin/zsh
set -eu
cd "${0:A:h}"
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"
url="http://127.0.0.1:${PORT:-4327}"
if curl --fail --silent --max-time 2 "$url/api/version" | grep -q '"revision"'; then
  open -a Safari "$url/"
  exit 0
fi
if ! command -v npm >/dev/null; then
  echo "Node.js と npm をインストールしてください。"
  exit 1
fi
if [[ ! -x node_modules/.bin/esbuild ]]; then
  npm ci
fi
npm run build
(
  for attempt in {1..50}; do
    if curl --silent --fail "$url/api/version" | grep -q '"revision"'; then
      open -a Safari "$url/"
      exit 0
    fi
    sleep .2
  done
) &
exec node server.mjs
