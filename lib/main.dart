import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart';
import 'data/store.dart';
import 'data/remote.dart';
import 'data/sync.dart';
import 'presentation/directory.dart';
import 'presentation/app.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final db = await openBook(
    databaseFactory,
    '${await getDatabasesPath()}/contacts.db',
  );
  final book = Book(db, DummyUsers(DummyUsers.client()));
  final settings = await db.query('settings', where: "key='dark'");
  final controller = Directory(book, SyncQueue(book), (dark) async {
    await db.insert('settings', {
      'key': 'dark',
      'value': dark.toString(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }, settings.isNotEmpty && settings.first['value'] == 'true');
  controller.start(network());
  runApp(
    ProviderScope(
      overrides: [directory.overrideWith((_) => controller)],
      child: const ContactFlow(),
    ),
  );
}

Stream<bool> network() async* {
  final connectivity = Connectivity();
  bool active(List<ConnectivityResult> items) =>
      items.any((i) => i != ConnectivityResult.none);
  yield active(await connectivity.checkConnectivity());
  yield* connectivity.onConnectivityChanged.map(active);
}
