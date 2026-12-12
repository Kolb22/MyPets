import 'package:get/get.dart';
import 'package:pets/app/data/models/owned_pet.dart';
import 'package:pets/app/data/models/shared_pet_preview.dart';
import 'package:pets/app/data/models/pet.dart';
import 'package:pets/app/data/providers/local/pet_provider.dart';
import 'package:pets/app/data/providers/remote/pet_api.dart';
import 'package:pets/app/data/repositories/remote/user_repository.dart';

class PetRepository {
  final PetProvider _petProvider = Get.find<PetProvider>();
  final PetApi _api = Get.find<PetApi>();
  final UserRepository _user = Get.find<UserRepository>();

  Future<List<Pet>> getPets() => _petProvider.getPets();

  Future<List<OwnedPet>> listOwned() => _user.withSession(_api.list);

  Future<SharedPetPreview> previewShare(String petId,
          {bool? includeEmergencyContact}) =>
      _user.withSession((token) => _api.previewShare(
            token,
            petId,
            includeEmergencyContact: includeEmergencyContact,
          ));

  Future<Uri> share(String petId, {bool? includeEmergencyContact}) =>
      _user.withSession((token) => _api.share(
            token,
            petId,
            includeEmergencyContact: includeEmergencyContact,
          ));

  Future<void> revokeShare(String petId) =>
      _user.withSession((token) => _api.revokeShare(token, petId));

  Future<OwnedPet> create(PetProfileInput profile) =>
      _user.withSession((token) => _api.create(token, profile));

  Future<OwnedPet> update(OwnedPet original, PetProfileInput profile) =>
      _user.withSession((token) => _api.update(token, original, profile));
}
