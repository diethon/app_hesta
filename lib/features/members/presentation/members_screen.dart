import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_radius.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../app/theme/glass_tokens.dart';
import '../../../core/exceptions/app_exception.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_pull_to_refresh.dart';
import '../../../core/widgets/app_text_field.dart';
import '../../../core/widgets/glass/glass.dart';
import '../../../core/widgets/state_views.dart';
import '../../authentication/presentation/auth_controller.dart';
import '../../home/data/home_providers.dart';
import '../data/member_repository.dart';
import '../domain/member_models.dart';

String errorText(Object error) =>
    error is AppException ? error.message : 'Đã có lỗi xảy ra, thử lại sau.';

void showMemberSnack(
  BuildContext context,
  String message, {
  bool error = false,
}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        backgroundColor: error ? AppColors.auroraError : null,
      ),
    );
}

/// Quản lý thành viên trong nhà: xem danh sách, mời, đổi vai trò, xoá và mở
/// màn phân quyền chi tiết. Tương đương `MemberPage` trên web.
class MembersScreen extends ConsumerStatefulWidget {
  const MembersScreen({super.key});

  @override
  ConsumerState<MembersScreen> createState() => _MembersScreenState();
}

class _MembersScreenState extends ConsumerState<MembersScreen> {
  int _filter = 0; // 0 tất cả, 1 chủ nhà, 2 thành viên
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final members = ref.watch(homeMembersProvider);
    final myRole = ref.watch(myHomeRoleProvider);
    final myId = ref.watch(authControllerProvider).session?.userId;
    final isOwnerViewer = myRole == MemberRole.owner;
    final homes = ref.watch(myHomesProvider).valueOrNull;
    final homeName = (homes != null && homes.isNotEmpty)
        ? homes.first.name
        : null;

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: isOwnerViewer
          ? FloatingActionButton.extended(
              onPressed: () => showInviteMemberSheet(context),
              icon: const Icon(Icons.person_add_alt_1_rounded),
              label: const Text('Mời thành viên'),
            )
          : FloatingActionButton.extended(
              onPressed: () => showJoinHomeSheet(context),
              icon: const Icon(Icons.vpn_key_outlined),
              label: const Text('Nhập mã mời'),
            ),
      body: Column(
        children: [
          GlassAppBar(
            title: 'Thành viên',
            subtitle: homeName,
            onBack: () =>
                context.canPop() ? context.pop() : context.go('/home'),
          ),
          Expanded(
            child: members.when(
              loading: () => const Padding(
                padding: EdgeInsets.all(AppSpacing.screen),
                child: GlassListSkeleton(itemHeight: 76),
              ),
              error: (error, _) => ErrorView(
                message: errorText(error),
                onRetry: () => ref.invalidate(homeMembersProvider),
              ),
              data: (items) {
                final owners = items.where((m) => m.isOwner).length;
                final q = _query.trim().toLowerCase();
                final visible = items.where((m) {
                  if (_filter == 1 && !m.isOwner) return false;
                  if (_filter == 2 && m.isOwner) return false;
                  if (q.isEmpty) return true;
                  return m.fullName.toLowerCase().contains(q) ||
                      (m.email ?? '').toLowerCase().contains(q);
                }).toList();

                return AppPullToRefresh(
                  onRefresh: () => ref.refresh(homeMembersProvider.future),
                  child: _CenteredList(
                    children: [
                      _SummaryCard(
                        total: items.length,
                        owners: owners,
                        isOwnerViewer: isOwnerViewer,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      GlassSegmentedControl(
                        segments: [
                          GlassSegment(label: 'Tất cả ${items.length}'),
                          GlassSegment(label: 'Chủ nhà $owners'),
                          GlassSegment(
                            label: 'Thành viên ${items.length - owners}',
                          ),
                        ],
                        selectedIndex: _filter,
                        onChanged: (i) => setState(() => _filter = i),
                      ),
                      if (items.length > 6) ...[
                        const SizedBox(height: AppSpacing.sm),
                        TextField(
                          onChanged: (v) => setState(() => _query = v),
                          decoration: const InputDecoration(
                            prefixIcon: Icon(Icons.search_rounded),
                            hintText: 'Tìm tên hoặc email…',
                          ),
                        ),
                      ],
                      const SizedBox(height: AppSpacing.md),
                      if (visible.isEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 48),
                          child: Text(
                            'Không có thành viên phù hợp.',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.onSurface.withValues(
                                alpha: 0.6,
                              ),
                            ),
                          ),
                        ),
                      for (final m in visible)
                        Padding(
                          padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                          child: _MemberTile(
                            member: m,
                            isMe: m.id == myId,
                            canManage:
                                isOwnerViewer && !m.isOwner && m.id != myId,
                          ),
                        ),
                      if (isOwnerViewer && items.length <= 1)
                        _InviteHint(
                          onTap: () => showInviteMemberSheet(context),
                        ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Danh sách căn giữa, giới hạn độ rộng để đẹp trên tablet.
class _CenteredList extends StatelessWidget {
  const _CenteredList({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.screen,
        AppSpacing.lg,
        AppSpacing.screen,
        AppSpacing.navClearance + 56,
      ),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            ),
          ),
        ),
      ],
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.total,
    required this.owners,
    required this.isOwnerViewer,
  });

  final int total;
  final int owners;
  final bool isOwnerViewer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;
    return GlassContainer(
      radius: AppRadius.hero,
      padding: const EdgeInsets.all(AppSpacing.lg),
      shadows: GlassTokens.shadowSoft,
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(AppRadius.lg),
            ),
            child: Icon(Icons.groups_2_outlined, color: accent, size: 28),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$total người trong nhà',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  isOwnerViewer
                      ? 'Bạn là chủ nhà · mời người thân và giới hạn quyền theo phòng, thiết bị.'
                      : 'Chỉ chủ nhà mới mời hoặc phân quyền thành viên.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.65),
                  ),
                ),
              ],
            ),
          ),
          GlassStatusPill(label: '$owners chủ nhà', color: accent),
        ],
      ),
    );
  }
}

class _MemberAvatar extends StatelessWidget {
  const _MemberAvatar({required this.member});

  final HomeMember member;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = member.isOwner
        ? theme.colorScheme.primary
        : theme.colorScheme.secondary;
    final url = member.avatarUrl;
    return CircleAvatar(
      radius: 22,
      backgroundColor: color.withValues(alpha: 0.18),
      foregroundImage: (url != null && url.startsWith('http'))
          ? NetworkImage(url)
          : null,
      child: Text(
        member.initials,
        style: theme.textTheme.titleMedium?.copyWith(
          color: color,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _MemberTile extends ConsumerWidget {
  const _MemberTile({
    required this.member,
    required this.isMe,
    required this.canManage,
  });

  final HomeMember member;
  final bool isMe;
  final bool canManage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurface.withValues(alpha: 0.6);
    final joined = member.joinedAt == null
        ? null
        : 'Tham gia ${DateFormat('dd/MM/yyyy').format(member.joinedAt!)}';

    return GlassCard(
      radius: AppRadius.card,
      blur: GlassTokens.blurSm,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm + 4,
      ),
      semanticLabel: member.fullName,
      onTap: () => _openActions(context, ref),
      child: Row(
        children: [
          _MemberAvatar(member: member),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isMe ? '${member.fullName} (Bạn)' : member.fullName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  [
                    if ((member.email ?? '').isNotEmpty) member.email!,
                    member.accessLabel,
                    ?joined,
                  ].join(' · '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(color: muted),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          _RoleChip(role: member.role),
          if (canManage) ...[
            const SizedBox(width: 4),
            Icon(Icons.more_vert_rounded, color: muted),
          ],
        ],
      ),
    );
  }

  Future<void> _openActions(BuildContext context, WidgetRef ref) async {
    if (!canManage) {
      if (member.isOwner || isMe) return;
      // Thành viên thường chỉ xem được quyền của chính họ qua chủ nhà.
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => GlassBottomSheet(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                _MemberAvatar(member: member),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Text(
                    member.fullName,
                    style: Theme.of(sheetContext).textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            GlassOptionTile(
              icon: Icons.tune_rounded,
              title: 'Phân quyền phòng & thiết bị',
              subtitle: member.accessLabel,
              onTap: () {
                Navigator.of(sheetContext).pop();
                context.push('/members/${member.id}/access');
              },
            ),
            GlassOptionTile(
              icon: Icons.workspace_premium_outlined,
              title: 'Chuyển thành chủ nhà',
              subtitle: 'Có toàn quyền như bạn, kể cả mời & xoá thành viên',
              onTap: () async {
                Navigator.of(sheetContext).pop();
                await _changeRole(context, ref, MemberRole.owner);
              },
            ),
            GlassOptionTile(
              icon: Icons.person_remove_outlined,
              title: 'Xoá khỏi nhà',
              color: AppColors.auroraError,
              titleColor: AppColors.auroraError,
              onTap: () async {
                Navigator.of(sheetContext).pop();
                await _remove(context, ref);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _changeRole(
    BuildContext context,
    WidgetRef ref,
    MemberRole role,
  ) async {
    final ok = await _confirm(
      context,
      title: 'Chuyển ${member.fullName} thành chủ nhà?',
      message:
          'Họ sẽ có toàn quyền điều khiển, mời và xoá thành viên trong nhà này.',
      confirm: 'Chuyển vai trò',
    );
    if (!ok || !context.mounted) return;
    final homeId = ref.read(currentHomeIdProvider);
    if (homeId == null) return;
    try {
      await ref
          .read(memberRepositoryProvider)
          .updateRole(homeId, member.id, role);
      ref.invalidate(homeMembersProvider);
      if (context.mounted) showMemberSnack(context, 'Đã cập nhật vai trò.');
    } catch (e) {
      if (context.mounted) showMemberSnack(context, errorText(e), error: true);
    }
  }

  Future<void> _remove(BuildContext context, WidgetRef ref) async {
    final ok = await _confirm(
      context,
      title: 'Xoá ${member.fullName} khỏi nhà?',
      message:
          'Họ sẽ mất quyền điều khiển thiết bị trong nhà này. Bạn có thể mời lại sau.',
      confirm: 'Xoá khỏi nhà',
      danger: true,
    );
    if (!ok || !context.mounted) return;
    final homeId = ref.read(currentHomeIdProvider);
    if (homeId == null) return;
    try {
      await ref.read(memberRepositoryProvider).remove(homeId, member.id);
      ref.invalidate(homeMembersProvider);
      if (context.mounted) {
        showMemberSnack(context, 'Đã xoá ${member.fullName} khỏi nhà.');
      }
    } catch (e) {
      if (context.mounted) showMemberSnack(context, errorText(e), error: true);
    }
  }
}

Future<bool> _confirm(
  BuildContext context, {
  required String title,
  required String message,
  required String confirm,
  bool danger = false,
}) async {
  final result = await showDialog<bool>(
    context: context,
    useRootNavigator: true,
    builder: (dialogContext) => GlassDialog(
      title: title,
      icon: danger ? Icons.warning_amber_rounded : Icons.help_outline_rounded,
      iconColor: danger ? AppColors.auroraError : null,
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('Huỷ'),
        ),
        FilledButton(
          style: danger
              ? FilledButton.styleFrom(backgroundColor: AppColors.auroraError)
              : null,
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: Text(confirm),
        ),
      ],
    ),
  );
  return result ?? false;
}

class _RoleChip extends StatelessWidget {
  const _RoleChip({required this.role});

  final MemberRole role;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = role == MemberRole.owner
        ? theme.colorScheme.primary
        : theme.colorScheme.onSurface.withValues(alpha: 0.7);
    return GlassStatusPill(
      label: role.label,
      icon: role == MemberRole.owner ? Icons.workspace_premium_outlined : null,
      color: color,
    );
  }
}

class _InviteHint extends StatelessWidget {
  const _InviteHint({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GlassCard(
      onTap: onTap,
      radius: AppRadius.card,
      blur: GlassTokens.blurSm,
      child: Row(
        children: [
          Icon(
            Icons.favorite_outline_rounded,
            color: theme.colorScheme.primary,
          ),
          const SizedBox(width: AppSpacing.md),
          const Expanded(
            child: Text(
              'Mời người thân để cùng điều khiển ngôi nhà — gửi mã hoặc email.',
            ),
          ),
          const Icon(Icons.chevron_right_rounded),
        ],
      ),
    );
  }
}

/// Sheet mời thành viên: nhập email (tuỳ chọn) → tạo mã & liên kết mời.
Future<void> showInviteMemberSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const GlassBottomSheet(child: _InviteMemberForm()),
  );
}

class _InviteMemberForm extends ConsumerStatefulWidget {
  const _InviteMemberForm();

  @override
  ConsumerState<_InviteMemberForm> createState() => _InviteMemberFormState();
}

class _InviteMemberFormState extends ConsumerState<_InviteMemberForm> {
  final _email = TextEditingController();
  bool _loading = false;
  HomeInvitation? _invitation;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final email = _email.text.trim();
    if (email.isNotEmpty &&
        !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      setState(() => _error = 'Email không hợp lệ.');
      return;
    }
    final homeId = ref.read(currentHomeIdProvider);
    if (homeId == null) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final invitation = await ref
          .read(memberRepositoryProvider)
          .invite(homeId, email: email.isEmpty ? null : email);
      if (mounted) setState(() => _invitation = invitation);
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _copy(String text, String message) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) showMemberSnack(context, message);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurface.withValues(alpha: 0.65);
    final invitation = _invitation;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Mời thành viên',
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          invitation == null
              ? 'Nhập email để gửi thư mời, hoặc để trống để lấy mã mời chia sẻ trực tiếp.'
              : invitation.emailSent
              ? 'Đã gửi thư mời qua email. Bạn cũng có thể gửi liên kết hoặc mã dưới đây.'
              : 'Gửi liên kết hoặc mã cho người thân. Mở liên kết để tham gia trên web, hoặc nhập mã trong app.',
          style: theme.textTheme.bodySmall?.copyWith(color: muted),
        ),
        const SizedBox(height: AppSpacing.lg),
        if (invitation == null) ...[
          AppTextField(
            label: 'Email (tuỳ chọn)',
            controller: _email,
            hintText: 'nguoithan@gmail.com',
            keyboardType: TextInputType.emailAddress,
            prefixIcon: Icons.mail_outline_rounded,
          ),
          if (_error != null) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(_error!, style: const TextStyle(color: AppColors.auroraError)),
          ],
          const SizedBox(height: AppSpacing.lg),
          AppButton(
            label: 'Tạo lời mời',
            icon: Icons.send_rounded,
            isLoading: _loading,
            onPressed: _loading ? null : _submit,
          ),
        ] else ...[
          GlassContainer(
            radius: AppRadius.card,
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              children: [
                Text('MÃ MỜI', style: theme.textTheme.labelSmall),
                const SizedBox(height: 6),
                SelectableText(
                  invitation.inviteCode,
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    letterSpacing: 6,
                  ),
                ),
                if (invitation.expiresAt != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    'Hết hạn ${DateFormat('HH:mm dd/MM/yyyy').format(invitation.expiresAt!)}',
                    style: theme.textTheme.bodySmall?.copyWith(color: muted),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          if (invitation.inviteToken.isNotEmpty) ...[
            Text('LIÊN KẾT THAM GIA', style: theme.textTheme.labelSmall),
            const SizedBox(height: 6),
            GlassContainer(
              radius: AppRadius.lg,
              padding: const EdgeInsets.fromLTRB(AppSpacing.md, 4, 4, 4),
              child: Row(
                children: [
                  Icon(Icons.link_rounded, size: 20, color: muted),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: SelectableText(
                      invitation.joinLink,
                      maxLines: 1,
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Sao chép liên kết',
                    icon: const Icon(Icons.copy_rounded, size: 20),
                    onPressed: () =>
                        _copy(invitation.joinLink, 'Đã sao chép liên kết mời.'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
          ],
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.pin_outlined, size: 18),
                  label: const Text('Sao chép mã'),
                  onPressed: () =>
                      _copy(invitation.inviteCode, 'Đã sao chép mã mời.'),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: AppButton(
                  label: 'Sao chép lời mời',
                  icon: Icons.ios_share_rounded,
                  onPressed: () => _copy(
                    'Mời bạn tham gia ngôi nhà của mình trên Hesta.\n'
                        'Mở liên kết: ${invitation.joinLink}\n'
                        'Hoặc nhập mã mời trong app: ${invitation.inviteCode}',
                    'Đã sao chép lời mời — dán vào Zalo/Messenger để gửi.',
                  ),
                ),
              ),
            ],
          ),
          TextButton(
            onPressed: () => setState(() {
              _invitation = null;
              _email.clear();
            }),
            child: const Text('Tạo lời mời khác'),
          ),
        ],
      ],
    );
  }
}

/// Sheet tham gia nhà bằng mã mời (cho thành viên).
Future<void> showJoinHomeSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const GlassBottomSheet(child: _JoinHomeForm()),
  );
}

class _JoinHomeForm extends ConsumerStatefulWidget {
  const _JoinHomeForm();

  @override
  ConsumerState<_JoinHomeForm> createState() => _JoinHomeFormState();
}

class _JoinHomeFormState extends ConsumerState<_JoinHomeForm> {
  final _code = TextEditingController();
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final code = _extractInvite(_code.text);
    if (code.isEmpty) {
      setState(() => _error = 'Nhập mã mời hoặc dán liên kết mời.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await ref.read(memberRepositoryProvider).join(code);
      ref
        ..invalidate(myHomesProvider)
        ..invalidate(homeMembersProvider);
      if (!mounted) return;
      Navigator.of(context).pop();
      showMemberSnack(context, 'Đã tham gia nhà.');
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Tham gia nhà',
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        AppTextField(
          label: 'Mã hoặc liên kết mời',
          controller: _code,
          hintText: 'VD: 7KQ2M9 hoặc https://hesta.homes/join?token=…',
          prefixIcon: Icons.vpn_key_outlined,
        ),
        if (_error != null) ...[
          const SizedBox(height: AppSpacing.sm),
          Text(_error!, style: const TextStyle(color: AppColors.auroraError)),
        ],
        const SizedBox(height: AppSpacing.lg),
        AppButton(
          label: 'Tham gia',
          icon: Icons.login_rounded,
          isLoading: _loading,
          onPressed: _loading ? null : _submit,
        ),
      ],
    );
  }
}

/// Nhận cả mã mời lẫn liên kết `…/join?token=X` hoặc `…/join/X`.
String _extractInvite(String raw) {
  final text = raw.trim();
  final uri = Uri.tryParse(text);
  if (uri != null && uri.hasScheme) {
    final token =
        uri.queryParameters['token'] ?? uri.queryParameters['inviteToken'];
    if (token != null && token.isNotEmpty) return token;
    final segs = uri.pathSegments;
    final i = segs.indexOf('join');
    if (i >= 0 && i + 1 < segs.length) return segs[i + 1];
  }
  return text;
}
