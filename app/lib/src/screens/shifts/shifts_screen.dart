import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../state/app_state.dart';
import '../../photo_upload.dart';
import '../../face_compare.dart';
import '../auth/face_circle_capture.dart';

class ShiftsScreen extends StatefulWidget {
  const ShiftsScreen({super.key});

  @override
  State<ShiftsScreen> createState() => _ShiftsScreenState();
}

class _ShiftsScreenState extends State<ShiftsScreen> {
  bool _busy = false;
  String? _message;
  bool _messageOk = false;
  List<Map<String, dynamic>> _shifts = [];
  List<Map<String, dynamic>> _sites = [];
  Map<String, dynamic>? _site;
  bool _loading = true;
  String? _faceStatus;

  @override
  void initState() {
    super.initState();
    _load();
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkFace());
  }

  Future<void> _checkFace() async {
    // Профиль грузится асинхронно после входа — дождёмся, пока появится.
    var prof = context.read<AppState>().profile;
    var tries = 0;
    while ((prof?.faceUrl == null || prof!.faceUrl!.isEmpty) && tries < 30) {
      await Future<void>.delayed(const Duration(milliseconds: 300));
      if (!mounted) return;
      prof = context.read<AppState>().profile;
      tries++;
    }
    if (prof?.faceUrl == null || prof!.faceUrl!.isEmpty) {
      setState(() => _faceStatus = 'эталон не задан');
      return;
    }
    try {
      final etalon = await _downloadBytes(prof.faceUrl!);
      if (etalon == null) {
        setState(() => _faceStatus = 'эталон не скачался');
        return;
      }
      final res = await compareFaces(etalon, etalon);
      setState(() => _faceStatus = res == null
          ? 'сверка недоступна на устройстве'
          : res.ok
              ? 'готово'
              : 'ошибка: ${res.error}');
    } catch (e) {
      setState(() => _faceStatus = 'ошибка: $e');
    }
  }

  Future<void> _load() async {
    final client = context.read<AppState>().client;
    try {
      final results = await Future.wait([
        client
            .from('shifts')
            .select('id, photo_url, shift_date, created_at, on_site, distance_m, '
                'profiles(full_name)')
            .order('created_at', ascending: false)
            .limit(50),
        client.from('sites').select().order('name'),
      ]);
      setState(() {
        _shifts = List<Map<String, dynamic>>.from(results[0]);
        _sites = List<Map<String, dynamic>>.from(results[1]);
        if (_site == null && _sites.isNotEmpty) _site = _sites.first;
      });
    } catch (e) {
      setState(() {
        _message = 'Не удалось загрузить данные: $e';
        _messageOk = false;
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<Position> _getPosition() async {
    final service = await Geolocator.isLocationServiceEnabled();
    if (!service) {
      throw Exception('Включите геолокацию на телефоне');
    }
    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) {
      perm = await Geolocator.requestPermission();
    }
    if (perm == LocationPermission.denied ||
        perm == LocationPermission.deniedForever) {
      throw Exception('Нет доступа к геолокации. Разрешите его в настройках');
    }
    return Geolocator.getCurrentPosition(
      desiredAccuracy: LocationAccuracy.high,
      timeLimit: const Duration(seconds: 20),
    );
  }

  Future<Uint8List?> _downloadBytes(String url) async {
    try {
      final resp = await http.get(Uri.parse(url));
      if (resp.statusCode == 200) return resp.bodyBytes;
    } catch (_) {}
    return null;
  }

  Future<void> _checkIn() async {
    setState(() {
      _busy = true;
      _message = null;
    });
    final client = context.read<AppState>().client;
    final user = client.auth.currentUser;
    try {
      if (user == null) throw Exception('Не авторизован');
      final site = _site;
      if (site == null) {
        throw Exception('Сначала выберите объект (объекты создаёт ИТР)');
      }

      // Нельзя отметиться второй раз в ту же смену.
      final today = DateTime.now().toIso8601String().substring(0, 10);
      final existing = await client
          .from('shifts')
          .select('id')
          .eq('user_id', user.id)
          .eq('shift_date', today)
          .limit(1);
      if ((existing as List).isNotEmpty) {
        setState(() {
          _message = 'Вы уже отметились сегодня. Повторная отметка невозможна.';
          _messageOk = false;
          _busy = false;
        });
        return;
      }

      final siteLat = (site['latitude'] as num?)?.toDouble();
      final siteLng = (site['longitude'] as num?)?.toDouble();
      final radius = (site['radius_m'] as num?)?.toDouble() ?? 200;
      if (siteLat == null || siteLng == null) {
        throw Exception(
            'У объекта не заданы координаты. Попросите ИТР указать точку на карте');
      }

      // 1. Определяем позицию
      final pos = await _getPosition();
      final distance = Geolocator.distanceBetween(
          pos.latitude, pos.longitude, siteLat, siteLng);

      // Учитываем погрешность GPS: если расстояние чуть больше радиуса,
      // но в пределах точности определения — пропускаем.
      final accuracy = pos.accuracy;
      final effective = radius + accuracy;

      // 2. Проверяем геозону ДО фото
      if (distance > effective) {
        setState(() {
          _message = 'Вы вне объекта: ${distance.round()} м от точки '
              '(разрешено ${radius.round()} м, точность GPS ±${accuracy.round()} м). '
              'Подойдите ближе к точке объекта и повторите.';
          _messageOk = false;
        });
        return;
      }

      // 3. Face ID: живое превью с круговым оверлеем
      if (!mounted) return;
      final bytes = await showDialog<Uint8List>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          title: const Text('Face ID'),
          content: SingleChildScrollView(
            child: FaceCircleCapture(
              onCaptured: (b) => Navigator.pop(ctx, b),
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Отмена')),
          ],
        ),
      );
      if (bytes == null) return;

      // 3.5 Сверка лица с эталоном (MediaPipe, бесплатно, на устройстве).
      // FAIL-CLOSED: если сверить не удалось — отметку НЕ пропускаем.
      final faceUrl = context.read<AppState>().profile?.faceUrl;
      if (faceUrl == null || faceUrl.isEmpty) {
        setState(() {
          _message = 'Не задан эталон лица. Зарегистрируйте Face ID '
              'в профиле и повторите отметку.';
          _messageOk = false;
          _busy = false;
        });
        return;
      }
      setState(() {
        _message = 'Проверяем лицо…';
        _messageOk = true;
      });
      final etalon = await _downloadBytes(faceUrl);
      if (etalon == null) {
        setState(() {
          _message = 'Не удалось получить эталон лица для сверки. '
              'Проверьте интернет и повторите.';
          _messageOk = false;
          _busy = false;
        });
        return;
      }
      final res = await compareFaces(etalon, bytes);
      if (res == null) {
        setState(() {
          _message = 'Сверка лица недоступна на этом устройстве. '
              'Отметка не принимается.';
          _messageOk = false;
          _busy = false;
        });
        return;
      }
      if (!res.ok) {
        setState(() {
          _message = res.error == 'no_face'
              ? 'Не удалось распознать лицо на снимке. '
                  'Сфотографируйтесь анфас при хорошем свете.'
              : 'Не удалось сравнить лицо. Попробуйте ещё раз.';
          _messageOk = false;
          _busy = false;
        });
        return;
      }
      if (!res.isSamePerson) {
        setState(() {
          _message = 'Лицо не совпадает с эталоном регистрации. '
              'Сфотографируйтесь лично — чужое фото не принимается.';
          _messageOk = false;
          _busy = false;
        });
        return;
      }

      // 4. Загрузка фото и запись отметки. Проверку радиуса и дубля
      // делает база (триггер + уникальный индекс) — обойти нельзя.
      final path = '${user.id}/${DateTime.now().millisecondsSinceEpoch}.jpg';
      await uploadPhoto(client.storage, path, bytes);
      final url = client.storage.from('photos').getPublicUrl(path);

      try {
        await client.from('shifts').insert({
          'user_id': user.id,
          'site_id': site['id'],
          'photo_url': url,
          'latitude': pos.latitude,
          'longitude': pos.longitude,
        });
      } on PostgrestException catch (pe) {
        final m = pe.message.toLowerCase();
        if (pe.code == '23505' || m.contains('duplicate') ||
            m.contains('uniq')) {
          setState(() {
            _message = 'Вы уже отметились в эту смену сегодня. '
                'Повторная отметка невозможна.';
            _messageOk = false;
          });
          return;
        }
        if (m.contains('вне объекта') || m.contains('геозон') ||
            m.contains('вне зоны')) {
          setState(() {
            _message = pe.message;
            _messageOk = false;
          });
          return;
        }
        rethrow;
      }

      setState(() {
        _message = 'Выход на смену подтверждён. Вы на объекте '
            '(${distance.round()} м от точки, совпадение лица '
            '${((1 - (res.distance ?? 0) / 0.06) * 100).clamp(0, 100).toStringAsFixed(0)}%).';
        _messageOk = true;
      });
      await _load();
    } catch (e) {
      setState(() {
        _message = 'Ошибка: $e';
        _messageOk = false;
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deleteShift(Map<String, dynamic> s) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Удалить отметку?'),
        content: const Text(
            'Отметка будет удалена безвозвратно. После удаления эту смену '
            'можно будет отметить заново.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Отмена')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Удалить')),
        ],
      ),
    );
    if (ok != true) return;
    final client = context.read<AppState>().client;
    try {
      await client.from('shifts').delete().eq('id', s['id']);
      setState(() {
        _shifts.removeWhere((e) => e['id'] == s['id']);
        _message = 'Отметка удалена.';
        _messageOk = true;
      });
    } catch (e) {
      setState(() {
        _message = 'Не удалось удалить: $e';
        _messageOk = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text('Отметка выхода на смену',
                        style: TextStyle(
                            fontSize: 16, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    const Text(
                        'Фото засчитывается только на территории объекта. '
                        'Геолокация проверяется автоматически.'),
                    const SizedBox(height: 12),
                    if (_sites.isEmpty)
                      const Text('Объектов нет. Их создаёт ИТР.',
                          style: TextStyle(color: Colors.orange))
                    else
                      DropdownButtonFormField<Map<String, dynamic>>(
                        initialValue: _site,
                        decoration:
                            const InputDecoration(labelText: 'Объект'),
                        items: _sites
                            .map((s) => DropdownMenuItem(
                                value: s,
                                child: Text(s['name'].toString())))
                            .toList(),
                        onChanged: (v) => setState(() => _site = v),
                      ),
                    if (_site != null && _site!['latitude'] != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        'Точка объекта: '
                        '${(_site!['latitude'] as num).toStringAsFixed(5)}, '
                        '${(_site!['longitude'] as num).toStringAsFixed(5)}'
                        ' · радиус ${_site!['radius_m'] ?? 200} м',
                        style: const TextStyle(fontSize: 12),
                      ),
                    ],
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: _busy || _site == null ? null : _checkIn,
                      icon: _busy
                          ? const SizedBox(
                              height: 18,
                              width: 18,
                              child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.location_on),                      label: const Text('Я на объекте — сделать фото'),
                    ),
                    if (_faceStatus != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        'Face ID: $_faceStatus',
                        style: TextStyle(
                          fontSize: 12,
                          color: _faceStatus == 'готово'
                              ? Colors.green.shade700
                              : Colors.orange.shade800,
                        ),
                      ),
                      Text(
                        'url: ${context.read<AppState>().profile?.faceUrl ?? "null"}',
                        style: const TextStyle(fontSize: 9),
                      ),
                    ],
                    if (_message != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        _message!,
                        style: TextStyle(
                          color: _messageOk
                              ? Colors.green.shade700
                              : Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            const Text('Последние отметки',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_shifts.isEmpty)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: Text('Пока нет отметок')),
              )
            else
              ..._shifts.map((s) {
                final profile = s['profiles'] as Map<String, dynamic>?;
                final name = (profile?['full_name'] ?? '') as String;
                final date = (s['shift_date'] ?? '') as String;
                final onSite = s['on_site'] == true;
                final dist = (s['distance_m'] as num?)?.round();
                return Card(
                  child: ListTile(
                    leading: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.network(
                        s['photo_url'] as String,
                        width: 56,
                        height: 56,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) =>
                            const Icon(Icons.image_not_supported, size: 40),
                      ),
                    ),
                    title: Text(name.isEmpty ? 'Сотрудник' : name),
                    subtitle: Text('Смена: $date'
                        '${dist != null ? ' · $dist м от объекта' : ''}'),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          onSite ? Icons.verified : Icons.error_outline,
                          color: onSite ? Colors.green : Colors.orange,
                        ),
                        IconButton(
                          tooltip: 'Удалить отметку',
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () => _deleteShift(s),
                        ),
                      ],
                    ),
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }
}
