import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final publicProfileAliasProvider = FutureProvider.autoDispose
    .family<String?, String>((ref, userId) async {
      final row = await Supabase.instance.client
          .from('users')
          .select('alias')
          .eq('id', userId)
          .maybeSingle()
          .timeout(const Duration(seconds: 12));
      return row?['alias'] as String?;
    });

String normalizeProfileAlias(String value) =>
    value.trim().toLowerCase().replaceFirst(RegExp(r'^@'), '');

String? validateProfileAlias(String? value) =>
    RegExp(r'^[a-z0-9_]{3,30}$').hasMatch(normalizeProfileAlias(value ?? ''))
    ? null
    : 'Usa de 3 a 30 letras, números o guiones bajos';

enum AliasAvailability { checking, available, taken, error }

final aliasAvailabilityProvider = FutureProvider.autoDispose
    .family<AliasAvailability, ({String alias, String? userId})>((ref, key) async {
  final alias = normalizeProfileAlias(key.alias);
  if (validateProfileAlias(alias) != null) return AliasAvailability.checking;

  try {
    // The server compares with everyone else's alias and only says yes or no.
    final available = await Supabase.instance.client
        .rpc<bool>('alias_available_v1', params: {'p_alias': alias})
        .timeout(const Duration(seconds: 8));
    return available ? AliasAvailability.available : AliasAvailability.taken;
  } catch (_) {
    return AliasAvailability.error;
  }
});
