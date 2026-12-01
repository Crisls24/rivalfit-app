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
