import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/profile.dart';
import '../photo_upload.dart';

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
      // ignore: avoid_print
      print('REFRESH profile row=$row');
      _profile = row == null ? null : Profile.fromMap(row);
      // ignore: avoid_print
      print('REFRESH faceUrl=${_profile?.faceUrl}');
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
      return _humanizeAuthError(e.message);
    } catch (e) {
      return _humanizeNetworkError(e);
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
      return _humanizeAuthError(e.message);
    } catch (e) {
      return _humanizeNetworkError(e);
    }
  }

  static String _humanizeAuthError(String message) {
    final m = message.toLowerCase();
    if (m.contains('invalid login credentials')) {
      return 'Неверный email или пароль.';
    }
    if (m.contains('email not confirmed')) {
      return 'Подтвердите email — проверьте почту.';
    }
    if (m.contains('user already registered')) {
      return 'Этот email уже зарегистрирован. Попробуйте войти.';
    }
    if (m.contains('password should be at least')) {
      return 'Пароль слишком короткий (минимум 6 символов).';
    }
    if (m.contains('rate limit') || m.contains('too many requests')) {
      return 'Слишком много попыток. Подождите минуту и повторите.';
    }
    return 'Не удалось выполнить вход. Попробуйте ещё раз.';
  }

  static String _humanizeNetworkError(Object e) {
    return 'Сервер недоступен. Проверьте подключение к интернету. '
        'Если это повторяется, возможно, приложение не настроено.';
  }

  Future<void> signOut() async {
    await _client.auth.signOut();
  }

  /// Загружает эталонное селфи и сохраняет ссылку в профиле.
  Future<String?> saveFace(Uint8List bytes) async {
    final user = _client.auth.currentUser;
    if (user == null) return 'Не авторизован.';
    try {
      final path = '${user.id}/face.jpg';
      await uploadPhoto(_client.storage, path, bytes, bucket: 'faces');
      final url = _client.storage.from('faces').getPublicUrl(path);
      await _client
          .from('profiles')
          .update({'face_url': url}).eq('id', user.id);
      await _refresh();
      return null;
    } catch (e) {
      return 'Не удалось сохранить селфи. Попробуйте ещё раз.';
    }
  }

  SupabaseClient get client => _client;
}
