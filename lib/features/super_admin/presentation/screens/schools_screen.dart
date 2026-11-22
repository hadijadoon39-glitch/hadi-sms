import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../shared/widgets/record_module_screen.dart';

final schoolsModuleConfig = RecordModuleConfig(
  table: 'schools',
  title: 'Schools (Tenants)',
  subtitle: 'Every school on the platform — data stays isolated per school.',
  icon: Icons.apartment_rounded,
  titleColumn: 'school_name',
  subtitleColumns: const ['city', 'plan'],
  status: const RecordStatus(
    column: 'status',
    colors: {
      'active': AppColors.success,
      'trial': AppColors.warning,
      'suspended': AppColors.error,
    },
  ),
  fields: const [
    RecordField(column: 'school_name', label: 'School name', required: true),
    RecordField(column: 'city', label: 'City', required: true),
    RecordField(column: 'phone', label: 'Phone'),
    RecordField(column: 'email', label: 'Email'),
    RecordField(
      column: 'plan',
      label: 'Plan',
      type: RecordFieldType.select,
      options: ['Basic', 'Standard', 'Premium'],
    ),
    RecordField(
      column: 'status',
      label: 'Status',
      type: RecordFieldType.select,
      options: ['active', 'trial', 'suspended'],
    ),
  ],
  metrics: [
    RecordMetric(
      label: 'Schools',
      icon: Icons.apartment_rounded,
      color: AppColors.primary,
      value: (rows) => rows.length.toString(),
    ),
    RecordMetric(
      label: 'Active',
      icon: Icons.check_circle_outline_rounded,
      color: AppColors.success,
      value: (rows) =>
          rows.where((row) => row['status'] == 'active').length.toString(),
    ),
    RecordMetric(
      label: 'On Trial',
      icon: Icons.hourglass_empty_rounded,
      color: AppColors.warning,
      value: (rows) =>
          rows.where((row) => row['status'] == 'trial').length.toString(),
    ),
  ],
);

class SchoolsScreen extends StatelessWidget {
  const SchoolsScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      RecordModuleScreen(config: schoolsModuleConfig);
}
