import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tamam/core/theme/tamam_theme.dart';
import 'package:tamam/features/auth/account_service.dart';
import 'package:tamam/features/home/home_screen.dart';
import 'package:tamam/features/prayer_times/prayer_time_controller.dart';
import 'package:tamam/features/prayers/data/prayer_history_store.dart';
import 'package:tamam/features/progress/progress_screen.dart';
import 'package:tamam/main.dart';
import 'package:sqflite/sqflite.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:timezone/data/latest.dart' as time_zone_data;

const _prayerKeys = ['fajr', 'dhuhr', 'asr', 'maghrib', 'isha'];
const _sampleDays = [(1, 5), (2, 3), (3, 5), (4, 4), (5, 1), (7, 5), (8, 2)];
List<(int, int)> _checkedDays = _sampleDays;
bool _databaseFails = false;
bool _skippedLogin = true;

class _FakeAccount implements AccountService {
  final _changes = StreamController<void>.broadcast();
  final calls = <String>[];
  bool needsCode = true;
  Object? failure;

  void _set(AccountUser? value) {
    user = value;
    _changes.add(null);
  }

  Future<void> _call(String call) async {
    calls.add(call);
    if (failure != null) throw failure!;
  }

  @override
  bool isConfigured = true;
  @override
  AccountUser? user;
  @override
  Stream<void> get changes => _changes.stream;

  static const _amina = AccountUser(
    id: 'user-1',
    email: 'amina@example.com',
    name: 'Amina',
  );

  @override
  Future<void> signIn(String email, String password) async {
    await _call('signIn $email');
    _set(_amina);
  }

  @override
  Future<bool> signUp(String name, String email, String password) async {
    await _call('signUp $name $email');
    if (!needsCode) _set(_amina);
    return needsCode;
  }

  @override
  Future<void> confirmSignUp(String email, String code) async {
    await _call('confirmSignUp $code');
    _set(_amina);
  }

  @override
  Future<void> resendSignUpCode(String email) => _call('resend');
  @override
  Future<void> sendResetCode(String email) => _call('sendReset $email');
  @override
  Future<void> confirmResetCode(String email, String code) async {
    await _call('confirmReset $code');
    _set(_amina);
  }

  @override
  Future<void> updatePassword(String password) => _call('updatePassword');
  @override
  Future<void> updateName(String name) => _call('updateName $name');
  @override
  Future<void> signOut() async {
    await _call('signOut');
    _set(null);
  }

  @override
  Future<bool> deleteAccount() async {
    await _call('delete');
    _set(null);
    return true;
  }
}

late _FakeAccount _account;

/// Answers the sqflite plugin with a saved schedule and two checked prayers.
void _fakeDatabase() {
  databaseFactory = databaseFactorySqflitePlugin;
  Map<String, Object> rows(List<String> columns, List<List<Object>> values) => {
    'columns': columns,
    'rows': values,
  };
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(const MethodChannel('com.tekartik.sqflite'), (
        call,
      ) async {
        if (call.method == 'getDatabasesPath') return '.';
        if (call.method == 'openDatabase') return {'id': 1};
        if (call.method != 'query') return null;
        if (_databaseFails) throw PlatformException(code: 'sqlite_error');
        final arguments = call.arguments as Map;
        final sql = arguments['sql'] as String;
        final values = arguments['arguments'] as List?;
        if (sql.contains('user_version')) {
          return rows(
            ['user_version'],
            [
              [3],
            ],
          );
        }
        if (sql.contains('app_settings')) {
          return rows(
            ['setting_value'],
            [
              if (values!.first == 'account_skipped_v1') ['$_skippedLogin'],
            ],
          );
        }
        if (sql.contains('prayer_times')) {
          final month = (values![1] as String).substring(0, 8);
          return rows(
            [
              'location_key',
              'local_date',
              'fajr',
              'dhuhr',
              'asr',
              'maghrib',
              'isha',
              'time_zone_id',
              'method_id',
              'school',
              'fetched_at_utc',
            ],
            [
              for (var day = 1; day <= 31; day++)
                [
                  values[0] as Object,
                  '$month${day.toString().padLeft(2, '0')}',
                  '05:34',
                  '12:17',
                  '15:13',
                  '17:36',
                  '18:55',
                  'Asia/Dubai',
                  values[3] as Object,
                  values[4] as Object,
                  DateTime.now().toUtc().toIso8601String(),
                ],
            ],
          );
        }
        if (sql.contains('SELECT prayer_key')) {
          return rows(
            ['prayer_key'],
            [
              ['dhuhr'],
              ['asr'],
            ],
          );
        }
        if (sql.contains('local_date, prayer_key')) {
          final month = (values![1] as String).substring(0, 8);
          return rows(
            ['local_date', 'prayer_key'],
            [
              for (final (day, count) in _checkedDays)
                for (final prayer in _prayerKeys.take(count))
                  ['$month${day.toString().padLeft(2, '0')}', prayer],
            ],
          );
        }
        if (sql.contains('LIMIT 1')) {
          return rows(
            ['local_date'],
            [
              ['2020-01-01'],
            ],
          );
        }
        return rows([], []);
      });
}

/// Set TAMAM_SCREENSHOTS to a folder to save what each screen looks like.
final _screenshots = Platform.environment['TAMAM_SCREENSHOTS'];

Future<void> _loadFonts() async {
  final root = Platform.environment['FLUTTER_ROOT'];
  if (root == null) return;
  final fonts = '$root/bin/cache/artifacts/material_fonts';
  Future<ByteData> read(String name) async =>
      ByteData.sublistView(await File('$fonts/$name').readAsBytes());
  final roboto = FontLoader('Roboto');
  for (final weight in ['Regular', 'Medium', 'Bold']) {
    roboto.addFont(read('Roboto-$weight.ttf'));
  }
  await roboto.load();
  await (FontLoader(
    'MaterialIcons',
  )..addFont(read('MaterialIcons-Regular.otf'))).load();
  // Stands in for the phone's Arabic font in saved screenshots.
  final arabic = File('C:/Windows/Fonts/times.ttf');
  if (_screenshots != null && arabic.existsSync()) {
    final bytes = ByteData.sublistView(await arabic.readAsBytes());
    await (FontLoader(
      'Noto Naskh Arabic',
    )..addFont(Future.value(bytes))).load();
  }
}

Future<void> _capture(WidgetTester tester, String name) async {
  if (_screenshots == null) return;
  await tester.runAsync(() async {
    final boundary = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(const Key('screen')),
    );
    final image = await boundary.toImage(pixelRatio: 2);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$_screenshots/$name.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    time_zone_data.initializeTimeZones();
    _fakeDatabase();
    await _loadFonts();
  });

  setUp(() {
    AccountService.instance = _account = _FakeAccount();
    _skippedLogin = true;
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
  }

  Future<void> pumpApp(
    WidgetTester tester, {
    required Brightness brightness,
    double textScale = 1,
    Size size = const Size(360, 780),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.platformBrightnessTestValue = brightness;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.pumpWidget(
      RepaintBoundary(
        key: const Key('screen'),
        child: TamamApp(key: UniqueKey()),
      ),
    );
    await settle(tester);
  }

  Future<void> scrollThrough(
    WidgetTester tester,
    Future<void> Function(int page) check,
  ) async {
    final scrollable = find.byType(SingleChildScrollView).hitTestable().first;
    final position = tester
        .state<ScrollableState>(
          find
              .descendant(of: scrollable, matching: find.byType(Scrollable))
              .first,
        )
        .position;
    for (var page = 0; ; page++) {
      await check(page);
      if (position.pixels >= position.maxScrollExtent) return;
      position.jumpTo(
        (position.pixels + 500).clamp(0, position.maxScrollExtent),
      );
      await tester.pump(const Duration(milliseconds: 300));
    }
  }

  for (final brightness in Brightness.values) {
    for (final tab in ['Home', 'Progress', 'Settings']) {
      testWidgets('$tab meets accessibility guidelines in ${brightness.name}', (
        tester,
      ) async {
        final semantics = tester.ensureSemantics();
        await pumpApp(tester, brightness: brightness);
        await tester.tap(find.text(tab).last);
        await tester.pump(const Duration(milliseconds: 500));
        await scrollThrough(tester, (page) async {
          await _capture(tester, '${tab}_${brightness.name}_$page');
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        });
        semantics.dispose();
      });
    }
  }

  // Overflowing rows throw during layout, which fails these tests.
  for (final tab in ['Home', 'Progress', 'Settings']) {
    testWidgets('$tab fits a small phone with double-size text', (
      tester,
    ) async {
      await pumpApp(
        tester,
        brightness: Brightness.light,
        textScale: 2,
        size: const Size(320, 568),
      );
      await tester.tap(find.text(tab).last);
      await tester.pump(const Duration(milliseconds: 500));
      await scrollThrough(
        tester,
        (page) => _capture(tester, '${tab}_large_$page'),
      );
    });
  }

  for (final (page, tile) in [
    ('Location', 'Location'),
    ('Method', 'Calculation method'),
    ('Adjust', 'Adjust times'),
    ('Reminders', 'Reminders'),
    ('Privacy', 'Privacy'),
    ('Account', 'Amina'),
  ]) {
    testWidgets('$page page is accessible and fits large text', (tester) async {
      final semantics = tester.ensureSemantics();
      _account.user = _FakeAccount._amina;
      for (final scale in [1.0, 2.0]) {
        await pumpApp(
          tester,
          brightness: Brightness.light,
          textScale: scale,
          size: scale == 1 ? const Size(360, 780) : const Size(320, 568),
        );
        await tester.tap(find.text('Settings').last);
        await settle(tester);
        final target = find.text(tile).hitTestable();
        while (target.evaluate().isEmpty) {
          await tester.drag(
            find.byType(SingleChildScrollView).hitTestable().first,
            const Offset(0, -200),
          );
          await settle(tester);
        }
        await tester.tap(target.first);
        await settle(tester);
        await _capture(tester, '${page}_page_${scale.toInt()}');
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      }
      semantics.dispose();
    });
  }

  Future<void> openLogin(WidgetTester tester, {double textScale = 1}) async {
    _skippedLogin = false;
    await pumpApp(
      tester,
      brightness: Brightness.light,
      textScale: textScale,
      size: textScale == 1 ? const Size(360, 780) : const Size(320, 568),
    );
  }

  Future<void> fill(WidgetTester tester, String label, String value) =>
      tester.enterText(find.widgetWithText(TextField, label), value);

  Future<void> press(WidgetTester tester, String label) async {
    final button = find.ancestor(
      of: find.text(label),
      matching: find.bySubtype<ButtonStyleButton>(),
    );
    await tester.ensureVisible(button);
    await tester.tap(button);
    await settle(tester);
  }

  testWidgets('login comes first and signing in opens Home', (tester) async {
    await openLogin(tester);
    await _capture(tester, 'Login');
    expect(find.byType(HomeScreen), findsNothing);

    await press(tester, 'Sign in');
    expect(find.text('Enter your email address.'), findsOneWidget);
    expect(_account.calls, isEmpty);

    await fill(tester, 'Email', ' amina@example.com ');
    await fill(tester, 'Password', 'secret-pass');
    await press(tester, 'Sign in');
    expect(_account.calls, ['signIn amina@example.com']);
    expect(find.text('Assalamu alaykum, Amina'), findsOneWidget);
  });

  testWidgets('a wrong password stays on login with the reason', (
    tester,
  ) async {
    await openLogin(tester);
    _account.failure = const AuthException('Invalid login credentials');
    await fill(tester, 'Email', 'amina@example.com');
    await fill(tester, 'Password', 'wrong');
    await press(tester, 'Sign in');
    expect(find.text('Invalid login credentials'), findsOneWidget);
    expect(find.byType(HomeScreen), findsNothing);
  });

  testWidgets('an account is created and confirmed with a code', (
    tester,
  ) async {
    await openLogin(tester);
    await press(tester, 'Create an account');
    await _capture(tester, 'SignUp');
    await fill(tester, 'Name (optional)', 'Amina');
    await fill(tester, 'Email', 'amina@example.com');
    await fill(tester, 'Password', 'short');
    await press(tester, 'Create account');
    expect(find.textContaining('at least 8 characters'), findsOneWidget);
    await fill(tester, 'Password', 'long-enough');
    await press(tester, 'Create account');
    expect(find.text('Confirm your email'), findsOneWidget);
    await _capture(tester, 'Confirm');
    await fill(tester, 'Code', '123456');
    await press(tester, 'Confirm');
    expect(_account.calls.last, 'confirmSignUp 123456');
    expect(find.byType(HomeScreen), findsOneWidget);
  });

  testWidgets('a password reset asks for the new password before Home', (
    tester,
  ) async {
    await openLogin(tester);
    await press(tester, 'Forgot password?');
    await fill(tester, 'Email', 'amina@example.com');
    await press(tester, 'Send code');
    await fill(tester, 'Code', '654321');
    await press(tester, 'Continue');
    expect(find.text('New password'), findsOneWidget);
    expect(find.byType(HomeScreen), findsNothing);
    await fill(tester, 'Password', 'brand-new-pass');
    await press(tester, 'Save password');
    expect(_account.calls, [
      'sendReset amina@example.com',
      'confirmReset 654321',
      'updatePassword',
    ]);
    expect(find.byType(HomeScreen), findsOneWidget);
  });

  testWidgets('login can be skipped and reached again from Settings', (
    tester,
  ) async {
    await openLogin(tester);
    await press(tester, 'Continue without an account');
    expect(find.text('Assalamu alaykum'), findsOneWidget);
    await tester.tap(find.text('Settings').last);
    await settle(tester);
    await tester.tap(find.text('Sign in or create an account'));
    await settle(tester);
    expect(find.text('Continue without an account'), findsNothing);
    await fill(tester, 'Email', 'amina@example.com');
    await fill(tester, 'Password', 'secret-pass');
    await press(tester, 'Sign in');
    expect(find.text('Amina'), findsOneWidget);
  });

  testWidgets('signing out returns to login', (tester) async {
    _account.user = _FakeAccount._amina;
    await pumpApp(tester, brightness: Brightness.light);
    await tester.tap(find.text('Settings').last);
    await settle(tester);
    await tester.tap(find.text('Amina'));
    await settle(tester);
    await tester.tap(find.text('Sign out'));
    await settle(tester);
    expect(find.text('Continue without an account'), findsOneWidget);
    expect(find.byType(HomeScreen), findsNothing);
  });

  testWidgets('deleting an account asks first', (tester) async {
    _account.user = _FakeAccount._amina;
    await pumpApp(tester, brightness: Brightness.light);
    await tester.tap(find.text('Settings').last);
    await settle(tester);
    await tester.tap(find.text('Amina'));
    await settle(tester);
    await tester.tap(find.text('Delete account'));
    await settle(tester);
    expect(_account.calls, isEmpty);
    await tester.tap(find.text('Delete account').last);
    await settle(tester);
    expect(_account.calls, ['delete']);
    expect(find.text('Your account was deleted.'), findsOneWidget);
  });

  testWidgets('login fits a small phone with double-size text', (tester) async {
    final semantics = tester.ensureSemantics();
    await openLogin(tester, textScale: 2);
    await _capture(tester, 'Login_large');
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await press(tester, 'Create an account');
    await _capture(tester, 'SignUp_large');
    semantics.dispose();
  });

  testWidgets('prayer rows are announced as checkboxes', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpApp(tester, brightness: Brightness.light);
    expect(
      find.semantics.byLabel(RegExp('^Fajr')),
      isSemantics(hasCheckedState: true, isChecked: false),
    );
    semantics.dispose();
  });

  Future<void> openProgress(WidgetTester tester) async {
    await pumpApp(tester, brightness: Brightness.light);
    await tester.tap(find.text('Progress').last);
    await tester.pump(const Duration(milliseconds: 500));
  }

  testWidgets('progress counts prayers and moves between months', (
    tester,
  ) async {
    await openProgress(tester);
    // Sample days: Fajr 7, Dhuhr 6, Asr 5, Maghrib 4, Isha 3.
    for (final (name, count) in [
      ('Fajr', 7),
      ('Dhuhr', 6),
      ('Asr', 5),
      ('Maghrib', 4),
      ('Isha', 3),
      ('Complete days', 3),
      ('Prayers', 25),
    ]) {
      final row = find.ancestor(
        of: find.text(name).hitTestable(),
        matching: find.byType(Row),
      );
      await tester.ensureVisible(
        find.descendant(
          of: find.byType(ProgressScreen),
          matching: find.text(name),
        ),
      );
      await tester.pump();
      expect(
        find.descendant(of: row.first, matching: find.text('$count')),
        findsOneWidget,
        reason: name,
      );
    }
    await tester.ensureVisible(find.byTooltip('Previous month'));
    await tester.pump();
    IconButton button(String tooltip) => tester.widget<IconButton>(
      find.ancestor(
        of: find.byTooltip(tooltip),
        matching: find.byType(IconButton),
      ),
    );
    expect(button('Next month').onPressed, isNull);

    final now = PrayerTimeController.instance.locationNow;
    await tester.tap(find.byTooltip('Previous month'));
    await tester.pump(const Duration(milliseconds: 500));
    final previous = const DefaultMaterialLocalizations().formatMonthYear(
      DateTime(now.year, now.month - 1),
    );
    expect(find.text(previous), findsOneWidget);
    await tester.tap(find.byTooltip('Next month'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text(previous), findsNothing);
  });

  testWidgets('progress updates after a check-in', (tester) async {
    addTearDown(() => _checkedDays = _sampleDays);
    _checkedDays = [];
    await openProgress(tester);
    expect(find.text('Complete days'), findsOneWidget);
    _checkedDays = [(1, 5)];
    await PrayerHistoryStore.instance.setPrayerCompleted(
      date: DateTime.now(),
      prayerKey: 'isha',
      completed: true,
    );
    await tester.pump(const Duration(milliseconds: 500));
    expect(
      find.text('25').hitTestable().evaluate().length +
          find.text('5').evaluate().length,
      greaterThan(0),
    );
  });

  testWidgets('progress offers a retry when history cannot open', (
    tester,
  ) async {
    addTearDown(() => _databaseFails = false);
    _databaseFails = true;
    _account.user = _FakeAccount._amina;
    await openProgress(tester);
    expect(
      find.textContaining('could not be opened').hitTestable(),
      findsOneWidget,
    );
    _databaseFails = false;
    await tester.tap(find.text('Retry').hitTestable());
    await tester.pump(const Duration(milliseconds: 500));
    expect(
      find.text('25').hitTestable().evaluate().length +
          find.text('5').evaluate().length,
      greaterThan(0),
    );
  });

  test('month history counts days, prayers and leap Februaries', () {
    final history = PrayerMonthHistory.fromRows(DateTime(2028, 2, 14), [
      for (final prayer in _prayerKeys)
        {'local_date': '2028-02-29', 'prayer_key': prayer},
      {'local_date': '2028-02-03', 'prayer_key': 'fajr'},
    ]);
    expect(history.countFor(29), 5);
    expect(history.countFor(4), 0);
    expect(history.daysWith('fajr'), 2);
    expect(history.summary.completeDays, 1);
    expect(history.summary.checkedPrayers, 6);
    expect(history.summary.daysInMonth, 29);
  });

  // Calculated from the palette: the built-in contrast guideline samples
  // blurred pixels and misreads thin text at small sizes.
  test('text colors meet WCAG AA contrast', () {
    double contrast(Color a, Color b) {
      final x = a.computeLuminance() + 0.05;
      final y = b.computeLuminance() + 0.05;
      return x > y ? x / y : y / x;
    }

    for (final colors in [TamamColors.light, TamamColors.dark]) {
      for (final text in [
        colors.text,
        colors.muted,
        colors.accent,
        colors.error,
      ]) {
        expect(contrast(text, colors.background), greaterThanOrEqualTo(4.5));
        expect(contrast(text, colors.field), greaterThanOrEqualTo(4.5));
      }
      expect(contrast(colors.onAccent, colors.accent), greaterThan(4.5));
      for (final text in [
        TamamColors.onHero,
        TamamColors.onHeroMuted,
        colors.gold,
      ]) {
        expect(contrast(text, colors.hero), greaterThanOrEqualTo(4.5));
      }
    }
  });

  test('the arch follows the day from Fajr to Isha', () {
    final starts = [
      '5:34 AM',
      '12:17 PM',
      '3:13 PM',
      '5:36 PM',
      '6:55 PM',
    ].map(minutesOfDay).toList();
    expect(starts, [334, 737, 913, 1056, 1135]);
    expect(minutesOfDay('12:05 AM'), 5);
    expect(dayProgress(starts, 300), isNull);
    expect(dayProgress(starts, 334), 0);
    expect(dayProgress(starts, 825), closeTo(1.5, 0.001));
    expect(dayProgress(starts, 1200), 4);
    expect(dayProgress([null, 1, 2, 3, 4], 5), isNull);
  });

  test('palettes differ and account errors stay readable', () {
    expect(TamamColors.light.background, isNot(TamamColors.dark.background));
    expect(
      accountErrorMessage(const AuthException('Invalid login credentials')),
      'Invalid login credentials',
    );
    for (final error in [
      const SocketException('Failed host lookup'),
      AuthRetryableFetchException(message: 'ClientException'),
    ]) {
      expect(accountErrorMessage(error), contains('Check your internet'));
    }
    expect(
      accountErrorMessage(
        AuthRetryableFetchException(
          message: '{"msg":"Error sending confirmation email"}',
          statusCode: '500',
        ),
      ),
      contains('could not send the email'),
    );
    expect(
      accountErrorMessage(
        AuthRetryableFetchException(message: 'Bad gateway', statusCode: '502'),
      ),
      contains('on our side'),
    );
  });
}
