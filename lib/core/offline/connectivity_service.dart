import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Simple online/offline detection based on the device's network state.
class ConnectivityService {
  ConnectivityService._();

  static final Connectivity _connectivity = Connectivity();

  static bool _isOnline(List<ConnectivityResult> results) =>
      results.any((r) => r != ConnectivityResult.none);

  static Future<bool> isOnline() async {
    try {
      return _isOnline(await _connectivity.checkConnectivity());
    } catch (_) {
      return true;
    }
  }

  static Stream<bool> get onlineStream async* {
    yield await isOnline();
    yield* _connectivity.onConnectivityChanged.map(_isOnline).distinct();
  }
}

final connectivityProvider = StreamProvider<bool>((ref) {
  return ConnectivityService.onlineStream;
});
