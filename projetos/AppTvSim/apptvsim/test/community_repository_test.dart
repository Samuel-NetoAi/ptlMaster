import 'dart:convert';

import 'package:apptvsim/app/network/api_client.dart';
import 'package:apptvsim/features/auth/data/auth_repository.dart';
import 'package:apptvsim/features/communities/data/community_repository.dart';
import 'package:apptvsim/features/communities/data/models/community.dart';
import 'package:apptvsim/features/communities/data/models/community_member.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Adapter roteado por (método, caminho) — simula as respostas exatas dos
/// endpoints de Comunidades já implementados no backend (mesmo contrato
/// verificado nos controllers/OpenAPI), sem precisar de rede real.
class _ScriptedAdapter implements HttpClientAdapter {
  _ScriptedAdapter(this._handlers);

  final Map<String, ResponseBody Function(RequestOptions options)> _handlers;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final key = '${options.method} ${options.path}';
    final handler = _handlers[key];
    if (handler == null) {
      throw StateError('Sem script pra "$key" no teste.');
    }
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _json(Map<String, dynamic> data, int statusCode) =>
    ResponseBody.fromString(
      jsonEncode(data),
      statusCode,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );

void main() {
  // Necessário pro transformer JSON do Dio, que depende do binding do
  // Flutter estar inicializado mesmo fora de testWidgets.
  TestWidgetsFlutterBinding.ensureInitialized();

  // AuthInterceptor lê o token via flutter_secure_storage em toda
  // requisição — sem plugin real disponível em `flutter test`, mocka o
  // channel pra sempre devolver "sem token" em vez de MissingPluginException.
  const secureStorageChannel = MethodChannel(
    'plugins.it_nomads.com/flutter_secure_storage',
  );
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(secureStorageChannel, (call) async {
        if (call.method == 'readAll') return <String, String>{};
        return null;
      });

  setUpAll(ApiClient.init);

  group('modelos', () {
    test('Community.fromJson', () {
      final community = Community.fromJson({
        'id': 'c1',
        'name': 'Fãs de Jerusa Defende',
        'description': 'Comunidade oficial',
        'visibility': 'private',
        'member_count': 42,
        'is_admin': true,
        'created_at': '2026-07-08T12:00:00Z',
      });

      expect(community.name, 'Fãs de Jerusa Defende');
      expect(community.isPrivate, isTrue);
      expect(community.isAdmin, isTrue);
      expect(community.memberCount, 42);
    });

    test('CommunityMembership.fromJson', () {
      final membership = CommunityMembership.fromJson({
        'community_id': 'c1',
        'role': 'member',
        'status': 'requested',
        'joined_at': null,
      });

      expect(membership.role, CommunityRole.member);
      expect(membership.status, CommunityMemberStatus.requested);
      expect(membership.joinedAt, isNull);
    });
  });

  group('CommunityRepository', () {
    test(
      'create() envia visibility e faz parse da comunidade criada',
      () async {
        ApiClient.instance.dio.httpClientAdapter = _ScriptedAdapter({
          'POST /communities': (options) {
            final body = options.data as Map;
            expect(body['name'], 'Fãs de Jerusa Defende');
            expect(body['visibility'], 'private');
            return _json({
              'data': {
                'id': 'c1',
                'name': 'Fãs de Jerusa Defende',
                'description': null,
                'visibility': 'private',
                'member_count': 1,
                'is_admin': true,
                'created_at': '2026-07-09T10:00:00Z',
              },
            }, 201);
          },
        });

        final community = await CommunityRepository.instance.create(
          name: 'Fãs de Jerusa Defende',
          visibility: CommunityVisibility.private,
        );

        expect(community.id, 'c1');
        expect(community.isPrivate, isTrue);
        expect(community.isAdmin, isTrue);
      },
    );

    test('create() com nome inválido propaga a mensagem do backend', () async {
      ApiClient.instance.dio.httpClientAdapter = _ScriptedAdapter({
        'POST /communities': (_) => _json({
          'error': {
            'code': 'VALIDATION_ERROR',
            'message': 'O campo name é obrigatório.',
            'details': {
              'name': ['O campo name é obrigatório.'],
            },
          },
        }, 422),
      });

      await expectLater(
        CommunityRepository.instance.create(name: ''),
        throwsA(
          isA<AuthException>().having(
            (e) => e.message,
            'message',
            'O campo name é obrigatório.',
          ),
        ),
      );
    });

    test('join() em comunidade pública retorna status active', () async {
      ApiClient.instance.dio.httpClientAdapter = _ScriptedAdapter({
        'POST /communities/c1/join': (_) => _json({
          'data': {
            'community_id': 'c1',
            'role': 'member',
            'status': 'active',
            'joined_at': '2026-07-09T10:05:00Z',
          },
        }, 201),
      });

      final membership = await CommunityRepository.instance.join('c1');
      expect(membership.status, CommunityMemberStatus.active);
    });

    test('join() em comunidade privada retorna status requested', () async {
      ApiClient.instance.dio.httpClientAdapter = _ScriptedAdapter({
        'POST /communities/c2/join': (_) => _json({
          'data': {
            'community_id': 'c2',
            'role': 'member',
            'status': 'requested',
            'joined_at': null,
          },
        }, 201),
      });

      final membership = await CommunityRepository.instance.join('c2');
      expect(membership.status, CommunityMemberStatus.requested);
    });

    test('invite() com sucesso faz parse do membro convidado', () async {
      ApiClient.instance.dio.httpClientAdapter = _ScriptedAdapter({
        'POST /communities/c1/invite': (options) {
          final body = options.data as Map;
          expect(body['email'], 'convidado@exemplo.com');
          return _json({
            'data': {
              'user': {
                'id': 'u9',
                'name': 'Convidado Exemplo',
                'avatar_url': null,
              },
              'role': 'member',
              'status': 'invited',
              'joined_at': null,
            },
          }, 201);
        },
      });

      final member = await CommunityRepository.instance.invite(
        'c1',
        email: 'convidado@exemplo.com',
      );

      expect(member.user.name, 'Convidado Exemplo');
      expect(member.status, CommunityMemberStatus.invited);
    });

    test(
      'invite() sem ser admin propaga erro 403 como AuthException',
      () async {
        ApiClient.instance.dio.httpClientAdapter = _ScriptedAdapter({
          'POST /communities/c1/invite': (_) => _json({
            'error': {
              'code': 'FORBIDDEN',
              'message':
                  'Apenas administradores da comunidade podem convidar '
                  'membros.',
              'details': null,
            },
          }, 403),
        });

        await expectLater(
          CommunityRepository.instance.invite('c1', email: 'x@x.com'),
          throwsA(
            isA<AuthException>().having(
              (e) => e.message,
              'message',
              'Apenas administradores da comunidade podem convidar membros.',
            ),
          ),
        );
      },
    );

    test('posts() propaga 403 quando o usuário não é membro ativo', () async {
      ApiClient.instance.dio.httpClientAdapter = _ScriptedAdapter({
        'GET /communities/c1/posts': (_) => _json({
          'error': {
            'code': 'FORBIDDEN',
            'message':
                'Apenas membros da comunidade podem acessar este conteúdo.',
            'details': null,
          },
        }, 403),
      });

      await expectLater(
        CommunityRepository.instance.posts('c1'),
        throwsA(
          isA<DioException>().having(
            (e) => e.response?.statusCode,
            'statusCode',
            403,
          ),
        ),
      );
    });

    test('trending() faz parse da lista com score', () async {
      ApiClient.instance.dio.httpClientAdapter = _ScriptedAdapter({
        'GET /communities/c1/posts/trending': (_) => _json({
          'data': [
            {
              'post': {
                'id': 'p1',
                'community_id': 'c1',
                'user': {'id': 'u1', 'name': 'Jerusa', 'avatar_url': null},
                'body': 'Bastidores!',
                'media_url': null,
                'media_type': null,
                'views_count': 340,
                'created_at': '2026-07-09T09:00:00Z',
              },
              'score': 12.5,
            },
          ],
        }, 200),
      });

      final trending = await CommunityRepository.instance.trending('c1');
      expect(trending, hasLength(1));
      expect(trending.single.score, 12.5);
      expect(trending.single.post.viewsCount, 340);
    });
  });
}
