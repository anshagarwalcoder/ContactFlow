import 'dart:io';
import 'dart:async';
import 'package:contact_flow/domain/contacts.dart';
import 'package:contact_flow/data/store.dart';
import 'package:contact_flow/data/sync.dart';
import 'package:contact_flow/data/remote.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' hide Batch;

const original = Contact(
  id: 'remote-1',
  remoteId: 1,
  name: 'Sam',
  email: 'sam@example.org',
  phone: '123456789',
);
const edited = Contact(
  id: 'remote-1',
  remoteId: 1,
  name: 'Ásha',
  email: 'test@example.org',
  phone: '123456789',
);
const local = Contact(id: 'local', name: 'Kit');

class FakeApi implements Remote {
  final calls = <Job>[];
  bool failing = false;
  Future<void> Function()? hold;
  @override
  Future<Batch> page(int skip, String query) async {
    if (failing) throw NetworkFailure.offline;
    return (contacts: skip == 0 ? [original] : <Contact>[], total: 21);
  }

  @override
  Future<void> send(Job job) async {
    calls.add(job);
    if (failing) throw NetworkFailure.unavailable;
    await hold?.call();
  }
}

void main() {
  sqfliteFfiInit();
  late Database db;
  late FakeApi api;
  late Book book;
  late SyncQueue queue;
  int now = 0;
  setUp(() async {
    now = 0;
    db = await openBook(databaseFactoryFfi, inMemoryDatabasePath);
    api = FakeApi();
    book = Book(db, api);
    queue = SyncQueue(book, now: () => now);
  });
  tearDown(() async => db.close());
  Future<void> flush([bool online = true]) => queue.drain(() => online, () {});
  test(
    'offline edits collapse into one create and a delete cancels it',
    () async {
      await book.save(local);
      await book.save(const Contact(id: 'local', name: 'Kit Lee'));
      await flush(false);
      expect(api.calls, isEmpty);
      expect((await book.pending()).single.action, ActionType.create);
      expect((await book.list('LEE', Order.name)).single.name, 'Kit Lee');
      await book.remove(local);
      await flush();
      expect(await book.pending(), isEmpty);
      expect(await book.list('', Order.city), isEmpty);
    },
  );
  test(
    'refresh and failed pagination preserve edits, including after ack',
    () async {
      expect(await book.fetch(0, ''), isTrue);
      await SaveContact(book)(edited);
      await flush();
      await book.fetch(0, '');
      api.failing = true;
      await expectLater(book.fetch(20, ''), throwsA(NetworkFailure.offline));
      expect((await book.list('TEST@', Order.recent)).single, edited);
    },
  );
  test('edit then delete sends only delete and remains hidden', () async {
    await book.save(edited);
    await book.remove(edited);
    await flush();
    expect(api.calls.single.action, ActionType.delete);
    await book.fetch(0, '');
    expect(await book.list('', Order.recent), isEmpty);
  });
  test('backoff, visible failure and manual retry', () async {
    await book.save(local);
    api.failing = true;
    for (final delay in [2000, 4000, 8000]) {
      await flush();
      expect((await book.pending()).single.due, now + delay);
      await flush();
      now += delay;
    }
    expect(api.calls.length, 3);
    expect((await book.pending()).single.person.status, SyncState.failed);
    api.failing = false;
    await book.retry();
    await flush();
    expect(await book.pending(), isEmpty);
  });
  test('an in-flight response cannot clear a later revision', () async {
    await book.save(original);
    final entered = Completer<void>(), release = Completer<void>();
    api.hold = () {
      entered.complete();
      return release.future;
    };
    final work = flush();
    await entered.future;
    await book.save(edited);
    await flush();
    release.complete();
    await work;
    expect((await book.pending()).single.person.name, edited.name);
    expect(api.calls.length, 1);
  });
  test('pending changes survive closing and reopening a file', () async {
    final folder = await Directory.systemTemp.createTemp('contact-flow-');
    final path = '${folder.path}/book.db';
    final first = await openBook(databaseFactoryFfi, path);
    await Book(first, api).save(edited);
    await first.close();
    final reopened = await openBook(databaseFactoryFfi, path);
    try {
      final restored = Book(reopened, api);
      expect((await restored.pending()).single.person.name, edited.name);
      await SyncQueue(restored).drain(() => true, () {});
      expect(await restored.pending(), isEmpty);
      expect((await restored.list('', Order.name)).single, edited);
    } finally {
      await reopened.close();
      await folder.delete(recursive: true);
    }
  });
  test('stop between requests when connectivity drops', () async {
    await book.save(original);
    await book.save(local);
    var connected = true;
    api.hold = () async {
      connected = false;
    };
    await queue.drain(() => connected, () {});
    expect(api.calls.length, 1);
    expect((await book.pending()).length, 1);
    await flush();
    expect(await book.pending(), isEmpty);
  });
  test('missing fields and invalid input', () {
    expect(DummyUsers.decode({'id': 2}).label, 'Unnamed contact');
    expect(() => SaveContact(book)(local), throwsFormatException);
    expect(SaveContact.phone('123'), isNotNull);
    expect(SaveContact.name(' '), isNotNull);
  });
}
