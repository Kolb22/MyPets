import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:pets/app/data/models/shared_pet_preview.dart';
import 'package:pets/app/global_widgets/share_icon_button.dart';

import 'pet_list_controller.dart';

Future<void> showPetSharePreview(
  BuildContext context,
  PetListController controller,
  String petId,
) async {
  final link = await showModalBottomSheet<Uri>(
    context: context,
    isScrollControlled: true,
    isDismissible: false,
    enableDrag: false,
    builder: (_) => _PetSharePreview(controller: controller, petId: petId),
  );
  if (link != null && context.mounted) {
    await showPetShareOptions(context, link);
  }
}

class _PetSharePreview extends StatefulWidget {
  const _PetSharePreview({required this.controller, required this.petId});

  final PetListController controller;
  final String petId;

  @override
  State<_PetSharePreview> createState() => _PetSharePreviewState();
}

class _PetSharePreviewState extends State<_PetSharePreview> {
  bool? _selection;
  bool _saving = false;
  late Future<SharedPetPreview> _preview = _loadPreview();

  Future<SharedPetPreview> _loadPreview() => widget.controller.previewShare(
        widget.petId,
        includeEmergencyContact: _selection,
      );

  void _select(bool? include) {
    setState(() {
      _selection = include;
      _preview = _loadPreview();
    });
  }

  Future<void> _confirm(SharedPetPreview preview) async {
    if (_saving) return;
    setState(() => _saving = true);
    final link = await widget.controller.share(
      widget.petId,
      includeEmergencyContact: preview.emergencyContact != null,
    );
    if (!mounted) return;
    if (link != null) {
      Navigator.of(context).pop(link);
    } else {
      setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return PopScope(
      canPop: !_saving,
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: FutureBuilder<SharedPetPreview>(
            future: _preview,
            builder: (context, snapshot) {
              final ready = snapshot.connectionState == ConnectionState.done;
              final preview = ready ? snapshot.data : null;
              final contact = preview?.emergencyContact;

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('share_preview'.tr, style: theme.textTheme.titleLarge),
                  const SizedBox(height: 12),
                  if (!ready)
                    const Center(child: CircularProgressIndicator())
                  else if (preview == null) ...[
                    Text('share_preview_failed'.tr),
                    TextButton(
                      onPressed: () => _select(_selection),
                      child: Text('retry'.tr),
                    ),
                  ] else ...[
                    Text(preview.name, style: theme.textTheme.headlineSmall),
                    for (final (label, value) in [
                      ('shared_feeding', preview.feedingInstructions),
                      ('pet_routines', preview.routines),
                      (
                        'medication_instructions',
                        preview.medicationInstructions
                      ),
                      (
                        'emergency_contact',
                        contact == null
                            ? null
                            : '${contact.name}\n${contact.phone}'
                      ),
                    ])
                      if (value != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 10),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(label.tr, style: theme.textTheme.titleSmall),
                              Text(value),
                            ],
                          ),
                        ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('include_emergency_contact'.tr),
                      subtitle: Text('share_contact_visibility'.tr),
                      value: contact != null,
                      onChanged: preview.canIncludeEmergencyContact && !_saving
                          ? _select
                          : null,
                    ),
                  ],
                  Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 8,
                    children: [
                      TextButton(
                        onPressed:
                            _saving ? null : () => Navigator.of(context).pop(),
                        child: Text('cancel'.tr),
                      ),
                      FilledButton(
                        onPressed: preview == null || _saving
                            ? null
                            : () => _confirm(preview),
                        child: Text('continue_sharing'.tr),
                      ),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
