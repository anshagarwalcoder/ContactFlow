import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';
import '../domain/contacts.dart';
import 'directory.dart';

part 'person.dart';

class ContactFlow extends ConsumerStatefulWidget {
  const ContactFlow({super.key});
  @override
  ConsumerState<ContactFlow> createState() => _AppState();
}

class _AppState extends ConsumerState<ContactFlow> {
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, __) => const Home()),
      GoRoute(path: '/new', builder: (_, __) => const Editor()),
      GoRoute(path: '/person', builder: (_, s) => Profile(s.extra as Contact)),
      GoRoute(
        path: '/edit',
        builder: (_, s) => Editor(person: s.extra as Contact),
      ),
    ],
  );
  @override
  void dispose() {
    router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = ref.watch(directory.select((d) => d.dark));
    final colors =
        ColorScheme.fromSeed(
          seedColor: const Color(0xff5844bd),
          brightness: dark ? Brightness.dark : Brightness.light,
        ).copyWith(
          surface: dark ? const Color(0xff17161e) : const Color(0xfffaf9fd),
          primary: dark ? const Color(0xffc9baff) : const Color(0xff5640c4),
        );
    return MaterialApp.router(
      routerConfig: router,
      debugShowCheckedModeBanner: false,
      title: 'ContactFlow',
      theme: ThemeData(
        colorScheme: colors,
        scaffoldBackgroundColor: colors.surface,
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: colors.surfaceContainer,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(18),
            borderSide: BorderSide.none,
          ),
        ),
        appBarTheme: AppBarTheme(
          backgroundColor: colors.surface,
          scrolledUnderElevation: 0,
        ),
      ),
    );
  }
}

extension Palette on BuildContext {
  ColorScheme get colors => Theme.of(this).colorScheme;
}

class Avatar extends StatelessWidget {
  final Contact person;
  final double size;
  const Avatar(this.person, {super.key, this.size = 52});
  @override
  Widget build(BuildContext context) {
    final words = person.label.trim().split(RegExp(r'\s+'));
    final initials =
        (words.first.characters.first +
                (words.length > 1 ? words.last.characters.first : ''))
            .toUpperCase();
    final tint = const [
      Color(0xffd7e8ff),
      Color(0xfffce0cf),
      Color(0xffe8ddff),
      Color(0xffcef0df),
      Color(0xffffe6ad),
    ][person.label.runes.fold<int>(0, (a, b) => a + b) % 5];
    final fallback = Center(
      child: FittedBox(
        child: Text(
          initials,
          style: TextStyle(
            fontSize: size * .34,
            color: const Color(0xff342c50),
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
    return ClipOval(
      child: Container(
        width: size,
        height: size,
        color: tint,
        padding: EdgeInsets.all(size * .08),
        child: person.image.isEmpty
            ? fallback
            : Image.network(
                person.image,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => fallback,
              ),
      ),
    );
  }
}

class Status extends StatelessWidget {
  final SyncState state;
  const Status(this.state, {super.key});
  @override
  Widget build(BuildContext context) {
    final (icon, color, message) = switch (state) {
      SyncState.synced => (
        Icons.cloud_done_outlined,
        context.colors.onSurfaceVariant,
        'Synced',
      ),
      SyncState.pending => (
        Icons.schedule_rounded,
        context.colors.primary,
        'Pending',
      ),
      SyncState.failed => (Icons.error_outline, context.colors.error, 'Failed'),
    };
    return Tooltip(
      message: message,
      child: Icon(icon, size: 19, color: color),
    );
  }
}

class Home extends ConsumerStatefulWidget {
  const Home({super.key});
  @override
  ConsumerState<Home> createState() => _HomeState();
}

class _HomeState extends ConsumerState<Home> {
  final search = TextEditingController();
  final scroll = ScrollController();
  @override
  void initState() {
    super.initState();
    scroll.addListener(() {
      if (scroll.position.extentAfter < 280) ref.read(directory).next();
    });
  }

  @override
  void dispose() {
    search.dispose();
    scroll.dispose();
    super.dispose();
  }

  void filter(String value) {
    if (scroll.hasClients) scroll.jumpTo(0);
    ref.read(directory).search(value);
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(directory);
    final colors = context.colors;
    final failed = d.jobs
        .where((j) => j.person.status == SyncState.failed)
        .length;
    final compact =
        MediaQuery.sizeOf(context).height < 480 ||
        MediaQuery.viewInsetsOf(context).bottom > 0;
    return Scaffold(
      floatingActionButton: MediaQuery.viewInsetsOf(context).bottom > 0
          ? null
          : FloatingActionButton(
              tooltip: 'Add contact',
              backgroundColor: colors.primary,
              foregroundColor: colors.onPrimary,
              elevation: 3,
              onPressed: () => context.push('/new'),
              child: const Icon(Icons.add_rounded, size: 30),
            ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Column(
              children: [
                if (!compact)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 16, 10, 12),
                    child: Row(
                      children: [
                        Expanded(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Row(
                              children: [
                                const Text(
                                  'Contacts',
                                  style: TextStyle(
                                    fontSize: 34,
                                    letterSpacing: -1.4,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: colors.primaryContainer,
                                    borderRadius: BorderRadius.circular(25),
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 4,
                                    ),
                                    child: Text(
                                      '${d.people.length}',
                                      style: TextStyle(
                                        color: colors.onPrimaryContainer,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Change theme',
                          onPressed: d.theme,
                          icon: Icon(
                            d.dark
                                ? Icons.light_mode_outlined
                                : Icons.dark_mode_outlined,
                          ),
                        ),
                        PopupMenuButton<Order>(
                          tooltip: 'Sort contacts',
                          icon: const Icon(Icons.sort_rounded),
                          initialValue: d.order,
                          onSelected: d.sort,
                          itemBuilder: (_) => const [
                            PopupMenuItem(
                              value: Order.recent,
                              child: Text('Recently changed'),
                            ),
                            PopupMenuItem(
                              value: Order.name,
                              child: Text('Name A–Z'),
                            ),
                            PopupMenuItem(
                              value: Order.city,
                              child: Text('City A–Z'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 6,
                  ),
                  child: TextField(
                    controller: search,
                    onChanged: filter,
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.search_rounded),
                      hintText: 'Search name or email',
                      hintMaxLines: 1,
                      suffixIcon: search.text.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'Clear search',
                              icon: const Icon(Icons.close),
                              onPressed: () {
                                FocusScope.of(context).unfocus();
                                search.clear();
                                filter('');
                              },
                            ),
                    ),
                  ),
                ),
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: d.refresh,
                    child: ListView.builder(
                      controller: scroll,
                      physics: const AlwaysScrollableScrollPhysics(),
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: const EdgeInsets.fromLTRB(16, 2, 16, 100),
                      itemCount: d.people.length + 2,
                      itemBuilder: (context, i) {
                        if (i == 0)
                          return Padding(
                            padding: const EdgeInsets.fromLTRB(6, 10, 6, 10),
                            child: Row(
                              children: [
                                Icon(
                                  d.online
                                      ? Icons.cloud_outlined
                                      : Icons.cloud_off_outlined,
                                  size: 17,
                                  color: failed > 0
                                      ? colors.error
                                      : colors.primary,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    [
                                      d.online
                                          ? (d.syncing
                                                ? 'Syncing…'
                                                : d.jobs.isEmpty
                                                ? (d.error != null
                                                      ? 'Showing saved contacts'
                                                      : d.loading
                                                      ? 'Loading…'
                                                      : 'Up to date')
                                                : 'Online')
                                          : 'Offline',
                                      if (d.jobs.isNotEmpty)
                                        '${d.jobs.length} pending',
                                      if (failed > 0) '$failed failed',
                                    ].join('  ·  '),
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: failed > 0
                                          ? colors.error
                                          : colors.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                                if (d.jobs.isNotEmpty && d.online)
                                  TextButton(
                                    onPressed: d.syncing
                                        ? null
                                        : () => d.flush(force: true),
                                    child: const Text('Retry now'),
                                  ),
                              ],
                            ),
                          );
                        if (i == d.people.length + 1) {
                          if (d.loading)
                            return const Padding(
                              padding: EdgeInsets.all(36),
                              child: Center(child: CircularProgressIndicator()),
                            );
                          if (d.error != null)
                            return Center(
                              child: Column(
                                children: [
                                  Text(d.error!),
                                  TextButton(
                                    onPressed: d.retryPage,
                                    child: const Text('Retry'),
                                  ),
                                ],
                              ),
                            );
                          if (d.people.isEmpty)
                            return Padding(
                              padding: const EdgeInsets.symmetric(
                                vertical: 40,
                                horizontal: 12,
                              ),
                              child: Column(
                                children: [
                                  CircleAvatar(
                                    radius: 38,
                                    backgroundColor: colors.primaryContainer,
                                    child: Icon(
                                      d.query.isNotEmpty
                                          ? Icons.search_off_rounded
                                          : Icons.contact_page_outlined,
                                      size: 36,
                                      color: colors.onPrimaryContainer,
                                    ),
                                  ),
                                  const SizedBox(height: 18),
                                  Text(
                                    d.query.isNotEmpty
                                        ? 'No matches'
                                        : d.online
                                        ? 'No contacts yet'
                                        : 'You’re offline',
                                    style: Theme.of(
                                      context,
                                    ).textTheme.titleLarge,
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    d.query.isNotEmpty
                                        ? 'Try another name or email.'
                                        : 'Tap + to save a contact on this device.',
                                    textAlign: TextAlign.center,
                                  ),
                                ],
                              ),
                            );
                          if (d.more && d.online)
                            return TextButton(
                              onPressed: d.next,
                              child: const Text('Load more'),
                            );
                          return const SizedBox.shrink();
                        }
                        final p = d.people[i - 1];
                        return Material(
                          color: colors.surfaceContainerLowest,
                          borderRadius: BorderRadius.vertical(
                            top: Radius.circular(i == 1 ? 22 : 0),
                            bottom: Radius.circular(
                              i == d.people.length ? 22 : 0,
                            ),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: () async {
                              FocusScope.of(context).unfocus();
                              await context.push('/person', extra: p);
                            },
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                              ),
                              child: Row(
                                children: [
                                  Avatar(p),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 15,
                                      ),
                                      decoration: BoxDecoration(
                                        border: i == d.people.length
                                            ? null
                                            : Border(
                                                bottom: BorderSide(
                                                  color: colors.outlineVariant
                                                      .withValues(alpha: .5),
                                                  width: .7,
                                                ),
                                              ),
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            p.label,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 17,
                                              fontWeight: FontWeight.w700,
                                              letterSpacing: -.3,
                                            ),
                                          ),
                                          const SizedBox(height: 3),
                                          for (final s in [
                                            p.email.isEmpty
                                                ? 'No email'
                                                : p.email,
                                            p.phone.isEmpty
                                                ? 'No phone'
                                                : p.phone,
                                          ])
                                            Text(
                                              s,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 13,
                                                height: 1.45,
                                                color: colors.onSurfaceVariant,
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Status(p.status),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
