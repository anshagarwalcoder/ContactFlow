import 'store.dart';
import '../domain/contacts.dart';

class SyncQueue implements Synchronizer {
  final Book book;
  final int Function() clock;
  SyncQueue(this.book, {int Function()? now})
    : clock = now ?? (() => DateTime.now().millisecondsSinceEpoch);
  bool _running = false;

  @override
  Future<void> drain(bool Function() connected, void Function() changed) async {
    if (_running) return;
    _running = true;
    try {
      for (final job in await book.pending()) {
        if (!connected()) break;
        if (job.due > clock()) continue;
        try {
          await book.remote.send(job);
        } on NetworkFailure {
          // Retry after 2, 4, 8 ... seconds with a bounded interval.
          await book.finish(
            job,
            retryAt: clock() + 2000 * (1 << job.attempts.clamp(0, 7)),
          );
          changed();
          continue;
        }
        await book.finish(job);
        changed();
      }
    } finally {
      _running = false;
    }
  }
}
