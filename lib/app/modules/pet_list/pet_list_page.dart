import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:pets/app/data/models/owned_pet.dart';
import 'package:pets/app/global_widgets/app_menu_button.dart';
import 'package:pets/app/global_widgets/pet_card.dart';
import 'pet_share_preview.dart';
import 'package:pets/app/routes/app_routes.dart';

import 'pet_form.dart';
import 'pet_list_controller.dart';

class PetListPage extends GetView<PetListController> {
  const PetListPage({super.key});

  static const _peach = Color(0xFFffdec8);

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Scaffold(
        backgroundColor: _peach,
        appBar: AppBar(
          shape:
              const Border(bottom: BorderSide(color: Colors.black, width: 1.5)),
          centerTitle: true,
          title:
              Text('my_pets'.tr, style: const TextStyle(color: Colors.black)),
          backgroundColor: _peach,
          iconTheme: const IconThemeData(color: Colors.black),
          actions: [
            AppMenuButton(
              onSelected: (action) => _selectMenuAction(context, action),
              items: [
                _menuItem('search', Icons.search, 'search_pet'),
                _menuItem('create', Icons.create, 'add_pet'),
                _menuItem('share', Icons.share, 'share_profile'),
                _menuItem('logout', Icons.logout, 'logout'),
              ],
            ),
          ],
        ),
        floatingActionButton: Obx(
          () => FloatingActionButton.extended(
            backgroundColor: const Color(0xFF4b3306),
            foregroundColor: Colors.white,
            onPressed: controller.isLoading.value || controller.isSaving.value
                ? null
                : () => _showPetForm(context),
            icon: const Icon(Icons.add),
            label: Text('add_pet'.tr),
          ),
        ),
        body: Obx(() {
          if (controller.isLoading.value && controller.pets.isEmpty) {
            return const Center(child: CircularProgressIndicator());
          }
          final error = controller.loadError.value;
          if (error != null && controller.pets.isEmpty) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(error.tr),
                  TextButton(
                      onPressed: controller.getPets, child: Text('retry'.tr)),
                ],
              ),
            );
          }
          return RefreshIndicator(
            onRefresh: controller.getPets,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.only(bottom: 76),
              children: [
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.all(20),
                    child: Text(error.tr),
                  ),
                if (controller.pets.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(32),
                    child: Center(child: Text('no_pets'.tr)),
                  ),
                for (final pet in controller.pets)
                  PetCard(
                    key: ValueKey(pet.id),
                    name: pet.name,
                    onCardClick: () => _openPet(pet),
                  ),
              ],
            ),
          );
        }),
      ),
    );
  }

  PopupMenuItem<String> _menuItem(String value, IconData icon, String label) =>
      PopupMenuItem(
        value: value,
        child: ListTile(
          leading: Icon(icon, color: Colors.black),
          title: Text(label.tr),
          dense: true,
          contentPadding: EdgeInsets.zero,
        ),
      );

  Future<void> _selectMenuAction(BuildContext context, String action) async {
    switch (action) {
      case 'create':
        _showPetForm(context);
      case 'logout':
        controller.logout();
      case 'search':
      case 'share':
        final pet = await _pickPet(context, sharing: action == 'share');
        if (pet == null || !context.mounted) return;
        if (action == 'search') {
          _openPet(pet);
        } else {
          await showPetSharePreview(context, controller, pet.id);
        }
    }
  }

  Future<OwnedPet?> _pickPet(BuildContext context, {required bool sharing}) {
    var query = '';
    return showDialog<OwnedPet>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) {
          final pets = controller.pets
              .where((pet) => pet.name.toLowerCase().contains(query))
              .toList();
          return SimpleDialog(
            title: Text((sharing ? 'share_profile' : 'search_pet').tr),
            children: [
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
                child: TextField(
                  onChanged: (text) =>
                      setState(() => query = text.trim().toLowerCase()),
                  decoration: InputDecoration(labelText: 'search_pet'.tr),
                ),
              ),
              if (pets.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    (controller.pets.isEmpty ? 'no_pets' : 'no_matching_pets')
                        .tr,
                  ),
                ),
              for (final pet in pets)
                SimpleDialogOption(
                  onPressed: () => Navigator.of(context).pop(pet),
                  child: Text(pet.name),
                ),
            ],
          );
        },
      ),
    );
  }

  void _openPet(OwnedPet pet) =>
      Get.toNamed<void>(AppRoutes.PET, arguments: pet);

  void _showPetForm(BuildContext context) => showPetForm(context, controller);
}
