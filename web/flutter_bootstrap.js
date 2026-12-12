{{flutter_js}}
{{flutter_build_config}}

// service worker は登録しない（schedule.txt などをキャッシュさせず、毎回最新を読むため）
_flutter.loader.load();
