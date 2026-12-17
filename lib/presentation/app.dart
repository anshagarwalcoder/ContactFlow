import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';
import '../domain/contacts.dart';
import 'directory.dart';

part 'person.dart';
part 'identity.dart';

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
          surface: dark ? const Color(0xff111123) : const Color(0xfff3f4fa),
          surfaceContainerLowest: dark ? const Color(0xff1e1e34) : Colors.white,
          primary: dark ? const Color(0xffc9baff) : const Color(0xff5640c4),
        );
    return MaterialApp.router(
      routerConfig: router,
      builder: (_, child) => Intro(child: child!),
      debugShowCheckedModeBanner: false,
      title: 'ContactFlow',
      theme: ThemeData(
        colorScheme: colors,
        scaffoldBackgroundColor: colors.surface,
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: colors.surfaceContainerLowest,
          focusedBorder: OutlineInputBorder(
            borderSide: BorderSide(color: colors.primary, width: 1.5),
            borderRadius: BorderRadius.circular(18),
          ),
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
        const Color(0xff199575),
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
      child: Icon(icon, size: 16, color: color),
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
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    final compact = keyboard || MediaQuery.sizeOf(context).height < 500;
    return Scaffold(
      floatingActionButton: keyboard
          ? null
          : FloatingActionButton.extended(
              tooltip: 'Add contact',
              elevation: 2,
              backgroundColor: colors.primary,
              foregroundColor: colors.onPrimary,
              onPressed: () => context.push('/new'),
              icon: const Icon(Icons.person_add_alt_1_rounded),
              label: const Text(
                'Add contact',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 740),
            child: Column(
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(14, compact ? 4 : 12, 14, 0),
                  child: InkPanel(
                    radius: compact ? 22 : 30,
                    child: Padding(
                      padding: EdgeInsets.all(compact ? 6 : 16),
                      child: Column(
                        children: [
                          // Keep the field in the same slot during keyboard and orientation changes.
                          compact
                              ? const SizedBox.shrink()
                              : _header(context, d),
                          TextField(
                            key: const ValueKey('contact-search'),
                            controller: search,
                            onChanged: filter,
                            autocorrect: false,
                            enableSuggestions: false,
                            textInputAction: TextInputAction.search,
                            onSubmitted: (_) {
                              if (d.loading) d.refresh();
                            },
                            decoration: InputDecoration(
                              hintText: 'Name, email or phone',
                              hintMaxLines: 1,
                              prefixIcon: Icon(
                                Icons.search_rounded,
                                color: colors.primary,
                              ),
                              fillColor: colors.surfaceContainerLowest,
                              suffixIcon: search.text.isEmpty
                                  ? null
                                  : IconButton(
                                      tooltip: 'Clear search',
                                      icon: const Icon(Icons.cancel_outlined),
                                      onPressed: () {
                                        search.clear();
                                        filter('');
                                        FocusScope.of(context).unfocus();
                                      },
                                    ),
                            ),
                          ),
                        ],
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
                      padding: const EdgeInsets.fromLTRB(14, 0, 14, 110),
                      itemCount: d.people.length + 2,
                      itemBuilder: (context, i) {
                        if (i == 0) return _syncBar(context, d);
                        if (i == d.people.length + 1)
                          return _footer(context, d);
                        return _row(context, d, i);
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

  Widget _header(BuildContext context, Directory d) {
    return Column(
      children: [
        Row(
          children: [
            const Brand(size: 27),
            const SizedBox(width: 8),
            const Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  'ContactFlow',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -.5,
                  ),
                ),
              ),
            ),
            IconButton(
              tooltip: 'Change theme',
              color: Colors.white,
              onPressed: d.theme,
              icon: Icon(
                d.dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
              ),
            ),
            PopupMenuButton<Order>(
              tooltip: 'Sort contacts',
              icon: const Icon(Icons.sort_rounded, color: Colors.white),
              initialValue: d.order,
              onSelected: d.sort,
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: Order.recent,
                  child: Text('Recently changed'),
                ),
                PopupMenuItem(value: Order.name, child: Text('Name A–Z')),
                PopupMenuItem(value: Order.city, child: Text('City A–Z')),
              ],
            ),
          ],
        ),
        const SizedBox(height: 10),
        Align(
          alignment: Alignment.centerLeft,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              children: [
                Text(
                  d.query.isEmpty ? 'My contacts' : 'Search results',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 32,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -1.25,
                  ),
                ),
                const SizedBox(width: 12),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xffb8fbdb),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    '${d.people.length}',
                    style: const TextStyle(
                      color: Color(0xff163e3b),
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
      ],
    );
  }

  Widget _syncBar(BuildContext context, Directory d) {
    final colors = context.colors;
    final failed = d.jobs
        .where((j) => j.person.status == SyncState.failed)
        .length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 15, 6, 15),
      child: Row(
        children: [
          Icon(
            d.online ? Icons.cloud_outlined : Icons.cloud_off_outlined,
            size: 17,
            color: failed > 0 ? colors.error : colors.primary,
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
                if (d.jobs.isNotEmpty) '${d.jobs.length} pending',
                if (failed > 0) '$failed failed',
              ].join('  ·  '),
              style: TextStyle(
                fontSize: 13,
                color: failed > 0 ? colors.error : colors.onSurfaceVariant,
              ),
            ),
          ),
          if (d.jobs.isNotEmpty && d.online)
            TextButton(
              onPressed: d.syncing ? null : () => d.flush(force: true),
              child: const Text('Retry now'),
            ),
        ],
      ),
    );
  }

  Widget _footer(BuildContext context, Directory d) {
    final colors = context.colors;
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
            TextButton(onPressed: d.retryPage, child: const Text('Retry')),
          ],
        ),
      );
    if (d.people.isEmpty)
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 12),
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
              style: Theme.of(context).textTheme.titleLarge,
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
      return TextButton(onPressed: d.next, child: const Text('Load more'));
    return const SizedBox.shrink();
  }

  Widget _row(BuildContext context, Directory d, int i) {
    final p = d.people[i - 1];
    final colors = context.colors;
    return Padding(
      key: ValueKey(p.id),
      padding: const EdgeInsets.only(bottom: 9),
      child: Material(
        color: colors.surfaceContainerLowest,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: colors.outlineVariant.withValues(alpha: .34)),
          borderRadius: BorderRadius.circular(22),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () {
            FocusScope.of(context).unfocus();
            context.push('/person', extra: p);
          },
          onLongPress: () => confirmRemoval(context, d, p),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 2, 14),
            child: Row(
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Hero(
                      tag: p.id,
                      child: Material(
                        color: Colors.transparent,
                        child: Avatar(p, size: 54),
                      ),
                    ),
                    Positioned(
                      right: -4,
                      bottom: -4,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: colors.surfaceContainerLowest,
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(3),
                          child: Status(p.status),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        p.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -.4,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        p.phone.isEmpty ? 'No phone' : p.phone,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          color: colors.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        p.email.isEmpty ? 'No email' : p.email,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          height: 1.5,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  tooltip: 'Actions for ${p.label}',
                  icon: const Icon(Icons.more_vert_rounded),
                  onSelected: (action) {
                    if (action == 'edit') {
                      context.push('/edit', extra: p);
                    } else {
                      confirmRemoval(context, d, p);
                    }
                  },
                  itemBuilder: (_) => [
                    const PopupMenuItem(
                      value: 'edit',
                      child: Row(
                        children: [
                          Icon(Icons.edit_outlined),
                          SizedBox(width: 12),
                          Text('Edit'),
                        ],
                      ),
                    ),
                    PopupMenuItem(
                      value: 'delete',
                      child: Row(
                        children: [
                          Icon(Icons.delete_outline, color: colors.error),
                          const SizedBox(width: 12),
                          Flexible(
                            child: Text(
                              'Delete contact',
                              style: TextStyle(color: colors.error),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
