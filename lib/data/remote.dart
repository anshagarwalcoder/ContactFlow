import 'package:dio/dio.dart';
import '../domain/contacts.dart';

enum NetworkFailure { offline, rejected, malformed, unavailable }

abstract interface class Remote {
  Future<Batch> page(int skip, String query);
  Future<void> send(Job job);
}

class DummyUsers implements Remote {
  final Dio http;
  DummyUsers(this.http);
  static Dio client() => Dio(
    BaseOptions(
      baseUrl: 'https://dummyjson.com/users',
      connectTimeout: const Duration(seconds: 8),
      receiveTimeout: const Duration(seconds: 12),
      sendTimeout: const Duration(seconds: 10),
    ),
  );

  Future<T> _guard<T>(Future<T> Function() work) async {
    try {
      return await work();
    } on DioException catch (e) {
      final code = e.response?.statusCode ?? 0;
      if (code >= 400 && code < 500 && code != 429)
        throw NetworkFailure.rejected;
      if (code == 0) throw NetworkFailure.offline;
      throw NetworkFailure.unavailable;
    } on TypeError {
      throw NetworkFailure.malformed;
    }
  }

  static Contact decode(Map u) {
    String str(dynamic s) => s?.toString().trim() ?? '';
    final a = u['address'] as Map? ?? {};
    final company = u['company'] as Map? ?? {};
    final id = u['id'] as int;
    return Contact(
      id: 'remote-$id',
      remoteId: id,
      name: [str(u['firstName']), str(u['lastName'])].join(' ').trim(),
      email: str(u['email']),
      phone: str(u['phone']),
      image: str(u['image']),
      city: str(a['city']),
      address: [
        a['address'],
        a['state'],
        a['postalCode'],
        a['country'],
      ].map(str).where((s) => s.isNotEmpty).join(', '),
      company: str(company['name']),
      title: str(company['title']),
    );
  }

  @override
  Future<Batch> page(int skip, String query) => _guard(() async {
    final r = await http.get(
      query.isEmpty ? '' : '/search',
      queryParameters: {
        'skip': skip,
        'limit': 20,
        if (query.isNotEmpty) 'q': query,
        'select': 'firstName,lastName,email,phone,image,company,address',
      },
    );
    return (
      contacts: (r.data['users'] as List).map((e) => decode(e)).toList(),
      total: r.data['total'] as int,
    );
  });

  @override
  Future<void> send(Job job) => _guard(() async {
    final c = job.person;
    final parts = c.name.split(RegExp(r'\s+'));
    final body = {
      'firstName': parts.first,
      'lastName': parts.skip(1).join(' '),
      'email': c.email,
      'phone': c.phone,
      'address': {'city': c.city},
    };
    switch (job.action) {
      case ActionType.create:
        await http.post('/add', data: body);
      case ActionType.update:
        await http.put('/${c.remoteId}', data: body);
      case ActionType.delete:
        await http.delete('/${c.remoteId}');
    }
  });
}
