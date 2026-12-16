part of 'app.dart';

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
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 48),
            children: [
              Center(child: Avatar(c, size: 104)),
              const SizedBox(height: 16),
              Text(
                c.label,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -.7,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 6,
                children: [
                  Status(c.status),
                  Text(switch (c.status) {
                    SyncState.synced => 'Synced',
                    SyncState.pending => 'Waiting to sync',
                    SyncState.failed => 'Sync failed',
                  }),
                ],
              ),
              const SizedBox(height: 26),
              Material(
                color: context.colors.surfaceContainerLowest,
                borderRadius: BorderRadius.circular(24),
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
                          padding: const EdgeInsets.all(18),
                          child: Row(
                            children: [
                              Icon(icon, color: context.colors.primary),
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
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (value.isNotEmpty)
                                const Icon(Icons.copy_rounded, size: 16),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 22),
              TextButton.icon(
                style: TextButton.styleFrom(
                  foregroundColor: context.colors.error,
                ),
                icon: const Icon(Icons.delete_outline),
                label: const Text('Delete contact'),
                onPressed: () async {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('Delete contact?'),
                      content: const Text(
                        'This will remove the contact from your address book.',
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: const Text('Cancel'),
                        ),
                        FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: ctx.colors.error,
                          ),
                          onPressed: () => Navigator.pop(ctx, true),
                          child: const Text('Delete'),
                        ),
                      ],
                    ),
                  );
                  if (ok != true || !context.mounted) return;
                  try {
                    await d.mutate(c, delete: true);
                    if (context.mounted) context.pop();
                  } catch (_) {
                    if (context.mounted)
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Could not delete. Try again.'),
                        ),
                      );
                  }
                },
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
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 580),
            child: Form(
              key: form,
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(22, 18, 22, 36),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: ValueListenableBuilder(
                        valueListenable: fields.first,
                        builder: (_, value, __) => value.text.trim().isEmpty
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
                    const SizedBox(height: 30),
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
