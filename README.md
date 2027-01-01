# Retaly

[![CI](https://github.com/Crisls24/rivalfit-app/actions/workflows/ci.yml/badge.svg)](https://github.com/Crisls24/rivalfit-app/actions/workflows/ci.yml)
![Flutter 3.47.1](https://img.shields.io/badge/Flutter-3.47.1-02569B?logo=flutter)
![Supabase](https://img.shields.io/badge/Supabase-self--hosted-3ECF8E?logo=supabase&logoColor=white)
![Android 10+](https://img.shields.io/badge/Android-10%2B-34A853?logo=android&logoColor=white)

**Haz ejercicio frente a tu celular: la cámara cuenta tus repeticiones y los
puntos van a la liga que compartes con tus amigos.**

[Sitio web y descarga de la beta](https://retaly.iscx.site) ·
[Código del sitio](https://github.com/Crisls24/rivalfit-site)

![Retaly: reta a tus amigos, que la cámara cuente](docs/images/portada.png)

> **In English:** Retaly is a Flutter fitness app that counts reps with
> on-device pose detection (ML Kit) and turns them into points for private
> weekly leagues. It works offline-first, syncs to a self-hosted Supabase
> backend, and is available as an Android beta.

El proyecto nació como RivalFit. El repositorio y el paquete
`com.rivalfit.rivalfit` conservan ese nombre.

## La app

| Ligas con podio semanal | Varias ligas por persona | Pasos, ejercicio y calorías |
| :---: | :---: | :---: |
| <img src="docs/images/liga.webp" width="240" alt="Podio semanal de una liga con los músculos de cada integrante"> | <img src="docs/images/liga-familia.webp" width="240" alt="Pantalla de otra liga, formada por una familia"> | <img src="docs/images/avance.webp" width="240" alt="Gráficas de calorías estimadas, pasos y minutos de ejercicio"> |

- **Entrenamiento con cámara:** sentadillas, lagartijas, abdominales y plancha,
  con corrección de postura en pantalla y por voz.
- **Ligas privadas:** invitación por código o enlace, podio semanal y ranking
  global.
- **Progreso:** 12 rangos globales, niveles por grupo muscular, racha, peso y,
  desde Android 14, pasos diarios de Health Connect.
- **Notificaciones push** que abren la liga o el entrenamiento correspondiente.
- **Cuenta:** correo, Google, recuperación con código y eliminación de la cuenta
  desde la app.

## Retos técnicos

### Contar repeticiones sin enviar video

ML Kit detecta la postura en el teléfono y el conteo ocurre ahí mismo: el video
no se sube. Cada ejercicio tiene su propio contador en Dart, separado de la
cámara y de la interfaz, así que se prueba con posturas simuladas.

Una lagartija, por ejemplo, avanza por los estados *extendido → bajando →
abajo* y solo suma al volver arriba. Para que una mala lectura no cuente ni
arruine una repetición:

- Una mediana de tres muestras descarta los saltos del detector.
- Entrar en una postura exige más que mantenerla, lo que evita parpadeos.
- El hombro debe bajar de verdad. Levantar las manos o apoyar las rodillas no
  cuenta.

Código: [`push_up_counter.dart`](lib/features/exercise/domain/services/push_up_counter.dart)
y [`pose_tracking.dart`](lib/features/exercise/domain/services/pose_tracking.dart).

### Entrenar sin conexión

Cada sesión se guarda primero en el teléfono y se envía después. Los reintentos
se espacian cada vez más, y el identificador de la sesión no cambia: si la
respuesta se pierde y se vuelve a enviar, el servidor no la duplica.

Código: [`training_session_repository.dart`](lib/features/exercise/data/repositories/training_session_repository.dart).

### Puntos que decide el servidor

La app envía resultados, no puntos. PostgreSQL valida cada sesión, decide a qué
liga pertenece y calcula la clasificación. Las políticas RLS impiden que un
cliente modifique una sesión ya registrada.

Código: [`training_sessions_v1.sql`](infra/sql/training_sessions_v1.sql)
y [`exercise_points_v1.sql`](infra/sql/exercise_points_v1.sql).

## Arquitectura

```mermaid
flowchart LR
  subgraph Telefono["Teléfono"]
    Camara["Cámara"] --> MLKit["ML Kit<br/>postura"]
    MLKit --> Contador["Contador<br/>de repeticiones"]
    Contador --> Local["Historial local"]
  end
  Local -->|"sesión, sin video"| RPC["Funciones SQL"]
  subgraph Supabase["Supabase self-hosted"]
    RPC --> DB[("PostgreSQL<br/>con RLS")]
    DB --> Ranking["Ligas y ranking"]
  end
  Ranking --> App["Pantallas de la app"]
  DB --> Push["Avisos por FCM"]
```

El código se organiza por funcionalidad. Las más grandes separan `domain`
(reglas), `data` (servidor y archivos) y `presentation` (pantallas y estado).

```text
lib/
├── app/           # Rutas, tema y widgets compartidos
├── core/          # Enlaces profundos, notificaciones, pasos e imágenes
└── features/
    ├── auth/      # Registro, sesión y recuperación
    ├── exercise/  # Cámara, contadores y sincronización
    ├── home/      # Entrenar, progreso, perfil y ajustes
    ├── league/    # Ligas, invitaciones y clasificaciones
    ├── legal/     # Términos, privacidad y consentimiento
    └── profile/   # Datos personales y peso
infra/sql/         # Funciones, políticas y reglas de puntos
supabase/          # Edge Function para eliminar la cuenta
test/              # Pruebas unitarias y de widgets
```

| Área | Tecnología |
| --- | --- |
| App | Flutter, Dart, Riverpod, GoRouter |
| Visión | Google ML Kit Pose Detection |
| Android nativo | Kotlin: Health Connect y voz |
| Backend | Supabase self-hosted: PostgreSQL, Auth, Storage, Edge Functions |
| Notificaciones | Firebase Cloud Messaging |
| Calidad | `flutter analyze`, `flutter test` y GitHub Actions |

## Ejecutar el proyecto

Necesitas [FVM](https://fvm.app), el SDK de Android y una instancia de Supabase.
La cámara se prueba mejor en un teléfono real.

```sh
git clone https://github.com/Crisls24/rivalfit-app.git
cd rivalfit-app
fvm install
fvm flutter pub get
```

Ejecuta la app con los datos de tu servidor:

```sh
fvm flutter run --dart-define=SUPABASE_URL="<URL>" --dart-define=SUPABASE_ANON_KEY="<ANON_KEY>" --dart-define=TRAINING_SYNC_ENABLED=true
```

| Variable | Si falta |
| --- | --- |
| `SUPABASE_URL` | La app apunta al servidor de la beta |
| `SUPABASE_ANON_KEY` | El servidor rechaza las peticiones y no se puede iniciar sesión |
| `TRAINING_SYNC_ENABLED` | Las sesiones se quedan en el teléfono y no suman puntos |

Las notificaciones son opcionales: requieren tu propio
`android/app/google-services.json`. Sin ese archivo, la app funciona con ellas
desactivadas.

`infra/sql/` contiene los cambios que usa la app, no una instalación completa:
el esquema base y la configuración del servidor están en un repositorio privado.

### Pruebas

```sh
fvm flutter analyze
fvm flutter test
```

Las pruebas cubren los contadores, la sincronización sin conexión, las ligas, la
autenticación y los enlaces profundos. GitHub Actions ejecuta ambos comandos en
cada push y pull request a `main`.

## Estado

Beta pública para Android. Lo que falta:

- **iOS:** el proyecto existe, pero la cámara, los pasos y las notificaciones
  están desarrollados para Android.
- **Inicio de sesión** con Apple y Facebook.
- **Retos 1 contra 1** y entrenamiento de cardio.

## Autor

Desarrollado por [Cristopher (@Crisls24)](https://github.com/Crisls24).
