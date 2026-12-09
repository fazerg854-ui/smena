import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../../state/app_state.dart';

/// Управление объектами: название, точка на карте, радиус геозоны.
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
        text: (site?['radius_m']?.toString()) ?? '300');
    LatLng? point = (site?['latitude'] != null && site?['longitude'] != null)
        ? LatLng((site!['latitude'] as num).toDouble(),
            (site['longitude'] as num).toDouble())
        : null;
    double radiusM = double.tryParse(radius.text) ?? 300;

    Future<void> takeCurrent(StateSetter setLocal) async {
      try {
        final pos = await _currentPosition();
        setLocal(() => point = LatLng(pos.latitude, pos.longitude));
      } catch (_) {}
    }

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          insetPadding: const EdgeInsets.all(12),
          title: Text(site == null ? 'Новый объект' : 'Объект'),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                      controller: name,
                      decoration:
                          const InputDecoration(labelText: 'Название')),
                  const SizedBox(height: 8),
                  TextField(
                      controller: address,
                      decoration: const InputDecoration(labelText: 'Адрес')),
                  const SizedBox(height: 12),
                  Text('Точка объекта: нажмите на карте',
                      style: Theme.of(ctx).textTheme.bodySmall),
                  const SizedBox(height: 6),
                  SizedBox(
                    height: 260,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: _SiteMap(
                        point: point,
                        radiusM: radiusM,
                        onTap: (p) => setLocal(() => point = p),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          point == null
                              ? 'Точка не задана'
                              : '${point!.latitude.toStringAsFixed(5)}, '
                                  '${point!.longitude.toStringAsFixed(5)}',
                          style: TextStyle(
                              color:
                                  point != null ? Colors.green : Colors.orange),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () => takeCurrent(setLocal),
                        icon: const Icon(Icons.my_location, size: 18),
                        label: const Text('Взять мою'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      const Text('Радиус, м:'),
                      Expanded(
                        child: Slider(
                          value: radiusM.clamp(50, 1000),
                          min: 50,
                          max: 1000,
                          divisions: 19,
                          label: '${radiusM.round()} м',
                          onChanged: (v) => setLocal(() => radiusM = v),
                        ),
                      ),
                      Text('${radiusM.round()} м'),
                    ],
                  ),
                ],
              ),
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
      'radius_m': radiusM.round(),
      'latitude': point?.latitude,
      'longitude': point?.longitude,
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
                          'Объектов нет. Добавьте объект, поставьте точку на '
                          'карте и задайте радиус — по ним проверяется геозона '
                          'смены.'),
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

/// Карта выбора точки объекта с маркером и кругом радиуса.
class _SiteMap extends StatelessWidget {
  const _SiteMap({
    required this.point,
    required this.radiusM,
    required this.onTap,
  });

  final LatLng? point;
  final double radiusM;
  final ValueChanged<LatLng> onTap;

  @override
  Widget build(BuildContext context) {
    final center = point ?? const LatLng(55.751244, 37.618423);
    return FlutterMap(
      options: MapOptions(
        initialCenter: center,
        initialZoom: point == null ? 10 : 16,
        onTap: (_, p) => onTap(p),
      ),
      children: [
        TileLayer(
          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
          userAgentPackageName: 'ru.stroysmena.app',
        ),
        if (point != null) ...[
          CircleLayer(
            circles: [
              CircleMarker(
                point: point!,
                radius: radiusM,
                useRadiusInMeter: true,
                color: Colors.amber.withValues(alpha: 0.18),
                borderColor: Colors.amber.shade700,
                borderStrokeWidth: 2,
              ),
            ],
          ),
          MarkerLayer(
            markers: [
              Marker(
                point: point!,
                width: 40,
                height: 40,
                child: Icon(Icons.location_on,
                    color: Colors.red.shade700, size: 40),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

Future<Position> _currentPosition() async {
  var perm = await Geolocator.checkPermission();
  if (perm == LocationPermission.denied) {
    perm = await Geolocator.requestPermission();
  }
  return Geolocator.getCurrentPosition(
    desiredAccuracy: LocationAccuracy.high,
    timeLimit: const Duration(seconds: 20),
  );
}
