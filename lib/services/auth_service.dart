import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

enum SubscriptionPlan { free, plus }

class UserAccount {
  final String email;
  final String displayName;

  /// 'email' or 'google'.
  final String provider;

  const UserAccount({
    required this.email,
    required this.displayName,
    required this.provider,
  });

  Map<String, String> toJson() => {
    'email': email,
    'displayName': displayName,
    'provider': provider,
  };

  factory UserAccount.fromJson(Map<String, dynamic> json) => UserAccount(
    email: json['email'] as String,
    displayName: json['displayName'] as String,
    provider: json['provider'] as String,
  );
}

/// An error whose message is a translation key, so the screen can show it
/// in the user's language.
class AuthException implements Exception {
  final String messageKey;
  const AuthException(this.messageKey);
}

/// Everything the app needs from "accounts". A real server version
/// (for example Firebase) will implement the same methods.
abstract class AuthService extends ChangeNotifier {
  UserAccount? get user;
  SubscriptionPlan get plan;

  Future<void> load();
  Future<void> signInWithEmail({
    required String email,
    required String password,
    String? name,
  });
  Future<void> signInWithGoogle();
  Future<void> signOut();
}

/// DEMO version: no server. It only remembers the profile on this phone,
/// and it does not check the password.
class LocalAuthService extends AuthService {
  UserAccount? _user;

  @override
  UserAccount? get user => _user;

  @override
  SubscriptionPlan get plan => SubscriptionPlan.free;

  Future<File> _file() async {
    final dir = await getApplicationDocumentsDirectory();
    return File(p.join(dir.path, 'marginalia_account.json'));
  }

  @override
  Future<void> load() async {
    try {
      final file = await _file();
      if (!await file.exists()) return;
      final data =
          jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      _user = UserAccount.fromJson(data);
      notifyListeners();
    } catch (e) {
      debugPrint('Account load failed: $e');
    }
  }

  @override
  Future<void> signInWithEmail({
    required String email,
    required String password,
    String? name,
  }) async {
    final given = name?.trim() ?? '';
    final account = UserAccount(
      email: email,
      displayName: given.isNotEmpty ? given : email.split('@').first,
      provider: 'email',
    );

    final file = await _file();
    await file.writeAsString(jsonEncode(account.toJson()));
    _user = account;
    notifyListeners();
  }

  @override
  Future<void> signInWithGoogle() async {
    throw const AuthException('googleSoon');
  }

  @override
  Future<void> signOut() async {
    _user = null;
    notifyListeners();
    try {
      final file = await _file();
      if (await file.exists()) await file.delete();
    } catch (e) {
      debugPrint('Account delete failed: $e');
    }
  }
}

/// The one account service the whole app uses.
final AuthService authService = LocalAuthService();
