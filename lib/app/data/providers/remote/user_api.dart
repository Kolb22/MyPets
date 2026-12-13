import 'package:dio/dio.dart';
import 'package:get/get.dart';
import 'package:pets/app/data/dto/user_to.dart';
import 'package:pets/app/data/models/auth_session.dart';

class UserApi {
  final Dio _dio = Get.find<Dio>();

  Future<String> register(UserTO credentials) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/api/v1/auth/register',
      data: {'email': credentials.email, 'password': credentials.password},
    );
    return response.data!['email'] as String;
  }

  Future<AuthSession> login(UserTO credentials) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/api/v1/auth/login',
      data: {'email': credentials.email, 'password': credentials.password},
    );
    return AuthSession.fromJson(response.data!);
  }
}
