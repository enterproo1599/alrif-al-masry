import 'package:flutter/material.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/models/app_user.dart';
import 'admin_repository.dart';

/// شاشة إدارة الحسابات للمشرف فائق الصلاحيات (super admin).
///
/// تُعرض قائمة الحسابات مع إمكانية تعديل الدور/الشركة وتفعيل/تعليق الحساب
/// عبر إجراءات RPC الخادمة (`admin_update_account`, `admin_set_activation`).
class AdminUsersScreen extends StatefulWidget {
  const AdminUsersScreen({required this.controller, super.key});

  final AuthController controller;

  @override
  State<AdminUsersScreen> createState() => _AdminUsersScreenState();
}

class _AdminUsersScreenState extends State<AdminUsersScreen> {
  late final AdminRepository _admin;
  List<AppUser> _profiles = [];
  bool _loading = true;
  String? _error;
  bool _amAdmin = false;

  @override
  void initState() {
    super.initState();
    _admin = AdminRepository(widget.controller as AuthController); // placeholder
    _load();
  }

  Future<void> _load() async {
    try {
      final amAdmin = await _admin.amIAdmin();
      if (!amAdmin && mounted) {
        setState(() {
          _loading = false;
          _error = 'غير مصرح لك بعرض هذه الشاشة (مطلوب مشرف فائق).';
        });
        return;
      }
      final profiles = await _admin.listProfiles();
      if (mounted) {
        setState(() {
          _profiles = profiles;
          _loading = false;
          _amAdmin = amAdmin;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = error.toString();
        });
      }
    }
  }

  Future<void> _setActive(AppUser profile, bool active) async {
    try {
      await _admin.setActivation(profileId: profile.id, active: active);
      await _load();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('فشل تغيير الحالة: $error')),
        );
      }
    }
  }

  Future<void> _editAccount(AppUser profile) async {
    final TextEditingController nameCtrl =
        TextEditingController(text: profile.fullName);
    String role = profile.role;
    String? companyId = profile.companyId;
    String? entityName = profile.entityName;

    final companies = <String, String>{};
    for (final p in _profiles) {
      if (p.companyName != null && p.companyId != null) {
        companies[p.companyId!] = p.companyName!;
      }
    }

    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('تعديل الحساب'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'الاسم الكامل'),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: role,
                  decoration: const InputDecoration(labelText: 'الدور'),
                  items: const [
                    DropdownMenuItem(value: 'super_admin', child: Text('مشرف فائق')),
                    DropdownMenuItem(value: 'owner_engineer', child: 'مهندس मालك'),
                    DropdownMenuItem(value: 'survey_consultant', child: 'استشاري مسح'),
                    DropdownMenuItem(value: 'contractor', child: 'مقاول'),
                    DropdownMenuItem(value: 'site_supervisor', child: 'مشرف موقع'),
                    DropdownMenuItem(value: 'guest', child: 'ضيف'),
                  ],
                  onChanged: (v) => role = v ?? role,
                ),
                const SizedBox(height: 12),
                if (companies.isNotEmpty)
                  DropdownButtonFormField<String>(
                    value: companyId,
                    decoration: const InputDecoration(labelText: 'الشركة'),
                    items: [
                      const DropdownMenuItem(
                        value: null,
                        child: Text('بدون شركة'),
                      ),
                      ...companies.entries
                          .map((e) => DropdownMenuItem(
                                value: e.key,
                                child: Text(e.value),
                              ))
                          .toList(),
                    ],
                    onChanged: (v) => companyId = v,
                  ),
                if (companies.isNotEmpty)
                  TextField(
                    decoration: const InputDecoration(labelText: 'اسم الكيان (اختياري)'),
                    controller: TextEditingController(text: entityName ?? ''),
                    onChanged: (v) => entityName = v.isEmpty ? null : v,
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, {
                'full_name': nameCtrl.text.trim(),
                'role': role,
                'company_id': companyId,
                'entity_name': entityName,
              }),
              child: const Text('حفظ'),
            ),
          ],
        );
      },
    );

    if (result == null) return;
    try {
      await _admin.updateAccount(
        profileId: profile.id,
        fullName: result['full_name'] as String,
        role: result['role'] as String,
        companyId: result['company_id'] as String?,
        entityName: result['entity_name'] as String?,
      );
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم تحديث الحساب.')),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('فشل التحديث: $error')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('إدارة الحسابات'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.error_outline, size: 56),
                      const SizedBox(height: 16),
                      Text(_error!),
                      const SizedBox(height: 16),
                      FilledButton(onPressed: _load, child: const Text('إعادة المحاولة')),
                    ],
                  ),
                )
              : _profiles.isEmpty
                  ? const Center(child: Text('لا توجد حسابات.'))
                  : ListView.separated(
                      itemCount: _profiles.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final profile = _profiles[index];
                        return ListTile(
                          leading: CircleAvatar(
                            child: Text(profile.fullName.isNotEmpty
                                ? profile.fullName[0]
                                : '?'),
                          ),
                          title: Text(profile.fullName),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${profile.role.arabicLabel} • ${profile.companyName ?? 'بدون شركة'}',
                              ),
                              Text(
                                'الحالة: ${profile.activationStatus.arabicLabel}',
                                style: TextStyle(
                                  color: profile.activationStatus ==
                                          ActivationStatus.active
                                      ? Colors.green
                                      : Colors.orange,
                                ),
                              ),
                            ],
                          ),
                          trailing: Wrap(
                            spacing: 8,
                            children: [
                              IconButton(
                                icon: Icon(
                                  profile.isActive
                                      ? Icons.block
                                      : Icons.check_circle,
                                  color: profile.isActive ? Colors.red : Colors.green,
                                ),
                                tooltip: profile.isActive ? 'تعليق' : 'تفعيل',
                                onPressed: () =>
                                    _setActive(profile, !profile.isActive),
                              ),
                              IconButton(
                                icon: const Icon(Icons.edit),
                                tooltip: 'تعديل',
                                onPressed: () => _editAccount(profile),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                    ),
    );
  }

  @override
  void dispose() {
    super.dispose();
  }
}
