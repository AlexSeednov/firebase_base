import 'dart:async';

import 'package:firebase_base/core/service/firebase_messaging_service.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_test/flutter_test.dart';

///
void main() {
  late _Messaging api;
  late FirebaseMessagingService service;

  setUp(() {
    api = _Messaging();
    service = FirebaseMessagingService();
  });

  tearDown(() async {
    await service.dispose();
    await api.dispose();
  });

  test('notifies once when the first token arrives after startup', () async {
    final changes = <String>[];
    service.onTokenChanged = changes.add;
    api.pending = Completer<String?>();
    final ready = service.prepareDeviceToken(
      api,
      requiresApns: false,
      notifyInitial: true,
    );
    expect(service.token, isEmpty);
    api.pending!.complete('initial');
    await ready;
    api.refresh
      ..add('initial')
      ..add('rotated');
    expect(changes, ['initial', 'rotated']);
  });

  test('ignores a token received after disposal', () async {
    api.pending = Completer<String?>();
    final ready = service.prepareDeviceToken(
      api,
      requiresApns: false,
      notifyInitial: true,
    );
    await service.dispose();
    api.pending!.complete('late');
    await ready;
    expect(service.token, isEmpty);
  });

  testWidgets('waits for APNs before requesting an FCM token', (tester) async {
    final ready = service.prepareDeviceToken(api, requiresApns: true);
    await tester.pump();
    expect(api.reads, 0);
    api.apns = 'available';
    await tester.pump(const Duration(seconds: 1));
    await ready;
    expect(api.reads, 1);
    expect(service.token, 'initial');
    expect(service.apnsToken, 'available');
  });

  testWidgets('handles registration after startup without polling', (
    tester,
  ) async {
    final changes = <String>[];
    service.onTokenChanged = changes.add;
    final ready = service.prepareDeviceToken(api, requiresApns: true);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await ready;
    expect(api.reads, 0);
    expect(service.token, isEmpty);
    api.refresh
      ..add('late')
      ..add('late')
      ..add('rotated');
    await tester.pump();
    expect(changes, ['late', 'rotated']);
    expect(service.token, 'rotated');
  });

  test(
    'a refresh during the initial read wins, without APNs on Android',
    () async {
      api.pending = Completer<String?>();
      final ready = service.prepareDeviceToken(api, requiresApns: false);
      expect(api.reads, 1);
      api.refresh.add('updated');
      api.pending!.complete('old');
      await ready;
      expect(service.token, 'updated');
      expect(api.apnsReads, 0);
    },
  );
}

/// Only the platform API used during token registration.
final class _Messaging extends Fake implements FirebaseMessaging {
  ///
  final refresh = StreamController<String>.broadcast(sync: true);

  ///
  Future<void> dispose() => refresh.close();

  ///
  String? apns;

  ///
  Completer<String?>? pending;

  ///
  int reads = 0;

  ///
  int apnsReads = 0;

  ///
  @override
  Stream<String> get onTokenRefresh => refresh.stream;

  ///
  @override
  Future<String?> getAPNSToken() async {
    apnsReads++;
    return apns;
  }

  ///
  @override
  Future<String?> getToken({
    String? vapidKey,
    String? serviceWorkerScriptPath,
  }) {
    reads++;
    return pending?.future ?? Future.value('initial');
  }
}
