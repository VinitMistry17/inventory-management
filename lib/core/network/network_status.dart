import 'package:connectivity_plus/connectivity_plus.dart';

/// Fast, best-effort connectivity check used to avoid blocking cached screens
/// on HTTP calls when the device is clearly offline. API calls still handle
/// failures themselves because a connected network may not reach the server.
class NetworkStatus {
  final Connectivity _connectivity;

  NetworkStatus([Connectivity? connectivity])
    : _connectivity = connectivity ?? Connectivity();

  Future<bool> get isOnline async {
    try {
      final results = await _connectivity.checkConnectivity();
      return results.any((result) => result != ConnectivityResult.none);
    } catch (_) {
      return false;
    }
  }

  Stream<bool> get onStatusChanged => _connectivity.onConnectivityChanged
      .map(
        (results) => results.any((result) => result != ConnectivityResult.none),
      )
      .distinct();
}
