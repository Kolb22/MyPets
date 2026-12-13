import 'package:dio/dio.dart';
import 'package:get/get.dart';
import 'package:pets/app/data/dto/user_to.dart';
import 'package:pets/app/data/models/auth_session.dart';
import 'package:pets/app/data/providers/remote/user_api.dart';

class UserRepository {
  final UserApi _api = Get.find<UserApi>();
  AuthSession? _session;

  Future<String> register(UserTO credentials) => _api.register(credentials);

  Future<void> login(UserTO credentials) async {
    _session = await _api.login(credentials);
  }

  void logout() => _session = null;

  Future<T> withSession<T>(Future<T> Function(String token) request) async {
    final session = _session;
    if (session == null || session.isExpired) {
      logout();
      throw const SessionExpired();
    }
    try {
      return await request(session.accessToken);
    } on DioError catch (error) {
      if (error.response?.statusCode != 401) rethrow;
      if (identical(_session, session)) logout();
      throw const SessionExpired();
    }
  }
}
