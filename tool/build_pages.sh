#!/usr/bin/env bash
# GitHub Pages 用に Web 版を docs/ へ書き出す。
# 使い方: tool/build_pages.sh [ベースパス]   例: tool/build_pages.sh /First-R/
set -euo pipefail
cd "$(dirname "$0")/.."
BASE="${1:-/First-R/}"
flutter build web --release --no-web-resources-cdn --base-href "$BASE"
rm -rf docs
cp -r build/web docs
find docs -name "*.symbols" -delete  # デバッグ用の大きなファイルは不要
touch docs/.nojekyll
echo "docs/ に書き出しました（base href: $BASE）"
