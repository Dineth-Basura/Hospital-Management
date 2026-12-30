class Validators {
  Validators._();

  static String? required(String? v, [String field = 'This field']) =>
      v == null || v.trim().isEmpty ? '$field is required' : null;

  static String? email(String? v) {
    if (v == null || v.trim().isEmpty) return null;
    return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v.trim()) ? null : 'Enter a valid email';
  }

  static String? phone(String? v, {bool required = true}) {
    if (v == null || v.trim().isEmpty) return required ? 'Phone is required' : null;
    return RegExp(r'^[+0-9 ()-]{7,30}$').hasMatch(v.trim()) ? null : 'Enter a valid phone number';
  }

  static String? money(String? v, {bool required = true}) {
    if (v == null || v.trim().isEmpty) return required ? 'Amount is required' : null;
    final d = double.tryParse(v.trim());
    if (d == null || d < 0) return 'Enter a valid amount';
    return null;
  }

  static String? positiveInt(String? v, {int min = 1}) {
    final i = int.tryParse(v?.trim() ?? '');
    if (i == null || i < min) return 'Enter a whole number ≥ $min';
    return null;
  }

  static String? password(String? v) {
    if (v == null || v.isEmpty) return 'Password is required';
    if (!RegExp(r'^(?=.*[a-z])(?=.*[A-Z])(?=.*\d)(?=.*[^A-Za-z0-9]).{8,64}$').hasMatch(v)) {
      return '8+ chars with upper, lower, number and symbol';
    }
    return null;
  }

  static String? username(String? v) {
    if (v == null || v.trim().length < 3) return 'At least 3 characters';
    return RegExp(r'^[a-zA-Z0-9._-]+$').hasMatch(v.trim()) ? null : 'Letters, numbers, . _ - only';
  }
}
