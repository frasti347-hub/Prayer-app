import 'package:flutter/foundation.dart';

import '../services/social_blocker_repository.dart';

class SocialBlockerController extends ChangeNotifier {
  SocialBlockerController({SocialBlockerRepository? repository})
    : repository = repository ?? SocialBlockerRepository();
  final SocialBlockerRepository repository;
  SocialBlockerStatus? status;
  String? error;
  bool busy = false;
  bool _disposed = false;
  int _generation = 0;

  Future<void> refresh() async {
    final generation = ++_generation;
    try {
      final value = await repository.read();
      if (_disposed || generation != _generation) return;
      status = value;
      error = null;
    } catch (_) {
      if (_disposed || generation != _generation) return;
      error = 'Could not check the blocker. Please retry.';
    }
    notifyListeners();
  }

  Future<void> update(Future<void> Function() action) async {
    if (busy || _disposed) return;
    busy = true;
    error = null;
    notifyListeners();
    try {
      await action();
      await refresh();
    } catch (_) {
      if (!_disposed) error = 'Could not update the blocker. Please retry.';
    } finally {
      if (!_disposed) {
        busy = false;
        notifyListeners();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
