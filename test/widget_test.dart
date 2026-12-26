import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:numbers_round/ads.dart';
import 'package:numbers_round/app_config.dart';
import 'package:numbers_round/board.dart';
import 'package:numbers_round/main.dart';
import 'package:numbers_round/progress.dart';
import 'package:numbers_round/reminders.dart';
import 'package:numbers_round/seasons.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

void main() {
  // Falling petals never settle; keep backgrounds still in tests.
  // Tests cover every feature, so switch them all on (the app ships with
  // ad features off for now).
  setUp(() {
    AppConfig.showAdBanner = true;
    AppConfig.showShareToUnlock = true;
    AppConfig.showWatchAdToUnlock = true;
    AppConfig.showRemoveAdsPurchase = true;
  });

  setUpAll(() {
    SeasonBackground.animationsEnabled = false;
    rewardedAds = _InstantAd();
    reminders = MemoryReminders();
  });

  test('movesFor previews every distinct legal result', () {
    expect(movesFor(75, 25).map((m) => m.result), [100, 50, 1875, 3]);
    expect(movesFor(25, 75).map((m) => m.result), [100, 50, 1875, 3]);
    expect(movesFor(7, 3).map((m) => m.result), [10, 4, 21]);
    expect(movesFor(2, 2).map((m) => m.result), [4, 1]);
  });

  testWidgets('home is the level path: lesson 1 open, lesson 2 locked',
      (tester) async {
    await tester.pumpWidget(MyApp(progress: Progress.memory()));
    await tester.pump();

    expect(find.text('Meet the Giants'), findsOneWidget);
    expect(find.text('How many large numbers?'), findsNothing);

    // A locked level does nothing when tapped.
    await tester.tap(find.byKey(const ValueKey('level-0-1')),
        warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('hint')), findsNothing);
  });

  testWidgets('tutorial lesson: tip shown, exact answer wins',
      (tester) async {
    await tester.pumpWidget(MyApp(progress: Progress.memory()));
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('level-0-0')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('hint')), findsOneWidget);
    expect(find.text('Unit 1 · How to play'), findsOneWidget);

    // 25 × 4 = 100. Bubbles for 25 and 4: 29, 21, 100 (25 ÷ 4 isn't whole).
    await tester.tap(find.byKey(const ValueKey('tile-0')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('tile-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('choice-2')));
    await tester.pumpAndSettle();

    expect(find.text('Exact! 🎯'), findsOneWidget);
    expect(find.byKey(const ValueKey('continue')), findsOneWidget);
  });

  testWidgets('a miss shows the gap, hides the best answer until revealed', (tester) async {
    await tester.pumpWidget(MyApp(progress: Progress.memory()));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('level-0-0')));
    await tester.pumpAndSettle();

    // Submit straight away: closest is 25, 75 away from 100.
    await tapKey(tester, 'submit');
    expect(find.byKey(const ValueKey('retry')), findsOneWidget);
    expect(find.byKey(const ValueKey('gap')), findsOneWidget);
    expect(find.text('The best answer gets 75 closer to 100 than yours.'),
        findsOneWidget);
    // The best answer sits beside yours, locked, until revealed.
    expect(find.byKey(const ValueKey('best-locked')), findsOneWidget);
    expect(find.text('25 × 4 = 100'), findsNothing);

    // Unlock the answer by sharing with a friend or watching an ad.
    expect(find.byKey(const ValueKey('share-reveal')), findsOneWidget);
    expect(find.byKey(const ValueKey('ad-reveal')), findsOneWidget);

    await tapKey(tester, 'ad-reveal');
    expect(find.byKey(const ValueKey('side-by-side')), findsOneWidget);
    expect(find.text('25 × 4 = 100'), findsOneWidget);
    expect(find.text('Try it yourself'), findsOneWidget);
  });

  testWidgets('Jump here starts the placement test', (tester) async {
    await tester.pumpWidget(MyApp(progress: Progress.memory()));
    await tester.pump();
    await tester.scrollUntilVisible(
        find.byKey(const ValueKey('jump-2')), 300);
    await tester.tap(find.byKey(const ValueKey('jump-2')));
    await tester.pumpAndSettle();
    expect(find.text('Jump to Unit 2'), findsOneWidget);
  });

  testWidgets('re-entering a level resumes at the next unsolved puzzle',
      (tester) async {
    final progress = Progress.memory();
    await progress.savePartial(0, 0, [true]); // tutorial puzzle 1 solved
    await tester.pumpWidget(MyApp(progress: progress));
    await tester.pump();
    expect(find.text('1/3'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('level-0-0')));
    await tester.pumpAndSettle();
    // Puzzle 2 of the tutorial: make 106.
    expect(find.text('106'), findsOneWidget);
  });
  testWidgets('paying unlocks this answer and every future one',
      (tester) async {
    final progress = Progress.memory();
    await tester.pumpWidget(MyApp(progress: progress));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('level-0-0')));
    await tester.pumpAndSettle();
    await tapKey(tester, 'submit');

    // Three ways to unlock: share, watch an ad, or pay once.
    expect(find.byKey(const ValueKey('share-reveal')), findsOneWidget);
    expect(find.byKey(const ValueKey('ad-reveal')), findsOneWidget);
    expect(find.byKey(const ValueKey('pay-reveal')), findsOneWidget);

    await tapKey(tester, 'pay-reveal');
    // Apple requires a way to restore an earlier purchase.
    expect(find.byKey(const ValueKey('purchase-restore')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('purchase-confirm')));
    await tester.pumpAndSettle();

    expect(progress.answersUnlocked, isTrue);
    expect(find.text('25 × 4 = 100'), findsOneWidget);
  });

  testWidgets('after paying, answers open with one tap', (tester) async {
    await tester
        .pumpWidget(MyApp(progress: Progress.memory(answersUnlocked: true)));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('level-0-0')));
    await tester.pumpAndSettle();
    await tapKey(tester, 'submit');

    expect(find.byKey(const ValueKey('share-reveal')), findsNothing);
    await tapKey(tester, 'reveal');
    expect(find.text('25 × 4 = 100'), findsOneWidget);
    // Paying also removes the banner ad.
    expect(find.byKey(const ValueKey('ad-banner')), findsNothing);
  });

  testWidgets('Retry after a win replays the same puzzle, star kept',
      (tester) async {
    final progress = Progress.memory();
    await tester.pumpWidget(MyApp(progress: progress));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('level-0-0')));
    await tester.pumpAndSettle();

    // Win puzzle 1 exactly: 25 × 4 = 100.
    await tester.tap(find.byKey(const ValueKey('tile-0')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('tile-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('choice-2')));
    await tester.pumpAndSettle();
    expect(find.text('Exact! 🎯'), findsOneWidget);

    // Retry: same puzzle (target 100) again.
    await tapKey(tester, 'retry-won');
    expect(find.byKey(const ValueKey('submit')), findsOneWidget);
    expect(find.text('100'), findsWidgets);

    // A worse replay doesn't cost the earlier win.
    await tapKey(tester, 'submit');
    expect(find.byKey(const ValueKey('continue-kept')), findsOneWidget);
    await tapKey(tester, 'continue-kept');
    // On to puzzle 2 (target 106), with puzzle 1 still remembered.
    expect(find.text('106'), findsOneWidget);
    expect(progress.partialFor(0, 0), [true]);
  });

  testWidgets('config can switch off the banner and unlock options',
      (tester) async {
    AppConfig.showAdBanner = false;
    AppConfig.showWatchAdToUnlock = false;
    AppConfig.showRemoveAdsPurchase = false;
    addTearDown(() {
      AppConfig.showAdBanner = true;
      AppConfig.showWatchAdToUnlock = true;
      AppConfig.showRemoveAdsPurchase = true;
      AppConfig.showShareToUnlock = true;
    });
    await tester.pumpWidget(MyApp(progress: Progress.memory()));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('level-0-0')));
    await tester.pumpAndSettle();
    await tapKey(tester, 'submit');

    expect(find.byKey(const ValueKey('ad-banner')), findsNothing);
    expect(find.byKey(const ValueKey('share-reveal')), findsOneWidget);
    expect(find.byKey(const ValueKey('ad-reveal')), findsNothing);
    expect(find.byKey(const ValueKey('pay-reveal')), findsNothing);

    // With every unlock option off, the answer opens with one tap.
    AppConfig.showShareToUnlock = false;
    await tapKey(tester, 'retry');
    await tapKey(tester, 'submit');
    expect(find.byKey(const ValueKey('share-reveal')), findsNothing);
    await tapKey(tester, 'reveal');
    expect(find.text('25 × 4 = 100'), findsOneWidget);
  });

  testWidgets('banner ad appears only after finishing a puzzle',
      (tester) async {
    await tester.pumpWidget(MyApp(progress: Progress.memory()));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('level-0-0')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('ad-banner')), findsNothing);

    await tapKey(tester, 'submit');
    expect(find.byKey(const ValueKey('ad-banner')), findsOneWidget);

    await tapKey(tester, 'retry');
    expect(find.byKey(const ValueKey('ad-banner')), findsNothing);
  });

  testWidgets('weekly reminder can be set from the menu', (tester) async {
    final fake = MemoryReminders();
    reminders = fake;
    addTearDown(() => reminders = MemoryReminders());
    await tester.pumpWidget(MyApp(progress: Progress.memory()));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('menu')));
    await tester.pumpAndSettle();
    expect(find.text('Weekly reminder: Off'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('menu-reminder')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('reminder-day-7')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('reminder-save')));
    await tester.pumpAndSettle();

    expect(fake.settings.enabled, isTrue);
    expect(fake.settings.weekday, DateTime.sunday);
    expect(find.textContaining('See you every Sun'), findsOneWidget);
  });

  test('reminder fires on the next chosen weekday and time', () {
    tzdata.initializeTimeZones();
    final utc = tz.getLocation('UTC');
    // Wednesday 2026-12-09, 12:00.
    final now = tz.TZDateTime(utc, 2026, 12, 9, 12);
    const sat10 = ReminderSettings(enabled: true);
    expect(nextOccurrence(sat10, now), tz.TZDateTime(utc, 2026, 12, 12, 10));
    // Same day, time already passed: a week later.
    const wed9 = ReminderSettings(enabled: true, weekday: 3, hour: 9);
    expect(nextOccurrence(wed9, now), tz.TZDateTime(utc, 2026, 12, 16, 9));
    // Same day, later time: today.
    const wed18 = ReminderSettings(enabled: true, weekday: 3, hour: 18);
    expect(nextOccurrence(wed18, now), tz.TZDateTime(utc, 2026, 12, 9, 18));
  });
}

/// Finishes "watching" immediately, so tests don't wait for an ad.
class _InstantAd implements RewardedAdService {
  @override
  Future<bool> show(BuildContext context) async => true;
}

/// Scrolls a widget into view (as a player would), then taps it. The test
/// screen is only 800×600, so lower buttons start off-screen.
Future<void> tapKey(WidgetTester tester, String key) async {
  final target = find.byKey(ValueKey(key));
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}
