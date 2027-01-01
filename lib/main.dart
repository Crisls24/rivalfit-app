import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide AuthState;

import 'app/router.dart';
import 'app/route_keeper.dart';
import 'app/theme/app_theme.dart';
import 'core/deeplinks/deep_link.dart';
import 'core/deeplinks/deep_link_parser.dart';
import 'core/league_demo_mode.dart';
import 'core/notifications/league_push.dart';
import 'core/notifications/push_route.dart';
import 'core/server_url.dart';
import 'features/auth/presentation/controllers/auth_controller.dart';
import 'features/auth/presentation/controllers/auth_providers.dart';
import 'features/auth/presentation/widgets/otp_code_input.dart' show isOtpLength;
import 'features/league/data/repositories/demo_league_repository.dart';
import 'features/league/presentation/controllers/league_providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);

  await Supabase.initialize(
    url: serverUrl,
    publishableKey: const String.fromEnvironment(
      'SUPABASE_ANON_KEY',
      defaultValue: '',
    ),
    // PKCE: flujo OAuth que devuelve la sesion por el deep link
    // com.rivalfit.rivalfit://login-callback. El plugin de supabase_flutter
    // escucha el deep link (app_links) y restaura la sesion persistida antes
    // de que la UI arranque; los cambios se propagan via onAuthStateChange.
    authOptions: const FlutterAuthClientOptions(
      authFlowType: AuthFlowType.pkce,
    ),
  );

  Uri? initialLink;
  try {
    // Enlace profundo que abrio la app (NULL en arranque normal). En arranque
    // en frio por OAuth es el login-callback de PKCE; lo usamos para que el
    // primer frame arranque en /login y luego salte a /home, sin pasar por
    // onboarding.
    initialLink = await AppLinks().getInitialLink();
    // El enlace puede llevar el codigo de login: nunca en release.
    // ignore: avoid_print
    if (kDebugMode) print('[diag] initialLink en main: $initialLink');
  } catch (_) {
    initialLink = null;
  }

  // Red de seguridad INDEPENDIENTE del deep link: si hay un OAuth pendiente
  // de resolver (shared_preferences marcado al tocar "Continuar con Google"),
  // el primer frame arranca en /login, nunca en onboarding. Cubre los casos
  // donde el arranque en frio no entrega el login-callback como intent inicial.
  var oauthPending = false;
  try {
    oauthPending = await RouteKeeper.isOAuthPending();
  } catch (_) {
    oauthPending = false;
  }
  // ignore: avoid_print
  if (kDebugMode) print('[diag] oauthPending: $oauthPending');

  final leaguePush = leagueDemoMode
      ? null
      : await LeaguePush.configure(Supabase.instance.client);
  runApp(
    ProviderScope(
      overrides: [
        initialDeepLinkProvider.overrideWithValue(initialLink),
        oauthPendingProvider.overrideWithValue(oauthPending),
        leaguePushProvider.overrideWithValue(leaguePush),
        if (leagueDemoMode)
          leagueRepositoryProvider.overrideWithValue(
            DemoLeagueRepository(
              () => Supabase.instance.client.auth.currentUser?.id,
            ),
          ),
      ],
      child: const RivalFitApp(),
    ),
  );
}

class RivalFitApp extends ConsumerStatefulWidget {
  const RivalFitApp({super.key});

  @override
  ConsumerState<RivalFitApp> createState() => _RivalFitAppState();
}

class _RivalFitAppState extends ConsumerState<RivalFitApp>
    with WidgetsBindingObserver {
  final AppLinks _appLinks = AppLinks();
  StreamSubscription<Uri>? _linkSub;
  String? _lastSignature;
  DateTime? _lastHandledAt;
  StreamSubscription<RemoteMessage>? _pushOpens;
  StreamSubscription<String>? _pushTokens;
  RemoteMessage? _pendingPush;
  final Set<String> _handledPushes = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _listenDeepLinks();
    final push = ref.read(leaguePushProvider);
    if (push != null) {
      _pushOpens = push.openedMessages.listen(_queuePush);
      _pushTokens = push.tokenChanges.listen((_) => _syncPush());
      unawaited(
        push
            .initialMessage()
            .then((message) {
              if (message != null && mounted) _queuePush(message);
            })
            .catchError((Object error) {
              debugPrint('No se pudo obtener la notificación inicial.');
            }),
      );
      _syncPush();
    }
  }

  @override
  void dispose() {
    _linkSub?.cancel();
    _pushOpens?.cancel();
    _pushTokens?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _syncPush();
  }

  void _syncPush() {
    final push = ref.read(leaguePushProvider);
    if (push == null) return;
    unawaited(
      push.sync().catchError((Object error) {
        debugPrint('No se pudo sincronizar el registro de notificaciones.');
      }),
    );
  }

  void _queuePush(RemoteMessage message) {
    _pendingPush = message;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_openPendingPush());
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  Future<void> _openPendingPush() async {
    final data = _pendingPush?.data;
    if (data == null) return;
    final auth = ref.read(authControllerProvider);
    if (auth.status == AuthStatus.initial ||
        auth.status == AuthStatus.loading) {
      return;
    }
    _pendingPush = null;
    final destination = PushRoute.fromData(data);
    if (destination == null ||
        auth.status != AuthStatus.authenticated ||
        auth.user?.id != destination.recipientId ||
        !_handledPushes.add(destination.noticeId)) {
      return;
    }
    try {
      var leagueIds = const <String>[];
      final leagueId = destination.leagueId;
      if (leagueId != null) {
        final result = await ref.read(leagueRepositoryProvider).getMyLeagues();
        if (!mounted || result.error != null) return;
        leagueIds = [for (final league in result.leagues) league.id];
      }
      final currentAuth = ref.read(authControllerProvider);
      final location = destination.locationFor(
        userId: currentAuth.status == AuthStatus.authenticated
            ? currentAuth.user?.id
            : null,
        leagueIds: leagueIds,
      );
      if (location == null) return;
      ref.read(routerProvider).go(location.toString());
      if (leagueId != null) {
        unawaited(ref.read(leagueControllerProvider.notifier).open(leagueId));
      }
    } catch (_) {
      _handledPushes.remove(destination.noticeId);
    }
  }

  Future<void> _listenDeepLinks() async {
    _linkSub = _appLinks.uriLinkStream.listen(_handleUri, onError: (_) {});
    try {
      final initial = await _appLinks.getInitialLink();
      if (initial != null) _handleUri(initial);
    } catch (_) {
      // Sin enlace inicial: arranque normal.
    }
  }

  /// Resuelve los enlaces que abren la app:
  ///
  /// * Invitacion a liga (host=join u https://fit-api.iscx.site/join/CODE).
  /// * Recuperacion de contrasena (com.rivalfit.rivalfit://reset?.. o el
  ///   enlace https /reset?..): prellena y verifica el codigo OTP.
  ///
  /// Un mismo enlace puede emitirse dos veces (initial link + stream), por eso
  /// se deduplica por firma dentro de una ventana corta.
  void _handleUri(Uri uri) {
    final action = const DeepLinkParser().parse(uri);
    if (action == null) return;

    switch (action.kind) {
      case DeepLinkKind.join:
        final joinCode = action.joinCode;
        if (joinCode == null) return;
        if (!_claimLink('join|$joinCode')) return;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          final auth = ref.read(authControllerProvider);
          if (auth.status == AuthStatus.authenticated) {
            ref.read(routerProvider).go('/join/$joinCode');
          } else {
            // Sin sesion: guardamos el codigo y pasamos por login. Cuando la
            // sesion se complete (ver _checkPendingJoin), abrimos la invitacion.
            ref
                .read(leagueControllerProvider.notifier)
                .setPendingJoinCode(joinCode);
            ref.read(routerProvider).go('/login');
          }
        });
        return;

      case DeepLinkKind.reset:
        final email = action.email;
        final code = action.recoveryCode;
        if (email == null || code == null || !isOtpLength(code.length)) {
          return;
        }
        if (!_claimLink('$email|$code')) return;

        // Marca la sesion como "en recuperacion" ANTES de navegar: el guard del
        // router solo deja entrar a /recover si isRecovering ya es true.
        ref.read(authControllerProvider.notifier).setRecovering(true);
        ref
            .read(recoveryControllerProvider.notifier)
            .startFromLink(email: email, code: code);

        // En arranque en frio el GoRouter aun no esta montado cuando initState
        // resuelve el enlace inicial; navegar en el siguiente frame evita que
        // initialLocation('/onboarding') adelante a la navegacion.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          ref.read(routerProvider).go('/recover');
        });
        return;

      case DeepLinkKind.loginCallback:
        // Callback OAuth (PKCE): lo consume supabase_flutter, no es accion.
        // Red de seguridad para arranque en frio: si al montar el router aún
        // no hay sesion y quedó en /onboarding, se queda en /login y deja que
        // onAuthStateChange lo lleve a /home cuando la sesion se confirme.
        if (ref.read(authControllerProvider).status ==
            AuthStatus.authenticated) {
          return;
        }
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          final location = ref.read(routerProvider).state.matchedLocation;
          if (location != '/onboarding') return;
          if (ref.read(authControllerProvider).status ==
              AuthStatus.authenticated) {
            return;
          }
          ref.read(routerProvider).go('/login');
        });
        return;
    }
  }

  /// Marca el enlace como atendido. Devuelve false si ya se proceso una firma
  /// identica en los ultimos 3 segundos (initial link + stream duplicados).
  bool _claimLink(String signature) {
    final now = DateTime.now();
    if (_lastSignature == signature &&
        _lastHandledAt != null &&
        now.difference(_lastHandledAt!) < const Duration(seconds: 3)) {
      return false;
    }
    _lastSignature = signature;
    _lastHandledAt = now;
    return true;
  }

  @override
  Widget build(BuildContext context) {
    // Invitacion pendiente: si el usuario se loguea (o termina el perfil y
    // vuelve al home), se abre la pagina de invitacion guardada.
    ref.listen<AuthState>(authControllerProvider, (prev, next) {
      if (prev?.user?.id != next.user?.id || prev?.status != next.status) {
        _syncPush();
        final pendingPush = _pendingPush;
        if (pendingPush != null) _queuePush(pendingPush);
      }
      final wasAuthed = prev?.status == AuthStatus.authenticated;
      if (!wasAuthed && next.status == AuthStatus.authenticated) {
        final pending = ref.read(leagueControllerProvider).pendingJoinCode;
        if (pending != null && mounted) {
          context.go('/join/$pending');
        }
      }
    });
    final router = ref.watch(routerProvider);

    return MaterialApp.router(
      title: 'Retaly',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: ThemeMode.dark,
      routerConfig: router,
    );
  }
}
