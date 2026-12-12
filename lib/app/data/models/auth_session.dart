class AuthSession {
  AuthSession.fromJson(Map<String, dynamic> json)
      : accessToken = json['accessToken'] as String,
        expiresAt =
            DateTime.now().add(Duration(seconds: json['expiresIn'] as int));

  final String accessToken;
  final DateTime expiresAt;

  bool get isExpired => !DateTime.now().isBefore(expiresAt);
}

class SessionExpired implements Exception {
  const SessionExpired();
}
