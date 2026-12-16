import 'package:contact_flow/data/remote.dart';
import 'package:contact_flow/domain/contacts.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Dio dio;
  late DummyUsers api;
  final requests = <RequestOptions>[];
  setUp(() {
    requests.clear();
    dio = DummyUsers.client();
    api = DummyUsers(dio);
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          requests.add(options);
          final q = options.queryParameters['q'];
          if (q == 'reject' || q == 'unavailable') {
            handler.reject(
              DioException(
                requestOptions: options,
                response: Response(
                  requestOptions: options,
                  statusCode: q == 'reject' ? 400 : 503,
                ),
              ),
            );
            return;
          }
          handler.resolve(
            Response(
              requestOptions: options,
              statusCode: 200,
              data: q == 'broken'
                  ? {}
                  : {
                      'users': [
                        {
                          'id': 1,
                          'firstName': 'Jay',
                          'lastName': 'Rao',
                          'address': {'city': 'Agra'},
                        },
                      ],
                      'total': 1,
                    },
            ),
          );
        },
      ),
    );
  });
  test('page and search use separate paths and explicit offsets', () async {
    final result = await api.page(0, '');
    expect(requests.single.uri.path, '/users');
    expect(result.contacts.single.city, 'Agra');
    await api.page(20, 'Jay');
    expect(requests.last.uri.path, '/users/search');
    expect(requests.last.queryParameters['skip'], 20);
  });
  test(
    'writes target the selected user and preserve multi-word names',
    () async {
      for (final action in ActionType.values) {
        await api.send((
          person: const Contact(id: 'a', remoteId: 1, name: 'Jay K Rao'),
          action: action,
          revision: 1,
          attempts: 0,
          due: 0,
        ));
      }
      expect(requests.map((r) => r.method), ['POST', 'PUT', 'DELETE']);
      expect(requests.first.uri.path, '/users/add');
      expect(requests.first.data['lastName'], 'K Rao');
      expect(requests.last.uri.path, '/users/1');
    },
  );
  test('bad responses have typed errors', () async {
    await expectLater(api.page(0, 'broken'), throwsA(NetworkFailure.malformed));
    await expectLater(api.page(0, 'reject'), throwsA(NetworkFailure.rejected));
    await expectLater(
      api.page(0, 'unavailable'),
      throwsA(NetworkFailure.unavailable),
    );
  });
}
