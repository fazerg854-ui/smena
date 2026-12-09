import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:provider/provider.dart';

import '../../state/app_state.dart';

/// Управление объектами: название, координаты точки, радиус геозоны.
/// Доступно ИТР и руководителю.
class SitesScreen extends StatefulWidget {
  const SitesScreen({super.key});

  @override
  State<SitesScreen> createState() => _SitesScreenState();
}

class _SitesScreenState extends State<SitesScreen> {
  List<Map<String, dynamic>> _sites = [];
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
      final rows = await client.from('sites').select().order('name');
      setState(() {
        _sites = List<Map<String, dynamic>>.from(rows);
        _error = null;
      });
    } catch (e) {
      setState(() => _error = 'Не удалось загрузить объекты: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _edit([Map<String, dynamic>? site]) async {
    final client = context.read<AppState>().client;
    final name = TextEditingController(text: site?['name']?.toString() ?? '');
    final address =
        TextEditingController(text: site?['address']?.toString() ?? '');
    final radius = TextEditingController(
        text: (site?['radius_m']?.toString()) ?? '200');
    double? lat = (site?['latitude'] as num?)?.toDouble();
    double? lng = (site?['longitude'] as num?)?.toDouble();
    String? locError;

    Future<void> takeCurrent(StateSetter setLocal) async {
      try {
        var perm = await Geolocator.checkPermission();
        if (perm == LocationPermission.denied) {
          perm = await Geolocator.requestPermission();
        }
        final pos = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.high,
          timeLimit: const Duration(seconds: 20),
        );
        setLocal(() {
          lat = pos.latitude;
          lng = pos.longitude;
          locError = null;
        });
      } catch (e) {
        setLocal(() => locError = 'Не удалось получить позицию: $e');
      }
    }

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(site == null ? 'Новый объект' : 'Объект'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                    controller: name,
                    decoration: const InputDecoration(labelText: 'Название')),
                const SizedBox(height: 8),
                TextField(
                    controller: address,
                    decoration: const InputDecoration(labelText: 'Адрес')),
                const SizedBox(height: 8),
                TextField(
                    controller: radius,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                        labelText: 'Радиус геозоны, м')),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        lat != null && lng != null
                            ? 'Точка: ${lat!.toStringAsFixed(5)}, '
                                '${lng!.toStringAsFixed(5)}'
                            : 'Точка объекта не задана',
                        style: TextStyle(
                            color: lat != null ? Colors.green : Colors.orange),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () => takeCurrent(setLocal),
                      icon: const Icon(Icons.my_location, size: 18),
                      label: const Text('Взять мою'),
                    ),
                  ],
                ),
                if (locError != null)
                  Text(locError!, style: const TextStyle(color: Colors.red)),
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

    if (ok != true || name.text.trim().isEmpty) return;
    final payload = {
      'name': name.text.trim(),
      'address': address.text.trim(),
      'radius_m': int.tryParse(radius.text) ?? 200,
      'latitude': lat,
      'longitude': lng,
    };
    try {
      if (site == null) {
        await client.from('sites').insert(payload);
      } else {
        await client.from('sites').update(payload).eq('id', site['id']);
      }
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
      appBar: AppBar(title: const Text('Объекты')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(),
        icon: const Icon(Icons.add_location_alt),
        label: const Text('Объект'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Text(_error!))
              : _sites.isEmpty
                  ? const Center(
                      child: Padding(
                      padding: EdgeInsets.all(32),
                      child: Text(
                          'Объектов нет. Добавьте объект и задайте его точку '
                          'и радиус — по ним проверяется геозона смены.'),
                    ))
                  : ListView.builder(
                      padding: const EdgeInsets.all(16),
                      itemCount: _sites.length,
                      itemBuilder: (context, i) {
                        final s = _sites[i];
                        final hasCoords =
                            s['latitude'] != null && s['longitude'] != null;
                        return Card(
                          child: ListTile(
                            leading: Icon(
                              hasCoords ? Icons.place : Icons.place_outlined,
                              color: hasCoords ? Colors.green : Colors.orange,
                            ),
                            title: Text(s['name'].toString()),
                            subtitle: Text(
                              '${s['address'] ?? ''}'
                              '${(s['address'] ?? '').toString().isNotEmpty ? '\n' : ''}'
                              'Радиус: ${s['radius_m'] ?? 200} м'
                              '${hasCoords ? '' : ' · точка не задана'}',
                            ),
                            isThreeLine: true,
                            trailing: const Icon(Icons.edit),
                            onTap: () => _edit(s),
                          ),
                        );
                      },
                    ),
    );
  }
}
