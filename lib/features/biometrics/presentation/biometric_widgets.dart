import 'package:flutter/material.dart';

import '../../../app/theme/app_radius.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../core/widgets/glass/glass.dart';
import '../domain/biometric_models.dart';

/// Pill trạng thái nhỏ ở bên phải một dòng.
class BiometricStatusPill extends StatelessWidget {
  const BiometricStatusPill({
    required this.label,
    required this.color,
    this.busy = false,
    super.key,
  });

  final String label;
  final Color color;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (busy) ...[
            SizedBox(
              width: 10,
              height: 10,
              child: CircularProgressIndicator(strokeWidth: 1.6, color: color),
            ),
            const SizedBox(width: 6),
          ],
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

Color faceStatusColor(BuildContext context, FaceProfileStatus status) {
  final scheme = Theme.of(context).colorScheme;
  return switch (status) {
    FaceProfileStatus.trained => Colors.green.shade600,
    FaceProfileStatus.failed => scheme.error,
    _ => scheme.primary,
  };
}

/// Ô nhập tên + chọn cửa + chọn thành viên, dùng chung cho vân tay và khuôn mặt.
class BiometricFormFields extends StatelessWidget {
  const BiometricFormFields({
    required this.nameController,
    required this.nameLabel,
    required this.nameHint,
    required this.overview,
    required this.doorId,
    required this.onDoorChanged,
    required this.memberId,
    required this.onMemberChanged,
    this.allowNoDoor = false,
    super.key,
  });

  final TextEditingController nameController;
  final String nameLabel;
  final String nameHint;
  final BiometricOverview overview;
  final String? doorId;
  final ValueChanged<String?> onDoorChanged;
  final String? memberId;
  final ValueChanged<String?> onMemberChanged;

  /// Khuôn mặt có thể không gắn cửa (chỉ nhận diện, không mở cửa).
  final bool allowNoDoor;

  @override
  Widget build(BuildContext context) {
    return GlassContainer(
      radius: AppRadius.card,
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: nameController,
            maxLength: 100,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              labelText: nameLabel,
              hintText: nameHint,
              counterText: '',
              prefixIcon: const Icon(Icons.badge_outlined),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          DropdownButtonFormField<String?>(
            initialValue: doorId,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Cửa',
              prefixIcon: Icon(Icons.door_front_door_outlined),
            ),
            items: [
              if (allowNoDoor)
                const DropdownMenuItem<String?>(
                  value: null,
                  child: Text('Không mở cửa (chỉ nhận diện)'),
                ),
              for (final d in overview.doors)
                DropdownMenuItem<String?>(
                  value: d.id,
                  child: Text(
                    d.isOnline ? d.displayName : '${d.displayName} (offline)',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: onDoorChanged,
          ),
          const SizedBox(height: AppSpacing.md),
          DropdownButtonFormField<String?>(
            initialValue: memberId,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Thuộc về thành viên',
              prefixIcon: Icon(Icons.person_outline_rounded),
            ),
            items: [
              const DropdownMenuItem<String?>(
                value: null,
                child: Text('Không gắn thành viên'),
              ),
              for (final m in overview.members)
                DropdownMenuItem<String?>(
                  value: m.userId,
                  child: Text(m.fullName, overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: onMemberChanged,
          ),
        ],
      ),
    );
  }
}

/// Nút chính toàn chiều ngang.
class BiometricPrimaryButton extends StatelessWidget {
  const BiometricPrimaryButton({
    required this.label,
    required this.icon,
    required this.onPressed,
    this.busy = false,
    super.key,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 52,
      child: FilledButton.icon(
        onPressed: busy ? null : onPressed,
        icon: busy
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Icon(icon),
        label: Text(label),
        style: FilledButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.lg),
          ),
        ),
      ),
    );
  }
}

/// Khung trang có app bar kính cho các màn đăng ký.
class BiometricScaffold extends StatelessWidget {
  const BiometricScaffold({
    required this.title,
    required this.body,
    this.subtitle,
    this.onBack,
    super.key,
  });

  final String title;
  final String? subtitle;
  final Widget body;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Column(
        children: [
          GlassAppBar(
            title: title,
            subtitle: subtitle,
            onBack: onBack ?? () => Navigator.of(context).maybePop(),
          ),
          Expanded(child: body),
        ],
      ),
    );
  }
}

String formatAgo(DateTime? time) {
  if (time == null) return '';
  final diff = DateTime.now().difference(time);
  if (diff.inMinutes < 1) return 'vừa xong';
  if (diff.inHours < 1) return '${diff.inMinutes} phút trước';
  if (diff.inDays < 1) return '${diff.inHours} giờ trước';
  if (diff.inDays < 7) return '${diff.inDays} ngày trước';
  return '${time.day.toString().padLeft(2, '0')}/${time.month.toString().padLeft(2, '0')}/${time.year}';
}
