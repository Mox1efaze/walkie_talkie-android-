import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';

class NetworkService extends ChangeNotifier {
  final Connectivity _connectivity = Connectivity();
  StreamSubscription<List<ConnectivityResult>>? _subscription;
  bool _isConnected = true;
  bool _wasDisconnected = false;

  bool get isConnected => _isConnected;
  bool get wasDisconnected => _wasDisconnected;

  VoidCallback? onNetworkRestored;

  NetworkService() {
    _init();
  }

  void _init() {
    _checkConnectivity();
    _subscription = _connectivity.onConnectivityChanged.listen((results) {
      final connected =
          results.any((r) => r != ConnectivityResult.none);
      if (connected && !_isConnected) {
        _wasDisconnected = true;
        _isConnected = true;
        notifyListeners();
        onNetworkRestored?.call();
        // Reset flag after a short delay so UI can show toast
        Future.delayed(const Duration(seconds: 2), () {
          _wasDisconnected = false;
          notifyListeners();
        });
      } else if (!connected && _isConnected) {
        _isConnected = false;
        notifyListeners();
      }
    });
  }

  Future<void> _checkConnectivity() async {
    final results = await _connectivity.checkConnectivity();
    _isConnected = results.any((r) => r != ConnectivityResult.none);
    notifyListeners();
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}
