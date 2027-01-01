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

## Por dentro

| 31 mil líneas de Dart | 320 pruebas | 4 contadores propios | 0 videos enviados |
| :---: | :---: | :---: | :---: |
| organizadas por función | en cada cambio a `main` | uno por ejercicio | todo se analiza en el teléfono |

```mermaid
flowchart LR
  subgraph T["En el teléfono"]
    A["Cámara"] --> B["ML Kit<br/>ubica el cuerpo"] --> C["Contador<br/>valida y guarda"]
  end
  subgraph S["En el servidor"]
    D[("PostgreSQL<br/>valida y da puntos")]
  end
  C -->|"sin video"| D
  D --> E["Liga y ranking"]
  D --> F["Notificaciones"]
```

### 1. ¿Cómo sabe que la repetición fue buena?

ML Kit entrega puntos del cuerpo, no repeticiones. Encima escribí una máquina de
estados por ejercicio. Así funciona la de lagartijas, que mide la altura del
hombro sobre la mano:

```mermaid
stateDiagram-v2
  direction LR
  [*] --> Arriba: postura estable 350 ms
  Arriba --> Bajando: altura menor a 90 %
  Bajando --> Abajo: 78 % o menos, por 80 ms
  Bajando --> Arriba: sube antes, no cuenta
  Abajo --> Arriba: vuelve a 92 %, cuenta 1
```

| El problema | La solución |
| --- | --- |
| El detector da saltos entre imágenes | Mediana de tres muestras cercanas |
| La postura parpadea en el límite | Un umbral para entrar y otro, más tolerante, para mantenerse |
| Levantar las manos parece bajar el cuerpo | El hombro mismo debe descender al menos 14 % |
| Apoyar las rodillas | Se mide el ángulo entre hombro, rodilla y tobillo |
| Un teléfono lento se atrasa | Se descartan imágenes mientras otra se procesa |

→ [`push_up_counter.dart`](lib/features/exercise/domain/services/push_up_counter.dart)
· [`pose_tracking.dart`](lib/features/exercise/domain/services/pose_tracking.dart)
· [pruebas](test/push_up_training_test.dart)

### 2. ¿Y si se va el internet a media rutina?

La sesión recibe un identificador único en el teléfono y lo conserva en todos los
reintentos. Por eso, enviarla dos veces no suma dos veces:

```mermaid
sequenceDiagram
  participant A as App
  participant L as Archivo local
  participant P as PostgreSQL
  A->>L: guarda la sesión
  A->>P: la envía
  P--xA: se pierde la respuesta
  Note over A,L: espera y reintenta
  A->>P: la envía con el mismo id
  P-->>A: ya estaba guardada
  A->>L: marca como confirmada
```

La espera entre reintentos crece de 15 segundos a 15 minutos. Cada archivo se
escribe aparte antes de reemplazar al anterior y conserva un respaldo, por si la
app se cierra a la mitad.

→ [`training_session_repository.dart`](lib/features/exercise/data/repositories/training_session_repository.dart)
· [`training_session_file_store.dart`](lib/features/exercise/data/datasources/training_session_file_store.dart)
· [pruebas](test/training_session_repository_test.dart)

### 3. ¿Quién decide los puntos?

El servidor. La app envía lo que hiciste, nunca cuántos puntos vale. Las reglas
viven en una sola vista de PostgreSQL. Este fragmento aplica el tope de 100
puntos diarios entre abdominales y plancha:

```sql
select core.*, least(100, sum(crunches) over so_far
  + floor(sum(hold_us) over so_far / 3000000))::bigint as total
from core
window so_far as (partition by user_id, day
  order by league_received_at, id rows unbounded preceding)
```

Las políticas RLS impiden que la app cree, cambie o borre por su cuenta una
sesión verificada: solo puede registrarla con una función que la valida.

→ [`exercise_points_v1.sql`](infra/sql/exercise_points_v1.sql)
· [`training_sessions_v1.sql`](infra/sql/training_sessions_v1.sql)

### Decisiones y lo que costaron

| Decisión | Por qué | A cambio de |
| --- | --- | --- |
| Analizar en el teléfono | Privacidad, respuesta inmediata y sin gasto de servidor | Calibrar los umbrales con teléfonos reales |
| Reglas de puntos en SQL | Un solo lugar para cambiarlas y nadie las altera desde la app | Más lógica en la base de datos |
| Funciones con versión (`_v1`, `_v2`) | Las apps ya instaladas siguen funcionando | Mantener versiones anteriores |
| Supabase en servidor propio | Control de los datos y del costo | Encargarme de operarlo |
| Kotlin para pasos y voz | Acceso directo a Health Connect y a la voz del sistema | Escribir esa parte aparte para iPhone |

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
