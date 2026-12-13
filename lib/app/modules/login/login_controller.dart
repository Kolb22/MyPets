import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:pets/app/data/dto/user_to.dart';
import 'package:pets/app/data/repositories/local/pet_repository.dart';
import 'package:pets/app/data/repositories/remote/user_repository.dart';
import 'package:pets/app/routes/app_routes.dart';

class LoginController extends GetxController {
  final PetRepository _petRepository = Get.find<PetRepository>();
  final UserRepository _userRepository = Get.find<UserRepository>();
  final TextEditingController petCodeController = TextEditingController();
  final RxBool isSubmitting = false.obs;
  final RxnString errorKey = RxnString();

  late final TextEditingController emailController = TextEditingController(
    text: Get.arguments is String ? Get.arguments as String : '',
  );
  String password = '';

  Future<void> submit() async {
    if (isSubmitting.value) return;
    final email = emailController.text.trim();
    if (email.isEmpty || password.isEmpty) {
      errorKey.value = 'credentials_required';
      return;
    }

    isSubmitting.value = true;
    errorKey.value = null;
    try {
      await _userRepository.login(UserTO(email, password));
      if (isClosed) return;
      password = '';
      Get.offAllNamed(AppRoutes.PETS);
    } on DioError catch (error) {
      if (!isClosed) {
        errorKey.value = error.response?.statusCode == 401
            ? 'incorrect_credentials'
            : 'api_unavailable';
      }
    } catch (_) {
      if (!isClosed) errorKey.value = 'api_unavailable';
    } finally {
      if (!isClosed) isSubmitting.value = false;
    }
  }

  void forgotPassword() => Get.snackbar('forgot_password'.tr, 'coming_soon'.tr);

  Future<void> submitPetCode() async {
    final code = petCodeController.text.trim();
    if (code.isEmpty) {
      Get.snackbar('pet_code'.tr, 'pet_code_required'.tr);
      return;
    }

    final pets = await _petRepository.getPets();
    if (isClosed) return;
    for (final pet in pets) {
      if (pet.code.toLowerCase() == code.toLowerCase()) {
        Get.toNamed(AppRoutes.PET, arguments: pet);
        return;
      }
    }
    Get.snackbar('pet_code'.tr, 'pet_code_not_found'.tr);
  }

  @override
  void onClose() {
    emailController.dispose();
    petCodeController.dispose();
    super.onClose();
  }
}
