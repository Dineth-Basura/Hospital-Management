import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../core/auth/auth_state.dart';
import '../core/auth/role.dart';
import '../core/theme/app_colors.dart';
import '../models/models.dart';
import '../services/api_services.dart';
import 'common.dart';
import 'feedback.dart';
import 'light_markdown.dart';

/// One chat. Kept in memory only: a reload or "Clear" removes it, and another person never sees it.
class AssistantChat {
  AssistantChat({required this.owner, required this.intro, required this.status, required this.ask});

  final String owner;
  final String intro;
  final Future<AssistantStatus> Function() status;

  /// Changes when another patient page is open.
  Future<String> Function(String question, List<Json> history) ask;

  final messages = <ChatMessage>[];

  /// The last turns, so follow-up questions make sense. The server keeps nothing.
  List<Json> get history => [
        for (final m in messages.where((m) => !m.failed).toList().reversed.take(10).toList().reversed)
          {'role': m.mine ? 'user' : 'assistant', 'text': m.text.length > 4000 ? m.text.substring(0, 4000) : m.text},
      ];
}

class ChatMessage {
  const ChatMessage(this.text, {this.mine = false, this.failed = false});

  final String text;
  final bool mine;
  final bool failed;
}

AssistantChat? _staffChat;
AssistantChat? _visitorChat;

/// The staff assistant. It answers as the signed-in person; "this patient" is the patient page that is open.
Future<void> showStaffAssistant(BuildContext context) {
  final user = context.read<AuthState>().user!;
  final api = context.read<Services>().assistant;
  final path = GoRouterState.of(context).uri.path;
  final patientId = int.tryParse(RegExp(r'^/app/patients/(\d+)').firstMatch(path)?.group(1) ?? '');
  Future<String> ask(String q, List<Json> h) => api.ask(q, h, patientId: patientId);
  if (_staffChat?.owner != user.username) {
    _staffChat = AssistantChat(
      owner: user.username,
      intro: 'Ask about the data you can see as ${user.role.label.toLowerCase()}. I only look things up, I never change anything.',
      status: api.status,
      ask: ask,
    );
  }
  _staffChat!.ask = ask;
  return _open(context, _staffChat!,
      user.role == Role.doctor && patientId == null
          ? 'Tip: open a patient first, then ask about "this patient".'
          : null);
}

/// The assistant on the public home page.
Future<void> showVisitorAssistant(BuildContext context) {
  final api = context.read<Services>().assistant;
  _visitorChat ??= AssistantChat(
    owner: '',
    intro: 'Hello! Ask me about departments, doctors, fees, opening hours, booking or donating.',
    status: api.visitorStatus,
    ask: api.askVisitor,
  );
  return _open(context, _visitorChat!, 'Not for medical advice. In an emergency call the hospital.');
}

/// Slides in from the right on wide screens and fills the screen on phones.
Future<void> _open(BuildContext context, AssistantChat chat, String? tip) {
  final phone = MediaQuery.sizeOf(context).width < 600;
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close assistant',
    barrierColor: Colors.black26,
    transitionDuration: reduceMotion(context) ? Duration.zero : const Duration(milliseconds: 220),
    pageBuilder: (context, _, _) => Align(
      alignment: Alignment.centerRight,
      child: SizedBox(
        width: phone ? double.infinity : 460,
        height: double.infinity,
        child: Material(color: AppColors.background, child: SafeArea(child: AssistantPanel(chat: chat, tip: tip))),
      ),
    ),
    transitionBuilder: (context, a, _, child) => SlideTransition(
        position: Tween(begin: const Offset(1, 0), end: Offset.zero)
            .animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
        child: child),
  );
}

class AssistantPanel extends StatefulWidget {
  const AssistantPanel({super.key, required this.chat, this.tip});

  final AssistantChat chat;
  final String? tip;

  @override
  State<AssistantPanel> createState() => _AssistantPanelState();
}

class _AssistantPanelState extends State<AssistantPanel> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final _focus = FocusNode();
  AssistantStatus? _status;
  Object? _error;
  bool _waiting = false;

  AssistantChat get _chat => widget.chat;

  @override
  void initState() {
    super.initState();
    _load();
    _toEnd();
  }

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final s = await _chat.status();
      if (mounted) setState(() { _status = s; _error = null; });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  void _toEnd() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
      });

  Future<void> _send(String text) async {
    final q = text.trim();
    if (q.isEmpty || _waiting) return;
    final history = _chat.history;
    _input.clear();
    setState(() {
      _chat.messages.add(ChatMessage(q, mine: true));
      _waiting = true;
    });
    _toEnd();
    ChatMessage answer;
    try {
      answer = ChatMessage(await _chat.ask(q, history));
    } catch (e) {
      answer = ChatMessage(errorText(e), failed: true);
    }
    _chat.messages.add(answer);
    if (!mounted) return;
    setState(() => _waiting = false);
    _toEnd();
    _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final s = _status;
    final ready = s?.available ?? false;
    return Column(children: [
      Container(
        padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
        decoration: const BoxDecoration(
            color: AppColors.surface, border: Border(bottom: BorderSide(color: AppColors.border))),
        child: Row(children: [
          const CircleAvatar(
              radius: 18, backgroundColor: AppColors.primary, child: Icon(Icons.auto_awesome_rounded, color: Colors.white, size: 18)),
          const SizedBox(width: 12),
          const Expanded(child: Text('AI assistant', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 17))),
          if (_chat.messages.isNotEmpty)
            TextButton(
                onPressed: _waiting ? null : () => setState(_chat.messages.clear), child: const Text('Clear')),
          IconButton(
              tooltip: 'Close', onPressed: () => Navigator.of(context).pop(), icon: const Icon(Icons.close_rounded)),
        ]),
      ),
      Expanded(
        child: ListView(controller: _scroll, padding: const EdgeInsets.all(16), children: [
          if (_error != null)
            ErrorState(error: _error!, onRetry: _load)
          else if (s == null)
            const SkeletonList(rows: 2)
          else if (!ready)
            EmptyState(message: s.message ?? 'AI assistant is not configured.', icon: Icons.power_off_rounded)
          else ...[
            _Bubble(message: ChatMessage(widget.tip == null ? _chat.intro : '${_chat.intro}\n\n${widget.tip}'), intro: true),
            for (final m in _chat.messages) _Bubble(message: m),
            if (_waiting) const _Typing(),
            if (_chat.messages.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final e in s.examples)
                    ActionChip(
                        label: Text(e, softWrap: true, maxLines: 2),
                        avatar: const Icon(Icons.chat_bubble_outline_rounded, size: 16, color: AppColors.primary),
                        onPressed: () => _send(e)),
                ]),
              ),
          ],
        ]),
      ),
      if (ready)
        Container(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
          decoration:
              const BoxDecoration(color: AppColors.surface, border: Border(top: BorderSide(color: AppColors.border))),
          child: Column(children: [
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Expanded(
                child: TextField(
                  controller: _input,
                  focusNode: _focus,
                  autofocus: MediaQuery.sizeOf(context).width >= 600,
                  minLines: 1,
                  maxLines: 4,
                  inputFormatters: [LengthLimitingTextInputFormatter(1000)],
                  keyboardType: TextInputType.text,
                  textInputAction: TextInputAction.send,
                  onSubmitted: _send,
                  decoration: const InputDecoration(hintText: 'Type your question'),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                  tooltip: 'Send',
                  onPressed: _waiting ? null : () => _send(_input.text),
                  icon: const Icon(Icons.send_rounded)),
            ]),
            const SizedBox(height: 6),
            const Text('AI can make mistakes; check important details.',
                textAlign: TextAlign.center, style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
          ]),
        ),
    ]);
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.message, this.intro = false});

  final ChatMessage message;
  final bool intro;

  @override
  Widget build(BuildContext context) {
    final m = message;
    final bubble = Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: m.mine
            ? AppColors.primary
            : m.failed
                ? AppColors.warning.withValues(alpha: 0.1)
                : AppColors.surface,
        border: m.mine ? null : Border.all(color: m.failed ? AppColors.warning.withValues(alpha: 0.4) : AppColors.border),
        borderRadius: BorderRadius.only(
          topLeft: const Radius.circular(16),
          topRight: const Radius.circular(16),
          bottomLeft: Radius.circular(m.mine ? 16 : 4),
          bottomRight: Radius.circular(m.mine ? 4 : 16),
        ),
      ),
      child: m.mine
          ? SelectableText(m.text, style: const TextStyle(color: Colors.white))
          : SelectionArea(child: LightMarkdown(m.text)),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Align(
        alignment: m.mine ? Alignment.centerRight : Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width < 600 ? 320 : 390),
          child: Column(
              crossAxisAlignment: m.mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                bubble,
                if (!m.mine && !m.failed && !intro)
                  TextButton.icon(
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: m.text));
                      if (context.mounted) showSuccess(context, 'Copied');
                    },
                    icon: const Icon(Icons.copy_rounded, size: 15),
                    label: const Text('Copy', style: TextStyle(fontSize: 12.5)),
                  ),
              ]),
        ),
      ),
    );
  }
}

class _Typing extends StatelessWidget {
  const _Typing();

  @override
  Widget build(BuildContext context) => Semantics(
        liveRegion: true,
        label: 'The assistant is working on an answer',
        child: const Padding(
          padding: EdgeInsets.only(bottom: 12),
          child: Row(children: [
            SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
            SizedBox(width: 10),
            Text('Looking it up…', style: TextStyle(color: AppColors.textSecondary)),
          ]),
        ),
      );
}
