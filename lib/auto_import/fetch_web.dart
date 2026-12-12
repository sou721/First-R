// Web 版：同じサイトの schedule.txt をキャッシュを使わずに取得する

import 'dart:js_interop';

import 'package:web/web.dart' as web;

const bool scheduleFileSupported = true;

Future<String?> fetchScheduleFile(Uri url) async {
  final res = await web.window
      .fetch(
        url.toString().toJS,
        // ブラウザのキャッシュを読まず、保存もしない
        web.RequestInit(cache: 'no-store', credentials: 'same-origin'),
      )
      .toDart;
  if (!res.ok) return null; // 404 など（ファイルが無い）
  return (await res.text().toDart).toDart;
}
