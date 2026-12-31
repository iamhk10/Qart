import 'package:cloud_firestore/cloud_firestore.dart';

String str(Object? v, [String fallback = '']) => v is String ? v : fallback;
double dbl(Object? v) => v is num ? v.toDouble() : 0;
int integer(Object? v, [int fallback = 0]) => v is num ? v.toInt() : fallback;
bool flag(Object? v, [bool fallback = false]) => v is bool ? v : fallback;
DateTime? date(Object? v) => v is Timestamp ? v.toDate() : null;
List<String> strings(Object? v) => v is List ? v.whereType<String>().toList() : const [];
Map<String, dynamic> map(Object? v) => v is Map ? Map<String, dynamic>.from(v) : const {};
List<Map<String, dynamic>> maps(Object? v) =>
    v is List ? v.whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList() : const [];
