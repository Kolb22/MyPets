import 'package:pets/app/messages/labels/labels_en.dart';
import 'package:pets/app/messages/labels/labels_es.dart';
import 'package:get/get.dart';

class Messages extends Translations {
  @override
  Map<String, Map<String, String>> get keys => {
        'en': en,
        'es': es,
      };
}

final Map<String, String> en = {
  'login': LabelsEN.LOGIN,
  'email': LabelsEN.EMAIL,
  'password': LabelsEN.PASSWORD,
  'friend': LabelsEN.FRIEND,
  'activities': LabelsEN.ACTIVITIES,
  'forgot_password': LabelsEN.FORGOT_PASSWORD,
  'remember_me': LabelsEN.REMEMBER_ME,
  ...LabelsEN.ownerFlow,
};

final Map<String, String> es = {
  'login': LabelsES.LOGIN,
  'email': LabelsES.EMAIL,
  'password': LabelsES.PASSWORD,
  'friend': LabelsES.FRIEND,
  'activities': LabelsES.ACTIVITIES,
  'forgot_password': LabelsES.FORGOT_PASSWORD,
  'remember_me': LabelsES.REMEMBER_ME,
  ...LabelsES.ownerFlow,
};
