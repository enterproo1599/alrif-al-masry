import 'package:alrif_shared/alrif_shared.dart';

/// Canonical account roles shipped in migration 0001.
enum UserRole {
  contractor('contractor', 'مقاول'),
  surveyConsultant('survey_consultant', 'استشاري مساحة'),
  consultantEngineer('consultant_engineer', 'مهندس استشاري'),
  ownerEngineer('owner_engineer', 'مهندس المالك'),
  projectSupervisor('project_supervisor', 'مشرف مشروع'),
  superAdmin('super_admin', 'مدير النظام'),
  guest('guest', 'ضيف');

  const UserRole(this.dbValue, this.arabicLabel);
  final String dbValue;
  final String arabicLabel;

  static UserRole? tryParse(String? value) {
    for (final role in UserRole.values) {
      if (role.dbValue == value) return role;
    }
    return null;
  }

  bool get isStaff => switch (this) {
        surveyConsultant ||
        consultantEngineer ||
        ownerEngineer ||
        projectSupervisor =>
          true,
        _ => false,
      };

  bool get isAdmin => this == superAdmin;
  bool get isReadOnly => this == guest;
}

enum ActivationStatus {
  pending('pending', 'بانتظار التفعيل'),
  active('active', 'نشط'),
  suspended('suspended', 'موقوف');

  const ActivationStatus(this.dbValue, this.arabicLabel);
  final String dbValue;
  final String arabicLabel;

  static ActivationStatus tryParse(String? value) {
    for (final status in ActivationStatus.values) {
      if (status.dbValue == value) return status;
    }
    return ActivationStatus.pending;
  }
}

enum Affiliation {
  company('company', 'شركة'),
  consultantOffice('consultant_office', 'مكتب استشاري'),
  owner('owner', 'جهة المالك'),
  guest('guest', 'ضيف');

  const Affiliation(this.dbValue, this.arabicLabel);
  final String dbValue;
  final String arabicLabel;

  static Affiliation tryParse(String? value) {
    for (final affiliation in Affiliation.values) {
      if (affiliation.dbValue == value) return affiliation;
    }
    return Affiliation.guest;
  }
}

class CompanyRef {
  const CompanyRef({required this.id, required this.name, this.code});
  final String id;
  final String name;
  final String? code;

  factory CompanyRef.fromJson(Map<String, dynamic> json) => CompanyRef(
        id: json['id'] as String,
        name: json['name'] as String? ?? '',
        code: json['code'] as String?,
      );

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'code': code};
}

/// A profile row enriched with its company when the caller may see it.
class AppUser {
  const AppUser({
    required this.id,
    required this.fullName,
    required this.role,
    required this.affiliation,
    required this.activationStatus,
    required this.isActive,
    this.email,
    this.phone,
    this.companyId,
    this.companyName,
    this.entityName,
    this.isAnonymous = false,
  });

  final String id;
  final String fullName;
  final String? email;
  final String? phone;
  final UserRole role;
  final Affiliation affiliation;
  final ActivationStatus activationStatus;
  final bool isActive;
  final String? companyId;
  final String? companyName;
  final String? entityName;
  final bool isAnonymous;

  bool get canEnter => isActive && activationStatus == ActivationStatus.active;

  String get displayName {
    final name = fullName.trim();
    if (name.isNotEmpty) return name;
    if (isAnonymous) return 'ضيف';
    return email?.split('@').first ?? 'مستخدم';
  }

  String get initials {
    final parts =
        fullName.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
    if (parts.isEmpty) return '؟';
    if (parts.length == 1) return parts.first.substring(0, 1);
    return '${parts.first.substring(0, 1)}${parts.last.substring(0, 1)}';
  }

  factory AppUser.fromProfileJson(Map<String, dynamic> json) {
    final companyJson = json['companies'];
    final company = companyJson is Map<String, dynamic>
        ? CompanyRef.fromJson(companyJson)
        : null;
    return AppUser(
      id: json['id'] as String,
      fullName: json['full_name'] as String? ?? '',
      email: json['email'] as String?,
      phone: json['phone'] as String?,
      role: UserRole.tryParse(json['role'] as String?) ?? UserRole.guest,
      affiliation: Affiliation.tryParse(json['affiliation'] as String?),
      activationStatus:
          ActivationStatus.tryParse(json['activation_status'] as String?),
      isActive: json['is_active'] as bool? ?? false,
      companyId: json['company_id'] as String?,
      companyName: company?.name,
      entityName: json['entity_name'] as String?,
      isAnonymous: json['is_anonymous'] as bool? ?? false,
    );
  }

  AppUser copyWith({
    String? fullName,
    UserRole? role,
    ActivationStatus? activationStatus,
    bool? isActive,
    String? companyId,
    String? companyName,
    String? entityName,
  }) =>
      AppUser(
        id: id,
        fullName: fullName ?? this.fullName,
        email: email,
        phone: phone,
        role: role ?? this.role,
        affiliation: affiliation,
        activationStatus: activationStatus ?? this.activationStatus,
        isActive: isActive ?? this.isActive,
        companyId: companyId ?? this.companyId,
        companyName: companyName ?? this.companyName,
        entityName: entityName ?? this.entityName,
        isAnonymous: isAnonymous,
      );

  String get stationSafeLabel => bidiIsolate(displayName);
}
