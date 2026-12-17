#!/usr/bin/env bash
# GitHub Pages 用に Web 版を docs/ へ書き出す。
# 使い方: tool/build_pages.sh [ベースパス]   例: tool/build_pages.sh /First-R/
set -euo pipefail
cd "$(dirname "$0")/.."
BASE="${1:-/First-R/}"
flutter build web --release --no-web-resources-cdn --base-href "$BASE"
# docs/ に直接置いた .txt（schedule.txt の予定ファイル、morning.txt など）は消さずに残す。
# schedule.txt が無ければ web/schedule.txt の雛形を使う
KEEP="$(mktemp -d)"
if compgen -G "docs/*.txt" >/dev/null; then
  cp docs/*.txt "$KEEP"/
fi
rm -rf docs
cp -r build/web docs
if compgen -G "$KEEP/*.txt" >/dev/null; then
  cp "$KEEP"/*.txt docs/
fi
rm -rf "$KEEP"
find docs -name "*.symbols" -delete  # デバッグ用の大きなファイルは不要
touch docs/.nojekyll
echo "docs/ に書き出しました（base href: $BASE）"
