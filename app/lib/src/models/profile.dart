enum UserRole {
  employee,
  engineer,
  director;

  static UserRole fromString(String? value) {
    switch (value) {
      case 'engineer':
        return UserRole.engineer;
      case 'director':
      case 'manager': // старые данные — считаем директором
        return UserRole.director;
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
      case UserRole.director:
        return 'Директор';
    }
  }

  /// Значение для записи в базу (enum user_role).
  String get value {
    switch (this) {
      case UserRole.employee:
        return 'employee';
      case UserRole.engineer:
        return 'engineer';
      case UserRole.director:
        return 'director';
    }
  }

  /// Видит ли роль «Явку», объекты и отчёты по людям.
  bool get isStaff => this == UserRole.engineer || this == UserRole.director;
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
