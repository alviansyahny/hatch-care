import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:hatch_care/core/constants/app_colors.dart';
import 'package:hatch_care/core/constants/app_spacing.dart';
import 'package:hatch_care/core/network/api_exception.dart';
import 'package:hatch_care/features/auth/domain/models/auth_models.dart';
import 'package:hatch_care/features/auth/presentation/providers/auth_provider.dart';
import 'package:hatch_care/features/notification/data/notification_api.dart';
import 'package:hatch_care/features/notification/presentation/services/push_notification_service.dart';

/// Halaman Setting / Profil pengguna.
///
/// Mengacu pada desain Figma:
/// - design/screens/14_profil.png
/// - design/screens/15_setting.png
class SettingPage extends ConsumerWidget {
  const SettingPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(authSessionProvider);
    return Scaffold(
      backgroundColor: AppColors.neutral,
      appBar: AppBar(
        backgroundColor: AppColors.primary,
        foregroundColor: AppColors.neutral,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: AppColors.neutral),
          onPressed: () => context.go('/home'),
        ),
        title: const Text(
          'Setting & Profil',
          style: TextStyle(
            color: AppColors.neutral,
            fontWeight: FontWeight.bold,
            fontSize: 20,
          ),
        ),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(bottom: Radius.circular(20)),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.md,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Bagian Avatar Profil
              Center(
                child: Stack(
                  children: [
                    Container(
                      width: 96,
                      height: 96,
                      decoration: const BoxDecoration(
                        color: Color(0xFFD6E4FF),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.person,
                        size: 56,
                        color: Color(0xFF90B0E0),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: AppSpacing.sm),

              // Nama Pengguna
              Center(
                child: Text(
                  session?.user.name ?? 'Belum masuk',
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primary,
                  ),
                ),
              ),

              const SizedBox(height: 6),

              // Tombol Edit Profil
              Center(
                child: InkWell(
                  onTap: session == null
                      ? null
                      : () => _showAccountForm(context, ref, session, false),
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.fieldFill,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: AppColors.borderLight),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: const [
                        Icon(
                          Icons.edit_outlined,
                          size: 14,
                          color: AppColors.primary,
                        ),
                        SizedBox(width: 4),
                        Text(
                          'Edit Profil',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppColors.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              const SizedBox(height: AppSpacing.md),

              // Kartu Username & Email
              _buildInfoCard(
                icon: Icons.alternate_email,
                label: 'Username',
                value: session == null ? '-' : '@${session.user.username}',
              ),
              const SizedBox(height: AppSpacing.sm),
              _buildInfoCard(
                icon: Icons.mail_outline,
                label: 'Email',
                value: session?.user.email ?? '-',
              ),

              const SizedBox(height: AppSpacing.lg),

              _buildSettingItem(
                icon: Icons.tune,
                title: 'Remote Control',
                subtitle: 'Pengaturan candling dan inkubator',
                onTap: () => context.push('/remote-control'),
              ),
              const SizedBox(height: AppSpacing.lg),

              // Bagian Header Pengaturan Akun
              const Text(
                'PENGATURAN AKUN',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.0,
                  color: AppColors.iconAccent,
                ),
              ),

              const SizedBox(height: AppSpacing.sm),

              // Card List Pengaturan Akun
              Container(
                decoration: BoxDecoration(
                  color: AppColors.neutral,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: AppColors.borderLight),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.03),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    _buildSettingItem(
                      icon: Icons.lock_reset,
                      title: 'Ubah Password',
                      subtitle: 'Perbarui kata sandi akun',
                      onTap: () {
                        if (session != null) {
                          _showAccountForm(context, ref, session, true);
                        }
                      },
                    ),
                    const Divider(
                      height: 1,
                      color: AppColors.borderLight,
                      indent: 64,
                    ),
                    _buildSettingItem(
                      icon: Icons.notifications_none_outlined,
                      title: 'Notifikasi',
                      subtitle: 'Alert telur retak, suhu & status perangkat',
                      badge: 'Aktif',
                      onTap: () {
                        context.push('/notifications');
                      },
                    ),
                    const Divider(
                      height: 1,
                      color: AppColors.borderLight,
                      indent: 64,
                    ),
                    _buildSettingItem(
                      icon: Icons.info_outline,
                      title: 'Tentang HATCH-CARE',
                      subtitle: 'Informasi lisensi riset & modul IoT SVM',
                      onTap: () {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('HATCH-CARE v1.0.0')),
                        );
                      },
                    ),
                  ],
                ),
              ),

              const SizedBox(height: AppSpacing.xl),

              // Tombol Keluar (Logout)
              SizedBox(
                height: 48,
                child: ElevatedButton.icon(
                  onPressed: () async {
                    try {
                      if (session != null) {
                        await ref
                            .read(pushNotificationServiceProvider)
                            .unregisterToken(
                              session.token,
                              ref.read(notificationApiProvider),
                            );
                        await ref
                            .read(authRepositoryProvider)
                            .logout(token: session.token);
                      }
                    } catch (_) {
                      // Local logout remains available when the server is unreachable.
                    } finally {
                      await ref.read(authSessionProvider.notifier).clear();
                    }
                    if (context.mounted) context.go('/login');
                  },
                  icon: const Icon(
                    Icons.logout,
                    color: Color(0xFFD94444),
                    size: 20,
                  ),
                  label: const Text(
                    'Keluar (Logout)',
                    style: TextStyle(
                      color: Color(0xFFD94444),
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFFDEAEA),
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: const BorderSide(color: Color(0xFFF5C2C2)),
                    ),
                  ),
                ),
              ),

              const SizedBox(height: AppSpacing.sm),

              // Tombol Kembali
              SizedBox(
                height: 48,
                child: OutlinedButton(
                  onPressed: () => context.go('/home'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.primary,
                    side: const BorderSide(color: AppColors.borderLight),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: const Text(
                    'Kembali',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                ),
              ),

              const SizedBox(height: AppSpacing.lg),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInfoCard({
    required IconData icon,
    required String label,
    required String value,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.neutral,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.borderLight),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: AppColors.fieldFill,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 18, color: AppColors.primary),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.textMuted,
                  ),
                ),
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.primary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSettingItem({
    required IconData icon,
    required String title,
    required String subtitle,
    String? badge,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: const BoxDecoration(
                color: Color(0xFFF0F4FC),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: AppColors.primary, size: 22),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: AppColors.primary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            if (badge != null) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: AppColors.tertiary,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  badge,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primaryDark,
                  ),
                ),
              ),
            ],
            const SizedBox(width: 4),
            const Icon(
              Icons.chevron_right,
              color: AppColors.textMuted,
              size: 20,
            ),
          ],
        ),
      ),
    );
  }
}

void _showAccountForm(
  BuildContext context,
  WidgetRef ref,
  AuthSession session,
  bool password,
) {
  showDialog<void>(
    context: context,
    builder: (_) => _AccountForm(session: session, password: password),
  );
}

class _AccountForm extends ConsumerStatefulWidget {
  const _AccountForm({required this.session, required this.password});
  final AuthSession session;
  final bool password;

  @override
  ConsumerState<_AccountForm> createState() => _AccountFormState();
}

class _AccountFormState extends ConsumerState<_AccountForm> {
  final form = GlobalKey<FormState>();
  late final List<TextEditingController> fields;
  bool saving = false;
  String? error;

  @override
  void initState() {
    super.initState();
    final user = widget.session.user;
    fields =
        (widget.password
                ? ['', '', '']
                : [user.name, user.username, user.email])
            .map((value) => TextEditingController(text: value))
            .toList();
  }

  @override
  void dispose() {
    for (final field in fields) {
      field.dispose();
    }
    super.dispose();
  }

  Future<void> save() async {
    if (!form.currentState!.validate()) return;
    setState(() {
      saving = true;
      error = null;
    });
    try {
      final repo = ref.read(authRepositoryProvider);
      if (widget.password) {
        await repo.updatePassword(
          token: widget.session.token,
          currentPassword: fields[0].text,
          password: fields[1].text,
          confirmation: fields[2].text,
        );
      } else {
        final user = await repo.updateProfile(
          token: widget.session.token,
          name: fields[0].text.trim(),
          username: fields[1].text.trim(),
          email: fields[2].text.trim(),
        );
        if (ref.read(authSessionProvider)?.token == widget.session.token) {
          await ref
              .read(authSessionProvider.notifier)
              .setSession(AuthSession(token: widget.session.token, user: user));
        }
      }
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.pop(context);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            widget.password
                ? 'Kata sandi berhasil diubah.'
                : 'Profil berhasil diperbarui.',
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        setState(() {
          error = e is ApiException
              ? e.message
              : 'Terjadi kesalahan. Coba lagi.';
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final labels = widget.password
        ? ['Kata sandi saat ini', 'Kata sandi baru', 'Konfirmasi kata sandi']
        : ['Nama', 'Username', 'Email'];
    return AlertDialog(
      title: Text(widget.password ? 'Ubah Password' : 'Edit Profil'),
      content: Form(
        key: form,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < fields.length; i++)
                TextFormField(
                  controller: fields[i],
                  obscureText: widget.password,
                  enabled: !saving,
                  decoration: InputDecoration(labelText: labels[i]),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Wajib diisi';
                    }
                    if (widget.password && i == 1 && value.length < 8) {
                      return 'Minimal 8 karakter';
                    }
                    if (widget.password && i == 2 && value != fields[1].text) {
                      return 'Konfirmasi tidak cocok';
                    }
                    return null;
                  },
                ),
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: saving ? null : () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: saving ? null : save,
          child: Text(saving ? 'Menyimpan...' : 'Simpan'),
        ),
      ],
    );
  }
}
