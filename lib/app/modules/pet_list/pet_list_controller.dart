import 'package:dio/dio.dart';
import 'package:get/get.dart';
import 'package:pets/app/data/models/auth_session.dart';
import 'package:pets/app/data/models/owned_pet.dart';
import 'package:pets/app/data/models/shared_pet_preview.dart';
import 'package:pets/app/data/repositories/local/pet_repository.dart';
import 'package:pets/app/data/repositories/remote/user_repository.dart';
import 'package:pets/app/routes/app_routes.dart';

class PetListController extends GetxController {
  final PetRepository _petRepository = Get.find<PetRepository>();
  final UserRepository _userRepository = Get.find<UserRepository>();
  final RxList<OwnedPet> pets = <OwnedPet>[].obs;
  final RxBool isLoading = false.obs;
  final RxBool isSaving = false.obs;
  final RxnString loadError = RxnString();
  final RxnString saveError = RxnString();
  final RxnString sharingPetId = RxnString();

  @override
  void onReady() {
    super.onReady();
    getPets();
  }

  Future<void> getPets() async {
    if (isLoading.value || isSaving.value) return;
    isLoading.value = true;
    loadError.value = null;
    try {
      final loaded = await _petRepository.listOwned();
      if (!isClosed) pets.assignAll(loaded);
    } on SessionExpired {
      _returnToLogin();
    } catch (_) {
      if (!isClosed) loadError.value = 'pet_list_failed';
    } finally {
      if (!isClosed) isLoading.value = false;
    }
  }

  Future<bool> save(PetProfileInput profile, {OwnedPet? original}) async {
    if (isSaving.value || isLoading.value) return false;
    isSaving.value = true;
    saveError.value = null;
    try {
      final pet = original == null
          ? await _petRepository.create(profile)
          : await _petRepository.update(original, profile);
      if (isClosed) return false;

      final index = pets.indexWhere((item) => item.id == pet.id);
      if (index == -1) {
        pets.insert(0, pet);
      } else {
        pets[index] = pet;
      }
      return true;
    } on SessionExpired {
      _returnToLogin();
      return false;
    } on DioError catch (error) {
      if (!isClosed) {
        saveError.value = error.response?.statusCode == 422
            ? 'pet_invalid_fields'
            : 'pet_save_failed';
      }
      return false;
    } catch (_) {
      if (!isClosed) saveError.value = 'pet_save_failed';
      return false;
    } finally {
      if (!isClosed) isSaving.value = false;
    }
  }

  Future<SharedPetPreview> previewShare(String petId,
      {bool? includeEmergencyContact}) async {
    try {
      return await _petRepository.previewShare(
        petId,
        includeEmergencyContact: includeEmergencyContact,
      );
    } on SessionExpired {
      _returnToLogin();
      rethrow;
    }
  }

  Future<Uri?> share(String petId, {bool? includeEmergencyContact}) =>
      _withShareOperation(
        petId,
        'share_link_failed',
        () => _petRepository.share(petId,
            includeEmergencyContact: includeEmergencyContact),
      );

  Future<bool> revokeShare(String petId) async =>
      await _withShareOperation(petId, 'revoke_link_failed', () async {
        await _petRepository.revokeShare(petId);
        return true;
      }) ??
      false;

  Future<T?> _withShareOperation<T>(
    String petId,
    String errorKey,
    Future<T> Function() operation,
  ) async {
    if (sharingPetId.value != null) return null;
    sharingPetId.value = petId;
    try {
      final result = await operation();
      return isClosed ? null : result;
    } on SessionExpired {
      _returnToLogin();
      return null;
    } catch (_) {
      if (!isClosed) Get.snackbar('share_profile'.tr, errorKey.tr);
      return null;
    } finally {
      if (!isClosed) sharingPetId.value = null;
    }
  }

  void logout() {
    _userRepository.logout();
    Get.offAllNamed(AppRoutes.SPLASH_MENU);
  }

  void _returnToLogin() {
    if (isClosed) return;
    Get.offAllNamed(AppRoutes.LOGIN);
    Get.snackbar('login'.tr, 'session_expired'.tr);
  }
}
