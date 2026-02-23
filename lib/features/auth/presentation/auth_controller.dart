import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:chat_bot/features/auth/data/auth_repository.dart';
import 'auth_providers.dart';

class AuthController extends StateNotifier<AsyncValue<void>> {
  final Ref ref;
  late final AuthRepository _authRepository;

  AuthController(this.ref) : super(const AsyncValue.data(null)) {
    _authRepository = ref.read(authRepositoryProvider);
  }

  Future<void> signInWithEmailAndPassword(String email, String password) async {
    try {
      state = const AsyncValue.loading();
      await _authRepository.signInWithEmailAndPassword(email, password);
      state = const AsyncValue.data(null);
    } catch (e, stackTrace) {
      state = AsyncValue.error(e, stackTrace);
      rethrow;
    }
  }

  Future<void> signUpWithEmailAndPassword(
    String email,
    String password, {
    String? displayName,
  }) async {
    try {
      state = const AsyncValue.loading();
      await _authRepository.signUpWithEmailAndPassword(
        email,
        password,
        displayName: displayName,
      );
      state = const AsyncValue.data(null);
    } catch (e, stackTrace) {
      state = AsyncValue.error(e, stackTrace);
      rethrow;
    }
  }

  Future<void> signOut() async {
    try {
      state = const AsyncValue.loading();
      await _authRepository.signOut();
      state = const AsyncValue.data(null);
    } catch (e, stackTrace) {
      state = AsyncValue.error(e, stackTrace);
      rethrow;
    }
  }
}
