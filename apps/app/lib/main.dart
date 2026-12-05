import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'app.dart';
import 'data/local/app_database.dart';

/// نقطة دخول تطبيق الريف المصري.
///
/// يتم تهيئة قاعدة البيانات المحلية أولًا (لعمل القراءة دون اتصال)، ثم Supabase
/// إذا توفرت بيانات الاعتماد عبر `--dart-define`. إن تعذر فتح التخزين المحلي
/// (مثل نسخة الويب قبل توفير أصول `sql.js`) يستمر التطبيق وتوضح الشاشات السبب.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  AppDatabase? database;
  try {
    final candidate = AppDatabase();
    // Force the executor open now so a missing native/web driver is handled
    // here instead of failing on the first user tap.
    await candidate.customSelect('SELECT 1').get();
    database = candidate;
  } catch (error) {
    try {
      await database?.close();
    } catch (_) {
      // The executor never opened; nothing to close.
    }
    database = null;
    debugPrint('Local offline database unavailable: $error');
  }

  runApp(AlrifApp(database: database));
}
