import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../models/profile.dart';
import '../../state/app_state.dart';
import '../../utils/export.dart';

/// Дашборд руководителя: кто вышел на смену и кто нет, по выбранной дате.
class AttendanceScreen extends StatefulWidget {
  const AttendanceScreen({super.key});

  @override
  State<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends State<AttendanceScreen> {
  DateTime _date = DateTime.now();
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _profiles = [];
  List<Map<String, dynamic>> _shifts = [];

  String get _dateStr => DateFormat('yyyy-MM-dd').format(_date);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final client = context.read<AppState>().client;
    setState(() => _loading = true);
    try {
      final results = await Future.wait([
        client.from('profiles').select('id, full_name, role, face_url').order('full_name'),
        client
            .from('shifts')
            .select('user_id, shift_kind, on_site, distance_m, created_at, photo_url')
            .eq('shift_date', _dateStr),
      ]);
      setState(() {
        _profiles = List<Map<String, dynamic>>.from(results[0]);
        _shifts = List<Map<String, dynamic>>.from(results[1]);
        _error = null;
      });
    } catch (e) {
      setState(() => _error = 'Не удалось загрузить данные: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Map<String, Map<String, dynamic>> get _byUser {
    final map = <String, Map<String, dynamic>>{};
    for (final s in _shifts) {
      final id = s['user_id'] as String?;
      if (id == null) continue;
      final kind = (s['shift_kind'] ?? 'day').toString();
      map.putIfAbsent(id, () => {})[kind] = s;
    }
    return map;
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2024),
      lastDate: DateTime.now(),
      locale: const Locale('ru'),
    );
    if (picked != null) {
      setState(() => _date = picked);
      await _load();
    }
  }

  Future<void> _export() async {
    final map = _byUser;
    final rows = <List<Object?>>[];
    for (final p in _profiles) {
      final uid = p['id'] as String;
      final day = map[uid]?['day'];
      final night = map[uid]?['night'];
      rows.add([
        p['full_name'] ?? '',
        UserRole.fromString(p['role'] as String?).label,
        _state(day),
        _time(day?['created_at']),
        day?['distance_m'],
        _state(night),
        _time(night?['created_at']),
        night?['distance_m'],
      ]);
    }
    await exportTable(
      fileName: 'Смены_$_dateStr',
      headers: [
        'Сотрудник',
        'Роль',
        'Дневная смена',
        'Время',
        'Расст., м',
        'Ночная смена',
        'Время',
        'Расст., м',
      ],
      rows: rows,
    );
  }

  String _state(Map<String, dynamic>? s) {
    if (s == null) return 'нет';
    return s['on_site'] == true ? 'да' : 'вне зоны';
  }

  String _time(dynamic iso) {
    if (iso == null) return '';
    try {
      return DateFormat('HH:mm').format(DateTime.parse(iso.toString()).toLocal());
    } catch (_) {
      return '';
    }
  }

  @override
  Widget build(BuildContext context) {
    final map = _byUser;
    final dayOn = _shifts
        .where((s) => s['shift_kind'] == 'day' && s['on_site'] == true)
        .length;
    final nightOn = _shifts
        .where((s) => s['shift_kind'] == 'night' && s['on_site'] == true)
        .length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Кто на объекте'),
        actions: [
          IconButton(
            tooltip: 'Excel',
            icon: const Icon(Icons.download),
            onPressed: _profiles.isEmpty ? null : _export,
          ),
          IconButton(
            tooltip: 'Дата',
            icon: const Icon(Icons.calendar_month),
            onPressed: _pickDate,
          ),
        ],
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
                        child: Text(_error!),
                      ),
                    ],
                  )
                : ListView(
                    padding: const EdgeInsets.all(12),
                    children: [
                      Text(DateFormat('d MMMM yyyy', 'ru').format(_date),
                          style: const TextStyle(
                              fontSize: 18, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          _chip('Днём: $dayOn', Colors.orange),
                          const SizedBox(width: 8),
                          _chip('Ночью: $nightOn', Colors.indigo),
                          const SizedBox(width: 8),
                          _chip('Всего: ${_profiles.length}', Colors.grey),
                        ],
                      ),
                      const Divider(height: 24),
                      if (_profiles.isEmpty)
                        const Padding(
                          padding: EdgeInsets.all(32),
                          child: Center(child: Text('Сотрудников пока нет')),
                        )
                      else
                        ..._profiles.map((p) {
                          final uid = p['id'] as String;
                          final day = map[uid]?['day'];
                          final night = map[uid]?['night'];
                          return Card(
                            child: ListTile(
                              leading: _faceAvatar(p),
                              title: Text(
                                  (p['full_name'] ?? '').toString().isEmpty
                                      ? 'Без имени'
                                      : p['full_name'].toString()),
                              subtitle: Text(
                                  UserRole.fromString(p['role'] as String?)
                                      .label),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  _mark('Д', day),
                                  const SizedBox(width: 6),
                                  _mark('Н', night),
                                ],
                              ),
                              onTap: (day == null && night == null)
                                  ? null
                                  : () => _showCompare(p, day, night),
                            ),
                          );
                        }),
                    ],
                  ),
      ),
    );
  }

  Widget _faceAvatar(Map<String, dynamic> p) {
    final url = p['face_url'] as String?;
    if (url == null || url.isEmpty) {
      return const CircleAvatar(child: Icon(Icons.help_outline));
    }
    return CircleAvatar(
      backgroundImage: NetworkImage(url),
      onBackgroundImageError: (_, __) {},
    );
  }

  Future<void> _showCompare(
    Map<String, dynamic> p,
    Map<String, dynamic>? day,
    Map<String, dynamic>? night,
  ) async {
    final faceUrl = p['face_url'] as String?;
    final shift = day ?? night;
    final shiftUrl = shift?['photo_url'] as String?;
    final shiftLabel = day != null ? 'Дневная смена' : 'Ночная смена';
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        insetPadding: const EdgeInsets.all(16),
        title: Text((p['full_name'] ?? 'Сотрудник').toString()),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      children: [
                        const Text('Эталон (регистрация)',
                            style: TextStyle(fontWeight: FontWeight.bold)),
                        const SizedBox(height: 8),
                        _bigPhoto(faceUrl),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      children: [
                        Text(shiftLabel,
                            style:
                                const TextStyle(fontWeight: FontWeight.bold)),
                        const SizedBox(height: 8),
                        _bigPhoto(shiftUrl),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              const Text(
                'Сверьте лицо на снимке со смены с эталоном.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Закрыть')),
        ],
      ),
    );
  }

  Widget _bigPhoto(String? url) {
    if (url == null || url.isEmpty) {
      return Container(
        width: 140,
        height: 140,
        decoration: BoxDecoration(
          color: Colors.black12,
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Icon(Icons.image_not_supported, size: 40),
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Image.network(
        url,
        width: 140,
        height: 140,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => Container(
          width: 140,
          height: 140,
          decoration: BoxDecoration(
            color: Colors.black12,
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Icon(Icons.image_not_supported, size: 40),
        ),
      ),
    );
  }

  Widget _chip(String text, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(text, style: TextStyle(color: color, fontSize: 12)),
      );

  Widget _mark(String label, Map<String, dynamic>? shift) {
    final on = shift?['on_site'] == true;
    final color = shift == null
        ? Colors.grey
        : on
            ? Colors.green
            : Colors.orange;
    final icon = shift == null
        ? Icons.remove
        : on
            ? Icons.check
            : Icons.warning_amber;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        border: Border.all(color: color),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 4),
          Text(label, style: TextStyle(color: color, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }
}
