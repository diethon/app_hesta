import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons_500.dart';

import '../../../../app/theme/app_spacing.dart';
import '../../../../core/network/error_mapper.dart';
import '../../../../core/utils/time_format.dart';
import '../../../../core/widgets/studio.dart';
import '../../../automation/data/automation_providers.dart';
import '../../../automation/presentation/automation_rule_editor_screen.dart';
import '../../../home/data/home_providers.dart';
import '../../data/recommendation_providers.dart';
import '../../domain/recommendation_models.dart';

/// Home-screen suggestion, same layout and buttons as the web SpotlightRecommendationBanner.
/// Hidden when there is none or it fails, so the home screen never breaks because of it.
class TopRecommendationBanner extends ConsumerStatefulWidget {
  const TopRecommendationBanner({super.key});

  @override
  ConsumerState<TopRecommendationBanner> createState() =>
      _TopRecommendationBannerState();
}

class _TopRecommendationBannerState
    extends ConsumerState<TopRecommendationBanner> {
  bool _busy = false;

  /// Like the web: once answered, the banner stays hidden until Home is opened again.
  bool _answered = false;

  @override
  Widget build(BuildContext context) {
    final rec = ref.watch(topRecommendationProvider).valueOrNull;
    if (rec == null || _answered) return const SizedBox.shrink();
    final c = StudioColors.of(context);
    final action = rec.proposedAction.action;
    final actionLabel = switch (action) {
      'TURN_ON' || 'POWER_ON' || 'OPEN' => 'Bật',
      'TURN_OFF' => 'Tắt',
      _ => action,
    };
    final params = _paramText(rec.proposedAction.parameters);

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.lg),
      child: Semantics(
        button: true,
        label: 'Đề xuất thói quen thông minh',
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(24),
            onTap: _busy ? null : () => _openDetails(rec),
            child: Ink(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: c.accent.withValues(alpha: 0.3)),
                gradient: LinearGradient(
                  colors: [
                    c.accent.withValues(alpha: 0.10),
                    c.card.withValues(alpha: 0.92),
                    c.accent.withValues(alpha: 0.08),
                  ],
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(11),
                        decoration: BoxDecoration(
                          color: c.accent,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: const Icon(
                          LucideIcons500.sparkles,
                          size: 20,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                _Badge(
                                  icon: LucideIcons500.bot,
                                  label: rec.engineType == 'ML'
                                      ? 'AI SPOTLIGHT'
                                      : 'GỢI Ý THÔNG MINH',
                                  color: c.accent,
                                ),
                                _Badge(
                                  icon: LucideIcons500.zap,
                                  label: '${rec.confidencePercent}% Tin cậy',
                                  color: c.on,
                                ),
                                if (rec.roomName != null)
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        LucideIcons500.mapPin,
                                        size: 12,
                                        color: c.muted,
                                      ),
                                      const SizedBox(width: 3),
                                      Flexible(
                                        child: Text(
                                          rec.roomName!,
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: c.muted,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text.rich(
                              TextSpan(
                                text: 'Tự động ${actionLabel.toLowerCase()} ',
                                children: [
                                  TextSpan(
                                    text: rec.deviceName ?? 'thiết bị',
                                    style: TextStyle(color: c.accent),
                                  ),
                                ],
                              ),
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: c.text,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                _Chip(
                                  icon: LucideIcons500.clock,
                                  label: displayTime(
                                    rec.triggerCondition.time ?? '07:00',
                                  ),
                                  color: c.accent,
                                ),
                                if (params != null)
                                  _Chip(
                                    icon: LucideIcons500.slidersHorizontal,
                                    label: params,
                                    color: c.accent,
                                  ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              rec.explanation,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                height: 1.4,
                                color: c.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      StudioButton(
                        label: 'Chi tiết',
                        icon: LucideIcons500.chevronRight,
                        kind: StudioButtonKind.ghost,
                        small: true,
                        onPressed: _busy ? null : () => _openDetails(rec),
                      ),
                      StudioButton(
                        label: 'Bỏ qua',
                        icon: LucideIcons500.eyeOff,
                        kind: StudioButtonKind.outline,
                        small: true,
                        onPressed: _busy
                            ? null
                            : () => _resolve(rec, _Answer.dismiss),
                      ),
                      StudioButton(
                        label: 'Từ chối',
                        icon: LucideIcons500.x,
                        kind: StudioButtonKind.outline,
                        small: true,
                        onPressed: _busy
                            ? null
                            : () => _resolve(rec, _Answer.reject),
                      ),
                      StudioButton(
                        label: 'Áp dụng',
                        icon: LucideIcons500.check,
                        small: true,
                        loading: _busy,
                        onPressed: _busy
                            ? null
                            : () => _resolve(rec, _Answer.approve),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Web "Chi tiết": a new rule pre-filled from the suggestion; saving it accepts the suggestion.
  Future<void> _openDetails(Recommendation rec) async {
    final saved = await Navigator.of(context, rootNavigator: true).push<bool>(
      MaterialPageRoute(
        builder: (_) => AutomationRuleEditorScreen(recommendation: rec),
      ),
    );
    if (saved != true) return;
    ref
      ..invalidate(automationRulesListProvider)
      ..invalidate(topRecommendationProvider);
  }

  Future<void> _resolve(Recommendation rec, _Answer answer) async {
    if (answer == _Answer.approve) {
      final confirmed = await showStudioConfirm(
        context,
        title: 'Áp dụng thói quen này?',
        message:
            'HESTA sẽ thiết lập lịch tự động cho ${rec.deviceName ?? 'thiết bị'}.',
        confirmLabel: 'Áp dụng',
        icon: LucideIcons500.sparkles,
      );
      if (!confirmed || !mounted) return;
    }
    final homeId = ref.read(currentHomeIdProvider);
    if (homeId == null) return;
    setState(() => _busy = true);
    final repo = ref.read(recommendationRepositoryProvider);
    String? error;
    try {
      await switch (answer) {
        _Answer.approve => repo.approve(homeId, rec.id),
        _Answer.reject => repo.reject(homeId, rec.id),
        _Answer.dismiss => repo.dismiss(homeId, rec.id),
      };
    } catch (e) {
      // Like the web: the backend's reason when it sent one.
      error =
          (e is DioException
              ? readBackendError(e.response?.data).message
              : null) ??
          'Không thể xử lý gợi ý';
    }
    if (!mounted) return;
    final ok = error == null;
    // Approving creates an automation rule on the backend.
    if (ok && answer == _Answer.approve) {
      ref.invalidate(automationRulesListProvider);
    }
    setState(() {
      _busy = false;
      _answered = ok;
    });
    showStudioAlert(
      context,
      error ??
          switch (answer) {
            _Answer.approve =>
              'Đã tạo lịch tự động hóa thành công từ gợi ý thông minh!',
            _Answer.reject =>
              'Đã ghi nhận phản hồi từ chối để tối ưu hóa mô hình AI.',
            _Answer.dismiss => 'Đã tạm thời bỏ qua gợi ý.',
          },
      success: ok,
    );
  }

  /// "Nhiệt độ: 24°C • Độ sáng: 80%", like the web banner.
  static String? _paramText(Map<String, dynamic> params) {
    if (params.isEmpty) return null;
    return params.entries
        .map(
          (e) => switch (e.key) {
            'temperature' => 'Nhiệt độ: ${e.value}°C',
            'brightness' => 'Độ sáng: ${e.value}%',
            _ => '${e.key}: ${e.value}',
          },
        )
        .join(' • ');
  }
}

enum _Answer { approve, reject, dismiss }

class _Badge extends StatelessWidget {
  const _Badge({required this.icon, required this.label, required this.color});

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.3,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.icon, required this.label, required this.color});

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final c = StudioColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: c.soft,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: c.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: c.text,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
