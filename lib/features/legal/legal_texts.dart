import 'legal_details.dart';

const _owner = LegalDetails.owner == '' ? '[NOMBRE LEGAL]' : LegalDetails.owner;
const _address = LegalDetails.address == ''
    ? '[DOMICILIO]'
    : LegalDetails.address;
const _phone = LegalDetails.phone == '' ? '[TELÉFONO]' : LegalDetails.phone;
const _email = LegalDetails.email == ''
    ? '[CORREO DE CONTACTO]'
    : LegalDetails.email;
const _age = LegalDetails.minimumAge;
const _courts = LegalDetails.courts == ''
    ? '[CIUDAD Y ESTADO]'
    : LegalDetails.courts;
const _date = LegalDetails.date == '' ? '[FECHA]' : LegalDetails.date;
const _backupDays = LegalDetails.backupDays == ''
    ? '[DÍAS DE RESPALDO]'
    : LegalDetails.backupDays;
const _logPeriod = LegalDetails.logPeriod == ''
    ? '[PLAZO DE REGISTROS]'
    : LegalDetails.logPeriod;

/// The texts people read in the app. Blocks are separated by an empty line:
/// "## " starts a heading, "- " a list item, and **two stars** mark bold.
enum LegalDocument {
  terms('Términos y Condiciones', _terms),
  privacy('Aviso de Privacidad', _privacy);

  const LegalDocument(this.title, this.text);
  final String title;
  final String text;
}

const _terms =
    '''
Vigentes desde: **$_date**

## 1. Quiénes somos

Retaly es una app para entrenar y competir con amigos. La ofrece **$_owner**, con domicilio en **$_address**. Puedes escribirnos a **$_email** o llamar al **$_phone**.

Al crear tu cuenta aceptas estos términos. Si no estás de acuerdo, no uses la app.

## 2. Quién puede usarla

Retaly es solo para personas de **$_age** años o más. Si descubrimos una cuenta de alguien menor, la cerraremos.

## 3. Tu cuenta

- Usa datos verdaderos y una cuenta por persona.
- Cuida tu contraseña. Si crees que alguien más entró a tu cuenta, avísanos.
- Puedes eliminar tu cuenta cuando quieras en Ajustes de cuenta.

## 4. Tu salud va primero

- Retaly no es un servicio médico. No da diagnósticos ni sustituye a un profesional de la salud.
- El IMC, las calorías y los consejos son una guía aproximada.
- Si tienes una lesión, una enfermedad o estás embarazada, consulta a un médico antes de entrenar.
- Entrena en un lugar seguro y a tu ritmo. Si sientes dolor, mareo o te falta el aire, detente y busca ayuda si no se te pasa.
- La racha es para animarte. Descansar también cuenta: no entrenes lastimado por no perderla.

## 5. La cámara y el conteo

La cámara cuenta tus repeticiones y mide tu tiempo de plancha. Las imágenes se analizan en tu teléfono: Retaly no graba video ni envía imágenes de tu entrenamiento. Sí guardamos el resultado, como el ejercicio, la fecha, la duración y las repeticiones.

El conteo puede equivocarse por la luz, el ángulo o la ropa.

## 6. Puntos y rangos

Los puntos sirven para competir dentro de la app. No son dinero ni se pueden cambiar por premios. La competencia semanal empieza de cero cada lunes, con la hora del centro de México.

No se vale hacer trampa, por ejemplo simular repeticiones o alterar la app. Podemos quitar los puntos obtenidos así.

## 7. Tus ligas

Cada liga tiene hasta 10 personas y puedes estar en hasta 3 ligas. Tus entrenamientos cuentan en todas. Las personas de tus ligas ven:

- tu nombre, alias y foto;
- la figura que elegiste y el rango de tus músculos;
- tus puntos, tu lugar, tu último entrenamiento y tus totales de ejercicio.

No ven tu correo, peso, estatura, edad ni IMC. Quien tenga el código de una liga puede ver su nombre y el alias de quien la creó, y entrar si hay lugar, así que compártelo solo con quien quieras invitar. Puedes salir cuando quieras.

El reto de la liga es un acuerdo entre ustedes. Retaly no maneja dinero, no organiza apuestas y no obliga a nadie a cumplirlo. No propongan retos peligrosos, humillantes o ilegales.

## 8. El ranking Global

Solo apareces si aceptas. Al aceptar, personas que no conoces podrán ver tu alias, tu foto, tu rango y tus puntos de la semana. En tu perfil también verán tu figura, el rango de cada músculo, todas tus repeticiones y tu tiempo de plancha. Puedes dejar de aparecer cuando quieras.

## 9. Lo que publicas

Tus fotos, tu alias y los nombres de tus ligas siguen siendo tuyos. Nos das permiso de guardarlos y mostrarlos solo para que la app funcione, mientras los tengas en ella.

No publiques fotos de otras personas sin su permiso, ni contenido sexual, violento, de odio o que acose a alguien. Si ves algo así, escríbenos a **$_email**.

## 10. Tus datos

El Aviso de Privacidad explica qué datos guardamos, para qué los usamos y cómo pedir que los corrijamos o borremos.

## 11. Si se rompen las reglas

Podemos quitar contenido, suspender o cerrar una cuenta que incumpla estos términos. Te diremos el motivo y podrás pedir que lo revisemos. Si hay riesgo para otras personas, podemos actuar primero y avisarte después.

## 12. Fallas y cambios en la app

Hoy Retaly es gratis. Si algún día hay funciones de pago, te diremos el precio antes y tú decidirás si las quieres.

La app puede fallar, cambiar o dejar de estar disponible por un tiempo. Si vamos a cerrarla, te avisaremos con anticipación.

## 13. Responsabilidad

Respondemos por lo que la ley nos exige. No respondemos por acuerdos entre usuarios ni por fallas ajenas a nosotros, como las de tu teléfono o tu internet. Nada en estos términos te quita los derechos que te da la ley.

## 14. Cambios a estos términos

Si cambiamos algo importante, te avisaremos en la app al menos 15 días antes y te pediremos aceptarlo de nuevo. Si no estás de acuerdo, puedes eliminar tu cuenta.

## 15. Ley y desacuerdos

Si algo sale mal, escríbenos primero para intentar resolverlo. Estos términos se rigen por las leyes de México y los desacuerdos se atienden en los tribunales de **$_courts**. También puedes acudir a la Profeco cuando corresponda.
''';

const _privacy =
    '''
Última actualización: **$_date**

## 1. Quién cuida tus datos

**$_owner**, con domicilio en **$_address**, es responsable de los datos personales que usa Retaly. Para cualquier duda escribe a **$_email**.

## 2. Qué datos usamos y para qué

- **Correo, nombre y forma de inicio de sesión:** crear tu cuenta, dejarte entrar y recuperar tu contraseña.
- **Alias, foto y figura del mapa muscular:** mostrar tu perfil a tus ligas y, si aceptas, en Global.
- **Edad:** confirmar que tienes la edad mínima.
- **Peso y estatura (opcionales):** llevar tu historial y calcular tu IMC y tus calorías.
- **Nivel de actividad:** sugerirte una rutina.
- **Entrenamientos (ejercicio, fecha, duración, repeticiones y tiempo de plancha):** mostrar tu progreso y calcular puntos y rangos.
- **Ligas, retos y resultados semanales:** hacer funcionar la competencia.
- **Identificador de notificaciones de tu teléfono:** enviarte avisos, si los permites.
- **Versión y fecha de lo que aceptaste:** demostrar tu aceptación y tus permisos.

También guardamos registros de acceso para proteger las cuentas y resolver fallas. Pueden incluir tu dirección IP, correo, nombre, tipo de teléfono y la fecha en que entraste. La página web registra la dirección IP de quien la visita.

Todo esto es necesario para dar el servicio, salvo lo opcional. Hoy Retaly no tiene publicidad, y no usamos tus datos para publicidad ni los vendemos. Si eso va a cambiar, te avisaremos antes y te pediremos permiso cuando la ley lo exija.

## 3. Datos sensibles

Tu peso, tu estatura y otros datos sobre tu cuerpo pueden revelar información de tu salud. Por eso te pedimos un permiso aparte antes de guardarlos. Puedes usar Retaly sin dar tu peso ni tu estatura.

## 4. Lo que se queda en tu teléfono

- **Cámara.** Las imágenes se analizan en tu teléfono. No grabamos video ni enviamos imágenes de tu entrenamiento.
- **Pasos.** Con tu permiso, leemos tus pasos de hoy y de días anteriores en Health Connect, y los sensores de movimiento para contarlos en vivo. Los usamos en Entrenar y en Perfil. No los enviamos a nuestro servidor ni cuentan para el ranking.
- **IMC, calorías y racha.** Se calculan en tu teléfono y solo tú los ves.
- **Copia de seguridad de Android.** Si la tienes activada, puede guardar en tu cuenta de Google datos de la app que están en tu teléfono.

## 5. Quién puede ver tus datos

- **Tus ligas:** tu nombre, alias, foto, figura, rangos, puntos, último entrenamiento y totales de ejercicio.
- **Global, solo si aceptas:** tu alias, foto, rango, puntos de la semana, figura, rango de cada músculo, repeticiones y tiempo de plancha.
- **Nadie más en la app** ve tu correo, edad, peso o estatura.

Las fotos se guardan con un enlace largo. Quien tenga ese enlace puede abrir la foto.

## 6. Servicios que nos ayudan

- **Google Firebase** entrega las notificaciones.
- **Google ML Kit** analiza tu postura en el teléfono. Puede enviar a Google datos técnicos, como el modelo del teléfono y errores.
- **Google o Facebook** confirman quién eres, si entras con ellos.
- **Resend** envía los códigos para recuperar tu contraseña. Recibe tu correo y el mensaje.
- **Cloudflare** transmite los datos entre la app, la página web y nuestro servidor.

Fuera de esto, solo compartiremos tus datos si una autoridad lo pide conforme a la ley.

## 7. Cuánto tiempo los guardamos

Guardamos tus datos mientras tengas cuenta. Puedes borrarla en Ajustes de cuenta. Al hacerlo se eliminan del servidor tu perfil, fotos, entrenamientos y peso, y también lo guardado en el teléfono que uses para borrarla.

Las copias de respaldo pueden conservarlos hasta **$_backupDays** días más, o un poco más si el servidor estuvo apagado o falló el respaldo nuevo. Si creaste una liga con más personas, la liga sigue y pasa a otro integrante.

Los registros de acceso se borran después de **$_logPeriod**, aunque hayas eliminado tu cuenta antes. Tus sesiones abiertas, con su dirección IP y tipo de teléfono, se guardan hasta que cierres sesión o elimines tu cuenta.

## 8. Tus derechos

Puedes pedir acceso a tus datos, corregirlos, cancelarlos u oponerte a su uso. También puedes retirar tu consentimiento. Es gratis.

Escribe a **$_email** con:

- tu nombre y un medio para responderte;
- algo que confirme tu identidad, o la de quien te representa;
- qué derecho quieres ejercer y sobre qué datos;
- si es una corrección, el dato correcto y algo que lo respalde.

Responderemos en un máximo de 20 días y, si procede, lo haremos en los 15 días siguientes. La ley permite ampliar cada plazo una vez si se justifica. Si no estás de acuerdo con la respuesta, puedes acudir a la Secretaría Anticorrupción y Buen Gobierno.

## 9. Cómo limitar el uso de tus datos

Desde la app puedes dejar de aparecer en Global o salir de una liga. Desde tu teléfono puedes quitar los permisos de cámara, notificaciones y pasos.

## 10. Menores de edad

Retaly es solo para personas de **$_age** años o más. Si sabes de una cuenta de alguien menor, escríbenos a **$_email** y borraremos sus datos.

## 11. Seguridad

Protegemos tus datos con medidas técnicas y de acceso. Si una falla de seguridad te afecta de forma importante, te avisaremos de inmediato.

## 12. Cambios a este aviso

Si cambiamos este aviso, te avisaremos en la app antes de que empiece a valer. Si cambia para qué usamos tus datos, te pediremos permiso de nuevo.
''';
