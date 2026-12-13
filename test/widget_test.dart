import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:pets/app/global_widgets/app_menu_button.dart';
import 'package:pets/app/global_widgets/pet_card.dart';
import 'package:pets/app/modules/login/login_page.dart';
import 'package:pets/app/modules/pet/pet_page.dart';
import 'package:pets/app/routes/app_pages.dart';
import 'package:pets/app/routes/app_routes.dart';
import 'package:pets/app/utils/dependency_injection.dart';
import 'package:pets/app/utils/message_bundle.dart';

const _live = bool.fromEnvironment('MYPETS_LIVE_TEST');
const _password = String.fromEnvironment(
  'MYPETS_TEST_PASSWORD',
  defaultValue: 'flutter-smoke-local-2026',
);

void main() {
  testWidgets('owner registers, signs in, and manages a pet share link', (
    tester,
  ) async {
    await _exerciseOwnerFlow(tester, live: false);
  });

  testWidgets(
      'a new owner can register, sign in and manage pets with the Docker API', (
    tester,
  ) async {
    await HttpOverrides.runWithHttpOverrides(
      () => _exerciseOwnerFlow(tester, live: true),
      _RealHttpOverrides(),
    );
  }, skip: !_live);
}

Future<void> _exerciseOwnerFlow(
  WidgetTester tester, {
  required bool live,
}) async {
  DependencyInjection.init();
  final fake = live ? null : _PetApiFake();
  if (fake != null) Get.find<Dio>().httpClientAdapter = fake;

  String? copiedLink;
  String? nativeSharedLink;
  String? browserLink;
  const browserChannel = MethodChannel('plugins.flutter.io/url_launcher');
  const shareChannel = MethodChannel('dev.fluttercommunity.plus/share');
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
    if (call.method == 'Clipboard.setData') {
      copiedLink = (call.arguments as Map)['text'] as String;
    }
    return null;
  });
  messenger.setMockMethodCallHandler(shareChannel, (call) async {
    expect(call.method, 'share');
    nativeSharedLink = (call.arguments as Map)['uri'] as String;
    return 'test.target';
  });
  messenger.setMockMethodCallHandler(browserChannel, (call) async {
    expect(call.method, 'launch');
    final arguments = call.arguments as Map;
    expect(arguments['useWebView'], false);
    browserLink = arguments['url'] as String;
    return true;
  });
  addTearDown(() {
    messenger.setMockMethodCallHandler(browserChannel, null);
    messenger.setMockMethodCallHandler(SystemChannels.platform, null);
    messenger.setMockMethodCallHandler(shareChannel, null);
    Get.find<Dio>().close(force: true);
    Get.reset();
  });

  await tester.pumpWidget(
    GetMaterialApp(
      locale: const Locale('en'),
      translations: Messages(),
      initialRoute: AppRoutes.LOGIN,
      getPages: AppPages.pages,
    ),
  );
  await tester.pumpAndSettle();

  await tester.ensureVisible(find.text('Register'));
  await tester.tap(find.text('Register'));
  await tester.pumpAndSettle();

  final email = live
      ? 'owner-${DateTime.now().microsecondsSinceEpoch}@example.test'
      : 'owner@example.test';
  final registerFields = find.byType(TextFormField);
  await tester.enterText(registerFields.at(0), email);
  await tester.enterText(registerFields.at(1), _password);
  await tester.enterText(registerFields.at(2), 'different confirmation');
  final createAccount = find.widgetWithText(FilledButton, 'Create account');
  await tester.ensureVisible(createAccount);
  await tester.tap(createAccount);
  await tester.pumpAndSettle();
  expect(find.text('The passwords do not match.'), findsOneWidget);
  if (!live) expect(fake!.registeredEmail, isNull);

  await tester.enterText(registerFields.at(2), _password);
  if (live) {
    await tester.runAsync(() => tester.tap(createAccount));
  } else {
    await tester.tap(createAccount);
  }
  final prefilled = find.descendant(
    of: find.byType(LoginPage),
    matching: find.byWidgetPredicate(
      (widget) => widget is TextField && widget.controller?.text == email,
    ),
  );
  await _waitFor(tester, prefilled, live: live);
  await tester.pumpAndSettle();

  final fields = find.descendant(
    of: find.byType(LoginPage),
    matching: find.byType(TextField),
  );
  await tester.enterText(fields.at(1), _password);
  final login = find.widgetWithText(InkWell, 'SIGNIN');
  await tester.ensureVisible(login);
  if (live) {
    await tester.runAsync(() => tester.tap(login));
  } else {
    await tester.tap(login);
  }
  await _waitFor(tester, find.text('My Pets'), live: live);
  if (!live) {
    await _waitFor(tester, find.text("You haven't added a pet yet."),
        live: live);
  }
  await _waitFor(
    tester,
    find.byType(RefreshIndicator),
    live: live,
  );
  await tester.pumpAndSettle();
  final listScaffold = find
      .ancestor(
        of: find.byType(AppMenuButton),
        matching: find.byType(Scaffold),
      )
      .first;
  final scaffold = tester.widget<Scaffold>(listScaffold);
  expect(scaffold.backgroundColor, const Color(0xFFffdec8));
  expect((scaffold.appBar as AppBar).shape, isA<Border>());
  final addPet = find.widgetWithText(FloatingActionButton, 'Add pet');
  expect(addPet, findsOneWidget);
  await tester.tap(addPet);
  await tester.pumpAndSettle();
  final formFields = find.byType(TextFormField);
  final name = live ? 'Mia ${DateTime.now().microsecondsSinceEpoch}' : 'Mia';
  const instructions = 'One serving at 08:00.';
  await tester.enterText(formFields.at(0), name);
  await tester.enterText(formFields.at(1), instructions);
  final save = find.text('Save pet');
  await tester.ensureVisible(save);
  if (live) {
    await tester.runAsync(() => tester.tap(save));
  } else {
    await tester.tap(save);
  }

  await _waitFor(tester, find.widgetWithText(PetCard, name), live: live);
  await tester.pumpAndSettle();
  expect(find.byType(TextFormField), findsNothing);
  expect(
    find.descendant(
      of: find.widgetWithText(PetCard, name),
      matching: find.byWidgetPredicate((widget) =>
          widget is Image &&
          widget.image is AssetImage &&
          (widget.image as AssetImage).assetName == 'assets/images/dog.png'),
    ),
    findsOneWidget,
  );

  await _selectMenu(tester, 'Share profile');
  await _tapShare(
    tester,
    find.widgetWithText(SimpleDialogOption, name),
    live: live,
  );
  await tester.tap(find.text('Copy link'));
  await tester.pumpAndSettle();
  final copied = copiedLink;
  expect(copied, isNotNull);
  expect(Uri.parse(copied!).path, startsWith('/s/'));
  expect(find.text('Link copied.'), findsOneWidget);

  await _selectMenu(tester, 'Find pet');
  await tester.enterText(
    find.descendant(
        of: find.byType(SimpleDialog), matching: find.byType(TextField)),
    name,
  );
  await tester.pumpAndSettle();
  await tester.tap(find.widgetWithText(SimpleDialogOption, name));
  await tester.pumpAndSettle();
  expect(Get.currentRoute, AppRoutes.PET);
  expect(find.byType(PetPage), findsOneWidget);
  expect(find.byType(AlertDialog), findsNothing);
  final instructionSection = find.text('Instructions');
  await tester.ensureVisible(instructionSection);
  await tester.tap(instructionSection);
  await tester.pumpAndSettle();
  expect(find.text(instructions), findsOneWidget);

  await _selectMenu(tester, 'Edit profile');
  expect(
    find.descendant(of: formFields.first, matching: find.text(name)),
    findsOneWidget,
  );
  final editedName = '$name edited';
  const routines = 'Evening walk';
  const medication = 'See the care label.';
  const contactName = 'Care coordinator';
  const contactPhone = '555-0100';
  await tester.enterText(formFields.at(0), editedName);
  for (final (index, value) in [
    (2, routines),
    (3, medication),
    (4, contactName),
    (5, contactPhone),
  ]) {
    await tester.ensureVisible(formFields.at(index));
    await tester.enterText(formFields.at(index), value);
  }
  await tester.ensureVisible(save);
  if (live) {
    await tester.runAsync(() => tester.tap(save));
  } else {
    await tester.tap(save);
  }
  await _waitFor(
    tester,
    find.descendant(of: find.byType(PetPage), matching: find.text(editedName)),
    live: live,
  );
  await tester.pumpAndSettle();
  expect(find.byType(TextFormField), findsNothing);

  final contacts = find.text('Contacts');
  await tester.ensureVisible(contacts);
  await tester.tap(contacts);
  await tester.pumpAndSettle();
  expect(find.text(contactName), findsOneWidget);
  expect(find.text(contactPhone), findsOneWidget);

  await tester.tap(find.byType(AppMenuButton));
  await tester.pumpAndSettle();
  await _tapShare(
    tester,
    find.text('Share profile'),
    live: live,
    includeContact: true,
    contactText: '$contactName\n$contactPhone',
  );
  await tester.tap(find.text('Share via apps'));
  await tester.pumpAndSettle();
  expect(nativeSharedLink, copied);
  await tester.tap(find.text('Open in browser'));
  await tester.pumpAndSettle();
  expect(browserLink, copied);

  if (live) {
    await tester.runAsync(() async {
      final reader = Dio();
      try {
        final response = await reader.get<String>(
          copied,
          options: Options(responseType: ResponseType.plain),
        );
        expect(response.data, contains('<h1>$editedName</h1>'));
        expect(response.data, contains(routines));
        expect(response.data, contains(medication));
        expect(response.data, contains(contactName));
        expect(response.data, contains(contactPhone));
        expect(response.data, contains(instructions));
      } finally {
        reader.close();
      }
    });
  } else {
    expect(fake!.shareRequests, 2);
  }

  Navigator.of(tester.element(find.text('Copy link'))).pop();
  await tester.pumpAndSettle();

  await _selectMenu(tester, 'Revoke link');
  expect(find.text('Revoke this link?'), findsOneWidget);
  final confirm = find.widgetWithText(FilledButton, 'Revoke link');
  if (live) {
    await tester.runAsync(() => tester.tap(confirm));
  } else {
    await tester.tap(confirm);
  }
  await _waitFor(tester, find.text('Link revoked.'), live: live);
  await tester.pumpAndSettle();

  await _tapShare(tester, find.text('Generate new link'), live: live);
  await tester.tap(find.text('Copy link'));
  await tester.pumpAndSettle();
  final replacement = copiedLink;
  expect(replacement, isNotNull);
  expect(replacement, isNot(copied));

  if (live) {
    await tester.runAsync(() async {
      final reader = Dio();
      try {
        final oldPage = await reader.get<String>(
          copied,
          options: Options(
              responseType: ResponseType.plain, validateStatus: (_) => true),
        );
        expect(oldPage.statusCode, 404);
        expect(oldPage.data, contains('Link unavailable'));
        final newPage = await reader.get<String>(
          replacement!,
          options: Options(responseType: ResponseType.plain),
        );
        expect(newPage.statusCode, 200);
        expect(newPage.data, contains(editedName));
        expect(newPage.data, isNot(contains(contactPhone)));
      } finally {
        reader.close();
      }
    });
  } else {
    expect(fake!.revokeRequests, 1);
    expect(fake.shareRequests, 3);
  }

  await tester.pageBack();
  await tester.pumpAndSettle();
  expect(Get.currentRoute, AppRoutes.PETS);
  final updatedCard = find.widgetWithText(PetCard, editedName);
  expect(updatedCard, findsOneWidget);

  await tester.tap(updatedCard);
  await tester.pumpAndSettle();
  expect(Get.currentRoute, AppRoutes.PET);
  expect(find.byType(PetPage), findsOneWidget);

  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpAndSettle();
}

Future<void> _selectMenu(WidgetTester tester, String label) async {
  await tester.tap(find.byType(AppMenuButton));
  await tester.pumpAndSettle();
  await tester.tap(find.text(label));
  await tester.pumpAndSettle();
}

Future<void> _tapShare(
  WidgetTester tester,
  Finder button, {
  required bool live,
  bool includeContact = false,
  String? contactText,
}) async {
  Future<void> tap(Finder target) async {
    await tester.ensureVisible(target);
    if (live) {
      await tester.runAsync(() => tester.tap(target));
    } else {
      await tester.tap(target);
    }
  }

  await tap(button);
  final toggle = find.byType(SwitchListTile);
  await _waitFor(tester, toggle, live: live);
  await tester.pumpAndSettle();
  expect(tester.widget<SwitchListTile>(toggle).value, isFalse);
  expect(find.text('Copy link'), findsNothing);
  if (includeContact) {
    expect(find.text(contactText!), findsNothing);
    await tap(toggle);
    await _waitFor(tester, find.text(contactText), live: live);
    await tester.pumpAndSettle();
    expect(tester.widget<SwitchListTile>(toggle).value, isTrue);
  }
  await tap(find.text('Continue to share'));
  await _waitFor(tester, find.text('Copy link'), live: live);
  await tester.pumpAndSettle();
}

Future<void> _waitFor(
  WidgetTester tester,
  Finder target, {
  required bool live,
}) async {
  for (var attempt = 0; attempt < 80; attempt++) {
    if (target.evaluate().isNotEmpty) return;
    if (live) {
      await tester.runAsync(() => Future<void>.delayed(
            const Duration(milliseconds: 75),
          ));
    }
    await tester.pump(const Duration(milliseconds: 75));
  }
  expect(target, findsOneWidget);
}

class _RealHttpOverrides extends HttpOverrides {}

class _PetApiFake implements HttpClientAdapter {
  final _pets = <Map<String, dynamic>>[];
  String? registeredEmail;
  int shareRequests = 0;
  bool _includeContact = false;
  int revokeRequests = 0;
  int _linkNumber = 1;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<dynamic>? cancelFuture,
  ) async {
    if (options.path == '/api/v1/auth/register' && options.method == 'POST') {
      expect(
          options.data, {'email': 'owner@example.test', 'password': _password});
      registeredEmail = 'owner@example.test';
      return _json(201, {'id': 'test-owner', 'email': registeredEmail});
    }
    if (options.path == '/api/v1/auth/login' && options.method == 'POST') {
      expect(registeredEmail, isNotNull);
      expect(options.data, {'email': registeredEmail, 'password': _password});
      return _json(200, {'accessToken': 'test-token', 'expiresIn': 3600});
    }

    if (options.path == '/api/v1/pets/fake-pet-id/share/preview') {
      expect(options.method, 'GET');
      expect(options.headers['Authorization'], 'Bearer test-token');
      final pet = _pets.single;
      final contact = pet['emergencyContact'];
      final include =
          options.queryParameters['includeEmergencyContact'] as bool? ??
              _includeContact;
      return _json(200, {
        'name': pet['name'],
        'feedingInstructions': pet['feedingInstructions'],
        'routines': pet['routines'],
        'medicationInstructions': pet['medicationInstructions'],
        'emergencyContact': include ? contact : null,
        'canIncludeEmergencyContact': contact != null,
      });
    }

    if (options.path == '/api/v1/pets/fake-pet-id/share') {
      expect(options.headers['Authorization'], 'Bearer test-token');
      if (options.method == 'DELETE') {
        expect(options.data, isNull);
        revokeRequests++;
        _linkNumber++;
        _includeContact = false;
        return ResponseBody.fromString('', 204);
      }
      expect(options.method, 'POST');
      final requested = (options.data as Map)['includeEmergencyContact'];
      expect(requested, shareRequests == 1);
      _includeContact = requested as bool;
      shareRequests++;
      return _json(
          200, {'url': 'https://pets.example.test/s/fake-token-$_linkNumber'});
    }

    if (options.path == '/api/v1/pets/fake-pet-id') {
      expect(options.method, 'PATCH');
      expect(options.headers['Authorization'], 'Bearer test-token');
      final changes = options.data as Map<String, dynamic>;
      expect(
          changes.keys,
          unorderedEquals([
            'name',
            'routines',
            'medicationInstructions',
            'emergencyContact',
          ]));
      _pets.single.addAll(changes);
      return _json(200, _pets.single);
    }

    expect(options.path, '/api/v1/pets');
    expect(options.headers['Authorization'], 'Bearer test-token');
    if (options.method == 'GET') return _json(200, {'items': _pets});

    expect(options.method, 'POST');
    final pet = {'id': 'fake-pet-id', ...options.data as Map<String, dynamic>};
    _pets.add(pet);
    return _json(201, pet);
  }

  ResponseBody _json(int status, Map<String, dynamic> body) =>
      ResponseBody.fromString(
        jsonEncode(body),
        status,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType]
        },
      );

  @override
  void close({bool force = false}) {}
}
