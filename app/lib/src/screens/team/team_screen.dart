import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/profile.dart';
import '../../state/app_state.dart';

/// Экран управления ролями. Доступен только директору.
/// Показывает всех пользователей и позволяет назначить роль:
/// сотрудник / ИТР / директор.
class TeamScreen extends StatefulWidget {
  const TeamScreen({super.key});

  @override
  State<TeamScreen> createState() => _TeamScreenState();
}

class _TeamScreenState extends State<TeamScreen> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _people = [];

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
    final client = context.read<AppState>().client;
    try {
      final rows = await client
          .from('profiles')
          .select('id, full_name, role')
          .order('full_name');
      if (!mounted) return;
      setState(() {
        _people = List<Map<String, dynamic>>.from(rows);
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Не удалось загрузить список: $e';
        _loading = false;
      });
    }
  }

  Future<void> _setRole(Map<String, dynamic> person, UserRole role) async {
    final client = context.read<AppState>().client;
    final me = context.read<AppState>().profile;
    if (me != null && person['id'] == me.id && role != UserRole.director) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Сменить свою роль?'),
          content: const Text(
              'Вы лишите себя прав директора и больше не сможете управлять '
              'ролями. Продолжить?'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Отмена')),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Сменить')),
          ],
        ),
      );
      if (ok != true) return;
    }
    try {
      await client
          .from('profiles')
          .update({'role': role.value}).eq('id', person['id']);
      if (!mounted) return;
      setState(() {
        person['role'] = role.value;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Роль назначена: ${role.label}')),
      );
      // Если меняли себе — обновим профиль в приложении.
      if (me != null && person['id'] == me.id) {
        await context.read<AppState>().reloadProfile();
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось сохранить: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              FilledButton(onPressed: _load, child: const Text('Повторить')),
            ],
          ),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Назначайте роли: Сотрудник — отмечается на объекте, '
            'ИТР — видит явку и объекты, Директор — управляет ролями.',
            style: TextStyle(fontSize: 13),
          ),
          const SizedBox(height: 12),
          if (_people.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: Text('Пользователей нет')),
            )
          else
            ..._people.map((p) {
              final name = (p['full_name'] ?? '') as String;
              final role = UserRole.fromString(p['role'] as String?);
              return Card(
                child: ListTile(
                  leading: CircleAvatar(
                    child: Text(
                      name.isNotEmpty ? name[0].toUpperCase() : '?',
                    ),
                  ),
                  title: Text(name.isEmpty ? 'Без имени' : name),
                  subtitle: Text(role.label),
                  trailing: DropdownButton<UserRole>(
                    value: role,
                    underline: const SizedBox.shrink(),
                    items: const [
                      DropdownMenuItem(
                          value: UserRole.employee, child: Text('Сотрудник')),
                      DropdownMenuItem(
                          value: UserRole.engineer, child: Text('ИТР')),
                      DropdownMenuItem(
                          value: UserRole.director, child: Text('Директор')),
                    ],
                    onChanged: (v) {
                      if (v != null && v != role) _setRole(p, v);
                    },
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }
}
