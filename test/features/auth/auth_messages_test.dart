import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rivalfit/features/auth/data/datasources/supabase_auth_data_source.dart';
import 'package:rivalfit/features/auth/data/repositories/auth_repository_impl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _DataSource extends Mock implements SupabaseAuthDataSource {}

void main() {
  late _DataSource source;
  late AuthRepositoryImpl repo;
  setUp(() {
    source = _DataSource();
    repo = AuthRepositoryImpl(dataSource: source);
  });

  /// What each screen shows when the server answers [error].
  Future<List<String?>> messages(AuthException error) async {
    when(
      () => source.signInWithEmail(
        email: any(named: 'email'),
        password: any(named: 'password'),
      ),
    ).thenThrow(error);
    when(
      () => source.signUpWithEmail(
        email: any(named: 'email'),
        password: any(named: 'password'),
        displayName: any(named: 'displayName'),
        metadata: any(named: 'metadata'),
      ),
    ).thenThrow(error);
    when(() => source.updatePassword(any())).thenThrow(error);
    return [
      (await repo.signInWithEmail(email: 'a', password: 'b')).error?.message,
      (await repo.signUpWithEmail(
        email: 'a',
        password: 'b',
        displayName: 'c',
      )).error?.message,
      (await repo.resetPassword('b'))?.message,
    ];
  }

  test('too many attempts, with and without the server code', () async {
    for (final error in const [
      AuthException('Request rate limit reached', statusCode: '429'),
      AuthException('x', code: 'over_request_rate_limit'),
      AuthException('x', code: 'over_email_send_rate_limit'),
    ]) {
      expect(
        await messages(error),
        everyElement(startsWith('Demasiados intentos.')),
      );
    }
  });

  test('a refused password', () async {
    expect(
      await messages(
        AuthWeakPasswordException(
          message: 'Password should be at least 10 characters.',
          statusCode: '422',
          reasons: const ['length'],
        ),
      ),
      everyElement(startsWith('Esa contraseña no es segura.')),
    );
  });
}
