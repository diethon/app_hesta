import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_radius.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../app/theme/glass_tokens.dart';
import '../../../core/exceptions/app_exception.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/content_width.dart';
import '../../../core/widgets/glass/glass.dart';
import '../../home/data/home_providers.dart';
import '../data/maintenance_assistant_repository.dart';
import '../data/maintenance_repository.dart';
import '../domain/maintenance_assistant.dart';
import '../domain/maintenance_ticket.dart';
import 'maintenance_slot_editor.dart';

String _err(Object e, String fallback) =>
    e is AppException ? e.message : fallback;

/// Trợ lý chẩn đoán bảo trì (chatbot) — tương đương
/// `MaintenanceAssistantDrawer` trên web: chọn thiết bị → triệu chứng → hướng
/// dẫn tự xử lý; nếu không được thì soạn và tạo yêu cầu bảo trì.
class MaintenanceAssistantScreen extends ConsumerStatefulWidget {
  const MaintenanceAssistantScreen({this.deviceId, super.key});

  /// Mở từ màn thiết bị: bắt đầu cuộc mới cho đúng thiết bị đó.
  final String? deviceId;

  @override
  ConsumerState<MaintenanceAssistantScreen> createState() =>
      _MaintenanceAssistantScreenState();
}

class _MaintenanceAssistantScreenState
    extends ConsumerState<MaintenanceAssistantScreen> {
  final _input = TextEditingController();
  final _phone = TextEditingController();
  final _summary = TextEditingController();
  final _scroll = ScrollController();

  AssistantConversation? _conv;
  bool _loading = true;
  bool _sending = false;
  bool _confirming = false;
  String? _error;
  List<TimeSlot> _slots = [defaultSlot()];
  bool _summaryInit = false;
  bool _feedbackSent = false;
  int _localId = 0;

  /// Đã chạm giới hạn số phiên đang mở của backend (mặc định 5).
  bool _limitReached = false;

  // Giữ sẵn để dọn phiên trống trong dispose (khi đó không dùng được ref).
  MaintenanceAssistantRepository? _repoRef;
  String? _homeRef;

  MaintenanceAssistantRepository get _repo =>
      ref.read(maintenanceAssistantRepositoryProvider);

  String? get _homeId => ref.read(currentHomeIdProvider);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _boot(false));
  }

  @override
  void dispose() {
    // Phiên mở ra mà người dùng chưa trả lời gì → đóng luôn để không bị
    // tích lại đến giới hạn 5 phiên chưa hoàn tất.
    final conv = _conv;
    if (conv != null &&
        conv.isActive &&
        !conv.messages.any((m) => m.fromUser) &&
        _repoRef != null &&
        _homeRef != null) {
      _repoRef!.abandon(_homeRef!, conv.id).ignore();
    }
    _input.dispose();
    _phone.dispose();
    _summary.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _boot(bool forceNew) async {
    final homeId = _homeId;
    if (homeId == null) {
      setState(() {
        _loading = false;
        _error = 'Bạn chưa có nhà nào.';
      });
      return;
    }
    _repoRef = _repo;
    _homeRef = homeId;
    setState(() {
      _loading = true;
      _error = null;
      _limitReached = false;
    });
    try {
      AssistantConversation? conv;
      if (!forceNew) {
        // Tiếp tục phiên đang dở (cùng thiết bị nếu mở từ màn thiết bị)
        // thay vì luôn tạo phiên mới.
        final latest = await _repo.active(homeId);
        if (latest != null &&
            (widget.deviceId == null || latest.deviceId == widget.deviceId)) {
          conv = latest;
        }
      }
      conv ??= await _repo.start(homeId, deviceId: widget.deviceId);
      _show(conv);
    } catch (e) {
      if (!mounted) return;
      final message = _err(e, 'Không khởi tạo được trợ lý chẩn đoán.');
      setState(() {
        _error = message;
        _limitReached = message.contains('chưa hoàn tất');
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _show(AssistantConversation conv) {
    if (!mounted) return;
    setState(() {
      _conv = conv;
      _error = null;
      _limitReached = false;
    });
    _initSummary();
    _scrollToEnd();
  }

  /// Mở lại phiên gần nhất còn dang dở (bỏ qua điều kiện cùng thiết bị).
  Future<void> _resumeLatest() async {
    final homeId = _homeId;
    if (homeId == null) return;
    setState(() => _loading = true);
    try {
      final latest = await _repo.active(homeId);
      if (latest != null) {
        _show(latest);
      } else {
        await _boot(true);
      }
    } catch (e) {
      if (mounted) _snack(_err(e, 'Không tải được phiên cũ.'), error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Đóng toàn bộ phiên đang dở của nhà này rồi bắt đầu phiên mới.
  Future<void> _closeAllAndStart() async {
    final homeId = _homeId;
    if (homeId == null) return;
    setState(() => _loading = true);
    var closed = 0;
    try {
      for (var i = 0; i < 20; i++) {
        final latest = await _repo.active(homeId);
        if (latest == null) break;
        await _repo.abandon(homeId, latest.id);
        closed++;
      }
    } catch (e) {
      if (mounted) {
        _snack(_err(e, 'Không đóng được phiên cũ.'), error: true);
        setState(() => _loading = false);
      }
      return;
    }
    if (!mounted) return;
    if (closed > 0) _snack('Đã đóng $closed phiên cũ');
    _resetDraft();
    await _boot(true);
  }

  void _resetDraft() {
    _summary.clear();
    _phone.clear();
    _summaryInit = false;
    _feedbackSent = false;
    _slots = [defaultSlot()];
  }

  /// Kết thúc phiên hiện tại (không mở phiên mới).
  Future<void> _endCurrent() async {
    final conv = _conv;
    final homeId = _homeId;
    if (conv == null || homeId == null || !conv.isActive) return;
    try {
      await _repo.abandon(homeId, conv.id);
      if (!mounted) return;
      setState(() => _conv = conv.copyWith(status: 'ABANDONED'));
      _snack('Đã kết thúc phiên');
    } catch (e) {
      if (mounted) _snack(_err(e, 'Không kết thúc được phiên.'), error: true);
    }
  }

  void _initSummary() {
    if (_summaryInit || _conv == null) return;
    for (final m in _conv!.messages.reversed) {
      for (final b in m.blocks) {
        if (b['type'] == 'ticket_summary') {
          _summary.text =
              (b['aiSummary'] ?? b['extractedDetails'] ?? '') as String;
          _summaryInit = true;
          return;
        }
      }
    }
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _snack(String text, {bool error = false}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(text),
          behavior: SnackBarBehavior.floating,
          backgroundColor: error ? AppColors.auroraError : null,
        ),
      );
  }

  Future<void> _send(String type, String value, {String? label}) async {
    final conv = _conv;
    final homeId = _homeId;
    final v = value.trim();
    if (conv == null || homeId == null || _sending || !conv.isActive) return;
    if (v.isEmpty) return;
    setState(() => _sending = true);
    try {
      final reply = await _repo.send(homeId, conv.id, type: type, value: v);
      if (!mounted) return;
      setState(() {
        _conv = conv.copyWith(
          state: reply.state.isEmpty ? null : reply.state,
          status: reply.status,
          ticketId: reply.ticketId,
          manualFallbackNote: reply.manualFallbackNote,
          deviceId: conv.state == 'SELECT_DEVICE' && type == 'QUICK_REPLY'
              ? v
              : null,
          messages: [
            ...conv.messages,
            AssistantMessage(
              id: 'u${_localId++}',
              fromUser: true,
              blocks: [
                {'type': 'text', 'text': label ?? v},
              ],
            ),
            AssistantMessage(
              id: 'a${_localId++}',
              fromUser: false,
              blocks: reply.blocks,
            ),
          ],
        );
        if (type == 'TEXT') _input.clear();
      });
      _initSummary();
      _scrollToEnd();
    } catch (e) {
      if (mounted) {
        _snack(_err(e, 'Không gửi được tin nhắn, thử lại.'), error: true);
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _confirm() async {
    final conv = _conv;
    final homeId = _homeId;
    if (conv == null || homeId == null || _confirming) return;
    final problem = slotProblem(_slots);
    if (problem != null) {
      _snack(problem, error: true);
      return;
    }
    setState(() => _confirming = true);
    try {
      final res = await _repo.confirmTicket(
        homeId,
        conv.id,
        slots: _slots,
        contactPhone: _phone.text.trim().isEmpty ? null : _phone.text.trim(),
        editedSummary: _summary.text.trim().isEmpty
            ? null
            : _summary.text.trim(),
      );
      if (!mounted) return;
      setState(() {
        _conv = conv.copyWith(
          state: res.state,
          status: res.status,
          ticketId: res.ticketId,
          messages: [
            ...conv.messages,
            AssistantMessage(
              id: 'c${_localId++}',
              fromUser: false,
              blocks: res.blocks,
            ),
          ],
        );
      });
      ref.invalidate(maintenanceTicketsProvider);
      _snack('Đã tạo yêu cầu bảo trì ${res.ticketCode}');
      _scrollToEnd();
    } catch (e) {
      if (mounted) {
        _snack(_err(e, 'Không thể tạo yêu cầu bảo trì.'), error: true);
      }
    } finally {
      if (mounted) setState(() => _confirming = false);
    }
  }

  Future<void> _restart() async {
    final conv = _conv;
    final homeId = _homeId;
    if (conv != null && conv.isActive && homeId != null) {
      try {
        await _repo.abandon(homeId, conv.id);
      } catch (_) {
        // Bỏ qua — vẫn mở cuộc mới.
      }
    }
    _resetDraft();
    await _boot(true);
  }

  Future<void> _feedback(int rating) async {
    final conv = _conv;
    final homeId = _homeId;
    if (conv == null || homeId == null) return;
    try {
      await _repo.feedback(homeId, conv.id, rating);
      if (mounted) {
        setState(() => _feedbackSent = true);
        _snack('Cảm ơn bạn đã đánh giá!');
      }
    } catch (e) {
      if (mounted) _snack(_err(e, 'Không gửi được đánh giá.'), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final conv = _conv;
    final lastAssistant = conv?.messages.lastIndexWhere((m) => !m.fromUser);
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Column(
        children: [
          GlassAppBar(
            title: 'Trợ lý bảo trì',
            subtitle: 'Chẩn đoán sự cố & tạo yêu cầu sửa chữa',
            onBack: () =>
                context.canPop() ? context.pop() : context.go('/maintenance'),
            actions: [
              if (conv != null && conv.isActive) ...[
                GlassIconButton(
                  icon: Icons.stop_circle_outlined,
                  tooltip: 'Kết thúc phiên này',
                  onTap: _loading ? () {} : _endCurrent,
                ),
                const SizedBox(width: AppSpacing.sm),
              ],
              GlassIconButton(
                icon: Icons.restart_alt_rounded,
                tooltip: 'Bắt đầu cuộc mới',
                onTap: _loading ? () {} : _restart,
              ),
            ],
          ),
          Expanded(
            child: ContentWidth(
              maxWidth: 820,
              child: _loading && conv == null
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null && conv == null
                  ? _limitReached
                        ? _LimitState(
                            message: _error!,
                            onResume: _resumeLatest,
                            onCloseAll: _closeAllAndStart,
                          )
                        : _ErrorState(
                            message: _error!,
                            onRetry: () => _boot(false),
                          )
                  : ListView.builder(
                      controller: _scroll,
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.screen,
                        AppSpacing.md,
                        AppSpacing.screen,
                        AppSpacing.lg,
                      ),
                      itemCount: (conv?.messages.length ?? 0) + 1,
                      itemBuilder: (context, i) {
                        if (i == conv!.messages.length) {
                          return _Footer(
                            conv: conv,
                            sending: _sending,
                            feedbackSent: _feedbackSent,
                            onFeedback: _feedback,
                            onRestart: _restart,
                          );
                        }
                        final m = conv.messages[i];
                        return _MessageView(
                          message: m,
                          interactive:
                              conv.isActive && i == lastAssistant && !_sending,
                          onQuickReply: (value, label) =>
                              _send('QUICK_REPLY', value, label: label),
                          slots: _slots,
                          onSlots: (s) => setState(() => _slots = s),
                          phone: _phone,
                          summary: _summary,
                          confirming: _confirming,
                          onConfirm: _confirm,
                        );
                      },
                    ),
            ),
          ),
          if (conv != null && conv.isActive)
            ContentWidth(
              maxWidth: 820,
              child: _InputBar(
                controller: _input,
                enabled: !_sending && conv.state != 'SELECT_DEVICE',
                hint: conv.state == 'SELECT_DEVICE'
                    ? 'Chọn thiết bị ở trên để bắt đầu…'
                    : 'Mô tả thêm tình trạng thiết bị…',
                onSend: () => _send('TEXT', _input.text),
              ),
            ),
        ],
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.support_agent_rounded, size: 48),
            const SizedBox(height: AppSpacing.md),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: AppSpacing.md),
            OutlinedButton(onPressed: onRetry, child: const Text('Thử lại')),
          ],
        ),
      ),
    );
  }
}

/// Đã đủ số phiên chưa hoàn tất: cho chọn tiếp tục phiên cũ hoặc dọn sạch.
class _LimitState extends StatelessWidget {
  const _LimitState({
    required this.message,
    required this.onResume,
    required this.onCloseAll,
  });

  final String message;
  final VoidCallback onResume;
  final VoidCallback onCloseAll;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: GlassContainer(
            radius: AppRadius.card,
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Icon(Icons.forum_outlined, size: 40),
                const SizedBox(height: AppSpacing.md),
                Text(
                  'Bạn còn nhiều phiên chẩn đoán dang dở',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                AppButton(
                  label: 'Tiếp tục phiên gần nhất',
                  icon: Icons.history_rounded,
                  onPressed: onResume,
                ),
                const SizedBox(height: AppSpacing.sm),
                OutlinedButton.icon(
                  onPressed: onCloseAll,
                  icon: const Icon(Icons.cleaning_services_outlined),
                  label: const Text('Đóng các phiên cũ và bắt đầu mới'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _InputBar extends StatelessWidget {
  const _InputBar({
    required this.controller,
    required this.enabled,
    required this.hint,
    required this.onSend,
  });

  final TextEditingController controller;
  final bool enabled;
  final String hint;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.screen,
          AppSpacing.sm,
          AppSpacing.screen,
          AppSpacing.md,
        ),
        child: GlassContainer(
          radius: AppRadius.pill,
          padding: const EdgeInsets.fromLTRB(AppSpacing.md, 4, 4, 4),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: controller,
                  enabled: enabled,
                  maxLength: 1000,
                  minLines: 1,
                  maxLines: 4,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => onSend(),
                  decoration: InputDecoration(
                    hintText: hint,
                    counterText: '',
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    disabledBorder: InputBorder.none,
                    filled: false,
                  ),
                ),
              ),
              IconButton.filled(
                tooltip: 'Gửi',
                onPressed: enabled ? onSend : null,
                style: IconButton.styleFrom(
                  backgroundColor: theme.colorScheme.primary,
                  foregroundColor: theme.colorScheme.onPrimary,
                ),
                icon: const Icon(Icons.arrow_upward_rounded),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer({
    required this.conv,
    required this.sending,
    required this.feedbackSent,
    required this.onFeedback,
    required this.onRestart,
  });

  final AssistantConversation conv;
  final bool sending;
  final bool feedbackSent;
  final ValueChanged<int> onFeedback;
  final VoidCallback onRestart;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurface.withValues(alpha: 0.6);
    if (sending) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: AppSpacing.md),
        child: Row(
          children: [
            SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            SizedBox(width: AppSpacing.sm),
            Text('Trợ lý đang trả lời…'),
          ],
        ),
      );
    }
    if (conv.isActive) return const SizedBox(height: AppSpacing.md);
    final ended = switch (conv.status) {
      'RESOLVED' => 'Sự cố đã được xử lý. Rất vui vì đã giúp được bạn!',
      'ESCALATED' => 'Đã chuyển yêu cầu cho kỹ thuật viên Hesta.',
      'ABANDONED' => 'Đã kết thúc phiên này.',
      _ => 'Cuộc trò chuyện đã kết thúc.',
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
      child: GlassContainer(
        radius: AppRadius.card,
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(ended, style: theme.textTheme.titleSmall),
            if (conv.manualFallbackNote?.isNotEmpty ?? false) ...[
              const SizedBox(height: 4),
              Text(
                conv.manualFallbackNote!,
                style: theme.textTheme.bodySmall?.copyWith(color: muted),
              ),
            ],
            const SizedBox(height: AppSpacing.sm),
            if (conv.userRating == null && !feedbackSent)
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Trợ lý có giúp ích cho bạn không?',
                      style: theme.textTheme.bodySmall?.copyWith(color: muted),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Có ích',
                    onPressed: () => onFeedback(5),
                    icon: const Icon(Icons.thumb_up_alt_outlined),
                  ),
                  IconButton(
                    tooltip: 'Chưa ích',
                    onPressed: () => onFeedback(1),
                    icon: const Icon(Icons.thumb_down_alt_outlined),
                  ),
                ],
              ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: onRestart,
                icon: const Icon(Icons.add_comment_outlined),
                label: const Text('Bắt đầu cuộc trò chuyện mới'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MessageView extends StatelessWidget {
  const _MessageView({
    required this.message,
    required this.interactive,
    required this.onQuickReply,
    required this.slots,
    required this.onSlots,
    required this.phone,
    required this.summary,
    required this.confirming,
    required this.onConfirm,
  });

  final AssistantMessage message;
  final bool interactive;
  final void Function(String value, String label) onQuickReply;
  final List<TimeSlot> slots;
  final ValueChanged<List<TimeSlot>> onSlots;
  final TextEditingController phone;
  final TextEditingController summary;
  final bool confirming;
  final VoidCallback onConfirm;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (message.fromUser) {
      final text = message.blocks
          .map((b) => b['text']?.toString() ?? '[Ảnh]')
          .join('\n');
      return Align(
        alignment: Alignment.centerRight,
        child: Container(
          margin: const EdgeInsets.only(
            bottom: AppSpacing.sm,
            left: 64,
            top: AppSpacing.xs,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: theme.colorScheme.primary,
            borderRadius: BorderRadius.circular(
              18,
            ).copyWith(bottomRight: const Radius.circular(6)),
          ),
          child: Text(
            text,
            style: TextStyle(color: theme.colorScheme.onPrimary),
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm, right: 32),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 32,
            height: 32,
            margin: const EdgeInsets.only(top: 4, right: AppSpacing.sm),
            decoration: BoxDecoration(
              color: theme.colorScheme.primary,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.support_agent_rounded,
              size: 18,
              color: theme.colorScheme.onPrimary,
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final b in message.blocks)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: _BlockView(
                      block: b,
                      interactive: interactive,
                      onQuickReply: onQuickReply,
                      slots: slots,
                      onSlots: onSlots,
                      phone: phone,
                      summary: summary,
                      confirming: confirming,
                      onConfirm: onConfirm,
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

class _BlockView extends StatelessWidget {
  const _BlockView({
    required this.block,
    required this.interactive,
    required this.onQuickReply,
    required this.slots,
    required this.onSlots,
    required this.phone,
    required this.summary,
    required this.confirming,
    required this.onConfirm,
  });

  final AssistantBlock block;
  final bool interactive;
  final void Function(String value, String label) onQuickReply;
  final List<TimeSlot> slots;
  final ValueChanged<List<TimeSlot>> onSlots;
  final TextEditingController phone;
  final TextEditingController summary;
  final bool confirming;
  final VoidCallback onConfirm;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurface.withValues(alpha: 0.6);
    String s(String k) => block[k]?.toString() ?? '';

    switch (block['type']) {
      case 'text':
        final tone = s('tone');
        final color = switch (tone) {
          'warn' => AppColors.auroraWarning,
          'danger' => AppColors.auroraError,
          'ok' => AppColors.auroraMintOnLight,
          'info' => const Color(0xFF4F7BD9),
          _ => null,
        };
        return _Bubble(
          accent: color,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (block['aiGenerated'] == true)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                    '✦ Gợi ý từ AI',
                    style: theme.textTheme.labelSmall?.copyWith(color: muted),
                  ),
                ),
              Text(s('text')),
            ],
          ),
        );
      case 'quick_replies':
        final options = (block['options'] as List? ?? const [])
            .whereType<Map>()
            .toList();
        if (!interactive) return const SizedBox.shrink();
        return Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            for (final o in options)
              _ReplyChip(
                label: o['label']?.toString() ?? '',
                tone: o['tone']?.toString(),
                onTap: () => onQuickReply(
                  o['value']?.toString() ?? '',
                  o['label']?.toString() ?? '',
                ),
              ),
          ],
        );
      case 'device_picker':
        final devices = (block['devices'] as List? ?? const [])
            .whereType<Map>()
            .toList();
        return _Bubble(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Chọn thiết bị gặp sự cố',
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              for (final d in devices)
                ListTile(
                  dense: true,
                  enabled: interactive,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    d['status'] == 'OFFLINE'
                        ? Icons.cloud_off_rounded
                        : Icons.devices_other_rounded,
                    color: d['status'] == 'OFFLINE'
                        ? AppColors.auroraError
                        : null,
                  ),
                  title: Text(d['name']?.toString() ?? 'Thiết bị'),
                  subtitle: Text(
                    [
                      d['roomName'],
                      d['status'] == 'OFFLINE' ? 'Mất kết nối' : d['status'],
                    ].whereType<String>().join(' · '),
                  ),
                  trailing: interactive
                      ? const Icon(Icons.chevron_right_rounded)
                      : null,
                  onTap: () => onQuickReply(
                    d['deviceId']?.toString() ?? '',
                    d['name']?.toString() ?? 'Thiết bị',
                  ),
                ),
            ],
          ),
        );
      case 'device_card':
        final offline = s('status') == 'OFFLINE';
        final anomalies = (block['openAnomalies'] as List? ?? const [])
            .whereType<Map>()
            .toList();
        return _Bubble(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      s('name'),
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  GlassStatusPill(
                    label: offline
                        ? 'Mất kết nối'
                        : s('status') == 'ONLINE'
                        ? 'Trực tuyến'
                        : s('status'),
                    color: offline
                        ? AppColors.auroraError
                        : AppColors.auroraMintOnLight,
                  ),
                ],
              ),
              Text(
                [
                  block['roomName'],
                  block['model'],
                  block['offlineDurationLabel'],
                ].whereType<String>().where((e) => e.isNotEmpty).join(' · '),
                style: theme.textTheme.bodySmall?.copyWith(color: muted),
              ),
              if (s('currentStateSummary').isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(s('currentStateSummary')),
              ],
              if (block['healthPercent'] is num) ...[
                const SizedBox(height: 6),
                Text(
                  'Sức khoẻ thiết bị: ${(block['healthPercent'] as num).round()}%',
                  style: theme.textTheme.bodySmall,
                ),
              ],
              for (final a in anomalies)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    '⚠ ${a['reason'] ?? a['type'] ?? 'Bất thường đang mở'}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.auroraWarning,
                    ),
                  ),
                ),
            ],
          ),
        );
      case 'slot_picker':
        if (!interactive) return const SizedBox.shrink();
        return _Bubble(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(s('prompt'), style: theme.textTheme.bodySmall),
              SlotListEditor(slots: slots, onChanged: onSlots),
              TextField(
                controller: phone,
                maxLength: 20,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'Số điện thoại liên hệ (tuỳ chọn)',
                  hintText: 'Mặc định dùng số trong hồ sơ',
                ),
              ),
            ],
          ),
        );
      case 'ticket_summary':
        final safety = block['safetyFlag'] == true;
        return _Bubble(
          accent: safety ? AppColors.auroraError : null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Bản nháp yêu cầu bảo trì',
                style: theme.textTheme.labelSmall?.copyWith(color: muted),
              ),
              Text(
                s('title'),
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                [
                  s('deviceName'),
                  block['roomName'],
                  'Ưu tiên: ${maintenancePriorityLabels[s('priority')] ?? s('priority')}',
                ].whereType<String>().where((e) => e.isNotEmpty).join(' · '),
                style: theme.textTheme.bodySmall?.copyWith(color: muted),
              ),
              if (safety)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    '⚠ Có dấu hiệu nguy hiểm — ngắt điện thiết bị và tránh tự '
                    'sửa chữa.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.auroraError,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              if (s('diagnosisSummary').isNotEmpty) ...[
                const SizedBox(height: AppSpacing.sm),
                Text(s('diagnosisSummary')),
              ],
              if (interactive) ...[
                const SizedBox(height: AppSpacing.sm),
                TextField(
                  controller: summary,
                  minLines: 2,
                  maxLines: 5,
                  maxLength: 2000,
                  decoration: const InputDecoration(
                    labelText: 'Mô tả gửi kỹ thuật viên (sửa được)',
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                AppButton(
                  label: 'Tạo yêu cầu bảo trì',
                  icon: Icons.build_circle_outlined,
                  isLoading: confirming,
                  onPressed: confirming ? null : onConfirm,
                ),
              ],
            ],
          ),
        );
      case 'ticket_created':
        return _Bubble(
          accent: AppColors.auroraMintOnLight,
          child: Row(
            children: [
              const Icon(
                Icons.check_circle_rounded,
                color: AppColors.auroraMintOnLight,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      block['alreadyExisted'] == true
                          ? 'Đã có yêu cầu ${s('code')}'
                          : 'Đã tạo yêu cầu ${s('code')}',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(s('title'), style: theme.textTheme.bodySmall),
                  ],
                ),
              ),
              TextButton(
                onPressed: () => context.push('/maintenance/${s('ticketId')}'),
                child: const Text('Xem'),
              ),
            ],
          ),
        );
      case 'privacy_notice':
        return _Bubble(
          accent: const Color(0xFF4F7BD9),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(s('text')),
              if (interactive) ...[
                const SizedBox(height: AppSpacing.sm),
                Wrap(
                  spacing: AppSpacing.sm,
                  children: [
                    _ReplyChip(
                      label: 'Đồng ý',
                      tone: 'primary',
                      onTap: () => onQuickReply(s('acceptValue'), 'Đồng ý'),
                    ),
                    _ReplyChip(
                      label: 'Không',
                      onTap: () => onQuickReply(s('declineValue'), 'Không'),
                    ),
                  ],
                ),
              ],
            ],
          ),
        );
      case 'image_analysis':
        final obs = (block['observations'] as List? ?? const [])
            .map((e) => e.toString())
            .toList();
        return _Bubble(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Phân tích ảnh',
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              for (final o in obs) Text('• $o'),
              if (s('staticAdvice').isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  s('staticAdvice'),
                  style: theme.textTheme.bodySmall?.copyWith(color: muted),
                ),
              ],
            ],
          ),
        );
      case 'image':
        return _Bubble(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.image_outlined, size: 18),
              const SizedBox(width: 6),
              Text(s('caption').isEmpty ? 'Ảnh thiết bị' : s('caption')),
            ],
          ),
        );
      default:
        return const SizedBox.shrink();
    }
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.child, this.accent});

  final Widget child;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    return GlassContainer(
      radius: 18,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      shadows: GlassTokens.shadowSoft,
      child: accent == null
          ? child
          : Container(
              padding: const EdgeInsets.only(left: 10),
              decoration: BoxDecoration(
                border: Border(left: BorderSide(color: accent!, width: 3)),
              ),
              child: child,
            ),
    );
  }
}

class _ReplyChip extends StatelessWidget {
  const _ReplyChip({required this.label, required this.onTap, this.tone});

  final String label;
  final String? tone;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = tone == 'primary';
    final danger = tone == 'danger';
    return ActionChip(
      label: Text(label),
      onPressed: onTap,
      labelStyle: TextStyle(
        color: primary
            ? theme.colorScheme.onPrimary
            : danger
            ? AppColors.auroraError
            : theme.colorScheme.onSurface,
        fontWeight: FontWeight.w600,
      ),
      backgroundColor: primary
          ? theme.colorScheme.primary
          : theme.colorScheme.surface.withValues(alpha: 0.7),
      side: BorderSide(
        color: danger
            ? AppColors.auroraError.withValues(alpha: 0.5)
            : theme.colorScheme.onSurface.withValues(alpha: 0.15),
      ),
      shape: const StadiumBorder(),
    );
  }
}
