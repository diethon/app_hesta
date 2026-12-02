import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_spacing.dart';
import '../../../core/widgets/glass/glass.dart';
import '../data/gesture_providers.dart';
import '../domain/gesture_models.dart';
import 'gesture_common.dart';
import 'gesture_glyph.dart';

/// Result of the gesture picker: a gesture, or [remove] = delete the current gesture.
class GesturePick {
  const GesturePick(this.hand, this.gesture) : remove = false;
  const GesturePick.remove() : hand = null, gesture = null, remove = true;

  final String? hand;
  final String? gesture;
  final bool remove;
}

/// Pick a gesture for ([action], [target]) and save it right away.
Future<void> editShortcut(
  BuildContext context,
  WidgetRef ref, {
  required String action,
  required String target,
  required String targetName,
}) async {
  final state = ref.read(gestureSettingsControllerProvider);
  // The row that opened the picker may be rebuilt while saving: keep the messenger, not the context.
  final messenger = ScaffoldMessenger.of(context);
  void toast(String message) => messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));

  if (!state.canEdit) {
    toast('Chỉ chủ nhà mới được thay đổi cử chỉ.');
    return;
  }
  final pick = await showModalBottomSheet<GesturePick>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => GesturePickerSheet(
      state: state,
      action: action,
      target: target,
      title: targetName,
    ),
  );
  if (pick == null) return;

  final controller = ref.read(gestureSettingsControllerProvider.notifier);
  if (pick.remove) {
    if (await controller.remove(action, target)) {
      toast('Đã xóa cử chỉ của $targetName');
      return;
    }
  } else if (await controller.assign(
    action: action,
    target: target,
    hand: pick.hand!,
    gesture: pick.gesture!,
  )) {
    toast(
      'Đã gán "${state.catalog!.describeGesture(pick.hand!, pick.gesture!)}" cho $targetName',
    );
    return;
  }
  toast(
    ref.read(gestureSettingsControllerProvider).errorMessage ??
        'Không thể lưu cử chỉ',
  );
}

enum _Mode { oneHand, twoHands, combo }

class GesturePickerSheet extends StatefulWidget {
  const GesturePickerSheet({
    required this.state,
    required this.action,
    required this.target,
    required this.title,
    super.key,
  });

  final GestureSettingsState state;
  final String action;
  final String target;
  final String title;

  @override
  State<GesturePickerSheet> createState() => _GesturePickerSheetState();
}

class _GesturePickerSheetState extends State<GesturePickerSheet> {
  late _Mode _mode;
  late String _hand;
  String? _comboLeft;
  String? _comboRight;

  GestureShortcut? get _current =>
      widget.state.shortcutFor(widget.action, widget.target);

  GestureCatalog get _catalog => widget.state.catalog!;

  @override
  void initState() {
    super.initState();
    final current = _current;
    _hand = current?.hand == kHandLeft ? kHandLeft : kHandRight;
    _mode = switch (current?.hand) {
      kHandBoth => _Mode.twoHands,
      kHandCombo => _Mode.combo,
      _ => _Mode.oneHand,
    };
    final parts = current?.hand == kHandCombo
        ? splitCombo(current!.gesture)
        : null;
    _comboLeft = parts?.$1;
    _comboRight = parts?.$2;
  }

  String? _reason(String hand, String gesture) => widget.state.blockedReason(
    hand,
    gesture,
    action: widget.action,
    target: widget.target,
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final current = _current;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.85,
        ),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            0,
            AppSpacing.lg,
            AppSpacing.lg,
          ),
          children: [
            Text('Chọn cử chỉ', style: theme.textTheme.titleMedium),
            Text(
              current == null
                  ? widget.title
                  : '${widget.title} · đang dùng: ${widget.state.describe(current)}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            GlassSegmentedControl(
              segments: const [
                GlassSegment(label: 'Một tay', icon: Icons.front_hand_outlined),
                GlassSegment(
                  label: 'Hai tay',
                  icon: Icons.sign_language_outlined,
                ),
                GlassSegment(label: 'Kết hợp', icon: Icons.join_inner_rounded),
              ],
              selectedIndex: _mode.index,
              onChanged: (i) => setState(() => _mode = _Mode.values[i]),
            ),
            const SizedBox(height: AppSpacing.sm),
            ...switch (_mode) {
              _Mode.oneHand => _oneHand(),
              _Mode.twoHands => _gestureList(kHandBoth, const [
                'STATIC_TWO_HAND',
                'DYNAMIC_TWO_HAND',
                'BODY_POSE',
              ]),
              _Mode.combo => _combo(context),
            },
            if (current != null) ...[
              const Divider(),
              TextButton.icon(
                onPressed: () =>
                    Navigator.of(context).pop(const GesturePick.remove()),
                icon: const Icon(Icons.delete_outline_rounded),
                label: const Text('Xóa cử chỉ đang gán'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  List<Widget> _oneHand() => [
    GlassSegmentedControl(
      segments: const [
        GlassSegment(label: 'Tay phải'),
        GlassSegment(label: 'Tay trái'),
      ],
      selectedIndex: _hand == kHandLeft ? 1 : 0,
      onChanged: (i) => setState(() => _hand = i == 1 ? kHandLeft : kHandRight),
    ),
    if (_hand == kHandLeft)
      const Padding(
        padding: EdgeInsets.only(top: AppSpacing.sm),
        child: Text(
          'Tay trái chỉ dùng cử chỉ tĩnh. 1–5 ngón tay trái là cử chỉ mặc định chọn thiết bị.',
        ),
      ),
    ..._gestureList(_hand, const ['STATIC_ONE_HAND', 'DYNAMIC_ONE_HAND']),
  ];

  List<Widget> _gestureList(String hand, List<String> categories) {
    final theme = Theme.of(context);
    final current = _current;
    final widgets = <Widget>[];
    for (final category in categories) {
      final gestures = _catalog.gestures
          .where((g) => g.category == category && g.hands.contains(hand))
          .toList();
      if (gestures.isEmpty) continue;
      widgets.add(
        GestureSectionHeader(
          title: gestureCategoryLabels[category] ?? category,
        ),
      );
      for (final g in gestures) {
        final reason = _reason(hand, g.code);
        final selected =
            current != null &&
            current.hand == hand &&
            current.gesture == g.code;
        widgets.add(
          ListTile(
            contentPadding: EdgeInsets.zero,
            enabled: reason == null,
            leading: Opacity(
              opacity: reason == null ? 1 : 0.4,
              child: GestureGlyph(gesture: g.code, hand: hand, size: 30),
            ),
            title: Text(g.nameVi),
            subtitle: Text(
              reason ?? g.descriptionVi,
              style: reason == null
                  ? null
                  : theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.error.withValues(alpha: 0.8),
                    ),
            ),
            trailing: selected
                ? Icon(
                    Icons.check_circle_rounded,
                    color: theme.colorScheme.primary,
                  )
                : (reason != null
                      ? const Icon(Icons.block_rounded, size: 18)
                      : null),
            onTap: reason == null
                ? () => Navigator.of(context).pop(GesturePick(hand, g.code))
                : null,
          ),
        );
      }
    }
    if (widgets.isEmpty) {
      widgets.add(
        const Padding(
          padding: EdgeInsets.all(AppSpacing.md),
          child: Text('Không có cử chỉ nào.'),
        ),
      );
    }
    return widgets;
  }

  List<Widget> _combo(BuildContext context) {
    final theme = Theme.of(context);
    List<DropdownMenuItem<String>> items(String hand) => [
      for (final g in _catalog.gestures)
        if (g.isStaticOneHand &&
            !g.reserved &&
            !_catalog.defaultGestureKeys.contains(gestureKey(hand, g.code)))
          DropdownMenuItem(value: g.code, child: Text(g.nameVi)),
    ];
    final left = _comboLeft;
    final right = _comboRight;
    final gesture = left != null && right != null
        ? comboGesture(left, right)
        : null;
    final reason = gesture == null ? null : _reason(kHandCombo, gesture);
    return [
      const Padding(
        padding: EdgeInsets.symmetric(vertical: AppSpacing.sm),
        child: Text(
          'Giữ cùng lúc một cử chỉ tay trái và một cử chỉ tay phải. '
          'Chỉ dùng được cử chỉ tĩnh không thuộc cử chỉ mặc định.',
        ),
      ),
      DropdownButtonFormField<String>(
        key: const ValueKey('combo-left'),
        initialValue: left,
        isExpanded: true,
        decoration: const InputDecoration(labelText: 'Tay trái'),
        items: items(kHandLeft),
        onChanged: (v) => setState(() => _comboLeft = v),
      ),
      const SizedBox(height: AppSpacing.sm),
      DropdownButtonFormField<String>(
        key: const ValueKey('combo-right'),
        initialValue: right,
        isExpanded: true,
        decoration: const InputDecoration(labelText: 'Tay phải'),
        items: items(kHandRight),
        onChanged: (v) => setState(() => _comboRight = v),
      ),
      if (reason != null)
        Padding(
          padding: const EdgeInsets.only(top: AppSpacing.sm),
          child: Text(
            reason,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.error,
            ),
          ),
        ),
      const SizedBox(height: AppSpacing.md),
      FilledButton.icon(
        onPressed: gesture != null && reason == null
            ? () => Navigator.of(context).pop(GesturePick(kHandCombo, gesture))
            : null,
        icon: const Icon(Icons.check_rounded),
        label: const Text('Dùng cử chỉ kết hợp này'),
      ),
    ];
  }
}
