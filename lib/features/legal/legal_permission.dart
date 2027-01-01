/// What people agree to, each with its own checkbox. The name is also the
/// start of the keys saved in the account: "health_version" and
/// "health_accepted_at".
enum LegalPermission {
  legal('Acepto los {terms} y leí el {privacy}'),
  health(
    'Doy permiso para guardar mi peso y estatura y calcular con ellos mi IMC '
    'y mis calorías, como explica el {privacy}',
  );

  const LegalPermission(this.text);

  /// {terms} and {privacy} become links to those texts.
  final String text;
}
