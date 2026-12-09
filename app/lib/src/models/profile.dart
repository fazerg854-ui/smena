enum UserRole {
  employee,
  engineer,
  manager;

  static UserRole fromString(String? value) {
    switch (value) {
      case 'engineer':
        return UserRole.engineer;
      case 'manager':
        return UserRole.manager;
      default:
        return UserRole.employee;
    }
  }

  String get label {
    switch (this) {
      case UserRole.employee:
        return 'Сотрудник';
      case UserRole.engineer:
        return 'ИТР / прораб';
      case UserRole.manager:
        return 'Руководитель';
    }
  }
}

class Profile {
  final String id;
  final String fullName;
  final UserRole role;
  final String? faceUrl;

  Profile({
    required this.id,
    required this.fullName,
    required this.role,
    this.faceUrl,
  });

  /// Есть ли эталонное селфи для сверки на объекте.
  bool get hasFace => faceUrl != null && faceUrl!.isNotEmpty;

  factory Profile.fromMap(Map<String, dynamic> map) {
    return Profile(
      id: map['id'] as String,
      fullName: (map['full_name'] ?? '') as String,
      role: UserRole.fromString(map['role'] as String?),
      faceUrl: map['face_url'] as String?,
    );
  }
}
