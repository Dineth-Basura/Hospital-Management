import 'role.dart';

class AuthUser {
  AuthUser({
    required this.id,
    required this.username,
    required this.fullName,
    required this.role,
    this.email,
    this.mustChangePassword = false,
    this.doctorId,
    this.patientId,
    this.hasPassword = true,
  });

  final int id;
  final String username;
  final String fullName;
  final String? email;
  final Role role;
  final bool mustChangePassword;
  final int? doctorId;
  final int? patientId;

  /// False for patients who only sign in with Google.
  final bool hasPassword;

  factory AuthUser.fromJson(Map<String, dynamic> j) => AuthUser(
        id: j['id'] as int,
        username: j['username'] as String,
        fullName: j['fullName'] as String,
        email: j['email'] as String?,
        role: Role.fromCode(j['role'] as String),
        mustChangePassword: j['mustChangePassword'] as bool? ?? false,
        doctorId: j['doctorId'] as int?,
        patientId: j['patientId'] as int?,
        hasPassword: j['hasPassword'] as bool? ?? true,
      );

  String get initials {
    final parts = fullName.replaceAll('Dr. ', '').split(' ').where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    return (parts.first[0] + (parts.length > 1 ? parts.last[0] : '')).toUpperCase();
  }
}
