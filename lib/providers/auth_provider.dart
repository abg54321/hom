import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'app_providers.dart';

const FlutterSecureStorage _secureStorage = FlutterSecureStorage();

class AuthState {
  final bool isAuthenticated;
  final bool isLoading;
  final String? userId;
  final String? name;
  final String? email;
  final String? accessToken;
  final String? refreshToken;
  final String? error;

  const AuthState({
    this.isAuthenticated = false,
    this.isLoading = false,
    this.userId,
    this.name,
    this.email,
    this.accessToken,
    this.refreshToken,
    this.error,
  });

  AuthState copyWith({
    bool? isAuthenticated,
    bool? isLoading,
    String? userId,
    String? name,
    String? email,
    String? accessToken,
    String? refreshToken,
    String? error,
  }) {
    return AuthState(
      isAuthenticated: isAuthenticated ?? this.isAuthenticated,
      isLoading: isLoading ?? this.isLoading,
      userId: userId ?? this.userId,
      name: name ?? this.name,
      email: email ?? this.email,
      accessToken: accessToken ?? this.accessToken,
      refreshToken: refreshToken ?? this.refreshToken,
      error: error,
    );
  }
}

class AuthNotifier extends StateNotifier<AuthState> {
  final Ref ref;

  AuthNotifier(this.ref) : super(const AuthState());

  Future<void> loadSavedSession() async {
    final prefs = await SharedPreferences.getInstance();
    // Migrate/remove any legacy plaintext tokens from SharedPreferences
    await prefs.remove('nexus_access_token');
    await prefs.remove('nexus_refresh_token');

    String? access;
    String? refresh;
    try {
      access = await _secureStorage.read(key: 'nexus_access_token');
      refresh = await _secureStorage.read(key: 'nexus_refresh_token');
    } catch (_) {
      access = null;
      refresh = null;
    }
    final userId = prefs.getString('nexus_user_id');
    final name = prefs.getString('nexus_user_name');
    final email = prefs.getString('nexus_user_email');

    if (access != null && access.isNotEmpty) {
      final api = ref.read(backendApiProvider);
      api.accessToken = access;
      api.refreshToken = refresh;
      state = AuthState(
        isAuthenticated: true,
        userId: userId,
        name: name,
        email: email,
        accessToken: access,
        refreshToken: refresh,
      );
    }
  }

  Future<void> _saveSession({
    required Map<String, dynamic> user,
    required String accessToken,
    required String refreshToken,
  }) async {
    await _secureStorage.write(key: 'nexus_access_token', value: accessToken);
    await _secureStorage.write(key: 'nexus_refresh_token', value: refreshToken);

    try {
      await _secureStorage.delete(key: 'nexus_access_token');
      await _secureStorage.delete(key: 'nexus_refresh_token');
    } catch (_) {}
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('nexus_access_token');
    await prefs.remove('nexus_refresh_token');
    await prefs.setString('nexus_user_id', user['id'] as String);
    await prefs.setString('nexus_user_name', user['name'] as String);
    await prefs.setString('nexus_user_email', user['email'] as String);

    final api = ref.read(backendApiProvider);
    api.accessToken = accessToken;
    api.refreshToken = refreshToken;

    state = AuthState(
      isAuthenticated: true,
      userId: user['id'] as String,
      name: user['name'] as String,
      email: user['email'] as String,
      accessToken: accessToken,
      refreshToken: refreshToken,
    );
  }

  Future<bool> register({
    required String name,
    required String email,
    required String password,
    String? city,
  }) async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      final res = await ref.read(backendApiProvider).register(
            name: name,
            email: email,
            password: password,
            city: city,
          );
      await _saveSession(
        user: res['user'] as Map<String, dynamic>,
        accessToken: res['accessToken'] as String,
        refreshToken: res['refreshToken'] as String,
      );
      return true;
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
      return false;
    }
  }

  Future<bool> login({
    required String email,
    required String password,
  }) async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      final res = await ref.read(backendApiProvider).login(
            email: email,
            password: password,
          );
      await _saveSession(
        user: res['user'] as Map<String, dynamic>,
        accessToken: res['accessToken'] as String,
        refreshToken: res['refreshToken'] as String,
      );
      return true;
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
      return false;
    }
  }

  Future<bool> tryRefresh() async {
    final rt = state.refreshToken;
    if (rt == null || rt.isEmpty) return false;
    try {
      final res = await ref.read(backendApiProvider).refresh(rt);
      final newAccess = res['accessToken'] as String;
      final newRefresh = (res['refreshToken'] as String?) ?? rt;
      await _secureStorage.write(key: 'nexus_access_token', value: newAccess);
      await _secureStorage.write(key: 'nexus_refresh_token', value: newRefresh);
      ref.read(backendApiProvider).accessToken = newAccess;
      ref.read(backendApiProvider).refreshToken = newRefresh;
      state = state.copyWith(accessToken: newAccess, refreshToken: newRefresh);
      return true;
    } catch (_) {
      await logout();
      return false;
    }
  }

  Future<void> logout() async {
    try {
      await ref.read(backendApiProvider).logout(state.refreshToken);
    } catch (_) {}
    try {
      await _secureStorage.delete(key: 'nexus_access_token');
      await _secureStorage.delete(key: 'nexus_refresh_token');
    } catch (_) {}
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('nexus_access_token');
    await prefs.remove('nexus_refresh_token');
    await prefs.remove('nexus_user_id');
    await prefs.remove('nexus_user_name');
    await prefs.remove('nexus_user_email');
    final api = ref.read(backendApiProvider);
    api.accessToken = null;
    api.refreshToken = null;
    state = const AuthState(isAuthenticated: false);
  }
}

final authProvider = StateNotifierProvider<AuthNotifier, AuthState>((ref) {
  return AuthNotifier(ref);
});
