import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../domain/contacts.dart';
import '../data/sync.dart';
import '../data/remote.dart';

final directory = ChangeNotifierProvider<Directory>(
  (_) => throw StateError('Missing directory'),
);

class Directory extends ChangeNotifier {
  final Contacts repo;
  final SyncQueue sync;
  final Future<void> Function(bool) persist;
  Directory(this.repo, this.sync, this.persist, this.dark);
  bool dark, online = false, loading = true, more = false, syncing = false;
  bool _closed = false;
  String query = '';
  Order order = Order.recent;
  String? error;
  List<Contact> people = [];
  List<Job> jobs = [];
  int _page = 0, _generation = 0, _read = 0;
  Timer? _debounce, _timer;
  StreamSubscription<bool>? _events;
  @override
  void dispose() {
    _closed = true;
    _timer?.cancel();
    _events?.cancel();
    _debounce?.cancel();
    super.dispose();
  }

  void _notify() {
    if (!_closed) notifyListeners();
  }

  void start(Stream<bool> network) {
    _events = network.distinct().listen(
      connection,
      onError: (_) => connection(false),
    );
    _timer = Timer.periodic(const Duration(seconds: 2), (_) {
      if (jobs.isNotEmpty) flush();
    });
    reload();
  }

  Future<void> connection(bool value) async {
    online = value;
    if (!value) {
      _generation++;
      loading = false;
      error = null;
      _notify();
      await reload();
      return;
    }
    unawaited(flush());
    await refresh();
  }

  Future<void> reload() async {
    final ticket = ++_read;
    final rows = await repo.list(query, order);
    final pending = await repo.pending();
    if (ticket != _read || _closed) return;
    people = rows;
    jobs = pending;
    _notify();
  }

  Future<void> flush({bool force = false}) async {
    if (!online || syncing || _closed) return;
    syncing = true;
    _notify();
    try {
      if (force) await repo.retry();
      await sync.drain(() => online && !_closed, () => unawaited(reload()));
      await reload();
    } finally {
      syncing = false;
      _notify();
    }
  }

  void search(String input) {
    _debounce?.cancel();
    _generation++;
    _read++;
    query = input.trim();
    error = null;
    loading = true;
    people = [];
    _notify();
    _debounce = Timer(const Duration(milliseconds: 350), refresh);
  }

  Future<void> refresh() async {
    _debounce?.cancel();
    final ticket = ++_generation;
    _page = 0;
    more = true;
    error = null;
    loading = true;
    _notify();
    await reload();
    if (ticket == _generation) await _load(ticket);
  }

  Future<void> next() async {
    if (!more || loading || !online || error != null) return;
    loading = true;
    _notify();
    await _load(_generation);
  }

  Future<void> _load(int ticket) async {
    try {
      if (online) {
        final hasNext = await repo.fetch(_page * 20, query);
        if (ticket != _generation) return;
        more = hasNext;
        _page++;
        await reload();
      }
    } on NetworkFailure catch (e) {
      if (ticket == _generation)
        error = e == NetworkFailure.offline
            ? 'Connection interrupted'
            : 'Couldn’t load contacts';
    } finally {
      if (ticket == _generation) {
        loading = false;
        _notify();
      }
    }
  }

  Future<void> retryPage() async {
    if (loading) return;
    error = null;
    await next();
  }

  Future<void> mutate(Contact c, {bool delete = false}) async {
    if (delete) {
      await repo.remove(c);
    } else {
      await SaveContact(repo)(c);
    }
    await reload();
    unawaited(flush());
  }

  Future<void> theme() async {
    dark = !dark;
    _notify();
    await persist(dark);
  }

  void sort(Order value) {
    order = value;
    reload();
  }
}
