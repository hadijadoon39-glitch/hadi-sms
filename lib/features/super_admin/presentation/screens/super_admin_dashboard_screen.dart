import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/demo/demo_mode.dart';
import '../../../../core/widgets/main_wrapper.dart';

class SuperAdminDashboardScreen extends StatelessWidget {
  const SuperAdminDashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final schools = DemoMode.enabled ? DemoStore.rows('schools') : const [];
    final active = schools.where((s) => s['status'] == 'active').length;
    final trial = schools.where((s) => s['status'] == 'trial').length;

    return MainWrapper(
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            'Super Admin',
            style: Theme.of(context)
                .textTheme
                .headlineSmall
                ?.copyWith(fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 4),
          Text(
            'Platform control — all schools (tenants) on HADI SMS.',
            style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 20),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              _StatCard(
                  label: 'Total Schools',
                  value: '${schools.length}',
                  icon: Icons.apartment_rounded),
              _StatCard(
                  label: 'Active',
                  value: '$active',
                  icon: Icons.check_circle_outline_rounded),
              _StatCard(
                  label: 'On Trial',
                  value: '$trial',
                  icon: Icons.hourglass_empty_rounded),
            ],
          ),
          const SizedBox(height: 20),
          Card(
            child: ListTile(
              leading: const Icon(Icons.apartment_rounded),
              title: const Text('Schools (Tenants)'),
              subtitle: const Text('Add, edit, activate or suspend schools'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => context.push('/schools'),
            ),
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.dashboard_rounded),
              title: const Text('School Dashboard'),
              subtitle: const Text('Open the school admin dashboard'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => context.push('/dashboard'),
            ),
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.settings_rounded),
              title: const Text('Platform Settings'),
              subtitle: const Text('System settings and school profile'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => context.push('/settings'),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;

  const _StatCard({required this.label, required this.value, required this.icon});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 160,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 22),
              const SizedBox(height: 10),
              Text(value,
                  style: const TextStyle(
                      fontSize: 24, fontWeight: FontWeight.w900)),
              Text(label,
                  style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      fontSize: 12)),
            ],
          ),
        ),
      ),
    );
  }
}
