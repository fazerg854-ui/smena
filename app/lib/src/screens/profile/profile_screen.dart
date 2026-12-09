import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/profile.dart';
import '../../state/app_state.dart';
import '../sites/sites_screen.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final profile = state.profile;
    final email = state.client.auth.currentUser?.email ?? '';

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                const CircleAvatar(
                  radius: 28,
                  child: Icon(Icons.person, size: 32),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        profile?.fullName.isNotEmpty == true
                            ? profile!.fullName
                            : 'Без имени',
                        style: const TextStyle(
                            fontSize: 18, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 2),
                      Text(email),
                      const SizedBox(height: 6),
                      Chip(
                        label: Text(profile?.role.label ?? 'Сотрудник'),
                        visualDensity: VisualDensity.compact,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Card(
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.info_outline),
                title: const Text('Роль'),
                subtitle: Text(profile?.role.label ?? 'Сотрудник'),
              ),
              const Divider(height: 1),
              const ListTile(
                leading: Icon(Icons.construction),
                title: Text('СтройСмена'),
                subtitle: Text('MVP · версия 0.1.0'),
              ),
              if ((profile?.role ?? UserRole.employee) != UserRole.employee) ...[
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.place),
                  title: const Text('Объекты и геозоны'),
                  subtitle: const Text('Точки объектов и радиус проверки'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const SitesScreen()),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 24),
        OutlinedButton.icon(
          onPressed: () => context.read<AppState>().signOut(),
          icon: const Icon(Icons.logout),
          label: const Text('Выйти'),
        ),
      ],
    );
  }
}
