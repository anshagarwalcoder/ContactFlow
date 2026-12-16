import 'package:equatable/equatable.dart';

enum SyncState { synced, pending, failed }

enum ActionType { create, update, delete }

enum Order { recent, name, city }

class Contact extends Equatable {
  final String id, name, email, phone, image, city, address, company, title;
  final int? remoteId;
  final SyncState status;
  const Contact({
    required this.id,
    required this.name,
    this.email = '',
    this.phone = '',
    this.remoteId,
    this.image = '',
    this.city = '',
    this.address = '',
    this.company = '',
    this.title = '',
    this.status = SyncState.synced,
  });

  String get label => name.trim().isEmpty ? 'Unnamed contact' : name;
  Map<String, dynamic> toJson() => {
    'id': id,
    'remoteId': remoteId,
    'name': name,
    'email': email,
    'phone': phone,
    'city': city,
    'address': address,
    'company': company,
    'title': title,
    'image': image,
    'status': status.name,
  };
  factory Contact.fromJson(Map<String, dynamic> row) => Contact(
    id: row['id'],
    remoteId: row['remoteId'],
    name: row['name'],
    email: row['email'],
    phone: row['phone'],
    image: row['image'],
    city: row['city'],
    address: row['address'],
    company: row['company'],
    title: row['title'],
    status: SyncState.values.byName(row['status']),
  );
  @override
  List<Object?> get props => toJson().values.toList();
}

typedef Batch = ({List<Contact> contacts, int total});
typedef Job = ({
  Contact person,
  ActionType action,
  int revision,
  int attempts,
  int due,
});

abstract interface class Contacts {
  Future<List<Contact>> list(String query, Order order);
  Future<void> save(Contact person);
  Future<void> remove(Contact person);
  Future<bool> fetch(int skip, String query);
  Future<List<Job>> pending();
  Future<void> retry();
}

class SaveContact {
  final Contacts repo;
  const SaveContact(this.repo);
  static String? name(String? s) =>
      (s ?? '').trim().isEmpty ? 'Enter a name' : null;
  static String? email(String? s) =>
      RegExp(r'^[^@\s]+@[^@\s.]+(?:\.[^@\s.]+)+$').hasMatch(s?.trim() ?? '')
      ? null
      : 'Enter a valid email address';
  static String? phone(String? s) {
    final v = s?.trim() ?? '';
    final count = v.replaceAll(RegExp(r'\D'), '').length;
    return RegExp(r'^\+?[0-9 ()-]+$').hasMatch(v) && count >= 7 && count <= 15
        ? null
        : 'Enter a phone number with 7–15 digits';
  }

  Future<void> call(Contact c) {
    final error = name(c.name) ?? email(c.email) ?? phone(c.phone);
    if (error != null) throw FormatException(error);
    return repo.save(c);
  }
}

enum NetworkFailure { offline, rejected, malformed, unavailable }

abstract interface class Synchronizer {
  Future<void> drain(bool Function() connected, void Function() changed);
}
