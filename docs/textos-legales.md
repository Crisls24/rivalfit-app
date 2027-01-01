# Textos legales

Los Términos y el Aviso de Privacidad que se leen en la app.

- **Datos personales:** `legal_details.json`, en la raíz. Nombre, domicilio, teléfono, correo y ciudad. Git lo ignora porque el repositorio es público: nunca los escribas en otro archivo. Para crearlo, copia `legal_details.example.json`.
- **Datos pendientes y versión:** `lib/features/legal/legal_details.dart`.
- **Textos:** `lib/features/legal/legal_texts.dart`. Lo que falta se ve entre corchetes.
- **Edad mínima:** `BodyLimits.minAge`. El servidor no la revisa.

Compila con los datos personales así:

```powershell
fvm flutter run --dart-define-from-file=legal_details.json
```

Sin esa opción, la app funciona y los textos muestran los espacios en blanco. Quien instale la app podrá leer esos datos.

## Publicar los textos finales

1. Llena todos los datos.
2. Revisa que los textos sean los que aprobó Cristopher, después del abogado.
3. Cambia `approved` a `true`.
4. Cambia `version` cada vez que cambie algo importante. Todas las personas tendrán que aceptar de nuevo al abrir la app, y necesitan internet para hacerlo.

## Mientras sea un borrador

- La compilación de publicación (`--release`) falla con "Constant evaluation error" en `legalTextsAreNotReady`.
- Para una versión de prueba, agrega `--dart-define=LEGAL_DRAFT=true`. Los textos se ven marcados como borrador y no se guarda ninguna aceptación.
- Las casillas aparecen al registrarse. Las cuentas que ya existen no las ven hasta que los textos sean finales.

## Los dos permisos

Sus frases están en `lib/features/legal/legal_permission.dart`.

| Permiso | Cuándo se pide |
| --- | --- |
| `legal`: Términos y Aviso | Al registrarse, y con cada versión nueva |
| `health`: peso y estatura | Antes de guardar la primera medida. Sin él se puede usar la app |

## Qué se guarda

En la cuenta, `<permiso>_version` y `<permiso>_accepted_at`, con la hora del teléfono. `infra/sql/legal_acceptances_v1.sql` agrega un registro con la hora del servidor que nadie puede editar desde la app. La app funciona sin él, pero conviene aplicarlo antes de publicar los textos finales.
