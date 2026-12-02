import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_radius.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../core/widgets/glass/glass.dart';
import '../../../core/widgets/state_views.dart';
import '../data/perception_client.dart';
import '../domain/perception_models.dart';
import '../../../core/widgets/app_pull_to_refresh.dart';

/// Khung trang Camera AI: app bar kính, tải / lỗi, kéo để làm mới và tự làm mới định kỳ.
class AiPage<T> extends ConsumerStatefulWidget {
  const AiPage({
    required this.title,
    required this.provider,
    required this.builder,
    this.subtitle,
    this.actions = const [],
    this.refreshEvery = const Duration(seconds: 3),
    super.key,
  });

  final String title;
  final String? subtitle;
  final AutoDisposeFutureProvider<T> provider;
  final List<Widget> Function(BuildContext context, T data) builder;
  final List<Widget> actions;
  final Duration? refreshEvery;

  @override
  ConsumerState<AiPage<T>> createState() => _AiPageState<T>();
}

class _AiPageState<T> extends ConsumerState<AiPage<T>> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    final every = widget.refreshEvery;
    if (every != null) {
      _timer = Timer.periodic(every, (_) {
        if (mounted) ref.invalidate(widget.provider);
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(widget.provider);
    final Widget body = async.when(
      skipLoadingOnRefresh: true,
      skipError: false,
      loading: () => const LoadingView(),
      error: (e, _) => _ServerError(
        message: e.toString(),
        onRetry: () => ref.invalidate(widget.provider),
      ),
      data: (data) => AppPullToRefresh(
        onRefresh: () => ref.refresh(widget.provider.future),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.screen,
            AppSpacing.md,
            AppSpacing.screen,
            AppSpacing.navClearance,
          ),
          children: widget.builder(context, data),
        ),
      ),
    );

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Column(
        children: [
          GlassAppBar(
            title: widget.title,
            subtitle: widget.subtitle,
            onBack: () => Navigator.of(context).maybePop(),
            actions: widget.actions,
          ),
          Expanded(child: body),
        ],
      ),
    );
  }
}

class _ServerError extends ConsumerWidget {
  const _ServerError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final url = ref.watch(perceptionBaseUrlProvider);
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.screen),
      children: [
        const SizedBox(height: AppSpacing.xl),
        Icon(
          Icons.videocam_off_rounded,
          size: 48,
          color: theme.colorScheme.onSurface.withValues(alpha: 0.45),
        ),
        const SizedBox(height: AppSpacing.md),
        Text(
          message,
          textAlign: TextAlign.center,
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          'Máy chủ camera AI: $url\n'
          'Trên máy tính có camera, chạy:\n'
          '.venv\\Scripts\\python.exe -m uvicorn app.api:app --host 0.0.0.0 --port 8000\n'
          'Tablet cắm USB: adb reverse tcp:8000 tcp:8000',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: AppSpacing.sm,
          children: [
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Thử lại'),
            ),
            OutlinedButton.icon(
              onPressed: () => showServerUrlDialog(context, ref),
              icon: const Icon(Icons.dns_rounded),
              label: const Text('Đổi địa chỉ'),
            ),
          ],
        ),
      ],
    );
  }
}

/// Huỷ controller của một hộp thoại SAU khi hộp thoại đóng hẳn.
///
/// `showDialog` trả kết quả ngay khi bắt đầu animation đóng (vd. bấm ra ngoài),
/// lúc đó TextField trong hộp thoại vẫn còn gắn với controller — dispose ngay
/// sẽ gây lỗi `'_dependents.isEmpty': is not true`.
void disposeAfterDialog(List<ChangeNotifier> notifiers) {
  unawaited(
    Future<void>.delayed(const Duration(milliseconds: 600), () {
      for (final n in notifiers) {
        n.dispose();
      }
    }),
  );
}

Future<void> showServerUrlDialog(BuildContext context, WidgetRef ref) async {
  final controller = TextEditingController(
    text: ref.read(perceptionBaseUrlProvider),
  );
  final url = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Máy chủ camera AI'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: controller,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(
              labelText: 'Địa chỉ',
              hintText: 'http://192.168.1.10:8000',
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'Cắm USB + adb reverse: dùng $kDefaultPerceptionUrl. '
            'Cùng Wi-Fi: dùng IP máy tính chạy perception service.',
            style: Theme.of(ctx).textTheme.bodySmall,
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, ''),
          child: const Text('Mặc định'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Hủy'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, controller.text),
          child: const Text('Lưu'),
        ),
      ],
    ),
  );
  disposeAfterDialog([controller]);
  if (url != null) await savePerceptionBaseUrl(ref, url);
}

class AiSectionHeader extends StatelessWidget {
  const AiSectionHeader({required this.title, this.trailing, super.key});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xs,
        AppSpacing.lg,
        AppSpacing.xs,
        AppSpacing.sm,
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title.toUpperCase(),
              style: theme.textTheme.labelSmall?.copyWith(
                letterSpacing: 0.8,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.55),
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

class AiInfoCard extends StatelessWidget {
  const AiInfoCard({
    required this.text,
    this.icon = Icons.info_outline_rounded,
    this.color,
    super.key,
  });

  final String text;
  final IconData icon;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tint = color ?? theme.colorScheme.primary;
    return GlassContainer(
      radius: AppRadius.card,
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: tint),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.75),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Thẻ kính chứa các dòng cách nhau bởi đường kẻ.
class AiGroupCard extends StatelessWidget {
  const AiGroupCard({required this.rows, super.key});

  final List<Widget> rows;

  @override
  Widget build(BuildContext context) {
    final divider = Divider(
      height: 0,
      indent: AppSpacing.md,
      color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.08),
    );
    return GlassContainer(
      radius: AppRadius.card,
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) divider,
            rows[i],
          ],
        ],
      ),
    );
  }
}

class AiRow extends StatelessWidget {
  const AiRow({
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.iconColor,
    super.key,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: 12,
        ),
        child: Row(
          children: [
            Icon(icon, size: 22, color: iconColor ?? theme.colorScheme.primary),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.labelMedium?.copyWith(fontSize: 15),
                  ),
                  if (subtitle != null && subtitle!.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.6,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (trailing != null) ...[
              const SizedBox(width: AppSpacing.sm),
              trailing!,
            ],
          ],
        ),
      ),
    );
  }
}

/// Ô số lớn (VD "Hôm nay đã học 25:00").
class AiStatTile extends StatelessWidget {
  const AiStatTile({
    required this.label,
    required this.value,
    this.icon,
    this.color,
    super.key,
  });

  final String label;
  final String value;
  final IconData? icon;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tint = color ?? theme.colorScheme.primary;
    return GlassContainer(
      radius: AppRadius.card,
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (icon != null) ...[
                Icon(icon, size: 16, color: tint),
                const SizedBox(width: 6),
              ],
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Lưới các ô số: 2 cột trên điện thoại, 4 cột trên tablet.
class AiStatGrid extends StatelessWidget {
  const AiStatGrid({required this.tiles, super.key});

  final List<Widget> tiles;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = constraints.maxWidth > 600 ? 4 : 2;
        final w = (constraints.maxWidth - AppSpacing.sm * (cols - 1)) / cols;
        return Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [for (final t in tiles) SizedBox(width: w, child: t)],
        );
      },
    );
  }
}

/// Chấm trạng thái + chữ (Đang chạy / Đã dừng).
class AiStatusDot extends StatelessWidget {
  const AiStatusDot({required this.label, required this.color, super.key});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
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

/// Nhãn trạng thái nền đặc (chữ trắng đậm + biểu tượng): nổi rõ trên nền kính / card sáng,
/// không bị lẫn như nhãn nền nhạt. Dùng cho lịch sử xe ra vào garage.
class AiVerdictBadge extends StatelessWidget {
  const AiVerdictBadge({
    required this.label,
    required this.color,
    this.icon,
    super.key,
  });

  final String label;
  final Color color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: EdgeInsets.fromLTRB(icon == null ? 10 : 7, 4, 10, 4),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(color: Colors.white.withValues(alpha: 0.35)),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.35),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: Colors.white),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            maxLines: 1,
            style: theme.textTheme.labelSmall?.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.2,
            ),
          ),
        ],
      ),
    );
  }
}

/// Nhãn, màu đậm (đủ tương phản với chữ trắng) và biểu tượng của từng kết quả nhận diện biển số.
({String label, Color color, IconData icon}) plateVerdictStyle(
  PlateVerdict verdict,
) => switch (verdict) {
  PlateVerdict.opened => (
    label: 'Đã mở cửa',
    color: const Color(0xFF1E8E4A),
    icon: Icons.lock_open_rounded,
  ),
  PlateVerdict.allowed => (
    label: 'Được phép',
    color: const Color(0xFF2F6FB8),
    icon: Icons.check_circle_rounded,
  ),
  PlateVerdict.spoof => (
    label: 'Nghi giả mạo',
    color: const Color(0xFFC62828),
    icon: Icons.gpp_bad_rounded,
  ),
  PlateVerdict.unknown => (
    label: 'Xe lạ',
    color: const Color(0xFFC2410C),
    icon: Icons.report_rounded,
  ),
};

const aiRunningColor = AppColors.auroraMint;
const aiWarnColor = AppColors.auroraWarning;

void aiToast(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

Future<bool> aiConfirm(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  bool destructive = false,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Hủy'),
        ),
        FilledButton(
          style: destructive
              ? FilledButton.styleFrom(
                  backgroundColor: Theme.of(ctx).colorScheme.error,
                )
              : null,
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return result ?? false;
}

/// Chạy [action]; lỗi thì hiện thông báo. Trả về false nếu lỗi.
Future<bool> aiRun(
  BuildContext context,
  Future<void> Function() action, {
  String? success,
}) async {
  try {
    await action();
    if (success != null && context.mounted) aiToast(context, success);
    return true;
  } on PerceptionException catch (e) {
    if (context.mounted) aiToast(context, e.message);
    return false;
  }
}

/// Thao tác của phụ huynh khi máy chủ đặt mã PIN: hỏi PIN (nhớ trong phiên), sai thì hỏi lại.
Future<bool> aiRunWithPin(
  BuildContext context,
  WidgetRef ref,
  bool pinRequired,
  Future<void> Function(String? pin) action, {
  String? success,
}) async {
  var pin = ref.read(parentPinProvider);
  for (var attempt = 0; attempt < 3; attempt++) {
    if (pinRequired && (pin == null || pin.isEmpty)) {
      if (!context.mounted) return false;
      pin = await _askPin(context, retry: attempt > 0);
      if (pin == null) return false;
    }
    try {
      await action(pin);
      if (pinRequired) ref.read(parentPinProvider.notifier).state = pin;
      if (success != null && context.mounted) aiToast(context, success);
      return true;
    } on PerceptionException catch (e) {
      if (e.pinRejected) {
        ref.read(parentPinProvider.notifier).state = null;
        pin = null;
        pinRequired = true;
        if (!context.mounted) return false;
        continue;
      }
      if (context.mounted) aiToast(context, e.message);
      return false;
    }
  }
  return false;
}

Future<String?> _askPin(BuildContext context, {bool retry = false}) {
  final controller = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Mã PIN phụ huynh'),
      content: TextField(
        controller: controller,
        autofocus: true,
        obscureText: true,
        keyboardType: TextInputType.number,
        decoration: InputDecoration(
          labelText: 'Nhập mã PIN',
          errorText: retry ? 'Sai mã PIN, thử lại' : null,
        ),
        onSubmitted: (v) => Navigator.pop(ctx, v),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Hủy'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, controller.text),
          child: const Text('Xác nhận'),
        ),
      ],
    ),
  );
}

String timeAgo(DateTime? t) {
  if (t == null) return '';
  final d = DateTime.now().difference(t);
  if (d.inSeconds < 60) return 'vừa xong';
  if (d.inMinutes < 60) return '${d.inMinutes} phút trước';
  if (d.inHours < 24) return '${d.inHours} giờ trước';
  return '${t.day.toString().padLeft(2, '0')}/${t.month.toString().padLeft(2, '0')} '
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
}

String clockText(DateTime? t) => t == null
    ? ''
    : '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}'
          ' ${t.day.toString().padLeft(2, '0')}/${t.month.toString().padLeft(2, '0')}';

/// Ô nhập số phút có nút +/-.
class AiMinutesField extends StatelessWidget {
  const AiMinutesField({
    required this.label,
    required this.value,
    required this.onChanged,
    this.min = 1,
    this.step = 5,
    super.key,
  });

  final String label;
  final double value;
  final ValueChanged<double> onChanged;
  final double min;
  final double step;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Expanded(child: Text(label, style: theme.textTheme.bodyMedium)),
        IconButton(
          // Về bội số liền dưới / liền trên của step (VD 7 -> 5 / 10), không xuống dưới min.
          onPressed: value > min
              ? () => onChanged(
                  math.max(min, (value / step).ceil() * step - step),
                )
              : null,
          icon: const Icon(Icons.remove_circle_outline_rounded),
        ),
        SizedBox(
          width: 64,
          child: Text(
            '${formatNumber(value)} phút',
            textAlign: TextAlign.center,
            style: theme.textTheme.titleSmall,
          ),
        ),
        IconButton(
          onPressed: () => onChanged((value / step).floor() * step + step),
          icon: const Icon(Icons.add_circle_outline_rounded),
        ),
      ],
    );
  }
}
