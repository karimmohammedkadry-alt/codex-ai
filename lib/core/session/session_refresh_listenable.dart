import 'dart:async';
import 'package:flutter/foundation.dart';

class SessionRefreshListenable extends ChangeNotifier {
  SessionRefreshListenable(Stream<Object?> stream) { _subscription = stream.listen((_) => notifyListeners()); }
  late final StreamSubscription<Object?> _subscription;
  @override
  void dispose() { _subscription.cancel(); super.dispose(); }
}
