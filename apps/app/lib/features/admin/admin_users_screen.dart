import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show Supabase;

import '../../core/auth/auth_controller.dart';
import '../../core/models/app_user.dart';
import 'admin_repository.dart';

/// شاشة إدارة الحسابات للمشرف فائق الصلاحيات (super admin).
///
/// تُعرض قائمة الحسابات مع إمكانية تعديل الدور/الشركة وتفعيل/تعليق الحساب
/// عبر إجراءات RPC الخادمة (`admin_update_account`, `admin_set_activation`).
class AdminUsersScreen extends StatefulWidget {
  const AdminUsersScreen({
    required this.controller,
    this.repository,
    super.key,
  });

  final AuthController controller;

  /// Test seam. When omitted, the screen uses the live Supabase client.
  final AdminRepository? repository;

  @override
  State<AdminUsersScreen> createState() => _AdminUsersScreenState();
}

class _AdminUsersScreenState extends State<AdminUsersScreen> {
  late final AdminRepository _admin;
  List<AppUser> _profiles = <AppUser>[];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _admin = widget.repository ?? AdminRepository(Supabase.instance.client);
    _load();
  }

  Future<void> _load() async {
    try {
      final amAdmin = await _admin.amIAdmin();
      if (!amAdmin) {
        if (mounted) {
          setState(() {
            _loading = false;
            _error = 'غير مصرح لك بعرض هذه الشاشة (مطلوب مشرف فائق).';
          });
        }
        return;
      }
      final profiles = await _admin.listProfiles();
      if (mounted) {
        setState(() {
          _profiles = profiles;
          _loading = false;
          _error = null;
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
    final nameCtrl = TextEditingController(text: profile.fullName);
    final entityCtrl = TextEditingController(text: profile.entityName ?? '');
    var role = profile.role;
    String? companyId = profile.companyId;
    String? entityName = profile.entityName;

    final companies = <String, String>{};
    for (final p in _profiles) {
      final id = p.companyId;
      final name = p.companyName;
      if (id != null && name != null) companies[id] = name;
    }

    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('تعديل الحساب'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: nameCtrl,
                      decoration:
                          const InputDecoration(labelText: 'الاسم الكامل'),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<UserRole>(
                      initialValue: role,
                      decoration: const InputDecoration(labelText: 'الدور'),
                      items: UserRole.values
                          .map(
                            (r) => DropdownMenuItem<UserRole>(
                              value: r,
                              child: Text(r.arabicLabel),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setDialogState(() => role = v);
                      },
                    ),
                    const SizedBox(height: 12),
                    if (companies.isNotEmpty)
                      DropdownButtonFormField<String>(
                        initialValue: companyId,
                        decoration: const InputDecoration(labelText: 'الشركة'),
                        items: [
                          const DropdownMenuItem<String>(
                            child: Text('بدون شركة'),
                          ),
                          ...companies.entries.map(
                            (e) => DropdownMenuItem<String>(
                              value: e.key,
                              child: Text(e.value),
                            ),
                          ),
                        ],
                        onChanged: (v) {
                          setDialogState(() => companyId = v);
                        },
                      ),
                    if (companies.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      TextField(
                        controller: entityCtrl,
                        decoration: const InputDecoration(
                          labelText: 'اسم الكيان (اختياري)',
                        ),
                        onChanged: (v) {
                          entityName = v.trim().isEmpty ? null : v.trim();
                        },
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('إلغاء'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(dialogContext, {
                    'full_name': nameCtrl.text.trim(),
                    'role': role.dbValue,
                    'company_id': companyId,
                    'entity_name': entityName,
                  }),
                  child: const Text('حفظ'),
                ),
              ],
            );
          },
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
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    final error = _error;
    if (error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, size: 56),
              const SizedBox(height: 16),
              Text(error, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _load,
                child: const Text('إعادة المحاولة'),
              ),
            ],
          ),
        ),
      );
    }
    if (_profiles.isEmpty) {
      return const Center(child: Text('لا توجد حسابات.'));
    }
    return ListView.separated(
      itemCount: _profiles.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final profile = _profiles[index];
        return ListTile(
          leading: CircleAvatar(child: Text(profile.initials)),
          title: Text(profile.fullName.isEmpty
              ? profile.displayName
              : profile.fullName),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${profile.role.arabicLabel} • ${profile.companyName ?? 'بدون شركة'}',
              ),
              Text(
                'الحالة: ${profile.activationStatus.arabicLabel}',
                style: TextStyle(
                  color: profile.activationStatus == ActivationStatus.active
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
                  profile.isActive ? Icons.block : Icons.check_circle,
                  color: profile.isActive ? Colors.red : Colors.green,
                ),
                tooltip: profile.isActive ? 'تعليق' : 'تفعيل',
                onPressed: () => _setActive(profile, !profile.isActive),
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
    );
  }
}
