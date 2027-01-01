import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pinus_mobile/app/cherry_milk.dart';
import 'package:pinus_mobile/app/pinus_logo.dart';
import 'package:pinus_mobile/app/request_runner.dart';
import 'package:pinus_mobile/app/widgets.dart';
import 'package:pinus_mobile/core/network/dio_provider.dart';
import 'package:pinus_mobile/core/share.dart';
import 'package:pinus_mobile/features/auth/auth_form.dart';
import 'package:pinus_mobile/features/space/space_state.dart';

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen>
    with RequestRunner {
  final _form = GlobalKey<FormState>();
  final _code = TextEditingController();
  bool _entering = false;

  /// The invitation made on this visit. The server never shows its code again.
  ({String id, String code})? _made;

  Timer? _copied;

  @override
  void dispose() {
    _copied?.cancel();
    _code.dispose();
    super.dispose();
  }

  Dio get _api => ref.read(authenticatedDioProvider);

  /// Resolves with the new state, so an action stays busy until it shows.
  Future<void> _reload() async {
    if (!mounted) return;
    ref.invalidate(pairingProvider);
    await ref.read(pairingProvider.future);
  }

  void _enter(bool entering) => setState(() {
    _entering = entering;
    error = null;
  });

  Future<void> _copy(String code) async {
    await Clipboard.setData(ClipboardData(text: code));
    if (!mounted) return;
    // Said on the button itself, since a snack bar would cover the actions.
    _copied?.cancel();
    setState(
      () => _copied = Timer(const Duration(seconds: 2), () => setState(() {})),
    );
  }

  Future<void> _invite() async {
    final response = await _api.post<Map<String, dynamic>>(
      '/pairing/invitations',
    );
    _made = (
      id: response.data!['id'] as String,
      code: response.data!['token'] as String,
    );
    await _reload();
  }

  /// Makes a code, in place of [old] if there is one, and offers to send it.
  Future<void> _inviteAndShare({String? old}) async {
    await run(() async {
      if (old != null) await _api.delete<void>('/pairing/invitations/$old');
      try {
        await _invite();
      } catch (_) {
        // The old code is gone, so stop showing it as waiting.
        if (old != null) await _reload();
        rethrow;
      }
    });
    if (mounted && error == null) await _share();
  }

  Future<void> _share() async {
    final code = _made?.code;
    if (code == null) return;
    final box = context.findRenderObject() as RenderBox?;
    try {
      await ref.read(shareTextProvider)(
        'Pair with me on Pinus. Open the app, choose "I have a code", and '
        'paste this message: $code',
        box == null ? null : box.localToGlobal(Offset.zero) & box.size,
      );
    } catch (_) {
      if (mounted) {
        setState(() => error = 'Could not open sharing. Copy the code.');
      }
    }
  }

  Future<void> _accept() async {
    final response = await _api.post<Map<String, dynamic>>(
      '/pairing/invitations/accept',
      // The whole shared message can be pasted. The code is its last word. The
      // message has no line breaks because the field would drop them.
      data: {'token': _code.text.trim().split(RegExp(r'\s+')).last},
    );
    if (mounted) await _finish(response.data);
  }

  /// The names are only decoration here, so pairing continues without them.
  Future<List<Member>> _members(String space) async {
    try {
      return await ref.read(membersProvider(space).future);
    } catch (_) {
      return const [];
    }
  }

  Future<void> _finish(Map<String, dynamic>? status) async {
    if (status?['state'] == 'ACTIVE' &&
        mounted &&
        !MediaQuery.disableAnimationsOf(context)) {
      final members = await _members(status!['space_id'] as String);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => _PairSuccess(members),
      );
    }
    await _reload();
  }

  @override
  Widget build(BuildContext context) {
    final pairing = ref.watch(pairingProvider).value ?? {};
    if (pairing['state'] == 'SPACE_SELECTION_REQUIRED') {
      return _selection(pairing);
    }
    if (_entering) return _entry();
    final invitation = pairing['invitation_id'] as String?;
    return invitation == null
        ? _start()
        : _waiting(
            invitation,
            DateTime.tryParse(
              pairing['invitation_expires_at'] as String? ?? '',
            )?.toLocal(),
          );
  }

  Widget _page({
    required String title,
    required String description,
    required List<Widget> actions,
  }) => AuthPage(
    top: const Align(
      alignment: Alignment.centerRight,
      child: _SettingsButton(),
    ),
    content: (context) => Column(
      children: [
        const PinusLogo(),
        const SizedBox(height: 28),
        AuthHeading(title, description: description),
        if (error case final error?) InlineError(error),
      ],
    ),
    actions: (_) => [
      for (final (index, action) in actions.indexed) ...[
        if (index > 0) const SizedBox(height: 12),
        action,
      ],
    ],
  );

  Widget _start() => _page(
    title: 'Pair with someone',
    description: 'Pinus is just for the two of you.',
    actions: [
      PrimaryAction(
        label: 'Send an invite',
        icon: Icons.ios_share_rounded,
        busy: busy,
        onPressed: _inviteAndShare,
      ),
      _haveCode(),
    ],
  );

  Widget _waiting(String id, DateTime? expiry) {
    final made = _made?.id == id ? _made : null;
    final copied = made != null && (_copied?.isActive ?? false);
    return _page(
      title: 'Waiting for your partner',
      description: [
        if (made != null) 'Send them your code.',
        if (expiry != null)
          'The code works until ${TimeOfDay.fromDateTime(expiry).format(context)}.',
      ].join('\n'),
      actions: [
        PrimaryAction(
          label: made == null ? 'Send a new code' : 'Send again',
          icon: Icons.ios_share_rounded,
          busy: busy,
          onPressed: made == null ? () => _inviteAndShare(old: id) : _share,
        ),
        if (made != null)
          OutlinedButton.icon(
            onPressed: () => _copy(made.code),
            icon: Icon(copied ? Icons.check_rounded : Icons.copy_rounded),
            label: Text(copied ? 'Copied' : 'Copy code'),
          ),
        if (made == null)
          _haveCode()
        else
          TextButton(
            onPressed: busy ? null : () => _enter(true),
            child: const Text('I have a code'),
          ),
      ],
    );
  }

  Widget _haveCode() => OutlinedButton(
    onPressed: busy ? null : () => _enter(true),
    child: const Text('I have a code'),
  );

  Widget _entry() => PopScope(
    canPop: false,
    onPopInvokedWithResult: (popped, _) {
      if (!popped && !busy) _enter(false);
    },
    child: AuthForm(
      formKey: _form,
      title: 'Enter your code',
      description: 'Paste the code your partner sent you.',
      fields: [
        AuthField(
          controller: _code,
          label: 'Invite code',
          enabled: !busy,
          validator: (value) =>
              (value ?? '').trim().isEmpty ? 'Enter the code.' : null,
          onDone: () => submitForm(_form, () => run(_accept)),
        ),
      ],
      watch: [_code],
      ready: () => _code.text.trim().isNotEmpty,
      onSubmit: () => run(_accept),
      busy: busy,
      error: error,
    ),
  );

  /// Two people who were paired before agree on a new Space.
  Widget _selection(Map<String, dynamic> pairing) {
    final chosen = pairing['selected_new'] == true;
    final id = pairing['id'];
    return _page(
      title: chosen ? 'Waiting for your partner' : 'Start again together',
      description: chosen
          ? 'They need to choose a new Space too.'
          : 'You both choose a new Space. Your earlier one cannot be '
                'restored yet.',
      actions: [
        if (!chosen)
          PrimaryAction(
            label: 'Create a new Space',
            busy: busy,
            onPressed: () => run(() async {
              final response = await _api.post<Map<String, dynamic>>(
                '/pairing/$id/space',
                data: <String, dynamic>{},
              );
              await _finish(response.data);
            }),
          ),
        TextButton(
          onPressed: busy
              ? null
              : () => run(() async {
                  await _api.delete<void>('/pairing/$id/selection');
                  _entering = false;
                  await _reload();
                }),
          child: const Text('Cancel pairing'),
        ),
      ],
    );
  }
}

class _SettingsButton extends StatelessWidget {
  const _SettingsButton();

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'Settings',
    style: roundButtonStyle(context),
    icon: const Icon(Icons.settings_outlined),
    onPressed: () => context.go('/settings'),
  );
}

/// The two people come in from either side and meet.
class _PairSuccess extends StatelessWidget {
  const _PairSuccess(this.members);
  final List<Member> members;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    String? name(int index) =>
        index < members.length ? members[index].name : null;
    Widget person(int index, double side) => TweenAnimationBuilder<double>(
      tween: Tween(begin: 1, end: 0),
      duration: const Duration(milliseconds: 900),
      curve: Curves.easeOutBack,
      builder: (context, away, child) => Opacity(
        opacity: (1 - away).clamp(0, 1),
        child: Transform.translate(
          offset: Offset(side * (40 + 90 * away), 0),
          child: child,
        ),
      ),
      child: PersonAvatar(name(index), size: 84),
    );
    return Theme(
      data: CherryMilk.authentication(theme),
      child: Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 36, 24, 24),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  height: 84,
                  child: Stack(
                    alignment: Alignment.center,
                    clipBehavior: Clip.none,
                    children: [
                      person(0, -1),
                      person(1, 1),
                      TweenAnimationBuilder<double>(
                        tween: Tween(begin: 0, end: 1),
                        duration: const Duration(milliseconds: 1300),
                        // Appears once the two have met.
                        curve: const Interval(0.6, 1, curve: Curves.elasticOut),
                        builder: (context, scale, child) =>
                            Transform.scale(scale: scale, child: child),
                        child: Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: theme.colorScheme.surface,
                          ),
                          child: Icon(
                            Icons.favorite_rounded,
                            size: 18,
                            color: theme.colorScheme.primary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 28),
                AuthHeading(
                  'Your Space is ready',
                  description: members.length == 2
                      ? '${name(0)} and ${name(1)}'
                      : null,
                ),
                const SizedBox(height: 28),
                PrimaryAction(
                  label: 'Open Space',
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
