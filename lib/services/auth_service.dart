/// Serviço de autenticação simplificado (mock).
///
/// A pré-condição do caso de uso exige um usuário autenticado; aqui apenas
/// expomos o usuário corrente para preencher a metadata de rastreabilidade.
/// Substitua por sua integração real (Firebase Auth, OAuth, etc.).
class AuthService {
  AuthService._();
  static final AuthService instance = AuthService._();

  String? _userId;
  String? _userName;

  bool get isAuthenticated => _userId != null;
  String get currentUserId => _userId ?? 'desconhecido';
  String get currentUserName => _userName ?? 'Usuário';

  Future<bool> signIn({required String user, required String password}) async {
    // Simulação de chamada de rede.
    await Future<void>.delayed(const Duration(milliseconds: 600));
    if (user.trim().isEmpty || password.isEmpty) return false;
    _userId = user.trim().toLowerCase();
    _userName = user.trim();
    return true;
  }

  void signOut() {
    _userId = null;
    _userName = null;
  }
}
