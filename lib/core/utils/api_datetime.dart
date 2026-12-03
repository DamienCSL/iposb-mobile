import 'package:intl/intl.dart';

/// True when [dt] looks like a real booking time (not epoch / schema default).
bool isPlausibleApiDateTime(DateTime? dt) {
  if (dt == null) return false;
  // Schema DATE DEFAULT '1970-01-01' and Flutter epoch fallbacks.
  return dt.year > 1970;
}

/// Format for courier / shipment tiles; null when unknown so UI can hide it.
String? formatApiDateTime(
  DateTime? dt, {
  String pattern = 'MMM d, yyyy · h:mm a',
}) {
  if (!isPlausibleApiDateTime(dt)) return null;
  return DateFormat(pattern).format(dt!.toLocal());
}

/// Parse API date/datetime strings. Rejects MySQL sentinels (1970-01-01, 0000-00-00).
DateTime? parseApiDateTime(Object? raw) {
  if (raw == null) return null;
  final text = raw.toString().trim();
  if (text.isEmpty || text == 'null') return null;
  if (text.startsWith('0000-00-00') || text.startsWith('1970-01-01')) {
    return null;
  }

  final normalized = text.contains('T') ? text : text.replaceFirst(' ', 'T');
  final parsed = DateTime.tryParse(normalized) ?? DateTime.tryParse(text);
  if (!isPlausibleApiDateTime(parsed)) return null;
  return parsed;
}

/// Booking time for a job map — prefers createdAt / cn_dt_tm only (not pu_dt).
DateTime? parseJobCreatedAt(Map<String, dynamic> job) {
  return parseApiDateTime(job['createdAt']) ??
      parseApiDateTime(job['cnDtTm']) ??
      parseApiDateTime(job['cn_dt_tm']) ??
      parseApiDateTime(job['cnDate']) ??
      parseApiDateTime(job['cn_date']);
}

/// Non-null DateTime for entities that still require one; UI must use [formatApiDateTime].
DateTime jobCreatedAtOrEpoch(Map<String, dynamic> job) {
  return parseJobCreatedAt(job) ??
      DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
}
