import 'package:dio/dio.dart';
import 'package:get/get.dart';
import 'package:pets/app/data/dto/user_to.dart';
import 'package:pets/app/data/repositories/remote/user_repository.dart';

class RegisterController extends GetxController {
  final UserRepository _repository = Get.find<UserRepository>();
  final RxBool isSubmitting = false.obs;
  final RxnString errorKey = RxnString();

  Future<String?> submit(String email, String password) async {
    if (isSubmitting.value) return null;
    isSubmitting.value = true;
    errorKey.value = null;

    try {
      final registeredEmail =
          await _repository.register(UserTO(email.trim(), password));
      return isClosed ? null : registeredEmail;
    } on DioError catch (error) {
      if (!isClosed) {
        errorKey.value = switch (error.response?.statusCode) {
          409 => 'register_email_in_use',
          422 => 'register_invalid_fields',
          _ => 'register_failed',
        };
      }
      return null;
    } catch (_) {
      if (!isClosed) errorKey.value = 'register_failed';
      return null;
    } finally {
      if (!isClosed) isSubmitting.value = false;
    }
  }
}
