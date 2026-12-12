import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:pets/app/data/models/owned_pet.dart';
import 'package:pets/app/data/models/pet.dart';
import 'package:pets/app/global_widgets/app_menu_button.dart';
import 'package:pets/app/modules/pet_list/pet_share_preview.dart';
import 'package:pets/app/modules/pet_list/pet_form.dart';
import 'package:pets/app/modules/pet_list/pet_list_controller.dart';
import 'package:pets/app/routes/app_routes.dart';
import 'package:share_plus/share_plus.dart';

import 'pet_controller.dart';

class PetPage extends GetView<PetController> {
  const PetPage({super.key});

  static const _peach = Color(0xFFffdec8);

  @override
  Widget build(BuildContext context) {
    final original = controller.ownedPet;
    if (original != null) {
      final list = Get.find<PetListController>();
      return Obx(() {
        final pet = list.pets.firstWhere(
          (item) => item.id == original.id,
          orElse: () => original,
        );
        return _page(
          context,
          name: pet.name,
          menu: _ownerMenu(context, list, pet),
          instructions: [
            if (pet.feedingInstructions case final text?)
              _detail('feeding_instructions'.tr, text),
            if (pet.routines case final text?) _detail('pet_routines'.tr, text),
            if (pet.medicationInstructions case final text?)
              _detail('medication_instructions'.tr, text),
          ],
          contacts: [
            if (pet.emergencyContact case final contact?) ...[
              _detail('emergency_contact_name'.tr, contact.name),
              _detail('emergency_contact_phone'.tr, contact.phone),
            ],
          ],
        );
      });
    }

    final pet = controller.pet;
    return _page(
      context,
      name: pet?.name,
      imageUrl: pet?.imageUrl,
      menu: _legacyMenu(),
      description: [
        if (pet != null) ...[
          ('Birthday', pet.birthday),
          ('Age', pet.age),
          ('Animal', pet.animal),
          ('Race', pet.race),
          ('Weight', pet.weight),
        ],
      ],
      instructions: _legacyInstructions(pet),
      contacts: _legacyContacts(pet),
    );
  }

  Widget _page(
    BuildContext context, {
    required String? name,
    required Widget menu,
    String? imageUrl,
    List<(String, String)> description = const [],
    required List<Widget> instructions,
    required List<Widget> contacts,
  }) {
    return SafeArea(
      child: Scaffold(
        appBar: AppBar(
          shape:
              const Border(bottom: BorderSide(color: Colors.black, width: 1.5)),
          centerTitle: true,
          iconTheme: const IconThemeData(color: Colors.black),
          title: Text('pet_detail_title'.tr,
              style: const TextStyle(color: Colors.black)),
          backgroundColor: _peach,
          actions: [menu],
        ),
        backgroundColor: _peach,
        resizeToAvoidBottomInset: false,
        body: name == null
            ? Center(child: Text('pet_select_prompt'.tr))
            : SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _panel(_photo(context, imageUrl)),
                    const SizedBox(height: 8),
                    _panel(
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          children: [
                            Text(
                              'pet_description'.tr,
                              style: const TextStyle(
                                  fontSize: 20, fontWeight: FontWeight.bold),
                            ),
                            const Divider(),
                            _detail('pet_name'.tr, name),
                            for (final (label, value) in description)
                              _detail(label, value),
                          ],
                        ),
                      ),
                    ),
                    if (instructions.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      _section(context, 'pet_instructions'.tr, instructions),
                    ],
                    if (contacts.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      _section(context, 'pet_contacts'.tr, contacts),
                    ],
                  ],
                ),
              ),
      ),
    );
  }

  Widget _photo(BuildContext context, String? imageUrl) {
    final height = MediaQuery.sizeOf(context).width * 0.7;
    Widget placeholder() => ColoredBox(
          color: _peach,
          child: Image.asset(
            'assets/images/dog.png',
            height: height,
            width: double.infinity,
            fit: BoxFit.contain,
            excludeFromSemantics: true,
          ),
        );

    if (imageUrl == null || imageUrl.isEmpty) return placeholder();
    return Image.network(
      imageUrl,
      height: height,
      width: double.infinity,
      fit: BoxFit.cover,
      errorBuilder: (context, error, stackTrace) => placeholder(),
    );
  }

  Widget _panel(Widget child) => Card(
        clipBehavior: Clip.antiAlias,
        color: Colors.grey[50],
        elevation: 10,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(30),
          side: const BorderSide(width: 2, color: Colors.black),
        ),
        child: child,
      );

  Widget _section(BuildContext context, String title, List<Widget> items) =>
      _panel(
        Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: ExpansionTile(
              title: Text(
                title,
                style: const TextStyle(
                  fontSize: 25,
                  fontWeight: FontWeight.bold,
                  letterSpacing: .6,
                ),
              ),
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              children: items,
            ),
          ),
        ),
      );

  List<Widget> _legacyInstructions(Pet? pet) => [
        for (final instruction in pet?.instructions ?? const <PetInstruction>[])
          ExpansionTile(
            title: Text(instruction.title),
            children: [
              _detail('Frequency', instruction.frequency),
              _detail('Description', instruction.description),
              _detail('Notes', instruction.notes),
            ],
          ),
      ];

  List<Widget> _legacyContacts(Pet? pet) => [
        for (final contact in pet?.contacts ?? const <PetContact>[])
          ExpansionTile(
            title: Text(contact.name),
            subtitle: Text(contact.role,
                style: const TextStyle(fontWeight: FontWeight.bold)),
            children: [
              _detail('Name', contact.name),
              _detail('Role', contact.role),
              _detail('Phone', contact.phone),
            ],
          ),
      ];

  Widget _detail(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 115,
              child: Text(
                label,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: Colors.black54,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(child: Text(value, style: const TextStyle(fontSize: 14))),
          ],
        ),
      );

  Widget _ownerMenu(
          BuildContext context, PetListController list, OwnedPet pet) =>
      AppMenuButton(
        items: [
          _menuItem('edit', Icons.edit, 'edit_pet'.tr),
          _menuItem('share', Icons.share, 'share_profile'.tr),
          _menuItem('revoke', Icons.link_off, 'revoke_link'.tr),
          _menuItem('logout', Icons.logout, 'logout'.tr),
        ],
        onSelected: (action) async {
          switch (action) {
            case 'edit':
              await showPetForm(context, list, original: pet);
            case 'share':
              await showPetSharePreview(context, list, pet.id);
            case 'revoke':
              await _confirmRevoke(context, list, pet.id);
            case 'logout':
              list.logout();
          }
        },
      );

  Future<void> _confirmRevoke(
    BuildContext context,
    PetListController list,
    String petId,
  ) async {
    if (list.sharingPetId.value != null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('revoke_link_confirm'.tr),
        content: Text('revoke_link_description'.tr),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text('cancel'.tr),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text('revoke_link'.tr),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    final revoked = await list.revokeShare(petId);
    if (!revoked || !context.mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('share_link_revoked'.tr),
        action: SnackBarAction(
          label: 'generate_new_link'.tr,
          onPressed: () {
            if (context.mounted && ModalRoute.of(context)?.isCurrent == true) {
              showPetSharePreview(context, list, petId);
            }
          },
        ),
      ),
    );
  }

  Widget _legacyMenu() => AppMenuButton(
        items: [
          _menuItem('pdf', Icons.download, 'Download PDF'),
          _menuItem('share', Icons.share, 'Share'),
          _menuItem('logout', Icons.logout, 'Logout'),
        ],
        onSelected: (action) {
          switch (action) {
            case 'pdf':
              controller.createPDF();
            case 'share':
              SharePlus.instance
                  .share(ShareParams(text: 'The number of my list is: 213123'));
            case 'logout':
              Get.offNamed(AppRoutes.SPLASH_MENU);
          }
        },
      );

  PopupMenuItem<String> _menuItem(String action, IconData icon, String label) =>
      PopupMenuItem(
        value: action,
        child: ListTile(
          leading: Icon(icon, color: Colors.black),
          title: Text(label),
          dense: true,
          contentPadding: EdgeInsets.zero,
        ),
      );
}
