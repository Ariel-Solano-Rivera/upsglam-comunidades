import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:upsglam/core/upsglam_api.dart';
import 'package:upsglam/models/app_models.dart';
import 'package:upsglam/widgets/common.dart';

const _group = {
  'id': 'g1',
  'slug': 'robotica',
  'name': 'Robótica',
  'category': 'Tecnología',
  'visibility': 'private',
  'is_joined': true,
  'my_role': 'owner',
};

Future<T> _withServer<T>(
  Future<http.Response> Function(http.Request request) handler,
  Future<T> Function(UpsGlamApi api) body,
) => http.runWithClient(
  () => body(UpsGlamApi(baseUrl: 'http://server', token: 'jwt')),
  () => MockClient(handler),
);

void main() {
  test('crear un grupo envía los datos y reconoce a quien lo creó', () async {
    late http.Request sent;
    final row = await _withServer(
      (request) async {
        sent = request;
        return http.Response.bytes(utf8.encode(jsonEncode(_group)), 201);
      },
      (api) => api.createCommunity(
        name: 'Robótica',
        description: '',
        category: 'Tecnología',
        visibility: 'private',
      ),
    );
    expect(sent.method, 'POST');
    expect(sent.url.path, '/api/v1/communities');
    expect(sent.headers['Authorization'], 'Bearer jwt');
    expect(jsonDecode(sent.body)['visibility'], 'private');

    final community = Community.fromApi(row);
    expect(community.isOwner, isTrue);
    expect(community.canManage, isTrue);
    expect(community.isPrivate, isTrue);
    expect(community.isVerified, isFalse);
  });

  test('un miembro común no administra', () {
    final member = Community.fromApi({..._group, 'my_role': 'member'});
    expect(member.canManage, isFalse);
    final visitor = Community.fromApi({..._group, 'my_role': null});
    expect(visitor.canManage, isFalse);
  });

  test('buscar personas codifica el texto y lee el resultado', () async {
    late Uri url;
    final rows = await _withServer((request) async {
      url = request.url;
      return http.Response(
        jsonEncode([
          {'id': 'u1', 'username': 'ana.ups', 'display_name': 'Ana'},
        ]),
        200,
      );
    }, (api) => api.searchUsers(' ana & co '));
    expect(url.queryParameters['search'], 'ana & co');
    expect(Person.fromApi(rows.single).displayName, 'Ana');
  });

  test('sin conexión se muestra un mensaje que se puede resolver', () async {
    await expectLater(
      _withServer(
        (_) async => throw const SocketException('x'),
        (api) => api.members('g1'),
      ),
      throwsA(
        isA<ApiFailure>().having(
          (error) => error.message,
          'message',
          contains('Conexión con la API'),
        ),
      ),
    );
  });

  testWidgets('quien administra no sale del grupo con un toque', (
    tester,
  ) async {
    var opened = 0;
    var left = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CommunityListTile(
            community: Community.fromApi(_group),
            joined: true,
            onTap: () => opened++,
            onJoin: () => left++,
          ),
        ),
      ),
    );
    await tester.tap(find.text('Administrar'));
    expect(opened, 1);
    expect(left, 0);
  });
}
