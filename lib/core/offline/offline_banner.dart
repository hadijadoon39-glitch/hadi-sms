import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../constants/app_colors.dart';
import 'connectivity_service.dart';
import 'offline_store.dart';

/// Thin status bar shown under the app bar while offline, or while
/// offline changes are still waiting to sync.
class OfflineBanner extends ConsumerWidget {
  const OfflineBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final online = ref.watch(connectivityProvider).valueOrNull ?? true;
    final listenable = OfflineStore.outboxListenable;

    if (listenable == null) {
      return online ? const SizedBox.shrink() : _bar(online, 0);
    }

    return ValueListenableBuilder<Box<String>>(
      valueListenable: listenable,
      builder: (context, box, _) {
        final pending = box.length;
        if (online && pending == 0) return const SizedBox.shrink();
        return _bar(online, pending);
      },
    );
  }

  Widget _bar(bool online, int pending) {
    final String text;
    if (!online) {
      text = pending > 0
          ? 'Offline — $pending change(s) will sync when connection returns'
          : 'Offline — changes will sync when connection returns';
    } else {
      text = 'Syncing $pending offline change(s)…';
    }

    return Container(
      width: double.infinity,
      color: AppColors.warning,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            online ? Icons.sync_rounded : Icons.cloud_off_rounded,
            size: 15,
            color: Colors.white,
          ),
          const SizedBox(width: 7),
          Flexible(
            child: Text(
              text,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
