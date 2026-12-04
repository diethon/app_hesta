import 'package:flutter/material.dart';
import '../../../../core/utils/time_format.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../core/widgets/studio.dart';
import '../../domain/recommendation_models.dart';

class RecommendationItemCard extends StatelessWidget {
  const RecommendationItemCard({
    required this.recommendation,
    required this.onApprove,
    required this.onReject,
    required this.onDismiss,
    super.key,
  });

  final Recommendation recommendation;
  final VoidCallback onApprove;
  final VoidCallback onReject;
  final VoidCallback onDismiss;

  /// Mức phù hợp bằng lời thay cho con số phần trăm thô.
  static String fitLabel(int percent) => percent >= 90
      ? 'Rất phù hợp'
      : percent >= 80
      ? 'Phù hợp'
      : 'Có thể phù hợp';

  String get _when {
    final t = recommendation.triggerCondition;
    final time = t.time;
    if (time == null || time.isEmpty) return 'Khi có hoạt động tương tự';
    return 'Lúc ${displayTime(time)} · ${describeDays(t.repeatDays)}';
  }

  @override
  Widget build(BuildContext context) {
    final c = StudioColors.of(context);
    final theme = Theme.of(context);
    final rec = recommendation;
    final device = rec.deviceName ?? 'Thiết bị';
    final percent = rec.confidencePercent;

    return StudioCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              StudioIconTile(
                icon: studioDeviceIcon(null, rec.deviceName),
                active: rec.isPending || rec.isApproved,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      device,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: c.text,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Gợi ý từ thói quen của bạn',
                      style: TextStyle(fontSize: 12, color: c.muted),
                    ),
                  ],
                ),
              ),
              Tooltip(
                message: 'Độ tin cậy $percent%',
                child: StudioTag(label: fitLabel(percent), color: c.accent),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            rec.explanation,
            style: TextStyle(fontSize: 14, height: 1.45, color: c.text),
          ),
          const SizedBox(height: 12),
          Semantics(
            label: 'Mức phù hợp $percent%',
            child: Row(
              children: [
                Text(
                  'Mức phù hợp',
                  style: TextStyle(fontSize: 12, color: c.muted),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: LinearProgressIndicator(
                      value: rec.confidence.clamp(0, 1).toDouble(),
                      minHeight: 6,
                      color: c.accent,
                      backgroundColor: c.soft,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  '$percent%',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: c.text,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Quy tắc sẽ được tạo, viết thành 2 dòng dễ đọc.
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: c.soft,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              children: [
                _RuleLine(icon: LucideIcons.clock, label: 'Khi', text: _when),
                const SizedBox(height: 8),
                _RuleLine(
                  icon: LucideIcons.zap,
                  label: 'Thì',
                  text:
                      '$device: ${describeAction(rec.proposedAction.action, params: rec.proposedAction.parameters)}',
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          if (rec.isPending)
            Row(
              children: [
                StudioIconButton(
                  icon: LucideIcons.clock,
                  tooltip: 'Để sau – ẩn tạm, có thể gợi ý lại',
                  kind: StudioButtonKind.outline,
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    onDismiss();
                  },
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Tooltip(
                    message: 'Không gợi ý lại việc này',
                    child: StudioButton(
                      onPressed: () {
                        HapticFeedback.lightImpact();
                        onReject();
                      },
                      icon: LucideIcons.x,
                      label: 'Không cần',
                      kind: StudioButtonKind.outline,
                      expand: true,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 3,
                  child: StudioButton(
                    onPressed: () {
                      HapticFeedback.mediumImpact();
                      onApprove();
                    },
                    icon: LucideIcons.check,
                    label: 'Tạo quy tắc',
                    expand: true,
                  ),
                ),
              ],
            )
          else
            Row(
              children: [
                StudioTag(
                  label: rec.isApproved
                      ? 'Đã tạo quy tắc'
                      : rec.status.toUpperCase() == 'REJECTED'
                      ? 'Đã từ chối'
                      : 'Đã ẩn',
                  icon: rec.isApproved
                      ? LucideIcons.circleCheck
                      : LucideIcons.circleMinus,
                  color: rec.isApproved ? c.on : null,
                ),
                const Spacer(),
                Text(
                  describeWhen(rec.resolvedAt),
                  style: TextStyle(fontSize: 12, color: c.faint),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _RuleLine extends StatelessWidget {
  const _RuleLine({
    required this.icon,
    required this.label,
    required this.text,
  });

  final IconData icon;
  final String label;
  final String text;

  @override
  Widget build(BuildContext context) {
    final c = StudioColors.of(context);
    return Row(
      children: [
        Icon(icon, size: 16, color: c.accent),
        const SizedBox(width: 8),
        SizedBox(
          width: 28,
          child: Text(label, style: TextStyle(fontSize: 12.5, color: c.muted)),
        ),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: c.text,
            ),
          ),
        ),
      ],
    );
  }
}
