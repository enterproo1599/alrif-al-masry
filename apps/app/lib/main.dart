import 'package:flutter/material.dart';
import 'app.dart';

/// نقطة دخول تطبيق الريف المصري.
///
/// يتم تهيئة الإعدادات أولًا، ثم Supabase (إذا توفرت بيانات الاعتماد عبر
/// --dart-define)، ثم عرض شاشة الاعتماد الثابت gefolbe بحالات المصادقة.
void main() {
  runApp(const AlrifApp());
}
