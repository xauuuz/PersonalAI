import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../models/app_surface.dart';
import '../models/build_file.dart';
import '../models/chat_message.dart';
import '../models/core_state.dart';
import '../services/build_service.dart';
import '../services/creator_agent_service.dart';
import '../services/screen_intent_service.dart';
import '../state/jarvis_controller.dart';
import '../theme/hud_theme.dart';
import '../widgets/chat_bubble.dart';
import '../widgets/creator_core.dart';

/// Build: Creator Mode. Default state is just the bare cylinder - no
/// modules, no file panel. The user speaks or types what they want built,
/// and every message first goes through a short clarifying conversation
/// with the Creator Agent (same chat-bubble UI as Command's full
/// conversation view) until it has enough context. Only once Jarvis says
/// it's ready do the relevant module chips fly in, the cylinder turns
/// WORKING, and the file panel slides up to show generation live. Done
/// deploys - opens a real PR with the primary file.
class BuildScreen extends StatefulWidget {
  const BuildScreen({super.key});

  @override
  State<BuildScreen> createState() => _BuildScreenState();
}

class _BuildScreenState extends State<BuildScreen> {
  static const _uuid = Uuid();

  final _buildService = BuildService();
  final _creatorAgent = CreatorAgentService();
  final _textController = TextEditingController();
  final _scrollController = ScrollController();

  final List<ChatMessage> _conversation = [];
  final List<BuildFile> _files = [];
  final List<List<BuildFile>> _undoStack = [];
  List<String> _modules = [];
  CoreState _coreState = CoreState.ready;
  int _activeFile = 0;
  Set<int> _highlightedLines = {};
  Timer? _highlightTimer;
  String _summary = '';
  bool _busy = false;
  String? _deployMessage;

  @override
  void dispose() {
    _textController.dispose();
    _scrollController.dispose();
    _highlightTimer?.cancel();
    super.dispose();
  }

  List<BuildFile> _snapshot() => [for (final f in _files) BuildFile(name: f.name, content: f.content)];

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  void _say(String text, MessageSender sender) {
    setState(() => _conversation.add(ChatMessage(id: _uuid.v4(), text: text, sender: sender, timestamp: DateTime.now())));
    _scrollToBottom();
  }

  /// Every message goes through the Creator Agent's clarifying conversation
  /// first - only once it reports `ready` does actual generation start.
  /// This handles both the first build request and later follow-ups
  /// ("also add a logout button") uniformly, since either can legitimately
  /// need another clarifying question or go straight to building.
  Future<void> _submit(String text) async {
    if (text.trim().isEmpty || _busy) return;

    // A build-keyword match here is real content ("build me a login
    // screen") - only "go back"/"plan" are actually navigation while
    // already on this screen.
    final target = ScreenIntentService.detectTarget(text);
    if (target != null && target != AppSurface.build) {
      _textController.clear();
      context.read<JarvisController>().goToSurface(target);
      return;
    }

    _textController.clear();
    _say(text, MessageSender.user);
    setState(() {
      _busy = true;
      _deployMessage = null;
    });
    try {
      final result = await _creatorAgent.converse(conversation: _conversation, currentFiles: _files);
      _say(
        result.message.isNotEmpty
            ? result.message
            : (result.ready ? 'Got it. Building now.' : "Tell me a bit more about what you'd like to build."),
        MessageSender.jarvis,
      );
      if (result.ready) {
        await _build(result.summary.isNotEmpty ? result.summary : text, result.modules);
      }
    } catch (e) {
      _say("Something went wrong reaching the Creator Agent: $e", MessageSender.jarvis);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _build(String command, List<String> modules) async {
    final before = _snapshot();
    setState(() {
      _modules = modules;
      _coreState = CoreState.working;
    });
    try {
      final result = await _buildService.generate(command, _files);
      setState(() {
        _undoStack.add(before);
        _summary = result.summary.isNotEmpty ? result.summary : _summary;
        for (final generated in result.files) {
          final existingIndex = _files.indexWhere((f) => f.name == generated.name);
          if (existingIndex >= 0) {
            _files[existingIndex] = generated;
            _activeFile = existingIndex;
          } else {
            _files.add(generated);
            _activeFile = _files.length - 1;
          }
        }
        _highlightNewLines();
        _coreState = CoreState.applied;
      });
    } catch (e) {
      setState(() => _coreState = CoreState.error);
      _say('Build failed: $e', MessageSender.jarvis);
    }
  }

  void _highlightNewLines() {
    if (_files.isEmpty) return;
    final lineCount = _files[_activeFile].lines.length;
    _highlightedLines = {for (var i = 0; i < lineCount; i++) i};
    _highlightTimer?.cancel();
    _highlightTimer = Timer(const Duration(milliseconds: 2200), () {
      if (mounted) setState(() => _highlightedLines = {});
    });
  }

  Future<void> _useMic(JarvisController controller) async {
    final text = await controller.listenOnce();
    if (text != null && mounted) await _submit(text);
  }

  void _undo() {
    if (_undoStack.isEmpty) return;
    setState(() {
      final prev = _undoStack.removeLast();
      _files
        ..clear()
        ..addAll(prev);
      _activeFile = _activeFile.clamp(0, _files.isEmpty ? 0 : _files.length - 1);
      _highlightedLines = {};
    });
  }

  Future<void> _editLine(int lineIndex) async {
    final file = _files[_activeFile];
    final controller = TextEditingController(text: file.lines[lineIndex]);
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: HudColors.surfaceElevated,
        title: Text('Edit line ${lineIndex + 1}', style: HudTextStyles.body),
        content: TextField(
          controller: controller,
          style: HudTextStyles.mono,
          maxLines: null,
          autofocus: true,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('CANCEL')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('SAVE')),
        ],
      ),
    );
    if (saved == true) {
      setState(() => file.lines[lineIndex] = controller.text);
    }
  }

  Future<void> _deploy() async {
    if (_files.isEmpty || _busy) return;
    setState(() {
      _busy = true;
      _deployMessage = 'Deploying...';
    });
    try {
      final result = await _buildService.deploy(_files, _summary);
      setState(() => _deployMessage = result.message);
    } catch (e) {
      setState(() => _deployMessage = 'Deploy failed: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickModules() async {
    final current = Set<String>.from(_modules);
    final picked = await showDialog<Set<String>>(
      context: context,
      builder: (context) => _ModulePickerDialog(selected: current),
    );
    if (picked != null) setState(() => _modules = picked.toList());
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<JarvisController>();
    final showPanel = _coreState != CoreState.ready || _files.isNotEmpty;
    return Column(
      children: [
        _Toolbar(
          busy: _busy,
          canUndo: _undoStack.isNotEmpty,
          onUndo: _undo,
          onDone: _deploy,
          onAddModule: _pickModules,
        ),
        if (_deployMessage != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Text(_deployMessage!, style: HudTextStyles.mono.copyWith(color: HudColors.success)),
          ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth > constraints.maxHeight;
              final left = Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Center(child: CreatorCore(coreState: _coreState, modules: _modules)),
                  ),
                  if (_conversation.isNotEmpty)
                    Expanded(
                      child: ListView.builder(
                        controller: _scrollController,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        itemCount: _conversation.length,
                        itemBuilder: (context, i) => ChatBubble(message: _conversation[i]),
                      ),
                    ),
                ],
              );
              final panel = AnimatedSwitcher(
                duration: const Duration(milliseconds: 350),
                transitionBuilder: (child, anim) => SlideTransition(
                  position: Tween<Offset>(begin: const Offset(0, 1), end: Offset.zero).animate(anim),
                  child: FadeTransition(opacity: anim, child: child),
                ),
                child: showPanel
                    ? _FilePanel(
                        key: const ValueKey('panel'),
                        files: _files,
                        activeIndex: _activeFile,
                        highlightedLines: _highlightedLines,
                        onSelectFile: (i) => setState(() => _activeFile = i),
                        onEditLine: _editLine,
                      )
                    : const SizedBox.shrink(key: ValueKey('empty')),
              );
              if (wide) {
                return Row(
                  children: [
                    Expanded(child: left),
                    if (showPanel) Expanded(child: panel),
                  ],
                );
              }
              return Column(
                children: [
                  Expanded(child: left),
                  if (showPanel) SizedBox(height: 320, child: panel),
                ],
              );
            },
          ),
        ),
        if (_busy)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                _coreState == CoreState.working ? 'BUILDING...' : 'THINKING...',
                style: HudTextStyles.label.copyWith(color: HudColors.accentBright, fontSize: 10),
              ),
            ),
          ),
        Container(
          padding: EdgeInsets.fromLTRB(12, 10, 12, 10 + MediaQuery.of(context).padding.bottom),
          decoration: const BoxDecoration(
            color: HudColors.surface,
            border: Border(top: BorderSide(color: HudColors.border)),
          ),
          child: Row(
            children: [
              IconButton(
                onPressed: _busy ? null : () => _useMic(controller),
                icon: Icon(
                  controller.isListening ? Icons.mic : Icons.mic_none,
                  color: controller.isListening ? HudColors.danger : HudColors.accent,
                ),
              ),
              Expanded(
                child: Container(
                  decoration: hudGlowDecoration(glowRadius: 6, opacity: 0.3, borderRadius: 22),
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: TextField(
                    controller: _textController,
                    style: HudTextStyles.body,
                    cursorColor: HudColors.accent,
                    enabled: !_busy,
                    decoration: InputDecoration(
                      border: InputBorder.none,
                      hintText: _conversation.isEmpty ? 'Speak or type what to create...' : 'Reply...',
                      hintStyle: const TextStyle(color: HudColors.textSecondary),
                    ),
                    onSubmitted: _submit,
                    textInputAction: TextInputAction.send,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                onPressed: _busy ? null : () => _submit(_textController.text),
                icon: Icon(Icons.arrow_forward, color: _busy ? HudColors.textSecondary : HudColors.accent),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Toolbar extends StatelessWidget {
  final bool busy;
  final bool canUndo;
  final VoidCallback onUndo;
  final VoidCallback onDone;
  final VoidCallback onAddModule;

  const _Toolbar({
    required this.busy,
    required this.canUndo,
    required this.onUndo,
    required this.onDone,
    required this.onAddModule,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 12, 6),
      child: Row(
        children: [
          const Icon(Icons.insert_drive_file_outlined, size: 18, color: HudColors.accentBright),
          const SizedBox(width: 8),
          Text('untitled_app', style: HudTextStyles.body.copyWith(fontWeight: FontWeight.w700)),
          const Spacer(),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: HudColors.accent.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text('CREATOR MODE', style: HudTextStyles.label.copyWith(color: HudColors.accentBright, fontSize: 9)),
          ),
          IconButton(
            onPressed: onAddModule,
            icon: const Icon(Icons.add_circle_outline, size: 20),
            color: HudColors.textSecondary,
            tooltip: 'Add module manually',
          ),
          IconButton(
            onPressed: canUndo && !busy ? onUndo : null,
            icon: const Icon(Icons.undo, size: 20),
            color: HudColors.textSecondary,
            tooltip: 'Undo',
          ),
          TextButton.icon(
            onPressed: busy ? null : onDone,
            icon: const Icon(Icons.check, size: 16),
            label: const Text('DONE'),
            style: TextButton.styleFrom(
              backgroundColor: HudColors.success.withValues(alpha: 0.16),
              foregroundColor: HudColors.success,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            ),
          ),
        ],
      ),
    );
  }
}

/// The "+" button's manual override - not the default flow, which reaches
/// `ready` through conversation. Purely local UI state, no network call.
class _ModulePickerDialog extends StatefulWidget {
  final Set<String> selected;
  const _ModulePickerDialog({required this.selected});

  @override
  State<_ModulePickerDialog> createState() => _ModulePickerDialogState();
}

class _ModulePickerDialogState extends State<_ModulePickerDialog> {
  late final Set<String> _picked = Set.from(widget.selected);

  static const _options = [
    (key: 'code', label: 'Code', icon: Icons.code),
    (key: 'data', label: 'Data', icon: Icons.storage_rounded),
    (key: 'security', label: 'Security', icon: Icons.shield_outlined),
  ];

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: HudColors.surfaceElevated,
      title: Text('Add module', style: HudTextStyles.body),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final opt in _options)
            CheckboxListTile(
              value: _picked.contains(opt.key),
              onChanged: (v) => setState(() => v == true ? _picked.add(opt.key) : _picked.remove(opt.key)),
              secondary: Icon(opt.icon, color: HudColors.accentBright),
              title: Text(opt.label, style: HudTextStyles.body),
              activeColor: HudColors.accent,
            ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('CANCEL')),
        TextButton(onPressed: () => Navigator.pop(context, _picked), child: const Text('APPLY')),
      ],
    );
  }
}

class _FilePanel extends StatelessWidget {
  final List<BuildFile> files;
  final int activeIndex;
  final Set<int> highlightedLines;
  final ValueChanged<int> onSelectFile;
  final ValueChanged<int> onEditLine;

  const _FilePanel({
    super.key,
    required this.files,
    required this.activeIndex,
    required this.highlightedLines,
    required this.onSelectFile,
    required this.onEditLine,
  });

  @override
  Widget build(BuildContext context) {
    if (files.isEmpty) {
      return Center(
        child: Text('Generating...', style: HudTextStyles.mono, textAlign: TextAlign.center),
      );
    }
    final active = files[activeIndex];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 44,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            itemCount: files.length,
            itemBuilder: (context, i) {
              final selected = i == activeIndex;
              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: InkWell(
                  onTap: () => onSelectFile(i),
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(
                          color: selected ? HudColors.accent : Colors.transparent,
                          width: 2,
                        ),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.circle, size: 6, color: selected ? HudColors.accent : HudColors.textSecondary),
                        const SizedBox(width: 6),
                        Text(
                          files[i].name.split('/').last,
                          style: HudTextStyles.mono.copyWith(
                            color: selected ? HudColors.textPrimary : HudColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        const Divider(height: 1, color: HudColors.border),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.symmetric(vertical: 8),
            itemCount: active.lines.length,
            itemBuilder: (context, i) {
              final highlighted = highlightedLines.contains(i);
              return InkWell(
                onTap: () => onEditLine(i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 600),
                  color: highlighted ? HudColors.accentBright.withValues(alpha: 0.12) : Colors.transparent,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 28,
                        child: Text('${i + 1}',
                            style: HudTextStyles.mono.copyWith(color: HudColors.textSecondary, fontSize: 11)),
                      ),
                      Expanded(
                        child: AnimatedDefaultTextStyle(
                          duration: const Duration(milliseconds: 600),
                          style: HudTextStyles.mono.copyWith(
                            color: highlighted ? HudColors.accentBright : HudColors.textPrimary,
                            fontSize: 12.5,
                          ),
                          child: Text(active.lines[i].isEmpty ? ' ' : active.lines[i]),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
