import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/profile.dart';
import '../state/app_state.dart';
import 'attendance/attendance_screen.dart';
import 'shifts/shifts_screen.dart';
import 'reports/reports_screen.dart';
import 'profile/profile_screen.dart';
import 'team/team_screen.dart';
import 'auth/face_circle_capture.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final profile = state.profile;

    // Если эталонное селфи ещё не сделано — требуем его сразу.
    if (profile != null && !profile.hasFace) {
      return const _RequireFaceScreen();
    }

    final role = profile?.role ?? UserRole.employee;
    final isManager = role.isStaff;
    final isDirector = role == UserRole.director;

    final pages = <Widget>[
      const ShiftsScreen(),
      const ReportsScreen(),
      if (isManager) const AttendanceScreen(),
      if (isDirector) const TeamScreen(),
      const ProfileScreen(),
    ];
    final titles = <String>[
      'Смена',
      'Отчёты',
      if (isManager) 'Кто на объекте',
      if (isDirector) 'Команда',
      'Профиль',
    ];
    final index = _index.clamp(0, pages.length - 1);

    return Scaffold(
      appBar: AppBar(
        title: Text(titles[index]),
        actions: [
          IconButton(
            tooltip: 'Выйти',
            icon: const Icon(Icons.logout),
            onPressed: () => context.read<AppState>().signOut(),
          ),
        ],
      ),
      body: IndexedStack(index: index, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: [
          const NavigationDestination(
              icon: Icon(Icons.camera_alt_outlined),
              selectedIcon: Icon(Icons.camera_alt),
              label: 'Смена'),
          const NavigationDestination(
              icon: Icon(Icons.assessment_outlined),
              selectedIcon: Icon(Icons.assessment),
              label: 'Отчёты'),
          if (isManager)
            const NavigationDestination(
                icon: Icon(Icons.groups_outlined),
                selectedIcon: Icon(Icons.groups),
                label: 'Явка'),
          if (isDirector)
            const NavigationDestination(
                icon: Icon(Icons.badge_outlined),
                selectedIcon: Icon(Icons.badge),
                label: 'Команда'),
          const NavigationDestination(
              icon: Icon(Icons.person_outline),
              selectedIcon: Icon(Icons.person),
              label: 'Профиль'),
        ],
      ),
    );
  }
}

/// Экран принудительного создания селфи-эталона для входа в систему.
class _RequireFaceScreen extends StatefulWidget {
  const _RequireFaceScreen();

  @override
  State<_RequireFaceScreen> createState() => _RequireFaceScreenState();
}

class _RequireFaceScreenState extends State<_RequireFaceScreen> {
  bool _busy = false;
  String? _error;

  Future<void> _save(Uint8List bytes) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final err = await context.read<AppState>().saveFace(bytes);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = err;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.face, size: 56, color: theme.colorScheme.primary),
                  const SizedBox(height: 8),
                  Text('Сделайте селфи',
                      style: theme.textTheme.headlineSmall
                          ?.copyWith(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 4),
                  const Text(
                      'Оно будет эталоном для сверки при отметке на объекте.',
                      textAlign: TextAlign.center),
                  const SizedBox(height: 20),
                  if (_busy)
                    const Padding(
                      padding: EdgeInsets.all(24),
                      child: CircularProgressIndicator(),
                    )
                  else
                    FaceCircleCapture(onCaptured: _save),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(_error!,
                        style: TextStyle(color: theme.colorScheme.error)),
                  ],
                  const SizedBox(height: 12),
                  TextButton(
                    onPressed: () => context.read<AppState>().signOut(),
                    child: const Text('Выйти'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
