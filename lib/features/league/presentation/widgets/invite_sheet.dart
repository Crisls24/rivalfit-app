import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:rivalfit/app/theme/app_colors.dart';
import 'package:rivalfit/core/deeplinks/deep_link_parser.dart';
import 'package:rivalfit/features/league/domain/invite_message.dart';
import 'package:rivalfit/features/league/domain/models/league.dart';
import 'package:share_plus/share_plus.dart';

Future<void> showInviteSheet(
  BuildContext context,
  League league, {
  required int memberCount,
}) {
  final link = league.isDemo
      ? 'https://rivalfit.example.invalid/join/${league.code}'
      : joinInviteLink(league.code);
  final available = (league.maxMembers - memberCount).clamp(
    0,
    league.maxMembers,
  );
  final message = leagueInviteMessage(
    leagueName: league.name,
    memberCount: memberCount,
    maxMembers: league.maxMembers,
    link: link,
  );
  String? feedback;
  return showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: Colors.white,
    builder: (_) => StatefulBuilder(
      builder: (sheet, setState) {
        Future<void> copy(String value, String confirmation) async {
          try {
            await Clipboard.setData(ClipboardData(text: value));
          } on PlatformException {
            if (sheet.mounted) {
              setState(
                () => feedback = 'No se pudo copiar. Inténtalo de nuevo.',
              );
            }
            return;
          }
          if (sheet.mounted) setState(() => feedback = confirmation);
        }

        return SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Invitar amigos',
                  style: TextStyle(
                    color: AppColors.carbon,
                    fontSize: 25,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  '${league.name} · ${available == 1 ? '1 lugar disponible' : '$available lugares disponibles'}',
                  style: const TextStyle(color: AppColors.grayMain),
                ),
                if (available > 0) ...[
                  const SizedBox(height: 12),
                  Text(
                    league.isDemo
                        ? 'Datos de prueba · Usa este código en la app de prueba.'
                        : 'Tus amigos pueden abrir el enlace o ingresar el código en Liga.',
                    style: const TextStyle(color: AppColors.grayMain),
                  ),
                  const SizedBox(height: 18),
                  Container(
                    padding: const EdgeInsets.all(15),
                    decoration: BoxDecoration(
                      color: AppColors.carbon,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 12,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Código de invitación',
                              style: TextStyle(color: Colors.white70),
                            ),
                            SelectableText(
                              league.code,
                              style: const TextStyle(
                                color: AppColors.volt,
                                fontSize: 24,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 1,
                              ),
                            ),
                          ],
                        ),
                        TextButton(
                          style: TextButton.styleFrom(
                            foregroundColor: Colors.white,
                          ),
                          onPressed: () => copy(league.code, 'Código copiado'),
                          child: const Text('Copiar código'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  FilledButton.icon(
                    onPressed: () =>
                        SharePlus.instance.share(ShareParams(text: message)),
                    icon: const Icon(Icons.share_rounded),
                    label: const Text('Compartir invitación'),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.volt,
                      foregroundColor: AppColors.carbon,
                      minimumSize: const Size.fromHeight(48),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () => copy(link, 'Enlace copiado'),
                    label: const Text('Copiar enlace'),
                    icon: const Icon(Icons.link_rounded),
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.carbon,
                    ),
                  ),
                  if (feedback != null)
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        feedback!,
                        style: const TextStyle(color: AppColors.grayMain),
                        textAlign: TextAlign.center,
                      ),
                    ),
                ] else
                  const Text(
                    'Podrás enviar invitaciones cuando haya un lugar libre.',
                    style: TextStyle(color: AppColors.grayMain),
                  ),
              ],
            ),
          ),
        );
      },
    ),
  );
}
