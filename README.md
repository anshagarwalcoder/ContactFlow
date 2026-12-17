# ContactFlow

[Watch the guided demo](docs/ContactFlow_Demo.gif) · about 68 seconds

An Android address book built with Flutter. Open the directory, pull down to refresh, search by name, email or phone, or tap **Add contact** to add someone. A clock marks a queued edit. A cloud with a check means the request succeeded. A warning icon means the change needs attention.

Use fictional contacts. The app sends search terms and contact changes to the public [DummyJSON Users API](https://dummyjson.com/docs/users). No API key or device address book permission is required.

## ContactFlow 2

The Android launcher shows **ContactFlow 2**. Its separate package ID lets it coexist with the earlier demo installation. Each installation has its own SQLite database. The animated launch screen respects the system setting for reduced motion.

Tap the three dots beside a contact and choose **Delete contact**, long-press a row, or use the fixed button on the profile. All three open the same confirmation. **Cancel** and the Android back button leave the record unchanged. Only **Delete** queues the removal.

## Run locally

Built with Flutter **3.35.7 stable**, Dart **3.9.2**, JDK 17 and Gradle 8.12. Install Android SDK platforms 34 and 36, Build Tools 35.0.0, CMake 3.22.1 and NDK 27.0.12077973. Use an Android emulator or connected Android phone.

```sh
flutter doctor -v
flutter pub get
flutter run
```

Build a debug APK with `flutter build apk --debug`. The output is `build/app/outputs/flutter-apk/app-debug.apk`. The Android workflow also builds an APK and uploads it alongside coverage after successful checks.

## Design

```mermaid
flowchart TD
  UI[Flutter screens] --> D[Directory controller]
  D --> V[SaveContact validation]
  D --> C[Contacts interface]
  V --> C
  C --> B[Book repository]
  B --> S[(SQLite)]
  B --> R[DummyUsers via Dio]
  D --> Q[Synchronizer]
  Q --> W[SyncQueue]
  W --> B
```

- **Presentation** uses Riverpod to inject a directory controller with one observable state for the list, query, pagination and sync feedback. Provider overrides let widget tests supply a deterministic network. GoRouter owns page navigation.
- **Domain** defines the immutable contact, validation rules, queue record and interfaces. Screens depend on these contracts. The composition root wires concrete services in `lib/main.dart`.
- **Data** uses sqflite for durable transactions. Each contact row holds its own pending operation. A single transaction updates the local contact and the queue together. Dio handles request timeouts and maps failures into specific error types.
- **Reads** always come from SQLite. Network pages are merged into the database before the controller reloads. Each page requests 20 records using limit and skip. Refresh starts at the first page and keeps previously cached rows. The detail screen uses the fields already returned by the list. Search immediately filters saved names, emails and normalized phone digits. A 350 ms debounce limits online requests. The keyboard can resize the header without replacing the focused text field. A generation counter prevents stale requests from replacing the active query’s loading, error or pagination state.

## When connectivity changes

SQLite stores an operation, revision, attempt count and next eligible retry time on each changed row. A single worker sends eligible jobs in change order on launch, reconnect and save. While the app is running, a two-second timer also checks for pending work. Retry intervals start at 2, 4 and 8 seconds and cap at 256 seconds. After three failed attempts the UI shows a failure and offers **Retry now**. A response updates the row only if its revision still matches.

| Offline actions | Result |
| --- | --- |
| Create, then edit | One POST carries the latest fields. |
| Create, then delete before sync | The draft and its queued operation disappear together. |
| Edit an existing record, then delete it | The hidden row retains one DELETE. A later refresh cannot bring it back. |
| Edit again during a request | The older acknowledgement cannot clear the newer revision. |

DummyJSON simulates writes. A successful response means the request was acknowledged. Locally modified rows and deletion markers therefore take precedence over downloaded records even after sync. New contacts keep a UUID because a synthetic POST ID cannot be reliably addressed later. Subsequent edits of those contacts use POST again and removing them is local. A persistent API would need server ID mapping, idempotency keys and server-side version checks.

## Verification

On Linux install `libsqlite3-dev` for the SQLite FFI test runner. From the project root run all tests with one command after setup.

```sh
flutter test --coverage
```

The measured run passed 18 tests. Line coverage in `coverage/lcov.info` was approximately **97% for data** (140/144) and **100% for domain** (41/41). Run `flutter analyze` separately for static checks.

Tests use real SQLite, a fake API and intercepted Dio requests. They cover database reopening, retry timing, operation ordering, interrupted sync, malformed responses, failed pagination, stale search results, duplicate submission, validation, large text, landscape and the full offline editing flow. The demo GIF uses Flutter widget-test captures with sample contacts and simulated connectivity.

### Manual device check

1. Start with cleared app data in airplane mode. Confirm that the offline empty state appears. Create a contact and restart while still offline.
2. Edit the name, search for the new value and check that only one change is pending.
3. Reconnect and wait for the clock to change to a cloud. Scroll through multiple pages. Interrupt the connection during a request and retry.
4. Delete an API contact, confirm the prompt and pull to refresh. The contact should stay hidden.

## Scope and limitations

The Android implementation includes list, search, detail, create, edit, delete, persisted theme, sorting and CI. iOS packaging, background execution after process termination, golden tests and custom illustrations are outside this build. Sync resumes on relaunch. Connectivity reports the network interface, so an unreachable API can still produce a retry on Wi-Fi. Offline search covers saved rows only. Avatars fall back to initials. Search and sort run in memory over locally saved rows, which suits the size of this sample directory. Physical-device behavior still needs a manual check.
