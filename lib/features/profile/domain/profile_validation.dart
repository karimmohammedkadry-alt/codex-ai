/// Local validation only; the Supabase Auth service remains responsible for
/// accepting or rejecting the actual password update.
String? passwordChangeValidationError({
  required String password,
  required String confirmation,
}) {
  if (password.length < 10) return 'too_short';
  if (password != confirmation) return 'mismatch';
  return null;
}
