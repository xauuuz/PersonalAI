import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/agent_workflow.dart';
import '../models/api_entry.dart';
import '../services/api_registry_service.dart';
import '../theme/hud_theme.dart';

enum _NodeKind { core, inner, api, agent }

class _MapNode {
  final String id;
  final String label;
  final _NodeKind kind;
  final Color color;
  final String status;
  final String? lastAction;
  Offset position = Offset.zero; // filled in by the layout pass

  _MapNode({
    required this.id,
    required this.label,
    required this.kind,
    required this.color,
    required this.status,
    this.lastAction,
  });
}

/// Full-screen interactive node map: JARVIS CORE at the center, the
/// inner ring is the fixed backend trio (DeepSeek, Claude API, n8n), the
/// middle ring is whatever's in the API registry, the outer ring is active
/// n8n workflows/subagents. Opened via a long-press on the HUD circle.
class HudNodeMapScreen extends StatefulWidget {
  final List<AgentWorkflow> agents;
  final List<ApiEntry> apiEntries;

  const HudNodeMapScreen({super.key, required this.agents, required this.apiEntries});

  static void show(BuildContext context, {required List<AgentWorkflow> agents, required List<ApiEntry> apiEntries}) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => HudNodeMapScreen(agents: agents, apiEntries: apiEntries),
      fullscreenDialog: true,
    ));
  }

  @override
  State<HudNodeMapScreen> createState() => _HudNodeMapScreenState();
}

class _HudNodeMapScreenState extends State<HudNodeMapScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 2),
  )..repeat();

  // Accumulated pan/zoom/rotate transform, plus the gesture-start baseline
  // it's built from - ScaleGestureRecognizer reports scale/rotation as
  // cumulative-since-gesture-start, so each new gesture composes onto the
  // previous end state rather than resetting it.
  Offset _panOffset = Offset.zero;
  double _scale = 1.0;
  double _rotation = 0.0;
  Offset _panStart = Offset.zero;
  double _scaleStart = 1.0;
  double _rotationStart = 0.0;

  List<_MapNode> _nodes = [];

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  List<_MapNode> _buildNodes(Size canvasSize) {
    final nodes = <_MapNode>[
      _MapNode(id: 'core', label: 'JARVIS CORE', kind: _NodeKind.core, color: HudColors.accentBright, status: 'online'),
    ];

    const inner = [
      ('deepseek', 'DeepSeek'),
      ('claude', 'Claude API'),
      ('n8n', 'n8n'),
    ];
    for (final (id, label) in inner) {
      nodes.add(_MapNode(id: id, label: label, kind: _NodeKind.inner, color: HudColors.accent, status: 'online'));
    }

    for (final api in widget.apiEntries) {
      nodes.add(_MapNode(
        id: 'api-${api.name}',
        label: api.name,
        kind: _NodeKind.api,
        color: api.isOnline ? HudColors.success : (api.isOffline ? HudColors.danger : HudColors.textSecondary),
        status: api.status,
        lastAction: api.lastChecked != null
            ? 'Last checked ${DateFormat('MMM d, HH:mm').format(api.lastChecked!)}'
            : null,
      ));
    }

    for (final agent in widget.agents) {
      nodes.add(_MapNode(
        id: 'agent-${agent.id}',
        label: agent.name,
        kind: _NodeKind.agent,
        color: agent.active ? HudColors.warning : HudColors.textSecondary,
        status: agent.active ? 'active' : 'inactive',
        lastAction: agent.updatedAt != null
            ? 'Updated ${DateFormat('MMM d, HH:mm').format(agent.updatedAt!)}'
            : null,
      ));
    }

    _positionRing(nodes, _NodeKind.core, canvasSize, 0);
    _positionRing(nodes, _NodeKind.inner, canvasSize, canvasSize.shortestSide * 0.16);
    _positionRing(nodes, _NodeKind.api, canvasSize, canvasSize.shortestSide * 0.30);
    _positionRing(nodes, _NodeKind.agent, canvasSize, canvasSize.shortestSide * 0.44);

    return nodes;
  }

  void _positionRing(List<_MapNode> nodes, _NodeKind kind, Size canvasSize, double radius) {
    final ring = nodes.where((n) => n.kind == kind).toList();
    if (ring.isEmpty) return;
    if (radius == 0) {
      ring.first.position = Offset.zero;
      return;
    }
    for (var i = 0; i < ring.length; i++) {
      final angle = (i / ring.length) * 2 * pi - (pi / 2);
      ring[i].position = Offset(radius * cos(angle), radius * sin(angle));
    }
  }

  Matrix4 get _transform => Matrix4.identity()
    ..translateByDouble(_panOffset.dx, _panOffset.dy, 0, 1)
    ..scaleByDouble(_scale, _scale, _scale, 1)
    ..rotateZ(_rotation);

  void _onTapUp(TapUpDetails details, Size canvasSize) {
    final center = Offset(canvasSize.width / 2, canvasSize.height / 2);
    // Invert the pan/zoom/rotate transform to map the tap back into the
    // untransformed node-position space the painter used.
    final inverse = Matrix4.inverted(_transform);
    final local = details.localPosition - center;
    final transformed = MatrixUtils.transformPoint(inverse, local);

    for (final node in _nodes) {
      if ((node.position - transformed).distance < 28) {
        _showNodeSheet(node);
        return;
      }
    }
  }

  void _showNodeSheet(_MapNode node) {
    showModalBottomSheet(
      context: context,
      backgroundColor: HudColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (context) => _NodeDetailSheet(node: node),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: HudColors.background,
      appBar: AppBar(
        title: const Text('NODE MAP', style: HudTextStyles.title),
        leading: IconButton(
          icon: const Icon(Icons.close, color: HudColors.accent),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final canvasSize = Size(constraints.maxWidth, constraints.maxHeight);
          _nodes = _buildNodes(canvasSize);
          return GestureDetector(
            onScaleStart: (details) {
              _panStart = _panOffset;
              _scaleStart = _scale;
              _rotationStart = _rotation;
            },
            onScaleUpdate: (details) {
              setState(() {
                _scale = (_scaleStart * details.scale).clamp(0.5, 3.0);
                _rotation = _rotationStart + details.rotation;
                _panOffset = _panStart + details.focalPointDelta;
              });
            },
            onTapUp: (details) => _onTapUp(details, canvasSize),
            child: AnimatedBuilder(
              animation: _pulse,
              builder: (context, _) {
                return CustomPaint(
                  size: canvasSize,
                  painter: _NodeMapPainter(
                    nodes: _nodes,
                    transform: _transform,
                    pulse: _pulse.value,
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

class _NodeMapPainter extends CustomPainter {
  final List<_MapNode> nodes;
  final Matrix4 transform;
  final double pulse;

  _NodeMapPainter({required this.nodes, required this.transform, required this.pulse});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.transform(transform.storage);

    final core = nodes.firstWhere((n) => n.kind == _NodeKind.core);
    for (final node in nodes) {
      if (node.kind == _NodeKind.core) continue;
      _paintConnection(canvas, core, node);
    }

    for (final node in nodes) {
      _paintNode(canvas, node);
    }

    canvas.restore();
  }

  void _paintConnection(Canvas canvas, _MapNode from, _MapNode to) {
    final active = to.status == 'online' || to.status == 'active';
    final linePaint = Paint()
      ..color = to.color.withValues(alpha: active ? 0.25 + pulse * 0.25 : 0.12)
      ..strokeWidth = 1.2;
    canvas.drawLine(from.position, to.position, linePaint);
  }

  void _paintNode(Canvas canvas, _MapNode node) {
    final radius = switch (node.kind) {
      _NodeKind.core => 26.0,
      _NodeKind.inner => 16.0,
      _NodeKind.api => 11.0,
      _NodeKind.agent => 9.0,
    };
    final active = node.status == 'online' || node.status == 'active';

    final glowPaint = Paint()
      ..color = node.color.withValues(alpha: (active ? 0.5 : 0.2) * (0.6 + pulse * 0.4))
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12);
    canvas.drawCircle(node.position, radius + 6, glowPaint);

    final fillPaint = Paint()..color = HudColors.surface;
    canvas.drawCircle(node.position, radius, fillPaint);

    final borderPaint = Paint()
      ..color = node.color.withValues(alpha: active ? 0.95 : 0.5)
      ..style = PaintingStyle.stroke
      ..strokeWidth = node.kind == _NodeKind.core ? 2.4 : 1.6;
    canvas.drawCircle(node.position, radius, borderPaint);

    final textPainter = TextPainter(
      text: TextSpan(
        text: node.label,
        style: HudTextStyles.label.copyWith(fontSize: node.kind == _NodeKind.core ? 9 : 8, color: HudColors.textPrimary),
      ),
      textAlign: TextAlign.center,
      textDirection: ui.TextDirection.ltr,
      maxLines: 2,
      ellipsis: '…',
    )..layout(maxWidth: 70);
    textPainter.paint(canvas, node.position + Offset(-textPainter.width / 2, radius + 4));
  }

  @override
  bool shouldRepaint(covariant _NodeMapPainter oldDelegate) =>
      oldDelegate.pulse != pulse || oldDelegate.nodes != nodes || oldDelegate.transform != transform;
}

class _NodeDetailSheet extends StatefulWidget {
  final _MapNode node;
  const _NodeDetailSheet({required this.node});

  @override
  State<_NodeDetailSheet> createState() => _NodeDetailSheetState();
}

class _NodeDetailSheetState extends State<_NodeDetailSheet> {
  final _registry = ApiRegistryService();
  bool _testing = false;
  String? _testResult;

  Future<void> _testConnection() async {
    setState(() {
      _testing = true;
      _testResult = null;
    });
    try {
      final apiName = widget.node.label;
      final status = await _registry.testApi(apiName);
      setState(() => _testResult = status);
    } catch (e) {
      setState(() => _testResult = 'failed: $e');
    } finally {
      setState(() => _testing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final node = widget.node;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(context).padding.bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(shape: BoxShape.circle, color: node.color),
              ),
              const SizedBox(width: 10),
              Expanded(child: Text(node.label, style: HudTextStyles.title.copyWith(fontSize: 16))),
            ],
          ),
          const SizedBox(height: 12),
          Text('STATUS: ${node.status.toUpperCase()}', style: HudTextStyles.label),
          if (node.lastAction != null) ...[
            const SizedBox(height: 6),
            Text(node.lastAction!, style: HudTextStyles.mono),
          ],
          if (_testResult != null) ...[
            const SizedBox(height: 10),
            Text('TEST RESULT: ${_testResult!.toUpperCase()}', style: HudTextStyles.label.copyWith(color: HudColors.accentBright)),
          ],
          if (node.kind == _NodeKind.api) ...[
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: _testing ? null : _testConnection,
              child: Text(_testing ? 'TESTING...' : 'TEST CONNECTION'),
            ),
          ],
        ],
      ),
    );
  }
}
