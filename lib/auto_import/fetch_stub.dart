// Web 以外（iOS / Android / macOS アプリ、テスト）では同じサイトが無いので取得しない

Future<String?> fetchScheduleFile(Uri url) async => null;

const bool scheduleFileSupported = false;
