class Validators {
  Validators._();

  static String? required(String? v, [String name = 'This field']) =>
      (v == null || v.trim().isEmpty) ? '$name is required' : null;

  static String? email(String? v) {
    if (v == null || v.trim().isEmpty) return 'Email is required';
    return RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$').hasMatch(v.trim()) ? null : 'Enter a valid email address';
  }

  static String? password(String? v) {
    if (v == null || v.isEmpty) return 'Password is required';
    if (v.length < 8) return 'At least 8 characters';
    if (!RegExp(r'[A-Za-z]').hasMatch(v) || !RegExp(r'\d').hasMatch(v)) return 'Use letters and numbers';
    return null;
  }

  static String? phone(String? v) {
    if (v == null || v.trim().isEmpty) return 'Phone number is required';
    final s = v.replaceAll(RegExp(r'[\s-]'), '');
    return RegExp(r'^(\+92|0092|0)3\d{9}$').hasMatch(s) ? null : 'Use format 03001234567';
  }

  static String? cnic(String? v) {
    if (v == null || v.trim().isEmpty) return 'CNIC is required';
    return RegExp(r'^\d{5}-\d{7}-\d$').hasMatch(v.trim()) ? null : 'Format: 12345-1234567-1';
  }

  static String? minLength(String? v, int n, String name) {
    if (v == null || v.trim().length < n) return '$name must be at least $n characters';
    return null;
  }

  static String? amount(String? v, {num min = 1}) {
    final n = num.tryParse((v ?? '').replaceAll(',', ''));
    if (n == null) return 'Enter a valid amount';
    if (n < min) return 'Minimum amount is $min';
    return null;
  }
}
