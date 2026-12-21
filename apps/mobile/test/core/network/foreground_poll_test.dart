import 'package:atlas_mobile/core/network/foreground_poll.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_test/flutter_test.dart';

/// The reads that follow work the server finishes in the background: growing
/// waits while the app is in front, none while it is not.
void main() {
  late List<Duration> reads;
  late Duration now;
  late ForegroundPoll poll;
  late bool again;

  setUp(() {
    reads = [];
    now = Duration.zero;
    again = true;
  });

  ForegroundPoll start(WidgetTester tester) {
    poll = ForegroundPoll(
      first: const Duration(seconds: 1),
      last: const Duration(seconds: 4),
      read: () {
        reads.add(now);
        again ? poll.next() : poll.stop();
      },
    );
    return poll;
  }

  Future<void> pass(WidgetTester tester, Duration d) async {
    now += d;
    await tester.pump(d);
  }

  void lifecycle(WidgetTester tester, List<AppLifecycleState> states) {
    for (final s in states) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
  }

  const away = [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused];
  const back = [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed];

  testWidgets('waits 1, 2, 4, 4 s; stop ends the reads', (tester) async {
    start(tester).next();
    for (var i = 0; i < 11; i++) {
      await pass(tester, const Duration(seconds: 1));
    }
    expect(reads, const [Duration(seconds: 1), Duration(seconds: 3), Duration(seconds: 7), Duration(seconds: 11)]);
    again = false;
    await pass(tester, const Duration(seconds: 4));
    await pass(tester, const Duration(minutes: 1));
    expect(reads, hasLength(5));
    poll.stop(); // the timer check runs before tear-downs
  });

  testWidgets('not in front: no reads; back: one at once, then from the first wait', (tester) async {
    addTearDown(() => lifecycle(tester, back));
    start(tester).next();
    await pass(tester, const Duration(seconds: 1));
    await pass(tester, const Duration(seconds: 2));
    expect(reads, hasLength(2));
    lifecycle(tester, away);
    await pass(tester, const Duration(hours: 1));
    expect(reads, hasLength(2));
    lifecycle(tester, back);
    expect(reads, hasLength(3));
    await pass(tester, const Duration(seconds: 1));
    expect(reads, hasLength(4), reason: 'the waits start again from the first');
    poll.stop(); // the timer check runs before tear-downs
  });

  testWidgets('started while not in front: the first read waits for the return', (tester) async {
    addTearDown(() => lifecycle(tester, back));
    lifecycle(tester, away);
    start(tester).next();
    await pass(tester, const Duration(minutes: 5));
    expect(reads, isEmpty);
    lifecycle(tester, back);
    expect(reads, hasLength(1));
    poll.stop(); // the timer check runs before tear-downs
  });

  testWidgets('back in front with no read due: nothing extra; after stop, a return reads nothing', (tester) async {
    addTearDown(() => lifecycle(tester, back));
    start(tester).next();
    lifecycle(tester, [AppLifecycleState.inactive]);
    lifecycle(tester, [AppLifecycleState.resumed]);
    expect(reads, isEmpty, reason: 'inactive (a dialog over the app) is still in front');
    await pass(tester, const Duration(seconds: 1));
    expect(reads, hasLength(1));
    poll.stop();
    lifecycle(tester, away);
    lifecycle(tester, back);
    await pass(tester, const Duration(minutes: 1));
    expect(reads, hasLength(1));
    poll.stop(); // the timer check runs before tear-downs
  });

  testWidgets('a read still running when the app leaves: the next waits for the return, then one read', (tester) async {
    addTearDown(() => lifecycle(tester, back));
    // A read that ends later (an answer on the way), as the controllers' are.
    var running = 0;
    late void Function() finish;
    poll = ForegroundPoll(
      first: const Duration(seconds: 1),
      last: const Duration(seconds: 4),
      read: () {
        running++;
        reads.add(now);
        finish = () {
          running--;
          poll.next();
        };
      },
    )..next();
    await pass(tester, const Duration(seconds: 1));
    expect(running, 1);
    lifecycle(tester, away);
    finish();
    await pass(tester, const Duration(minutes: 5));
    expect(reads, hasLength(1), reason: 'nothing read while away');
    lifecycle(tester, back);
    expect(reads, hasLength(2), reason: 'back in front: the read that fell due, once');
    finish();
    await pass(tester, const Duration(seconds: 1));
    expect(reads, hasLength(3), reason: 'then the waits from the first');
    poll.stop(); // the timer check runs before tear-downs
  });

  testWidgets('cancel drops the read that is due; restart begins the waits again', (tester) async {
    start(tester).next();
    await pass(tester, const Duration(seconds: 1));
    await pass(tester, const Duration(seconds: 1));
    poll.cancel();
    await pass(tester, const Duration(seconds: 10));
    expect(reads, hasLength(1));
    poll
      ..restart()
      ..next();
    await pass(tester, const Duration(seconds: 1));
    expect(reads, hasLength(2));
    poll.stop(); // the timer check runs before tear-downs
  });
}
