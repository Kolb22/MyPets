import 'package:dio/dio.dart';
import 'package:get/get.dart';
import 'package:pets/app/data/providers/local/mobile_provider.dart';
import 'package:pets/app/data/providers/local/pet_provider.dart';
import 'package:pets/app/data/providers/remote/pet_api.dart';
import 'package:pets/app/data/providers/remote/user_api.dart';
import 'package:pets/app/data/repositories/local/mobile_repository.dart';
import 'package:pets/app/data/repositories/local/pet_repository.dart';
import 'package:pets/app/data/repositories/remote/user_repository.dart';

class DependencyInjection {
  static void init() {
    const apiUrl = String.fromEnvironment(
      'MYPETS_API_URL',
      defaultValue: 'http://127.0.0.1:8080',
    );
    Get.put(
      Dio(BaseOptions(
          baseUrl: apiUrl, connectTimeout: 10000, receiveTimeout: 10000)),
      permanent: true,
    );
    Get.put(MobileProvider(), permanent: true);
    Get.put(PetProvider(), permanent: true);
    Get.put(UserApi(), permanent: true);
    Get.put(PetApi(), permanent: true);
    Get.put(MobileRepository(), permanent: true);
    Get.put(UserRepository(), permanent: true);
    Get.put(PetRepository(), permanent: true);
  }
}
