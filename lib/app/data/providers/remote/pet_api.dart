import 'package:dio/dio.dart';
import 'package:get/get.dart';
import 'package:pets/app/data/models/owned_pet.dart';
import 'package:pets/app/data/models/shared_pet_preview.dart';

class PetApi {
  static const _petsPath = '/api/v1/pets';
  final Dio _dio = Get.find<Dio>();

  Future<List<OwnedPet>> list(String token) async {
    final response = await _dio.get<Map<String, dynamic>>(
      _petsPath,
      options: _authenticated(token),
    );
    return (response.data!['items'] as List<dynamic>)
        .map((item) => OwnedPet.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  Future<OwnedPet> create(String token, PetProfileInput profile) async {
    final response = await _dio.post<Map<String, dynamic>>(
      _petsPath,
      data: profile.toJson(),
      options: _authenticated(token),
    );
    return OwnedPet.fromJson(response.data!);
  }

  Future<OwnedPet> update(
    String token,
    OwnedPet original,
    PetProfileInput profile,
  ) async {
    final response = await _dio.patch<Map<String, dynamic>>(
      '$_petsPath/${Uri.encodeComponent(original.id)}',
      data: profile.changesFrom(original),
      options: _authenticated(token),
    );
    return OwnedPet.fromJson(response.data!);
  }

  Future<SharedPetPreview> previewShare(
    String token,
    String petId, {
    bool? includeEmergencyContact,
  }) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '$_petsPath/${Uri.encodeComponent(petId)}/share/preview',
      queryParameters: {
        if (includeEmergencyContact != null)
          'includeEmergencyContact': includeEmergencyContact,
      },
      options: _authenticated(token),
    );
    return SharedPetPreview.fromJson(response.data!);
  }

  Future<Uri> share(String token, String petId,
      {bool? includeEmergencyContact}) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '$_petsPath/${Uri.encodeComponent(petId)}/share',
      data: includeEmergencyContact == null
          ? null
          : {'includeEmergencyContact': includeEmergencyContact},
      options: _authenticated(token),
    );
    final rawUrl = response.data?['url'];
    final link = rawUrl is String ? Uri.tryParse(rawUrl) : null;
    if (link == null ||
        (link.scheme != 'http' && link.scheme != 'https') ||
        link.host.isEmpty ||
        link.userInfo.isNotEmpty) {
      throw const FormatException('Invalid pet share URL');
    }
    return link;
  }

  Future<void> revokeShare(String token, String petId) async {
    await _dio.delete<void>(
      '$_petsPath/${Uri.encodeComponent(petId)}/share',
      options: _authenticated(token),
    );
  }

  Options _authenticated(String token) => Options(
      headers: {'Authorization': 'Bearer $token'}, followRedirects: false);
}
