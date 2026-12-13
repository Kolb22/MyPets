import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:pets/app/data/models/owned_pet.dart';

import 'pet_list_controller.dart';

Future<void> showPetForm(
  BuildContext context,
  PetListController controller, {
  OwnedPet? original,
}) async {
  if (controller.isSaving.value || controller.isLoading.value) return;
  controller.saveError.value = null;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    isDismissible: false,
    enableDrag: false,
    builder: (context) => PetForm(controller: controller, original: original),
  );
}

class PetForm extends StatefulWidget {
  const PetForm({super.key, required this.controller, this.original});

  final PetListController controller;
  final OwnedPet? original;

  @override
  State<PetForm> createState() => _PetFormState();
}

class _PetFormState extends State<PetForm> {
  final _form = GlobalKey<FormState>();
  late final _contactName = TextEditingController(
    text: widget.original?.emergencyContact?.name,
  );
  late final _contactPhone = TextEditingController(
    text: widget.original?.emergencyContact?.phone,
  );
  String _name = '';
  String? _feedingInstructions;
  String? _routines;
  String? _medicationInstructions;

  Future<void> _save() async {
    final form = _form.currentState!;
    if (!form.validate()) return;
    form.save();
    FocusScope.of(context).unfocus();

    final contactName = _contactName.text.trim();
    final profile = PetProfileInput(
      name: _name,
      feedingInstructions: _feedingInstructions,
      routines: _routines,
      medicationInstructions: _medicationInstructions,
      emergencyContact: contactName.isEmpty
          ? null
          : EmergencyContact(
              name: contactName, phone: _contactPhone.text.trim()),
    );
    final saved =
        await widget.controller.save(profile, original: widget.original);
    if (saved && mounted) Navigator.of(context).pop();
  }

  @override
  void dispose() {
    _contactName.dispose();
    _contactPhone.dispose();
    super.dispose();
  }

  String? _lengthError(String value, int limit) => value.runes.length > limit
      ? 'pet_field_too_long'.trParams({'limit': '$limit'})
      : null;

  Widget _notes({
    required bool enabled,
    required String label,
    required String? initialValue,
    required ValueChanged<String?> onSaved,
  }) =>
      TextFormField(
        enabled: enabled,
        initialValue: initialValue,
        minLines: 1,
        maxLines: 4,
        decoration: InputDecoration(labelText: label.tr),
        validator: (value) => _lengthError(value?.trim() ?? '', 1000),
        onSaved: (value) {
          final text = value?.trim() ?? '';
          onSaved(text.isEmpty ? null : text);
        },
      );

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final original = widget.original;
    return Obx(() {
      final saving = widget.controller.isSaving.value;
      final error = widget.controller.saveError.value;
      return PopScope(
        canPop: !saving,
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              24,
              24,
              24,
              24 + MediaQuery.viewInsetsOf(context).bottom,
            ),
            child: Form(
              key: _form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    (original == null ? 'add_pet' : 'edit_pet').tr,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    enabled: !saving,
                    initialValue: original?.name,
                    textInputAction: TextInputAction.next,
                    decoration: InputDecoration(labelText: 'pet_name'.tr),
                    validator: (value) {
                      final name = value?.trim() ?? '';
                      return name.isEmpty
                          ? 'pet_name_required'.tr
                          : _lengthError(name, 80);
                    },
                    onSaved: (value) => _name = value!.trim(),
                  ),
                  const SizedBox(height: 12),
                  _notes(
                    enabled: !saving,
                    label: 'feeding_instructions',
                    initialValue: original?.feedingInstructions,
                    onSaved: (value) => _feedingInstructions = value,
                  ),
                  const SizedBox(height: 12),
                  _notes(
                    enabled: !saving,
                    label: 'pet_routines',
                    initialValue: original?.routines,
                    onSaved: (value) => _routines = value,
                  ),
                  const SizedBox(height: 12),
                  _notes(
                    enabled: !saving,
                    label: 'medication_instructions',
                    initialValue: original?.medicationInstructions,
                    onSaved: (value) => _medicationInstructions = value,
                  ),
                  const SizedBox(height: 20),
                  Text('emergency_contact'.tr,
                      style: Theme.of(context).textTheme.titleMedium),
                  Text('emergency_contact_private'.tr),
                  TextFormField(
                    enabled: !saving,
                    controller: _contactName,
                    textInputAction: TextInputAction.next,
                    decoration:
                        InputDecoration(labelText: 'emergency_contact_name'.tr),
                    validator: (value) {
                      final name = value?.trim() ?? '';
                      if (name.isEmpty &&
                          _contactPhone.text.trim().isNotEmpty) {
                        return 'emergency_contact_name_required'.tr;
                      }
                      return _lengthError(name, 80);
                    },
                  ),
                  TextFormField(
                    enabled: !saving,
                    controller: _contactPhone,
                    keyboardType: TextInputType.phone,
                    decoration: InputDecoration(
                        labelText: 'emergency_contact_phone'.tr),
                    validator: (value) {
                      final phone = value?.trim() ?? '';
                      if (phone.isEmpty &&
                          _contactName.text.trim().isNotEmpty) {
                        return 'emergency_contact_phone_required'.tr;
                      }
                      return _lengthError(phone, 40);
                    },
                  ),
                  if (error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child:
                          Text(error.tr, style: TextStyle(color: colors.error)),
                    ),
                  const SizedBox(height: 20),
                  Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 8,
                    children: [
                      TextButton(
                        onPressed:
                            saving ? null : () => Navigator.of(context).pop(),
                        child: Text('cancel'.tr),
                      ),
                      FilledButton(
                        onPressed: saving ? null : _save,
                        child: saving
                            ? const SizedBox.square(
                                dimension: 20,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              )
                            : Text('save_pet'.tr),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    });
  }
}
