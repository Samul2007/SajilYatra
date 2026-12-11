import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sajilyatra/model/profile_model.dart';
import 'package:sajilyatra/model/user_model.dart';
import 'package:sajilyatra/repository/profile_store.dart';
import 'package:sajilyatra/repository/user_repo.dart';

/// The accounts on this phone and the login session, saved on the phone and
/// copied to the server ([UserDirectory], Firestore) so a number can log in
/// from another phone. Several accounts can share one phone.
/// shortcut: the server copy is a plain lookup with no security rules yet, and
/// the OTP is the only proof of identity (see [OtpProvider]).
class AccountStore extends ChangeNotifier {
  AccountStore({this.customDirectory}); // tests pass a fake directory
  static final instance = AccountStore();

  // Looked up late: Firebase starts after this object is created.
  final UserDirectory? customDirectory;
  UserDirectory get directory => customDirectory ?? UserDirectory.current();

  /// Every account that has signed up or logged in on this phone.
  final known = <UserRecord>[];

  String? name;
  String? phone; // null for an account made with Google
  String? email;
  bool loggedIn = false; // stays true until the user logs out
  bool biometricEnabled = false;
  bool biometricAsked = false; // the "turn on fingerprint?" offer was answered

  bool isRegistered(String number) =>
      known.any((u) => u.phone == number) || (phone != null && phone == number);

  /// Whether [number] has an account, here or on the server. An account found
  /// on the server is copied to this phone so the login can go on.
  Future<bool> findAccount(String number) async {
    if (isRegistered(number)) return true;
    final user = await directory.byPhone(number);
    if (user == null) return false;
    _remember(user);
    await _save();
    return true;
  }

  void _remember(UserRecord user) {
    known.removeWhere((u) => u.id == user.id);
    known.add(user);
  }

  /// Makes the account with this phone number or email the current one, and
  /// brings back its profile type.
  Future<void> switchTo({String? phone, String? email}) async {
    final u = known.where((u) => u.matches(phone: phone, email: email));
    if (u.isEmpty) return;
    final user = u.first;
    name = user.name;
    this.phone = user.phone;
    this.email = user.email;
    if (ProfileStore.instance.role != user.role &&
        profileRoles.contains(user.role)) {
      await ProfileStore.instance.setRole(user.role);
    }
    await _save();
  }

  Future<void> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      name = p.getString('acct_name');
      phone = p.getString('acct_phone');
      email = p.getString('acct_email');
      loggedIn = (phone != null || email != null) &&
          (p.getBool('acct_logged_in') ?? false);
      known.clear();
      final raw = p.getString('acct_known');
      if (raw != null) {
        known.addAll([
          for (final m in jsonDecode(raw) as List)
            UserRecord.fromJson(m as Map<String, dynamic>),
        ]);
      }
      // An account saved before several accounts were allowed.
      if (known.isEmpty && name != null && (phone != null || email != null)) {
        known.add(UserRecord(
            name: name!,
            phone: phone,
            email: email,
            role: 'Commuter',
            createdAt: DateTime.now()));
      }
      biometricEnabled = p.getBool('acct_biometric') ?? false;
      biometricAsked = p.getBool('acct_biometric_asked') ?? false;
    } catch (_) {} // nothing saved: start logged out
  }

  /// Creates the account and logs the user in.
  Future<void> register(
      {required String name,
      String? phone,
      required String email,
      String role = 'Commuter'}) {
    this.name = name;
    this.phone = phone;
    this.email = email;
    loggedIn = true;
    biometricEnabled = false;
    biometricAsked = false;
    final user = UserRecord(
        name: name,
        phone: phone,
        email: email,
        role: role,
        createdAt: DateTime.now());
    _remember(user);
    unawaited(directory.save(user)); // the server copy; failures are logged, not shown
    return _save();
  }

  /// Google account chosen: log in if it is already known (here or on the
  /// server), else create it. Other accounts on this phone are kept.
  Future<void> signInWithGoogle(
      {required String name, required String email, String role = 'Commuter'}) async {
    if (!known.any((u) => u.matches(email: email))) {
      final saved = await directory.byEmail(email);
      if (saved != null) {
        _remember(saved);
      } else {
        return register(name: name, email: email, role: role);
      }
    }
    await switchTo(email: email);
    return logIn();
  }

  Future<void> logIn() {
    loggedIn = true;
    return _save();
  }

  Future<void> logOut() {
    loggedIn = false;
    return _save();
  }

  /// Records the answer to the "turn on fingerprint / Face ID?" offer.
  Future<void> setBiometric(bool enabled) {
    biometricEnabled = enabled;
    biometricAsked = true;
    return _save();
  }

  Future<void> _save() async {
    notifyListeners();
    try {
      final p = await SharedPreferences.getInstance();
      for (final e in {
        'acct_name': name,
        'acct_phone': phone,
        'acct_email': email,
      }.entries) {
        e.value == null ? await p.remove(e.key) : await p.setString(e.key, e.value!);
      }
      await p.setString('acct_known', jsonEncode([for (final u in known) u.toJson()]));
      await p.setBool('acct_logged_in', loggedIn);
      await p.setBool('acct_biometric', biometricEnabled);
      await p.setBool('acct_biometric_asked', biometricAsked);
    } catch (_) {} // not saving is fine: the session still works until the app closes
  }
}
