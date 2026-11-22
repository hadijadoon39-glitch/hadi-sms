import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/demo/demo_mode.dart';
import '../../../../core/widgets/main_wrapper.dart';

class StudentDashboardScreen extends StatelessWidget {
  const StudentDashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final name = DemoMode.enabled ? DemoMode.userName : 'Student';

    return MainWrapper(
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            'Welcome, $name',
            style: Theme.of(context)
                .textTheme
                .headlineSmall
                ?.copyWith(fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 4),
          Text(
            'Your classes, homework, results and notices — all in one place.',
            style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 20),
          const Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              _StatCard(label: 'Attendance', value: '96%', icon: Icons.fact_check_rounded),
              _StatCard(label: 'Class Position', value: '3rd', icon: Icons.emoji_events_rounded),
              _StatCard(label: 'Pending Homework', value: '2', icon: Icons.menu_book_rounded),
            ],
          ),
          const SizedBox(height: 20),
          const _LinkTile(
            icon: Icons.calendar_month_rounded,
            title: 'Timetable & Classes',
            subtitle: 'Your class schedule and subjects',
            route: '/academic',
          ),
          const _LinkTile(
            icon: Icons.menu_book_rounded,
            title: 'Homework',
            subtitle: 'Daily homework and submissions',
            route: '/homework',
          ),
          const _LinkTile(
            icon: Icons.assignment_rounded,
            title: 'Assignments',
            subtitle: 'Class assignments and deadlines',
            route: '/assignment',
          ),
          const _LinkTile(
            icon: Icons.grade_rounded,
            title: 'My Results',
            subtitle: 'Exam results and report card',
            route: '/result',
          ),
          const _LinkTile(
            icon: Icons.fact_check_rounded,
            title: 'My Attendance',
            subtitle: 'Present, absent and leave record',
            route: '/attendance',
          ),
          const _LinkTile(
            icon: Icons.campaign_rounded,
            title: 'Notices',
            subtitle: 'School announcements and messages',
            route: '/communication',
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

class _LinkTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final String route;

  const _LinkTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.route,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        leading: Icon(icon),
        title: Text(title),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: () => context.push(route),
      ),
    );
  }
}
