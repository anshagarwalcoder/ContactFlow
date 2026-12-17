part of 'app.dart';

Future<void> confirmRemoval(
  BuildContext context,
  Directory d,
  Contact c, {
  bool closeProfile = false,
}) async {
  FocusScope.of(context).unfocus();
  final remove = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (dialog) => AlertDialog(
      scrollable: true,
      icon: Center(child: Avatar(c, size: 64)),
      title: const Text('Delete contact?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            c.label,
            textAlign: TextAlign.center,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
          ),
          const SizedBox(height: 10),
          const Text(
            'This contact will be removed from your address book. You can’t undo this.',
            textAlign: TextAlign.center,
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialog).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: dialog.colors.error),
          onPressed: () => Navigator.of(dialog).pop(true),
          child: const Text('Delete'),
        ),
      ],
    ),
  );
  if (remove != true || !context.mounted) return;
  final messenger = ScaffoldMessenger.of(context);
  try {
    await d.mutate(c, delete: true);
    if (closeProfile && context.mounted) context.pop();
    messenger.showSnackBar(
      const SnackBar(
        content: Text('Contact deleted'),
        duration: Duration(seconds: 2),
      ),
    );
  } catch (_) {
    messenger.showSnackBar(
      const SnackBar(content: Text('Could not delete. Try again.')),
    );
  }
}

class Profile extends ConsumerWidget {
  final Contact person;
  const Profile(this.person, {super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(directory);
    final c = d.people.where((p) => p.id == person.id).firstOrNull ?? person;
    final items = [
      (Icons.phone_outlined, 'Phone', c.phone),
      (Icons.alternate_email, 'Email', c.email),
      (Icons.location_city_outlined, 'City', c.city),
      if (c.address.isNotEmpty) (Icons.place_outlined, 'Address', c.address),
      if (c.company.isNotEmpty) (Icons.business_outlined, 'Company', c.company),
      if (c.title.isNotEmpty) (Icons.badge_outlined, 'Role', c.title),
    ];
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Profile',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          TextButton.icon(
            icon: const Icon(Icons.edit_outlined),
            label: const Text('Edit'),
            onPressed: () async {
              final saved = await context.push<bool>('/edit', extra: c);
              if (saved == true && context.mounted) context.pop();
            },
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 6, 18, 10),
          child: FilledButton.tonalIcon(
            style: FilledButton.styleFrom(
              backgroundColor: context.colors.errorContainer,
              foregroundColor: context.colors.onErrorContainer,
              minimumSize: const Size(0, 50),
            ),
            icon: const Icon(Icons.delete_outline_rounded),
            label: const Text('Delete contact'),
            onPressed: () => confirmRemoval(context, d, c, closeProfile: true),
          ),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
            children: [
              InkPanel(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: 26,
                    horizontal: 16,
                  ),
                  child: Column(
                    children: [
                      Hero(
                        tag: c.id,
                        child: Material(
                          shape: const CircleBorder(),
                          color: Colors.white,
                          child: Padding(
                            padding: const EdgeInsets.all(4),
                            child: Avatar(c, size: 88),
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        c.label,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 27,
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          letterSpacing: -.8,
                        ),
                      ),
                      const SizedBox(height: 10),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: context.colors.surfaceContainerLowest,
                          borderRadius: BorderRadius.circular(24),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 5,
                          ),
                          child: Wrap(
                            spacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Status(c.status),
                              Text(switch (c.status) {
                                SyncState.synced => 'Synced',
                                SyncState.pending => 'Waiting to sync',
                                SyncState.failed => 'Sync failed',
                              }, style: const TextStyle(fontSize: 13)),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(6, 20, 0, 12),
                child: Text(
                  'Contact details',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
                ),
              ),
              Material(
                color: context.colors.surfaceContainerLowest,
                borderRadius: BorderRadius.circular(24),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    for (final (icon, label, value) in items)
                      InkWell(
                        onTap: value.isEmpty
                            ? null
                            : () async {
                                await Clipboard.setData(
                                  ClipboardData(text: value),
                                );
                                if (context.mounted)
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text('$label copied')),
                                  );
                              },
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Row(
                            children: [
                              CircleAvatar(
                                backgroundColor:
                                    context.colors.primaryContainer,
                                child: Icon(
                                  icon,
                                  color: context.colors.onPrimaryContainer,
                                  size: 19,
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      label,
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: context.colors.onSurfaceVariant,
                                      ),
                                    ),
                                    Text(
                                      value.isEmpty ? 'Not provided' : value,
                                      style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (value.isNotEmpty)
                                Icon(
                                  Icons.copy_rounded,
                                  size: 16,
                                  color: context.colors.onSurfaceVariant,
                                ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class Editor extends ConsumerStatefulWidget {
  final Contact? person;
  const Editor({super.key, this.person});
  @override
  ConsumerState<Editor> createState() => _EditorState();
}

class _EditorState extends ConsumerState<Editor> {
  final form = GlobalKey<FormState>();
  late final original =
      widget.person ?? Contact(id: const Uuid().v4(), name: '');
  late final fields = [
    original.name,
    original.email,
    original.phone,
    original.city,
  ].map((s) => TextEditingController(text: s)).toList();
  bool saving = false;
  @override
  void dispose() {
    for (final field in fields) {
      field.dispose();
    }
    super.dispose();
  }

  Future<void> submit() async {
    if (saving || !form.currentState!.validate()) return;
    setState(() => saving = true);
    try {
      final c = Contact.fromJson({
        ...original.toJson(),
        'name': fields[0].text.trim(),
        'email': fields[1].text.trim(),
        'phone': fields[2].text.trim(),
        'city': fields[3].text.trim(),
      });
      await ref.read(directory).mutate(c);
      if (mounted) context.pop(true);
    } catch (_) {
      if (!mounted) return;
      setState(() => saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not save. Try again.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final offline = !ref.watch(directory.select((d) => d.online));
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.person == null ? 'New contact' : 'Edit contact'),
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 580),
            child: Form(
              key: form,
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(22, 18, 22, 36),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    InkPanel(
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          children: [
                            Center(
                              child: ValueListenableBuilder(
                                valueListenable: fields.first,
                                builder: (_, value, __) =>
                                    value.text.trim().isEmpty
                                    ? CircleAvatar(
                                        radius: 42,
                                        backgroundColor:
                                            context.colors.primaryContainer,
                                        child: const Icon(
                                          Icons.person_outline_rounded,
                                          size: 42,
                                        ),
                                      )
                                    : Avatar(
                                        Contact(
                                          id: original.id,
                                          name: value.text,
                                          image: original.image,
                                        ),
                                        size: 84,
                                      ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            ValueListenableBuilder(
                              valueListenable: fields.first,
                              builder: (_, v, __) => Text(
                                v.text.trim().isEmpty
                                    ? 'New contact'
                                    : v.text.trim(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    for (int i = 0; i < 4; i++)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: TextFormField(
                          controller: fields[i],
                          enabled: !saving,
                          validator: [
                            SaveContact.name,
                            SaveContact.email,
                            SaveContact.phone,
                            null,
                          ][i],
                          textInputAction: i == 3
                              ? TextInputAction.done
                              : TextInputAction.next,
                          keyboardType: [
                            TextInputType.name,
                            TextInputType.emailAddress,
                            TextInputType.phone,
                            TextInputType.text,
                          ][i],
                          textCapitalization: i == 0 || i == 3
                              ? TextCapitalization.words
                              : TextCapitalization.none,
                          decoration: InputDecoration(
                            labelText: [
                              'Full name',
                              'Email',
                              'Phone',
                              'City (optional)',
                            ][i],
                            errorMaxLines: 3,
                            prefixIcon: Icon(
                              [
                                Icons.person_outline,
                                Icons.alternate_email,
                                Icons.local_phone_outlined,
                                Icons.location_city_outlined,
                              ][i],
                            ),
                          ),
                        ),
                      ),
                    if (offline)
                      const Padding(
                        padding: EdgeInsets.only(bottom: 16),
                        child: Text(
                          'Offline · Changes will sync when you reconnect.',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    FilledButton(
                      onPressed: saving ? null : submit,
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 18),
                      ),
                      child: Text(saving ? 'Saving…' : 'Save contact'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
