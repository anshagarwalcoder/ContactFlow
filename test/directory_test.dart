import 'dart:async';
import 'dart:io' show File, Platform;
import 'dart:ui' as ui;
import 'package:contact_flow/data/store.dart';
import 'package:contact_flow/data/sync.dart';
import 'package:contact_flow/data/remote.dart';
import 'package:contact_flow/domain/contacts.dart';
import 'package:contact_flow/presentation/app.dart';
import 'package:contact_flow/presentation/directory.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' hide Batch;

class SampleApi implements Remote {
  final searches = <String>[];
  final delayed = Completer<void>();
  final people = [
    'Mira Kapoor',
    'Dev Mehta',
    'Aarav Rao',
    'Isha Sen',
    'Kabir Shah',
    'Nina Roy',
    'Rehan Bose',
    'Alex Lin',
  ];
  @override
  Future<Batch> page(int skip, String query) async {
    searches.add(query);
    if (query == 'slow') {
      await delayed.future;
      throw NetworkFailure.unavailable;
    }
    final rows = [
      for (final (i, name) in people.indexed)
        Contact(
          id: 'remote-$i',
          remoteId: i,
          name: name,
          email: '${name.toLowerCase().replaceAll(' ', '.')}@example.org',
          phone: '+1 202 555 014$i',
          city: 'New York',
          company: 'Studio North',
          title: 'Designer',
        ),
    ];
    return (contacts: rows, total: rows.length);
  }

  @override
  Future<void> send(Job job) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final output = Platform.environment['DEMO_DIR'];
  setUpAll(() async {
    sqfliteFfiInit();
    if (output == null) return;
    final fonts =
        '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts';
    for (final family in ['Roboto', 'MaterialIcons']) {
      final loader = FontLoader(family);
      for (final file
          in family == 'Roboto'
              ? ['Roboto-Regular.ttf', 'Roboto-Bold.ttf']
              : ['MaterialIcons-Regular.otf']) {
        loader.addFont(
          Future.value(
            ByteData.sublistView(File('$fonts/$file').readAsBytesSync()),
          ),
        );
      }
      await loader.load();
    }
  });
  late Database db;
  late Directory d;
  late SampleApi api;
  setUp(() async {
    db = await openBook(databaseFactoryFfiNoIsolate, inMemoryDatabasePath);
    api = SampleApi();
    final book = Book(db, api);
    d = Directory(book, SyncQueue(book), (_) async {}, false);
  });
  tearDown(() async => db.close());
  final key = GlobalKey();
  Future<void> mount(
    WidgetTester t, {
    double width = 390,
    bool animate = false,
  }) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = Size(width, 844);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(
      ProviderScope(
        overrides: [directory.overrideWith((_) => d)],
        child: RepaintBoundary(key: key, child: const ContactFlow()),
      ),
    );
    if (animate && output != null) {
      for (int index = 0; index < 31; index++) {
        await t.pump(const Duration(milliseconds: 50));
        final boundary =
            key.currentContext!.findRenderObject() as RenderRepaintBoundary;
        await t.runAsync(() async {
          final image = await boundary.toImage(pixelRatio: 1);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          File(
            '$output/intro${index.toString().padLeft(2, '0')}.png',
          ).writeAsBytesSync(bytes!.buffer.asUint8List());
          image.dispose();
        });
      }
    }
    await t.pumpAndSettle();
  }

  testWidgets(
    'keyboard resize keeps focus and filters names, emails and phone numbers offline',
    (t) async {
      await d.connection(true);
      await d.connection(false);
      await mount(t);
      final input = find.byKey(const ValueKey('contact-search'));
      await t.tap(input);
      await t.pump();
      t.view.viewInsets = const FakeViewPadding(bottom: 320);
      addTearDown(t.view.resetViewInsets);
      await t.pumpAndSettle();
      expect(t.testTextInput.isVisible, isTrue);
      expect(
        t.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus,
        isTrue,
      );
      for (final term in ['kaPOor', 'mira.kapoor@', '2025550140']) {
        t.testTextInput.enterText(term);
        await t.pump(const Duration(milliseconds: 400));
        await t.pumpAndSettle();
        expect(d.people.single.name, 'Mira Kapoor');
      }
      await t.tap(find.byTooltip('Clear search'));
      await t.pump(const Duration(milliseconds: 400));
      await t.pumpAndSettle();
      expect(d.people.length, 8);
    },
  );

  testWidgets('list removal requires confirmation and respects cancel', (
    t,
  ) async {
    await d.connection(true);
    await d.connection(false);
    await mount(t);
    await t.tap(find.byTooltip('Actions for Mira Kapoor'));
    await t.pumpAndSettle();
    await t.tap(find.text('Delete contact'));
    await t.pumpAndSettle();
    expect(find.text('Delete contact?'), findsOneWidget);
    expect(d.jobs, isEmpty);
    await t.tap(find.text('Cancel'));
    await t.pumpAndSettle();
    expect(d.people.length, 8);
    await t.longPress(find.text('Mira Kapoor'));
    await t.pumpAndSettle();
    expect(find.text('Delete contact?'), findsOneWidget);
    await t.tap(find.text('Delete'));
    await t.pumpAndSettle();
    expect(d.people.length, 7);
    expect(d.jobs.single.action, ActionType.delete);
  });

  testWidgets('debounce skips intermediate input and stale errors', (t) async {
    await d.connection(true);
    await mount(t);
    d.search('s');
    await t.pump(const Duration(milliseconds: 120));
    d.search('slow');
    await t.pump(const Duration(milliseconds: 360));
    d.search('Mira');
    await t.pump(const Duration(milliseconds: 360));
    api.delayed.complete();
    await t.pumpAndSettle();
    expect(api.searches, ['', 'slow', 'Mira']);
    expect(d.error, isNull);
    expect(d.people.single.label, 'Mira Kapoor');
  });

  testWidgets('long names at large scale survive rotation', (t) async {
    api.people[0] = 'Zoë 👩🏽‍💻 王 ' * 30;
    t.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    await d.connection(true);
    await mount(t, width: 320);
    expect(t.takeException(), isNull);
    t.view.physicalSize = const Size(640, 320);
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  });

  testWidgets('double tap queues one save', (t) async {
    await d.connection(false);
    await mount(t);
    await t.tap(find.byTooltip('Add contact'));
    await t.pumpAndSettle();
    for (final (i, value) in [
      'Maya',
      'maya@example.org',
      '1234567890',
    ].indexed) {
      await t.enterText(find.byType(TextFormField).at(i), value);
    }
    final save = t.widget<FilledButton>(find.byType(FilledButton)).onPressed!;
    save();
    save();
    await t.pumpAndSettle();
    expect(d.jobs.length, 1);
    expect(d.jobs.single.revision, 1);
  });

  testWidgets('offline first launch and invalid form on a small screen', (
    t,
  ) async {
    await d.connection(false);
    await mount(t, width: 320);
    expect(find.text('You’re offline'), findsOneWidget);
    await t.tap(find.byTooltip('Add contact'));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Save contact'));
    await t.tap(find.text('Save contact'));
    await t.pumpAndSettle();
    expect(find.text('Enter a name'), findsOneWidget);
    expect(find.text('Enter a valid email address'), findsOneWidget);
    expect(await d.repo.pending(), isEmpty);
  });
  testWidgets('search, offline creation, edit, reconnect and delete', (
    t,
  ) async {
    var frame = 0;
    Future<void> snap() async {
      await t.pumpAndSettle();
      if (output == null) return;
      final boundary =
          key.currentContext!.findRenderObject() as RenderRepaintBoundary;
      await t.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 2);
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        File(
          '$output/${frame++}.png',
        ).writeAsBytesSync(data!.buffer.asUint8List());
        image.dispose();
      });
    }

    Future<void> tap(String label) async {
      final target = find.text(label);
      if (target.hitTestable().evaluate().isEmpty)
        await t.ensureVisible(target);
      await t.tap(target);
      await t.pumpAndSettle();
    }

    await d.connection(true);
    await mount(t, animate: true);
    await snap();
    await t.enterText(find.byType(TextField), 'Mira');
    await t.pump(const Duration(milliseconds: 400));
    await snap();
    expect(d.people.length, 1);
    await tap('Mira Kapoor');
    await snap();
    await t.pageBack();
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Clear search'));
    await t.pump(const Duration(milliseconds: 400));
    await d.connection(false);
    await snap();
    await t.tap(find.byTooltip('Add contact'));
    await snap();
    Future<void> type(int index, String value) =>
        t.enterText(find.byType(TextFormField).at(index), value);
    await type(0, 'Riya Jain');
    await type(1, 'riya@example.org');
    await type(2, '+1 202 555 0174');
    await type(3, 'Agra');
    await snap();
    await tap('Save contact');
    await snap();
    expect(d.jobs.length, 1);
    await tap('Riya Jain');
    await snap();
    await tap('Edit');
    await type(0, 'Riya Sharma');
    await snap();
    await tap('Save contact');
    await snap();
    expect(d.jobs.single.person.name, 'Riya Sharma');
    await d.connection(true);
    await snap();
    expect(d.jobs, isEmpty);
    await tap('Dev Mehta');
    await snap();
    await tap('Delete contact');
    await snap();
    await tap('Delete');
    await snap();
    expect(find.text('Dev Mehta'), findsNothing);
    await t.tap(find.byTooltip('Change theme'));
    await snap();
    expect(d.dark, isTrue);
  });
}
