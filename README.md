<div align="center">

![Retaly: la cámara cuenta tus repeticiones y tu liga cuenta los puntos](docs/images/portada.webp)

# Retaly

**Una app para entrenar en casa y competir con tus amigos, sin que nadie haga trampa.**

[![Descargar la beta](https://img.shields.io/badge/Descargar_la_beta-B8FF00?style=for-the-badge&logo=android&logoColor=black)](https://retaly.iscx.site)
[![Código del sitio](https://img.shields.io/badge/Código_del_sitio-111111?style=for-the-badge&logo=astro&logoColor=white)](https://github.com/Crisls24/rivalfit-site)

[![CI](https://github.com/Crisls24/rivalfit-app/actions/workflows/ci.yml/badge.svg)](https://github.com/Crisls24/rivalfit-app/actions/workflows/ci.yml)

Flutter · Dart · ML Kit · Kotlin · Supabase · PostgreSQL · Firebase

</div>

Apoyas el celular en el piso, haces ejercicio y la cámara cuenta. Cada
repetición bien hecha suma puntos en la liga que compartes con tus amigos, y el
lunes todo empieza de cero.

![Cuatro pantallas de la app: elegir rutina, entrenar, podio de la liga y rangos](docs/images/pantallas.webp)

## Qué puedes hacer

- **Entrenar** sentadillas, lagartijas, abdominales y plancha, con
  correcciones en pantalla y por voz.
- **Competir** en ligas privadas o en el ranking global.
- **Subir de rango** en pecho y brazos, abdomen y piernas, cada uno por
  separado.
- **Enterarte** cuando alguien te quita el lugar.
- **Seguir sin internet:** tus sesiones se envían cuando vuelve la conexión.

<div align="center">
<img src="assets/ranks/musculo_bronce.webp" width="68" alt="Bronce">
<img src="assets/ranks/musculo_plata.webp" width="68" alt="Plata">
<img src="assets/ranks/musculo_oro.webp" width="68" alt="Oro">
<img src="assets/ranks/musculo_platino.webp" width="68" alt="Platino">
<img src="assets/ranks/musculo_diamante.webp" width="68" alt="Diamante">
<img src="assets/ranks/musculo_obsidiana.webp" width="68" alt="Obsidiana">
<img src="assets/ranks/musculo_plasma.webp" width="68" alt="Plasma">
<img src="assets/ranks/musculo_supernova.webp" width="68" alt="Supernova">
<img src="assets/ranks/musculo_cosmico.webp" width="68" alt="Cósmico">
<img src="assets/ranks/musculo_divino.webp" width="68" alt="Divino">
<br>
<sub>De Bronce a Divino: los 10 rangos de cada grupo muscular</sub>
</div>

## Los tres problemas más interesantes

**1. ¿Cómo sabe que la repetición fue buena?**
ML Kit ubica el cuerpo en cada imagen y un contador sigue el movimiento
completo: bajar, llegar al fondo y volver a subir. Si apoyas las rodillas o te
quedas a medias, no cuenta. Todo ocurre en el teléfono y el video nunca se sube.
→ [`push_up_counter.dart`](lib/features/exercise/domain/services/push_up_counter.dart)

**2. ¿Y si se va el internet a media rutina?**
La sesión se guarda primero en el teléfono y se envía después. Aunque se mande
dos veces, el servidor la registra una sola.
→ [`training_session_repository.dart`](lib/features/exercise/data/repositories/training_session_repository.dart)

**3. ¿Quién decide los puntos?**
El servidor. La app manda el resultado y PostgreSQL lo valida, calcula los
puntos y ordena la liga. Una sesión ya registrada no se puede modificar desde la
app.
→ [`exercise_points_v1.sql`](infra/sql/exercise_points_v1.sql)

```mermaid
flowchart LR
  A["Cámara"] --> B["ML Kit<br/>ubica el cuerpo"] --> C["Contador<br/>valida la repetición"] --> D["Teléfono<br/>guarda la sesión"]
  D -->|"sin video"| E[("PostgreSQL<br/>calcula los puntos")] --> F["Liga"]
  E --> G["Avisos"]
```

## Pruébalo

La forma más rápida es [instalar la beta en Android](https://retaly.iscx.site).

<details>
<summary><b>Ejecutar el código</b></summary>

<br>

Necesitas [FVM](https://fvm.app), el SDK de Android y una instancia de Supabase.

```sh
git clone https://github.com/Crisls24/rivalfit-app.git
cd rivalfit-app
fvm install
fvm flutter pub get
fvm flutter run --dart-define=SUPABASE_URL="<URL>" --dart-define=SUPABASE_ANON_KEY="<ANON_KEY>" --dart-define=TRAINING_SYNC_ENABLED=true
```

Sin `TRAINING_SYNC_ENABLED`, las sesiones se quedan en el teléfono y no suman
puntos. Las notificaciones necesitan tu propio
`android/app/google-services.json`.

Este repositorio incluye las funciones SQL que usa la app. El esquema base y la
configuración del servidor están en un repositorio privado.

</details>

<details>
<summary><b>Estructura y pruebas</b></summary>

<br>

```text
lib/
├── app/           # Rutas y tema
├── core/          # Enlaces, notificaciones, pasos e imágenes
└── features/      # auth, exercise, home, league, legal y profile
infra/sql/         # Funciones y reglas de puntos
test/              # Más de 300 pruebas unitarias y de widgets
```

```sh
fvm flutter analyze
fvm flutter test
```

GitHub Actions ejecuta ambos comandos en cada cambio a `main`.

</details>

## Lo que sigue

- Versión para iPhone
- Inicio de sesión con Apple y Facebook
- Retos 1 contra 1
- Cardio

---

<div align="center">

Hecho por [Cristopher](https://github.com/Crisls24) · El proyecto nació como RivalFit

</div>
