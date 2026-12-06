import 'package:intl/intl.dart';

final _pkr = NumberFormat.decimalPattern('en_US');

String pkr(num? v) => v == null ? '—' : 'PKR ${_pkr.format(v)}';

DateTime? parseDate(dynamic v) {
  if (v == null) return null;
  final d = DateTime.tryParse(v.toString());
  return d?.toLocal();
}

String fmtDate(dynamic v) {
  final d = parseDate(v);
  return d == null ? '—' : DateFormat('d MMM yyyy').format(d);
}

String fmtDateTime(dynamic v) {
  final d = parseDate(v);
  return d == null ? '—' : DateFormat('d MMM yyyy, h:mm a').format(d);
}

String fmtTime(dynamic v) {
  final d = parseDate(v);
  return d == null ? '' : DateFormat('h:mm a').format(d);
}

String timeAgo(dynamic v) {
  final d = parseDate(v);
  if (d == null) return '';
  final diff = DateTime.now().difference(d);
  if (diff.inMinutes < 1) return 'just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
  if (diff.inHours < 24) return '${diff.inHours}h ago';
  if (diff.inDays < 7) return '${diff.inDays}d ago';
  return fmtDate(v);
}

/// "InProgress" -> "In Progress", "TemporarilyBlocked" -> "Temporarily Blocked"
String humanize(String? s) =>
    (s ?? '').replaceAllMapped(RegExp(r'([a-z])([A-Z])'), (m) => '${m[1]} ${m[2]}');

num toNum(dynamic v) => v is num ? v : num.tryParse(v?.toString() ?? '') ?? 0;
int toInt(dynamic v) => v is int ? v : int.tryParse(v?.toString() ?? '') ?? 0;
bool toBool(dynamic v) => v == true || v == 1 || v == 'true';
