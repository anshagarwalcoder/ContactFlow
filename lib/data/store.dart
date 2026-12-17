import 'dart:convert';
import 'package:sqflite/sqflite.dart';
import '../domain/contacts.dart';
import 'remote.dart';

Future<Database> openBook(DatabaseFactory factory, String path) =>
    factory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, _) async {
          await db.execute('''CREATE TABLE people(
    id TEXT PRIMARY KEY, body TEXT NOT NULL, changed INTEGER DEFAULT 0,
    hidden INTEGER DEFAULT 0, revision INTEGER DEFAULT 0,
    operation TEXT, attempts INTEGER DEFAULT 0, due INTEGER DEFAULT 0)''');
          await db.execute(
            'CREATE TABLE settings(key TEXT PRIMARY KEY, value TEXT)',
          );
        },
      ),
    );

class Book implements Contacts {
  final Database db;
  final Remote remote;
  Book(this.db, this.remote);
  Contact _read(Map row) => Contact.fromJson(jsonDecode(row['body']));
  @override
  Future<List<Contact>> list(String query, Order order) async {
    final q = query.trim().toLowerCase();
    final digits = q.replaceAll(RegExp(r'\D'), '');
    final numeric = digits.isNotEmpty && RegExp(r'^[+()0-9 .-]+$').hasMatch(q);
    final rows = await db.query(
      'people',
      where: 'hidden=0',
      orderBy: 'changed DESC,rowid ASC',
    );
    final people = rows
        .map(_read)
        .where(
          (c) =>
              c.name.toLowerCase().contains(q) ||
              c.email.toLowerCase().contains(q) ||
              (numeric &&
                  c.phone.replaceAll(RegExp(r'\D'), '').contains(digits)),
        )
        .toList();
    if (order != Order.recent) {
      String key(Contact c) => order == Order.city
          ? '${c.city.isEmpty ? "\uffff" : c.city} ${c.label}'
          : c.label;
      people.sort(
        (a, b) => key(a).toLowerCase().compareTo(key(b).toLowerCase()),
      );
    }
    return people;
  }

  @override
  Future<bool> fetch(int skip, String query) async {
    final batch = await remote.page(skip, query);
    await db.transaction((tx) async {
      for (final c in batch.contacts) {
        // DummyJSON always returns the original snapshot. Preserve local overrides.
        // Older Android SQLite versions do not support ON CONFLICT DO UPDATE.
        await tx.rawInsert(
          '''INSERT OR REPLACE INTO people(rowid,id,body)
             SELECT (SELECT rowid FROM people WHERE id=?),?,? WHERE NOT EXISTS
             (SELECT 1 FROM people WHERE id=? AND changed<>0)''',
          [c.id, c.id, jsonEncode(c.toJson()), c.id],
        );
      }
    });
    return batch.contacts.isNotEmpty &&
        skip + batch.contacts.length < batch.total;
  }

  @override
  Future<void> save(Contact person) => _write(person, false);
  @override
  Future<void> remove(Contact person) => _write(person, true);
  Future<void> _write(Contact c, bool delete) => db.transaction((tx) async {
    final old = await tx.query('people', where: 'id=?', whereArgs: [c.id]);
    // Synthetic IDs cannot be addressed on the server. Local-only deletion
    // cancels the pending create, even if a simulated POST is in flight.
    if (delete && c.remoteId == null) {
      await tx.delete('people', where: 'id=?', whereArgs: [c.id]);
      return;
    }
    final operation = delete
        ? ActionType.delete
        : c.remoteId == null
        ? ActionType.create
        : ActionType.update;
    await tx.insert('people', {
      'id': c.id,
      'body': jsonEncode({...c.toJson(), 'status': 'pending'}),
      'changed': DateTime.now().microsecondsSinceEpoch,
      'hidden': delete ? 1 : 0,
      'revision': old.isEmpty ? 1 : (old.first['revision'] as int) + 1,
      'operation': operation.name,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  });

  @override
  Future<List<Job>> pending() async {
    final rows = await db.query(
      'people',
      where: 'operation IS NOT NULL',
      orderBy: 'changed',
    );
    return rows
        .map(
          (r) => (
            person: _read(r),
            action: ActionType.values.byName(r['operation'] as String),
            revision: r['revision'] as int,
            attempts: r['attempts'] as int,
            due: r['due'] as int,
          ),
        )
        .toList();
  }

  Future<void> finish(Job job, {int? retryAt}) async {
    final failures = retryAt == null ? 0 : job.attempts + 1;
    final status = failures == 0
        ? 'synced'
        : failures >= 3
        ? 'failed'
        : 'pending';
    await db.update(
      'people',
      {
        'body': jsonEncode({...job.person.toJson(), 'status': status}),
        'attempts': failures,
        'due': retryAt ?? 0,
        if (retryAt == null) 'operation': null,
      },
      where: 'id=? AND revision=?',
      whereArgs: [job.person.id, job.revision],
    );
  }

  @override
  Future<void> retry() async {
    await db.rawUpdate('UPDATE people SET due=0 WHERE operation IS NOT NULL');
  }
}
