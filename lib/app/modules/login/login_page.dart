import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:pets/app/routes/app_routes.dart';

import 'login_controller.dart';

class LoginPage extends GetView<LoginController> {
  const LoginPage({super.key});

  @override
  Widget build(BuildContext context) => SafeArea(
        child: Scaffold(
          backgroundColor: Colors.white,
          body: GestureDetector(
            onTap: () => FocusScope.of(context).unfocus(),
            child: Stack(
              children: [
                Positioned(
                  top: 20,
                  right: 0,
                  left: 0,
                  child: Align(
                    alignment: Alignment.topRight,
                    child: Image.asset('assets/images/dog.png'),
                  ),
                ),
                SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(28, 310, 28, 40),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _Credentials(controller: controller),
                      _SignInButton(controller: controller),
                      TextButton(
                        onPressed: () async {
                          final email =
                              await Get.toNamed<String>(AppRoutes.REGISTER);
                          if (email != null && context.mounted) {
                            controller.emailController.text = email;
                          }
                        },
                        child: Text('register'.tr),
                      ),
                      _PetCode(controller: controller),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}

class _Credentials extends StatelessWidget {
  const _Credentials({required this.controller});

  final LoginController controller;

  @override
  Widget build(BuildContext context) => ColoredBox(
        color: Colors.white,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
          child: AutofillGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'login'.tr,
                  style: const TextStyle(
                    fontSize: 25,
                    fontWeight: FontWeight.bold,
                    letterSpacing: .6,
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: controller.emailController,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.username],
                  decoration: InputDecoration(
                    hintText: 'email'.tr,
                    hintStyle:
                        const TextStyle(color: Colors.grey, fontSize: 12),
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  obscureText: true,
                  textInputAction: TextInputAction.done,
                  autofillHints: const [AutofillHints.password],
                  decoration: InputDecoration(
                    hintText: 'password'.tr,
                    hintStyle:
                        const TextStyle(color: Colors.grey, fontSize: 12),
                  ),
                  onChanged: (value) => controller.password = value,
                  onSubmitted: (_) => controller.submit(),
                ),
                const SizedBox(height: 16),
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: InkWell(
                    onTap: controller.forgotPassword,
                    child: Text(
                      'forgot_password'.tr,
                      style: const TextStyle(
                        color: Colors.blue,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}

class _SignInButton extends StatelessWidget {
  const _SignInButton({required this.controller});

  final LoginController controller;

  @override
  Widget build(BuildContext context) => Obx(() {
        final error = controller.errorKey.value;
        final submitting = controller.isSubmitting.value;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  error.tr,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            DecoratedBox(
              decoration: BoxDecoration(
                image: const DecorationImage(
                  image: AssetImage('assets/images/hueso.png'),
                  fit: BoxFit.cover,
                ),
                gradient: const LinearGradient(
                  colors: [Color(0xFFffdec8), Color(0xFF4b3306)],
                ),
                borderRadius: BorderRadius.circular(6),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF6078ea).withValues(alpha: .3),
                    offset: const Offset(0, 8),
                    blurRadius: 8,
                  ),
                ],
              ),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(6),
                  onTap: submitting
                      ? null
                      : () {
                          FocusScope.of(context).unfocus();
                          controller.submit();
                        },
                  child: SizedBox(
                    height: 50,
                    child: Center(
                      child: submitting
                          ? const SizedBox.square(
                              dimension: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(
                              'login_submit'.tr,
                              style: const TextStyle(
                                color: Colors.black,
                                fontFamily: 'Poppins-Bold',
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 1,
                              ),
                            ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      });
}

class _PetCode extends StatelessWidget {
  const _PetCode({required this.controller});

  final LoginController controller;

  @override
  Widget build(BuildContext context) => Column(
        children: [
          Row(
            children: [
              const Expanded(child: Divider(indent: 8, endIndent: 8)),
              Text(
                'have_pet_code'.tr,
                style: const TextStyle(
                  fontSize: 16,
                  fontFamily: 'Poppins-Medium',
                ),
              ),
              const Expanded(child: Divider(indent: 8, endIndent: 8)),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                flex: 7,
                child: TextField(
                  controller: controller.petCodeController,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => controller.submitPetCode(),
                  decoration: InputDecoration(
                    enabledBorder: const OutlineInputBorder(
                      borderSide: BorderSide(color: Colors.black),
                    ),
                    hintText: 'insert_pet_code'.tr,
                    labelText: 'pet_code'.tr,
                    labelStyle: const TextStyle(fontWeight: FontWeight.bold),
                    floatingLabelBehavior: FloatingLabelBehavior.always,
                    hintStyle:
                        const TextStyle(color: Colors.grey, fontSize: 12),
                  ),
                ),
              ),
              const Spacer(),
              Expanded(
                flex: 2,
                child: Tooltip(
                  message: 'search_pet'.tr,
                  child: InkWell(
                    onTap: controller.submitPetCode,
                    child: Container(
                      height: 45,
                      decoration: BoxDecoration(
                        border: Border.all(color: Colors.black),
                        image: const DecorationImage(
                          image: AssetImage('assets/images/find.png'),
                        ),
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      );
}
