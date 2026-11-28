import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_radius.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../core/widgets/glass/glass.dart';
import '../data/perception_client.dart';
import '../domain/perception_models.dart';
import 'ai_common.dart';
import 'camera_ai_actions.dart';

final _selectedChildProvider = StateProvider.autoDispose<String?>(
  (ref) => null,
);

/// Học tập của con: giờ học do camera phòng con đếm, quy đổi ra giờ chơi, bắt đầu / dừng giờ chơi.
class StudyScreen extends ConsumerWidget {
  const StudyScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AiPage<StudyOverview>(
      title: 'Học tập của con',
      subtitle: 'Giờ học → giờ chơi',
      provider: studyProvider,
      refreshEvery: const Duration(seconds: 5),
      builder: (context, data) {
        if (data.children.isEmpty) {
          return [
            const AiInfoCard(
              icon: Icons.face_retouching_off_rounded,
              text:
                  'Chưa có ai đăng ký khuôn mặt. Đăng ký khuôn mặt của con để camera phòng con '
                  'nhận ra con và đếm giờ học.',
            ),
            const SizedBox(height: AppSpacing.md),
            FilledButton.icon(
              onPressed: () => context.push('/camera/faces'),
              icon: const Icon(Icons.face_rounded),
              label: const Text('Đăng ký khuôn mặt'),
            ),
          ];
        }
        final selectedId = ref.watch(_selectedChildProvider);
        final child = data.children.firstWhere(
          (c) => c.id == selectedId,
          orElse: () => data.children.first,
        );
        return [
          if (data.children.length > 1) ...[
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                for (final c in data.children)
                  GlassFilterChip(
                    label: c.name,
                    selected: c.id == child.id,
                    onTap: () =>
                        ref.read(_selectedChildProvider.notifier).state = c.id,
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
          ],
          _KidCameraCard(camera: data.camera, child: child),
          const SizedBox(height: AppSpacing.md),
          AiStatGrid(
            tiles: [
              AiStatTile(
                label: 'Hôm nay đã học',
                value: formatDuration(child.todaySeconds),
                icon: Icons.today_rounded,
                color: AppColors.orbTeal,
              ),
              AiStatTile(
                label: 'Tổng đã học',
                value: formatDuration(child.totalSeconds),
                icon: Icons.school_rounded,
              ),
              AiStatTile(
                label: 'Chưa quy đổi',
                value: formatDuration(child.availableSeconds),
                icon: Icons.hourglass_bottom_rounded,
                color: AppColors.lightGlow,
              ),
              AiStatTile(
                label: 'Giờ chơi còn',
                value: formatDuration(child.rewardSeconds),
                icon: Icons.sports_esports_rounded,
                color: AppColors.orbViolet,
              ),
            ],
          ),
          const AiSectionHeader(title: '7 ngày gần đây'),
          _WeekChart(week: child.week),
          if (child.running != null) ...[
            const AiSectionHeader(title: 'Đang chơi'),
            _RunningCard(
              session: child.running!,
              pinRequired: data.pinRequired,
            ),
          ],
          const AiSectionHeader(title: 'Quy đổi giờ học'),
          _ConvertCard(data: data, child: child),
          const AiSectionHeader(title: 'Giờ chơi'),
          _PlayCard(data: data, child: child),
          if (child.history.isNotEmpty) ...[
            const AiSectionHeader(title: 'Lịch sử'),
            AiGroupCard(
              rows: [for (final h in child.history) _HistoryRow(item: h)],
            ),
          ],
        ];
      },
    );
  }
}

class _KidCameraCard extends ConsumerStatefulWidget {
  const _KidCameraCard({required this.camera, required this.child});

  final AiCamera camera;
  final ChildStudy child;

  @override
  ConsumerState<_KidCameraCard> createState() => _KidCameraCardState();
}

class _KidCameraCardState extends ConsumerState<_KidCameraCard> {
  bool _busy = false;

  Future<void> _toggle(bool on) async {
    setState(() => _busy = true);
    final client = ref.read(perceptionClientProvider);
    await aiRun(
      context,
      () => on
          ? client.startCamera(
              'kid_room',
              child: widget.child.name,
              dryRun: ref.read(aiDryRunProvider),
            )
          : client.stopCamera('kid_room'),
      success: on
          ? 'Đã bật camera phòng con cho ${widget.child.name}'
          : 'Đã dừng camera phòng con',
    );
    if (!mounted) return;
    setState(() => _busy = false);
    ref.invalidate(studyProvider);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cam = widget.camera;
    final countingFor = cam.options['child'] as String?;
    final studyingNow =
        cam.running &&
        widget.child.lastStudyAt != null &&
        DateTime.now().difference(widget.child.lastStudyAt!) <
            const Duration(seconds: 90);
    return GlassCard(
      active: cam.running,
      padding: const EdgeInsets.all(AppSpacing.md),
      onTap: () => showCameraLog(context, cam),
      child: Row(
        children: [
          Icon(
            Icons.menu_book_rounded,
            color: cam.running ? aiRunningColor : theme.colorScheme.primary,
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(cam.name, style: theme.textTheme.labelMedium),
                const SizedBox(height: 2),
                Text(
                  cam.running
                      ? 'Đang đếm giờ học${countingFor != null ? ' của $countingFor' : ''} · '
                            'chỉ tính khi có sách vở trước mặt'
                      : 'Bật để bắt đầu đếm giờ học của ${widget.child.name}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                  ),
                ),
                if (studyingNow) ...[
                  const SizedBox(height: 6),
                  AiStatusDot(
                    label: '${widget.child.name} đang học',
                    color: aiRunningColor,
                  ),
                ],
              ],
            ),
          ),
          if (_busy)
            const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          else
            GlassToggle(value: cam.running, onChanged: _toggle),
        ],
      ),
    );
  }
}

class _WeekChart extends StatelessWidget {
  const _WeekChart({required this.week});

  final List<StudyDay> week;

  static const _weekday = ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final maxSeconds = week.fold<double>(0, (m, d) => math.max(m, d.seconds));
    final total = week.fold<double>(0, (s, d) => s + d.seconds);
    return GlassContainer(
      radius: AppRadius.card,
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Tuần này: ${formatMinutesText(total)}',
            style: theme.textTheme.labelMedium,
          ),
          const SizedBox(height: AppSpacing.md),
          SizedBox(
            height: 120,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < week.length; i++)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          if (week[i].seconds > 0)
                            Text(
                              '${(week[i].seconds / 60).round()}′',
                              style: theme.textTheme.labelSmall,
                            ),
                          const SizedBox(height: 2),
                          Container(
                            height: maxSeconds <= 0
                                ? 3
                                : math.max(
                                    3,
                                    80 * week[i].seconds / maxSeconds,
                                  ),
                            decoration: BoxDecoration(
                              color: i == week.length - 1
                                  ? AppColors.orbTeal
                                  : AppColors.orbTeal.withValues(alpha: 0.45),
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            i == week.length - 1
                                ? 'Nay'
                                : _weekday[week[i].day.weekday - 1],
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurface.withValues(
                                alpha: 0.6,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RunningCard extends ConsumerStatefulWidget {
  const _RunningCard({required this.session, required this.pinRequired});

  final PlaySession session;
  final bool pinRequired;

  @override
  ConsumerState<_RunningCard> createState() => _RunningCardState();
}

class _RunningCardState extends ConsumerState<_RunningCard> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = widget.session;
    final left = s.end == null
        ? s.remainingSeconds
        : math.max(0, s.end!.difference(DateTime.now()).inMilliseconds / 1000);
    final ratio = s.seconds <= 0 ? 0.0 : (left / s.seconds).clamp(0.0, 1.0);
    final warn = left <= 60;
    final color = warn ? theme.colorScheme.error : AppColors.orbViolet;
    return GlassContainer(
      radius: AppRadius.card,
      active: true,
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        children: [
          Row(
            children: [
              Icon(
                s.device == 'computer'
                    ? Icons.computer_rounded
                    : Icons.tv_rounded,
                color: color,
              ),
              const SizedBox(width: AppSpacing.sm),
              Text(
                'Đang chơi ${s.deviceName}',
                style: theme.textTheme.titleSmall,
              ),
              const Spacer(),
              Text(
                'còn',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            formatDuration(left),
            style: theme.textTheme.displaySmall?.copyWith(
              fontWeight: FontWeight.w800,
              color: color,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.pill),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 8,
              color: color,
              backgroundColor: color.withValues(alpha: 0.15),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'Hết giờ máy chủ camera AI tự gửi lệnh tắt ${s.deviceName}',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () async {
                final ok = await aiConfirm(
                  context,
                  title: 'Dừng sớm?',
                  message:
                      'Tắt ${s.deviceName} ngay. Thời gian chưa dùng được trả lại số dư.',
                  confirmLabel: 'Dừng sớm',
                  destructive: true,
                );
                if (!ok || !context.mounted) return;
                String? msg;
                final done = await aiRunWithPin(
                  context,
                  ref,
                  widget.pinRequired,
                  (pin) async => msg = await ref
                      .read(perceptionClientProvider)
                      .stopPlay(s.id, pin: pin),
                );
                if (done && context.mounted) {
                  aiToast(context, 'Đã dừng giờ chơi. ${msg ?? ''}');
                }
                ref.invalidate(studyProvider);
              },
              icon: const Icon(Icons.stop_rounded),
              label: const Text('Dừng sớm'),
            ),
          ),
        ],
      ),
    );
  }
}

class _ConvertCard extends ConsumerStatefulWidget {
  const _ConvertCard({required this.data, required this.child});

  final StudyOverview data;
  final ChildStudy child;

  @override
  ConsumerState<_ConvertCard> createState() => _ConvertCardState();
}

class _ConvertCardState extends ConsumerState<_ConvertCard> {
  late double _study = math.max(1, widget.data.studyMinutes);
  late double _play = math.max(1, widget.data.playMinutes);
  final _minutes = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _minutes.dispose();
    super.dispose();
  }

  double get _useSeconds {
    final typed = double.tryParse(_minutes.text.replaceAll(',', '.'));
    final available = widget.child.availableSeconds;
    return typed == null ? available : math.min(typed * 60, available);
  }

  Future<void> _convert() async {
    final typed = _minutes.text.trim();
    final minutes = typed.isEmpty
        ? null
        : double.tryParse(typed.replaceAll(',', '.'));
    if (typed.isNotEmpty && (minutes == null || minutes <= 0)) {
      aiToast(context, 'Số phút học phải là số lớn hơn 0');
      return;
    }
    setState(() => _busy = true);
    double gained = 0;
    final ok = await aiRunWithPin(
      context,
      ref,
      widget.data.pinRequired,
      (pin) async => gained = await ref
          .read(perceptionClientProvider)
          .convert(
            widget.child.id,
            studyMinutes: _study,
            playMinutes: _play,
            minutes: minutes,
            pin: pin,
          ),
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) {
      _minutes.clear();
      aiToast(
        context,
        '${widget.child.name} được thêm ${formatMinutesText(gained)} chơi',
      );
    }
    ref.invalidate(studyProvider);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final preview = _useSeconds * _play / _study;
    return GlassContainer(
      radius: AppRadius.card,
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AiMinutesField(
            label: 'Học',
            value: _study,
            step: 1,
            onChanged: (v) => setState(() => _study = v),
          ),
          AiMinutesField(
            label: 'được chơi',
            value: _play,
            step: 1,
            onChanged: (v) => setState(() => _play = v),
          ),
          const SizedBox(height: AppSpacing.xs),
          TextField(
            controller: _minutes,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: 'Số phút học muốn đổi',
              hintText:
                  'Để trống = đổi hết ${formatMinutesText(widget.child.availableSeconds)}',
              isDense: true,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              Expanded(
                child: Text(
                  widget.child.availableSeconds < 1
                      ? 'Chưa có giờ học nào để quy đổi'
                      : '${formatMinutesText(_useSeconds)} học → ${formatMinutesText(preview)} chơi',
                  style: theme.textTheme.bodyMedium,
                ),
              ),
              FilledButton(
                onPressed: _busy || widget.child.availableSeconds < 1
                    ? null
                    : _convert,
                child: Text(_busy ? '...' : 'Quy đổi'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PlayCard extends ConsumerStatefulWidget {
  const _PlayCard({required this.data, required this.child});

  final StudyOverview data;
  final ChildStudy child;

  @override
  ConsumerState<_PlayCard> createState() => _PlayCardState();
}

class _PlayCardState extends ConsumerState<_PlayCard> {
  int _device = 0; // 0 = TV, 1 = máy tính
  bool _powerOn = true;
  final _minutes = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _minutes.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    final typed = _minutes.text.trim();
    final minutes = typed.isEmpty
        ? null
        : double.tryParse(typed.replaceAll(',', '.'));
    if (typed.isNotEmpty && (minutes == null || minutes <= 0)) {
      aiToast(context, 'Số phút chơi phải là số lớn hơn 0');
      return;
    }
    setState(() => _busy = true);
    String? power;
    final ok = await aiRunWithPin(
      context,
      ref,
      widget.data.pinRequired,
      (pin) async => power = await ref
          .read(perceptionClientProvider)
          .startPlay(
            widget.child.id,
            device: _device == 0 ? 'tv' : 'computer',
            minutes: minutes,
            powerOn: _powerOn,
            pin: pin,
          ),
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) {
      _minutes.clear();
      aiToast(context, 'Bắt đầu giờ chơi${power != null ? '. $power' : ''}');
    }
    ref.invalidate(studyProvider);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasBalance = widget.child.rewardSeconds >= 1;
    final running = widget.child.running != null;
    return GlassContainer(
      radius: AppRadius.card,
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GlassSegmentedControl(
            segments: const [
              GlassSegment(label: 'TV', icon: Icons.tv_rounded),
              GlassSegment(label: 'Máy tính', icon: Icons.computer_rounded),
            ],
            selectedIndex: _device,
            onChanged: (i) => setState(() => _device = i),
          ),
          const SizedBox(height: AppSpacing.sm),
          TextField(
            controller: _minutes,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: 'Số phút chơi',
              hintText:
                  'Để trống = dùng hết ${formatMinutesText(widget.child.rewardSeconds)}',
              isDense: true,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Bật thiết bị khi bắt đầu',
                  style: theme.textTheme.bodyMedium,
                ),
              ),
              GlassToggle(
                value: _powerOn,
                onChanged: (v) => setState(() => _powerOn = v),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _busy || !hasBalance || running ? null : _start,
              icon: const Icon(Icons.play_arrow_rounded),
              label: Text(
                running
                    ? 'Đang có giờ chơi chạy'
                    : (hasBalance
                          ? 'Bắt đầu giờ chơi'
                          : 'Chưa có giờ chơi — quy đổi trước'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HistoryRow extends StatelessWidget {
  const _HistoryRow({required this.item});

  final StudyHistoryItem item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (item.isConversion) {
      return AiRow(
        icon: Icons.swap_horiz_rounded,
        iconColor: AppColors.lightGlow,
        title:
            'Quy đổi ${formatMinutesText(item.studySeconds)} học → '
            '${formatMinutesText(item.rewardSeconds)} chơi',
        subtitle:
            '${clockText(item.at)} · tỉ lệ ${formatNumber(item.studyMinutes)}:${formatNumber(item.playMinutes)}',
      );
    }
    final s = item.session!;
    final status = switch (s.status) {
      'running' => 'đang chạy',
      'stopped' => 'dừng sớm',
      'done' => s.offOk == true ? 'hết giờ, đã tắt' : 'hết giờ, CHƯA tắt được',
      _ => s.status,
    };
    return AiRow(
      icon: s.device == 'computer' ? Icons.computer_rounded : Icons.tv_rounded,
      iconColor: s.status == 'done' && s.offOk != true
          ? theme.colorScheme.error
          : AppColors.orbViolet,
      title: 'Chơi ${s.deviceName} ${formatMinutesText(s.seconds)}',
      subtitle:
          '${clockText(item.at)} · $status'
          '${s.offMessage != null && s.status == 'done' && s.offOk != true ? '\n${s.offMessage}' : ''}',
    );
  }
}
