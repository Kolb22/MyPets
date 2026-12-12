class EmergencyContact {
  const EmergencyContact({required this.name, required this.phone});

  EmergencyContact.fromJson(Map<String, dynamic> json)
      : name = json['name'] as String,
        phone = json['phone'] as String;

  final String name;
  final String phone;

  Map<String, String> toJson() => {'name': name, 'phone': phone};
}

class OwnedPet {
  OwnedPet.fromJson(Map<String, dynamic> json)
      : id = json['id'] as String,
        name = json['name'] as String,
        feedingInstructions = json['feedingInstructions'] as String?,
        routines = json['routines'] as String?,
        medicationInstructions = json['medicationInstructions'] as String?,
        emergencyContact = json['emergencyContact'] == null
            ? null
            : EmergencyContact.fromJson(
                json['emergencyContact'] as Map<String, dynamic>,
              );

  final String id;
  final String name;
  final String? feedingInstructions;
  final String? routines;
  final String? medicationInstructions;
  final EmergencyContact? emergencyContact;
}

class PetProfileInput {
  const PetProfileInput({
    required this.name,
    this.feedingInstructions,
    this.routines,
    this.medicationInstructions,
    this.emergencyContact,
  });

  final String name;
  final String? feedingInstructions;
  final String? routines;
  final String? medicationInstructions;
  final EmergencyContact? emergencyContact;

  Map<String, dynamic> toJson() => {
        'name': name,
        'feedingInstructions': feedingInstructions,
        'routines': routines,
        'medicationInstructions': medicationInstructions,
        'emergencyContact': emergencyContact?.toJson(),
      };

  Map<String, dynamic> changesFrom(OwnedPet original) => {
        if (name != original.name) 'name': name,
        if (feedingInstructions != original.feedingInstructions)
          'feedingInstructions': feedingInstructions,
        if (routines != original.routines) 'routines': routines,
        if (medicationInstructions != original.medicationInstructions)
          'medicationInstructions': medicationInstructions,
        if (emergencyContact?.name != original.emergencyContact?.name ||
            emergencyContact?.phone != original.emergencyContact?.phone)
          'emergencyContact': emergencyContact?.toJson(),
      };
}
