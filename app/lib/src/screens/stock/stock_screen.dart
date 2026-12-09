import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../state/app_state.dart';

class StockScreen extends StatefulWidget {
  const StockScreen({super.key});

  @override
  State<StockScreen> createState() => _StockScreenState();
}

class _StockScreenState extends State<StockScreen> {
  final _searchCtrl = TextEditingController();
  List<Map<String, dynamic>> _items = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final client = context.read<AppState>().client;
    setState(() => _loading = true);
    try {
      final rows = await client
          .from('items')
          .select()
          .order('name', ascending: true);
      setState(() {
        _items = List<Map<String, dynamic>>.from(rows);
        _error = null;
      });
    } catch (e) {
      setState(() => _error = 'Не удалось загрузить склад: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<Map<String, dynamic>> get _filtered {
    final q = _searchCtrl.text.trim().toLowerCase();
    if (q.isEmpty) return _items;
    return _items.where((i) {
      final name = (i['name'] ?? '').toString().toLowerCase();
      final loc = (i['location'] ?? '').toString().toLowerCase();
      return name.contains(q) || loc.contains(q);
    }).toList();
  }

  Future<void> _move(Map<String, dynamic> item, String type) async {
    final client = context.read<AppState>().client;
    final user = client.auth.currentUser;
    final ctrl = TextEditingController(text: '1');
    final qty = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(type == 'in' ? 'Приход' : 'Расход'),
        content: TextField(
          controller: ctrl,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: 'Количество, ${item['unit']}'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Отмена')),
          FilledButton(
            onPressed: () {
              final v = double.tryParse(ctrl.text.replaceAll(',', '.'));
              Navigator.pop(ctx, v);
            },
            child: const Text('OK'),
          ),
        ],
      ),
    );
    if (qty == null || qty <= 0) return;

    try {
      await client.from('stock_transactions').insert({
        'item_id': item['id'],
        'user_id': user?.id,
        'type': type,
        'quantity': qty,
      });
      final current = (item['quantity'] as num?)?.toDouble() ?? 0;
      final next = type == 'in' ? current + qty : current - qty;
      await client
          .from('items')
          .update({'quantity': next < 0 ? 0 : next}).eq('id', item['id']);
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Ошибка: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showAddDialog,
        icon: const Icon(Icons.add),
        label: const Text('Добавить'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: TextField(
              controller: _searchCtrl,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: 'Поиск: материал, инструмент или место',
                prefixIcon: Icon(Icons.search),
              ),
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _load,
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                      ? Center(child: Text(_error!))
                      : _filtered.isEmpty
                          ? const Center(child: Text('Ничего не найдено'))
                          : ListView.builder(
                              itemCount: _filtered.length,
                              itemBuilder: (context, i) {
                                final it = _filtered[i];
                                final isTool = it['category'] == 'tool';
                                final qty =
                                    (it['quantity'] as num?)?.toDouble() ?? 0;
                                return Card(
                                  margin: const EdgeInsets.symmetric(
                                      horizontal: 16, vertical: 6),
                                  child: ListTile(
                                    leading: CircleAvatar(
                                      child: Icon(isTool
                                          ? Icons.handyman
                                          : Icons.category),
                                    ),
                                    title: Text(it['name']?.toString() ?? ''),
                                    subtitle: Text(
                                      '${it['location'] ?? '—'}  ·  '
                                      '${qty.toStringAsFixed(qty % 1 == 0 ? 0 : 1)} '
                                      '${it['unit'] ?? ''}',
                                    ),
                                    trailing: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        IconButton(
                                          tooltip: 'Приход',
                                          icon: const Icon(Icons.add_box,
                                              color: Colors.green),
                                          onPressed: () =>
                                              _move(it, 'in'),
                                        ),
                                        IconButton(
                                          tooltip: 'Расход',
                                          icon: const Icon(Icons.indeterminate_check_box,
                                              color: Colors.red),
                                          onPressed: () =>
                                              _move(it, 'out'),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showAddDialog() async {
    final client = context.read<AppState>().client;
    final name = TextEditingController();
    final location = TextEditingController();
    final unit = TextEditingController(text: 'шт');
    final qty = TextEditingController(text: '0');
    bool isTool = false;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Новый материал / инструмент'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                    controller: name,
                    decoration: const InputDecoration(labelText: 'Название')),
                const SizedBox(height: 8),
                TextField(
                    controller: location,
                    decoration: const InputDecoration(
                        labelText: 'Где лежит (стеллаж, блок, склад)')),
                const SizedBox(height: 8),
                Row(children: [
                  Expanded(
                    child: TextField(
                        controller: unit,
                        decoration:
                            const InputDecoration(labelText: 'Ед.')),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                        controller: qty,
                        keyboardType: TextInputType.number,
                        decoration:
                            const InputDecoration(labelText: 'Кол-во')),
                  ),
                ]),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Это инструмент'),
                  value: isTool,
                  onChanged: (v) => setLocal(() => isTool = v),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Отмена')),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Добавить')),
          ],
        ),
      ),
    );

    if (ok != true || name.text.trim().isEmpty) return;
    try {
      await client.from('items').insert({
        'name': name.text.trim(),
        'location': location.text.trim(),
        'unit': unit.text.trim().isEmpty ? 'шт' : unit.text.trim(),
        'quantity': double.tryParse(qty.text.replaceAll(',', '.')) ?? 0,
        'category': isTool ? 'tool' : 'material',
      });
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Ошибка: $e')));
    }
  }
}
