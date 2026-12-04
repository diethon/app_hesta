import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons_500.dart';

import '../../../../core/utils/time_format.dart';
import '../../../../core/widgets/studio.dart';
import '../../domain/recommendation_models.dart';

/// "Bật Đèn phòng khách" — tiêu đề gợi ý như actionText trên web.
String recommendationTitle(Recommendation rec) =>
    '${describeAction(rec.proposedAction.action)} ${rec.deviceName ?? 'thiết bị'}';

/// ML reasons end with stats ("(lệch ±12 phút). Độ tin cậy 82% …"); keep only the plain sentence (web plainExplanation).
String plainExplanation(String text) {
  if (text.isEmpty) return '';
  final cut = RegExp(
    r'\s*\(lệch|[.,]?\s*(với )?độ tin cậy',
    caseSensitive: false,
  ).firstMatch(text)?.start;
  final head = (cut != null && cut > 0 ? text.substring(0, cut) : text)
      .trim()
      .replaceFirst(RegExp('^AI phát hiện bạn'), 'Bạn');
  return RegExp(r'[.!?]$').hasMatch(head) ? head : '$head.';
}

/// Mức chắc chắn bằng lời, cùng ngưỡng với web.
String confidenceLabel(double value) => value >= 0.9
    ? 'Rất chắc chắn'
    : value >= 0.75
    ? 'Khá chắc chắn'
    : 'Có thể';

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

  @override
  Widget build(BuildContext context) {
    final rec = recommendation;
    return rec.isPending ? _pending(context, rec) : _history(context, rec);
  }

  Widget _pending(BuildContext context, Recommendation rec) {
    final c = StudioColors.of(context);
    final time = rec.triggerCondition.time;
    final percent = rec.confidencePercent;

    return StudioCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    time == null || time.isEmpty ? '--:--' : displayTime(time),
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: c.text,
                    ),
                  ),
                  Text(
                    describeDays(rec.triggerCondition.repeatDays),
                    style: TextStyle(fontSize: 11.5, color: c.muted),
                  ),
                ],
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          recommendationTitle(rec),
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: c.text,
                          ),
                        ),
                        if (rec.roomName != null)
                          StudioTag(label: rec.roomName!),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      plainExplanation(rec.explanation),
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.4,
                        color: c.muted,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Tooltip(
                      message: '$percent%',
                      child: Row(
                        children: [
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
                            confidenceLabel(rec.confidence),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: c.text,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              StudioIconButton(
                icon: LucideIcons500.clock,
                tooltip: 'Để sau',
                kind: StudioButtonKind.outline,
                onPressed: () {
                  HapticFeedback.lightImpact();
                  onDismiss();
                },
              ),
              const SizedBox(width: 4),
              Expanded(
                child: StudioButton(
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    onReject();
                  },
                  label: 'Không cần',
                  kind: StudioButtonKind.outline,
                  expand: true,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: StudioButton(
                  onPressed: () {
                    HapticFeedback.mediumImpact();
                    onApprove();
                  },
                  icon: LucideIcons500.check,
                  label: 'Tạo quy tắc',
                  expand: true,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _history(BuildContext context, Recommendation rec) {
    final c = StudioColors.of(context);
    final rejected = rec.status.toUpperCase() == 'REJECTED';
    final date = (rec.resolvedAt ?? rec.createdAt)?.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');

    return StudioCard(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      recommendationTitle(rec),
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: c.text,
                      ),
                    ),
                    StudioTag(
                      label: rec.isApproved
                          ? 'Đã tạo quy tắc'
                          : rejected
                          ? 'Không cần'
                          : 'Để sau',
                      color: rejected ? c.danger : null,
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  plainExplanation(rec.explanation),
                  style: TextStyle(fontSize: 13, color: c.muted),
                ),
              ],
            ),
          ),
          if (date != null) ...[
            const SizedBox(width: 10),
            Text(
              '${two(date.day)}/${two(date.month)}/${date.year}',
              style: TextStyle(fontSize: 12, color: c.faint),
            ),
          ],
        ],
      ),
    );
  }
}
