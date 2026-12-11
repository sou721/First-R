// 通知（仕様書 5-5）
//  - 予定の開始時刻にローカル通知
//  - iOSは同時に64件までしか予約できないため、直近から順に登録する
//  - 名言通知は設定時刻に毎日（日替わりの文章にするため7日分を個別に予約）

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'l10n.dart';
import 'logic.dart';
import 'models.dart';
import 'quotes.dart';
import 'store.dart';

const int kMaxPendingNotifications = 64;
const int kQuoteDays = 7;

/// 通知が使えるプラットフォームか
bool get notificationsSupported =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.macOS);

/// 予約する予定の開始通知を、現在時刻より後のものから直近順に選ぶ
List<(Event, DateTime)> upcomingEventStarts(Iterable<Event> events, DateTime now, int limit) {
  final list = <(Event, DateTime)>[];
  for (final e in events) {
    if (!e.notify) continue;
    final d = parseDateKey(e.date);
    final at = DateTime(d.year, d.month, d.day, 0, e.startMinute);
    if (at.isAfter(now)) list.add((e, at));
  }
  list.sort((a, b) => a.$2.compareTo(b.$2));
  return list.take(limit).toList();
}

class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;
  Timer? _debounce;

  Future<void> init() async {
    if (!notificationsSupported) return;
    try {
      tzdata.initializeTimeZones();
      final info = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(info.identifier));
    } catch (_) {
      // タイムゾーンが取れなければUTCのまま
    }
    const darwin = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: darwin,
        macOS: darwin,
      ),
    );
    _ready = true;
  }

  Future<void> requestPermission() async {
    if (!_ready) return;
    await _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>()?.requestPermissions(
      alert: true,
      sound: true,
      badge: true,
    );
    await _plugin.resolvePlatformSpecificImplementation<MacOSFlutterLocalNotificationsPlugin>()?.requestPermissions(
      alert: true,
      sound: true,
      badge: true,
    );
    await _plugin
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();
  }

  /// 予定の保存・変更・削除のたびに呼ぶ。連続した変更はまとめて処理する。
  void scheduleRefresh(AppStore store, String languageCode) {
    if (!_ready) return;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 800), () => refresh(store, languageCode));
  }

  Future<void> refresh(AppStore store, String languageCode) async {
    if (!_ready) return;
    final l = L10n(languageCode);
    final s = store.settings;
    await _plugin.cancelAll();

    const details = NotificationDetails(
      android: AndroidNotificationDetails('events', 'Events', importance: Importance.high, priority: Priority.high),
      iOS: DarwinNotificationDetails(),
      macOS: DarwinNotificationDetails(),
    );
    const quoteDetails = NotificationDetails(
      android: AndroidNotificationDetails('quotes', 'Quotes'),
      iOS: DarwinNotificationDetails(),
      macOS: DarwinNotificationDetails(),
    );

    final now = DateTime.now();
    var budget = kMaxPendingNotifications;
    var id = 1;

    if (s.quoteNotify) {
      final quotes = quotesFor(languageCode);
      for (var i = 0; i < kQuoteDays + 1 && budget > 0; i++) {
        final d = addDays(now, i);
        final at = DateTime(d.year, d.month, d.day, 0, s.quoteNotifyMinute);
        if (!at.isAfter(now)) continue;
        final dayOfYear = at.difference(DateTime(at.year)).inDays;
        await _schedule(id++, at, l.t('appName'), quotes[dayOfYear % quotes.length], quoteDetails);
        budget--;
      }
    }

    if (s.eventNotify) {
      for (final (e, at) in upcomingEventStarts(store.allEvents, now, budget)) {
        final range = '${formatHM(e.startMinute)} - ${formatHM(e.endMinute)}';
        await _schedule(id++, at, e.title, range, details);
      }
    }
  }

  Future<void> _schedule(int id, DateTime at, String title, String body, NotificationDetails details) =>
      _plugin.zonedSchedule(
        id: id,
        scheduledDate: tz.TZDateTime.from(at, tz.local),
        notificationDetails: details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        title: title,
        body: body,
      );
}
