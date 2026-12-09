import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/profile.dart';

class AppState extends ChangeNotifier {
  final SupabaseClient _client;

  AppState(this._client) {
    _client.auth.onAuthStateChange.listen((_) => _refresh());
    _refresh();
  }

  Session? get session => _client.auth.currentSession;
  bool get isLoggedIn => session != null;

  Profile? _profile;
  Profile? get profile => _profile;

  Future<void> _refresh() async {
    final user = _client.auth.currentUser;
    if (user == null) {
      _profile = null;
      notifyListeners();
      return;
    }
    try {
      final row = await _client
          .from('profiles')
          .select()
          .eq('id', user.id)
          .maybeSingle();
      _profile = row == null ? null : Profile.fromMap(row);
    } catch (_) {
      _profile = null;
    }
    notifyListeners();
  }

  Future<String?> signIn(String email, String password) async {
    try {
      await _client.auth.signInWithPassword(
        email: email.trim(),
        password: password,
      );
      return null;
    } on AuthException catch (e) {
      return e.message;
    } catch (e) {
      return e.toString();
    }
  }

  Future<String?> signUp(String email, String password, String fullName) async {
    try {
      await _client.auth.signUp(
        email: email.trim(),
        password: password,
        data: {'full_name': fullName.trim()},
      );
      return null;
    } on AuthException catch (e) {
      return e.message;
    } catch (e) {
      return e.toString();
    }
  }

  Future<void> signOut() async {
    await _client.auth.signOut();
  }

  SupabaseClient get client => _client;
}
