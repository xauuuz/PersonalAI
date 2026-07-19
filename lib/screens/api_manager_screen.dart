import 'package:flutter/material.dart';

import '../models/api_entry.dart';
import '../services/api_registry_service.dart';
import '../theme/hud_theme.dart';

class ApiManagerScreen extends StatefulWidget {
  const ApiManagerScreen({super.key});

  @override
  State<ApiManagerScreen> createState() => _ApiManagerScreenState();
}

class _ApiManagerScreenState extends State<ApiManagerScreen> {
  final _registry = ApiRegistryService();
  List<ApiEntry> _apis = [];
  bool _loading = true;
  String? _error;
  final Set<String> _testingNames = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final apis = await _registry.listApis();
      apis.sort((a, b) => a.name.compareTo(b.name));
      setState(() => _apis = apis);
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      setState(() => _loading = false);
    }
  }

  Future<void> _testConnection(ApiEntry api) async {
    setState(() => _testingNames.add(api.name));
    try {
      final status = await _registry.testApi(api.name);
      if (status == 'no_test_endpoint') {
        _showSnack('${api.name} has no test endpoint configured.');
      } else {
        _showSnack('${api.name} is $status.');
      }
      await _load();
    } catch (e) {
      _showSnack('Test failed: $e');
    } finally {
      if (mounted) setState(() => _testingNames.remove(api.name));
    }
  }

  Future<void> _deleteApi(ApiEntry api) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: HudColors.surface,
        title: Text('Remove ${api.name}?', style: HudTextStyles.body),
        content: Text(
          'This deletes the stored credential too - Jarvis will lose access to it.',
          style: HudTextStyles.mono,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('CANCEL'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text('REMOVE', style: TextStyle(color: HudColors.danger)),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await _registry.deleteApi(api.name);
      await _load();
    } catch (e) {
      _showSnack('Could not remove ${api.name}: $e');
    }
  }

  void _showSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _showAddSheet() async {
    final nameCtrl = TextEditingController();
    final keyCtrl = TextEditingController();
    final testEndpointCtrl = TextEditingController();
    ApiCategory category = ApiCategory.automation;
    bool saving = false;

    await showModalBottomSheet(
      context: context,
      backgroundColor: HudColors.surface,
      isScrollControlled: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) => Padding(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 20,
            bottom: MediaQuery.of(sheetContext).viewInsets.bottom + 20,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('CONNECT A SERVICE', style: HudTextStyles.title.copyWith(fontSize: 16)),
              const SizedBox(height: 16),
              TextField(
                controller: nameCtrl,
                style: HudTextStyles.body,
                decoration: const InputDecoration(labelText: 'Name (e.g. Spotify)'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: keyCtrl,
                style: HudTextStyles.body,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'API key / token'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: testEndpointCtrl,
                style: HudTextStyles.body,
                decoration: const InputDecoration(
                  labelText: 'Test endpoint URL (optional)',
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<ApiCategory>(
                initialValue: category,
                dropdownColor: HudColors.surface,
                style: HudTextStyles.body,
                decoration: const InputDecoration(labelText: 'Category'),
                items: ApiCategory.values
                    .map((c) => DropdownMenuItem(
                          value: c,
                          child: Text(apiCategoryToString(c)),
                        ))
                    .toList(),
                onChanged: (v) => setSheetState(() => category = v ?? category),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: HudColors.accent,
                    foregroundColor: Colors.black,
                  ),
                  onPressed: saving
                      ? null
                      : () async {
                          if (nameCtrl.text.trim().isEmpty || keyCtrl.text.trim().isEmpty) {
                            _showSnack('Name and key are both required.');
                            return;
                          }
                          setSheetState(() => saving = true);
                          try {
                            await _registry.addApi(
                              name: nameCtrl.text.trim(),
                              key: keyCtrl.text.trim(),
                              category: category,
                              testEndpoint: testEndpointCtrl.text.trim().isEmpty
                                  ? null
                                  : testEndpointCtrl.text.trim(),
                            );
                            if (sheetContext.mounted) Navigator.pop(sheetContext);
                            await _load();
                          } catch (e) {
                            setSheetState(() => saving = false);
                            _showSnack('Could not connect: $e');
                          }
                        },
                  child: saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('CONNECT'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('API REGISTRY'),
        actions: [
          IconButton(
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh, color: HudColors.accent),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        backgroundColor: HudColors.accent,
        onPressed: _showAddSheet,
        child: const Icon(Icons.add, color: Colors.black),
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(color: HudColors.accent),
      );
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'Could not reach the registry:\n$_error',
            style: HudTextStyles.mono,
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    if (_apis.isEmpty) {
      return Center(
        child: Text('No services connected yet.', style: HudTextStyles.mono),
      );
    }

    final byCategory = <ApiCategory, List<ApiEntry>>{};
    for (final api in _apis) {
      byCategory.putIfAbsent(api.category, () => []).add(api);
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        for (final category in ApiCategory.values)
          if (byCategory[category] != null) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: 8, top: 8),
              child: Text(
                apiCategoryToString(category).toUpperCase(),
                style: HudTextStyles.label,
              ),
            ),
            for (final api in byCategory[category]!) _ApiCard(
              api: api,
              testing: _testingNames.contains(api.name),
              onTest: () => _testConnection(api),
              onDelete: () => _deleteApi(api),
            ),
            const SizedBox(height: 12),
          ],
      ],
    );
  }
}

class _ApiCard extends StatelessWidget {
  final ApiEntry api;
  final bool testing;
  final VoidCallback onTest;
  final VoidCallback onDelete;

  const _ApiCard({
    required this.api,
    required this.testing,
    required this.onTest,
    required this.onDelete,
  });

  Color get _statusColor {
    if (api.isOnline) return HudColors.success;
    if (api.isOffline) return HudColors.danger;
    return HudColors.textSecondary;
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: hudGlowDecoration(color: _statusColor, opacity: 0.35, glowRadius: 8),
      child: Row(
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: _statusColor,
              boxShadow: [BoxShadow(color: _statusColor.withValues(alpha: 0.7), blurRadius: 6)],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(api.name, style: HudTextStyles.body),
                const SizedBox(height: 2),
                Text(
                  api.status.toUpperCase() +
                      (api.testEndpoint == null ? ' · NO TEST ENDPOINT' : ''),
                  style: HudTextStyles.label.copyWith(color: _statusColor, fontSize: 10),
                ),
              ],
            ),
          ),
          if (testing)
            const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2, color: HudColors.accent),
            )
          else
            IconButton(
              tooltip: 'Test connection',
              icon: const Icon(Icons.network_check, color: HudColors.accent),
              onPressed: onTest,
            ),
          IconButton(
            tooltip: 'Remove',
            icon: Icon(Icons.delete_outline, color: HudColors.danger.withValues(alpha: 0.8)),
            onPressed: onDelete,
          ),
        ],
      ),
    );
  }
}
