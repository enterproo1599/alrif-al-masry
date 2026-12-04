import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import '../../core/models/app_user.dart';

/// Administrative RPCs over Supabase.
///
/// Requires the caller to be a super-admin; the database enforces this via
/// SECURITY DEFINER functions + auth role checks (migration 0011).
class AdminRepository {
  AdminRepository(this._client);
  final sb.SupabaseClient _client;

  /// Lists all profiles ordered by creation date (newest first).
  Future<List<AppUser>> listProfiles() async {
    final rows = await _client
        .from('profiles')
        .select('*, companies(id, name, code)')
        .order('created_at', ascending: false);
    return (rows as List).map(AppUser.fromProfileJson).toList();
  }

  /// Updates a profile's role, company, and entity name. Super-admin only.
  Future<AppUser> updateAccount({
    required String profileId,
    required String fullName,
    required String role,
    String? companyId,
    String? entityName,
  }) async {
    final data = await _client
        .rpc('admin_update_account', params: {
          'profile': profileId,
          'full_name': fullName.trim(),
          'role': role,
          'company_id': companyId,
          'entity_name': entityName?.trim(),
        })
        .select('*, companies(id, name, code)')
        .maybeSingle();
    if (data == null) {
      throw Exception('تعذر تحديث الحساب: لم يعثر على الملف الشخصي.');
    }
    return AppUser.fromProfileJson(data);
  }

  /// Activates or suspends a profile. Super-admin only.
  Future<AppUser> setActivation({
    required String profileId,
    required bool active,
  }) async {
    final status = active ? 'active' : 'suspended';
    final data = await _client
        .rpc('admin_set_activation', params: {
          'profile': profileId,
          'status': status,
        })
        .select('*, companies(id, name, code)')
        .maybeSingle();
    if (data == null) {
      throw Exception('تعذر تغيير حالة الحساب.');
    }
    return AppUser.fromProfileJson(data);
  }

  /// Returns true when the current session's profile is a super admin.
  Future<bool> amIAdmin() async {
    final me = sb.Supabase.instance.client.auth.currentUser;
    if (me == null) return false;
    final row = await _client
        .from('profiles')
        .select('role')
        .eq('id', me.id)
        .maybeSingle();
    if (row == null) return false;
    return (row['role'] as String?) == 'super_admin';
  }
}
