import 'owned_pet.dart';

class SharedPetPreview {
  SharedPetPreview.fromJson(Map<String, dynamic> json)
      : name = json['name'] as String,
        feedingInstructions = json['feedingInstructions'] as String?,
        routines = json['routines'] as String?,
        medicationInstructions = json['medicationInstructions'] as String?,
        canIncludeEmergencyContact = json['canIncludeEmergencyContact'] as bool,
        emergencyContact = json['emergencyContact'] == null
            ? null
            : EmergencyContact.fromJson(
                json['emergencyContact'] as Map<String, dynamic>,
              );

  final String name;
  final String? feedingInstructions;
  final String? routines;
  final String? medicationInstructions;
  final bool canIncludeEmergencyContact;
  final EmergencyContact? emergencyContact;
}
