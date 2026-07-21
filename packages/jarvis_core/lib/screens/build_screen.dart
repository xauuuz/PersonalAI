import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/build_file.dart';
import '../models/creator_observation.dart';
import '../services/build_service.dart';
import '../services/creator_agent_service.dart';
import '../state/jarvis_controller.dart';
import '../theme/hud_theme.dart';
import '../widgets/creator_core.dart';

/// Build: Creator Mode. Speak or type what to create, Jarvis generates
/// file content live in the right-hand panel (left half in landscape,
/// below in portrait). New lines highlight cyan as they appear; tap a
/// line to edit it. Done deploys - opens a real PR with the primary file.
class BuildScreen extends StatefulWidget {
  const BuildScreen({super.key});

  @override
  State<BuildScreen> createState() => _BuildScreenState();
}

class _BuildScreenState extends State<BuildScreen> {
  final _buildService = BuildService();
  final _creatorAgent = CreatorAgentService();
  final _textController = TextEditingController();
  final List<BuildFile> _files = [];
  final List<List<BuildFile>> _undoStack = [];
  int _activeFile = 0;
  Set<int> _highlightedLines = {};
  Timer? _highlightTimer;
  Timer? _observationTimer;
  String _summary = '';
  bool _busy = false;
  String? _deployMessage;
  CreatorObservation _observation = CreatorObservation.none;

  @override
  void dispose() {
    _textController.dispose();
    _highlightTimer?.cancel();
    _observationTimer?.cancel();
    super.dispose();
  }

  List<BuildFile> _snapshot() => [for (final f in _files) BuildFile(name: f.name, content: f.content)];

  Future<void> _submit(String text) async {
    if (text.trim().isEmpty || _busy) return;
    _textController.clear();
    final before = _snapshot();
    setState(() {
      _busy = true;
      _deployMessage = null;
    });
    unawaited(_observeQuietly(text, before));
    try {
      final result = await _buildService.generate(text, _files);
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
      });
    } catch (e) {
      setState(() => _summary = 'Generate failed: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// The Creator Agent is a silent observer, not part of the build flow -
  /// it runs alongside generate() rather than blocking it, and a failure
  /// here (network, timeout, no observation) is swallowed rather than
  /// surfaced, since it only ever adds commentary, never errors.
  Future<void> _observeQuietly(String text, List<BuildFile> filesAtSubmit) async {
    try {
      final result = await _creatorAgent.observe(
        userMessage: text,
        projectContext: _summary,
        currentFiles: filesAtSubmit,
      );
      if (!mounted || !result.hasObservation) return;
      _observationTimer?.cancel();
      setState(() => _observation = result);
      _observationTimer = Timer(const Duration(seconds: 9), () {
        if (mounted) setState(() => _observation = CreatorObservation.none);
      });
    } catch (_) {
      // Silent thinking partner - never surfaces its own failures.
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

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<JarvisController>();
    return Column(
      children: [
        _Toolbar(busy: _busy, canUndo: _undoStack.isNotEmpty, onUndo: _undo, onDone: _deploy),
        if (_deployMessage != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Text(_deployMessage!, style: HudTextStyles.mono.copyWith(color: HudColors.success)),
          ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth > constraints.maxHeight;
              final core = Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Center(
                  child: CreatorCore(coreState: controller.coreState, observation: _observation),
                ),
              );
              final panel = _FilePanel(
                files: _files,
                activeIndex: _activeFile,
                highlightedLines: _highlightedLines,
                onSelectFile: (i) => setState(() => _activeFile = i),
                onEditLine: _editLine,
              );
              if (wide) {
                return Row(
                  children: [
                    Expanded(child: core),
                    Expanded(child: panel),
                  ],
                );
              }
              return SingleChildScrollView(
                child: Column(
                  children: [
                    core,
                    SizedBox(height: 360, child: panel),
                  ],
                ),
              );
            },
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
                    decoration: const InputDecoration(
                      border: InputBorder.none,
                      hintText: 'Speak or type what to create...',
                      hintStyle: TextStyle(color: HudColors.textSecondary),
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

  const _Toolbar({required this.busy, required this.canUndo, required this.onUndo, required this.onDone});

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
          const SizedBox(width: 8),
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

class _FilePanel extends StatelessWidget {
  final List<BuildFile> files;
  final int activeIndex;
  final Set<int> highlightedLines;
  final ValueChanged<int> onSelectFile;
  final ValueChanged<int> onEditLine;

  const _FilePanel({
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
        child: Text('No files yet - describe what to build below.',
            style: HudTextStyles.mono, textAlign: TextAlign.center),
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
