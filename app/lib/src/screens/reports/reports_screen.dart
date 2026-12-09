import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../state/app_state.dart';

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  List<Map<String, dynamic>> _reports = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final client = context.read<AppState>().client;
    setState(() => _loading = true);
    try {
      final rows = await client
          .from('site_reports')
          .select('id, title, body, report_date, created_at, '
              'sites(name), profiles(full_name)')
          .order('report_date', ascending: false)
          .limit(100);
      setState(() {
        _reports = List<Map<String, dynamic>>.from(rows);
        _error = null;
      });
    } catch (e) {
      setState(() => _error = 'Не удалось загрузить отчёты: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addReport,
        icon: const Icon(Icons.post_add),
        label: const Text('Отчёт'),
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? ListView(
                    children: [
                      Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(_error!)),
                    ],
                  )
                : _reports.isEmpty
                    ? ListView(
                        children: const [
                          Padding(
                            padding: EdgeInsets.all(48),
                            child: Center(child: Text('Отчётов пока нет')),
                          ),
                        ],
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.all(16),
                        itemCount: _reports.length,
                        itemBuilder: (context, i) {
                          final r = _reports[i];
                          final site = r['sites'] as Map<String, dynamic>?;
                          final author =
                              r['profiles'] as Map<String, dynamic>?;
                          return Card(
                            margin: const EdgeInsets.only(bottom: 12),
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment:
                                    CrossAxisAlignment.start,
                                children: [
                                  Text(r['title']?.toString() ?? '',
                                      style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 16)),
                                  const SizedBox(height: 4),
                                  Text(
                                    '${site?['name'] ?? 'Объект'} · '
                                    '${r['report_date']} · '
                                    '${author?['full_name'] ?? ''}',
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall,
                                  ),
                                  if ((r['body'] ?? '')
                                      .toString()
                                      .isNotEmpty) ...[
                                    const SizedBox(height: 8),
                                    Text(r['body'].toString()),
                                  ],
                                ],
                              ),
                            ),
                          );
                        },
                      ),
      ),
    );
  }

  Future<void> _addReport() async {
    final client = context.read<AppState>().client;
    final user = client.auth.currentUser;
    final title = TextEditingController();
    final body = TextEditingController();
    Map<String, dynamic>? selectedSite;
    List<Map<String, dynamic>> sites = [];

    try {
      final rows = await client.from('sites').select().order('name');
      sites = List<Map<String, dynamic>>.from(rows);
    } catch (_) {}

    if (!mounted) return;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Новый отчёт по объекту'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (sites.isNotEmpty)
                  DropdownButtonFormField<Map<String, dynamic>>(
                    initialValue: selectedSite,
                    decoration:
                        const InputDecoration(labelText: 'Объект'),
                    items: sites
                        .map((s) => DropdownMenuItem(
                            value: s, child: Text(s['name'].toString())))
                        .toList(),
                    onChanged: (v) => setLocal(() => selectedSite = v),
                  ),
                const SizedBox(height: 8),
                TextField(
                    controller: title,
                    decoration:
                        const InputDecoration(labelText: 'Заголовок')),
                const SizedBox(height: 8),
                TextField(
                    controller: body,
                    maxLines: 4,
                    decoration:
                        const InputDecoration(labelText: 'Что сделано / статус')),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Отмена')),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Сохранить')),
          ],
        ),
      ),
    );

    if (ok != true || title.text.trim().isEmpty) return;
    if (selectedSite == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Сначала создайте объект в настройках')));
      return;
    }
    try {
      await client.from('site_reports').insert({
        'site_id': selectedSite!['id'],
        'author_id': user?.id,
        'title': title.text.trim(),
        'body': body.text.trim(),
      });
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Ошибка: $e')));
    }
  }
}
