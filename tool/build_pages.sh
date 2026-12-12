#!/usr/bin/env bash
# GitHub Pages 用に Web 版を docs/ へ書き出す。
# 使い方: tool/build_pages.sh [ベースパス]   例: tool/build_pages.sh /First-R/
set -euo pipefail
cd "$(dirname "$0")/.."
BASE="${1:-/First-R/}"
flutter build web --release --no-web-resources-cdn --base-href "$BASE"
# docs/schedule.txt（予定ファイル）は書き換えた中身を消さないよう残す。無ければ web/schedule.txt の雛形を使う
KEEP=""
if [ -f docs/schedule.txt ]; then
  KEEP="$(mktemp)"
  cp docs/schedule.txt "$KEEP"
fi
rm -rf docs
cp -r build/web docs
if [ -n "$KEEP" ]; then
  cp "$KEEP" docs/schedule.txt
  rm -f "$KEEP"
fi
find docs -name "*.symbols" -delete  # デバッグ用の大きなファイルは不要
touch docs/.nojekyll
echo "docs/ に書き出しました（base href: $BASE）"
