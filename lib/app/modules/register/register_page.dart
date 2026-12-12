import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:pets/app/routes/app_routes.dart';

import 'register_controller.dart';

class RegisterPage extends GetView<RegisterController> {
  const RegisterPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: const Color(0xFFffdec8),
        title: Text('create_owner_account'.tr),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: _RegisterForm(controller: controller),
          ),
        ),
      ),
    );
  }
}

class _RegisterForm extends StatefulWidget {
  const _RegisterForm({required this.controller});

  final RegisterController controller;

  @override
  State<_RegisterForm> createState() => _RegisterFormState();
}

class _RegisterFormState extends State<_RegisterForm> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirmation = TextEditingController();
  static final _emailPattern = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

  Future<void> _submit() async {
    if (widget.controller.isSubmitting.value ||
        !(_form.currentState?.validate() ?? false)) {
      return;
    }
    FocusScope.of(context).unfocus();
    final email = await widget.controller.submit(_email.text, _password.text);
    if (!mounted || email == null) return;

    _password.clear();
    _confirmation.clear();
    final messenger = ScaffoldMessenger.of(context);
    final previousRoute = Get.previousRoute;
    if (previousRoute == AppRoutes.LOGIN ||
        previousRoute == AppRoutes.SPLASH_MENU) {
      Navigator.of(context).pop(email);
    } else {
      Get.offNamed(AppRoutes.LOGIN, arguments: email);
    }
    messenger.showSnackBar(SnackBar(content: Text('register_success'.tr)));
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final errorColor = Theme.of(context).colorScheme.error;
    return Obx(() {
      final submitting = widget.controller.isSubmitting.value;
      final error = widget.controller.errorKey.value;
      return PopScope(
        canPop: !submitting,
        child: Form(
          key: _form,
          child: AutofillGroup(
            child: ListView(
              padding: const EdgeInsets.all(28),
              children: [
                TextFormField(
                  controller: _email,
                  enabled: !submitting,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.email],
                  decoration: InputDecoration(labelText: 'email'.tr),
                  validator: (value) {
                    final email = value?.trim() ?? '';
                    return _emailPattern.hasMatch(email) &&
                            utf8.encode(email).length <= 254
                        ? null
                        : 'register_email_invalid'.tr;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _password,
                  enabled: !submitting,
                  obscureText: true,
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.newPassword],
                  decoration: InputDecoration(
                    labelText: 'password'.tr,
                    helperText: 'register_password_minimum'.tr,
                  ),
                  validator: (value) {
                    final password = value ?? '';
                    if (password.trim().isEmpty || password.runes.length < 12) {
                      return 'register_password_minimum'.tr;
                    }
                    return utf8.encode(password).length <= 1024
                        ? null
                        : 'register_password_too_long'.tr;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _confirmation,
                  enabled: !submitting,
                  obscureText: true,
                  textInputAction: TextInputAction.done,
                  onFieldSubmitted: (_) => _submit(),
                  decoration: InputDecoration(labelText: 'confirm_password'.tr),
                  validator: (value) => value == _password.text
                      ? null
                      : 'register_password_mismatch'.tr,
                ),
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(error.tr, style: TextStyle(color: errorColor)),
                  ),
                const SizedBox(height: 24),
                FilledButton(
                  style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF4b3306)),
                  onPressed: submitting ? null : _submit,
                  child: submitting
                      ? const SizedBox.square(
                          dimension: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text('create_owner_account'.tr),
                ),
              ],
            ),
          ),
        ),
      );
    });
  }
}
