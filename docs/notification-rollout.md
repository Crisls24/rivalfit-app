# Cierre de notificaciones push de RivalFit

El proyecto Firebase es `rivalfit-e5e9a`. El backend ya reportó las migraciones
19 y 20 aplicadas, un aviso general recibido en Android y el adelantamiento
verificado en PostgreSQL. Los eventos pendientes reutilizan la cola y el worker
FCM existentes. Mantén el envío administrativo restringido a cuentas de prueba.

## Eventos y mensajes

| Evento | Destinatario y momento | Ejemplo |
| --- | --- | --- |
| Adelantamiento | Rival que perdió posición. Mantener la prioridad, los empates y el límite de la migración 20. | 👑 Ana te quitó el liderato · Quedaste 2.º en Los Mamados, a 4 puntos de la cima. |
| Ingreso a Liga | Dueño de la liga cuando se confirma el ingreso de otro integrante. Contar integrantes después del ingreso y evitar duplicados por reintento del mismo alta. | 🥊 Vale entró al juego · Ya son 5 en Los Mamados. |
| Cierre cercano | Domingo a las 17:00 para quien tenga puntos y esté a 1–15 puntos del grupo inmediatamente superior. Calcular con el ranking vigente y omitirlo si ya recibió un aviso de adelantamiento de esa liga ese domingo. | ⚡ Tienes el podio cerca · Te faltan 8 puntos para empatar el 3.º lugar. |
| Resultado semanal | Lunes a las 09:00 para quien sumó puntos en la semana cerrada. Guardar un resultado inmutable usando el corte actual de Liga y respetar los empates. Incluir la posición y los puntos históricos en el mensaje. | 🏆 Así cerraste la semana · Terminaste 2.º con 124 puntos en Los Mamados. |
| Recordatorio de rutina | Inicialmente a las 16:30, máximo uno por persona y día, también para quien no pertenezca a una liga. Enviar solo si la cuenta sigue sin una sesión de entrenamiento válida registrada ese día. | ⏱️ ¿A qué hora empiezas tu rutina de hoy? · Tu próxima sesión te espera en Entrenar. |

Usa `America/Mexico_City` para el reloj, las fechas de deduplicación y el corte
vigente del ranking. Resuelve nombres y puntos del backend al generar cada
aviso. Conserva un emoji en el título y evita cifras o afirmaciones sin datos.

## Contrato con Android

Envía el título y cuerpo en `message.notification`. Envía los datos de
navegación como cadenas en `message.data`.

| Campo | Avisos de Liga | Recordatorio de rutina |
| --- | --- | --- |
| `schema_version` | `1` | `1` |
| `route` | `league` | `training` |
| `recipient_user_id` | ID de la cuenta destinataria | ID de la cuenta destinataria |
| `notification_id` | ID estable de la fila de aviso | ID estable de la fila de aviso |
| `league_id` | ID de la liga | Omitir la clave |

La versión de Flutter que incluye este cambio abre Entrenar para
`route=training` y conserva la navegación a Liga para los avisos existentes.
El aviso de resultado contiene la marca histórica y abre la ficha de la liga.
Una pantalla de historial de clasificaciones queda fuera de este cambio.

## Cola y horarios

- Genera el aviso de ingreso desde el alta confirmada y los avisos programados
  desde una tarea del backend. Ejecuta la tarea con un reloj inyectable en pruebas.
- Si la cola actual exige una liga, la migración nueva debe admitir avisos
  personales con `league_id` nulo y validar qué combinaciones admite cada ruta.
  Conserva la comprobación de membresía para la ruta de Liga y la vinculación
  activa del dispositivo y de la cuenta para ambas rutas.
- Usa claves únicas en la base de datos según el evento. Para el ingreso usa
  el ID del alta y el destinatario. Para los avisos semanales usa evento,
  semana, liga y destinatario. Para rutina usa evento, fecha y destinatario.
  Las inserciones deben tolerar reintentos y dos ejecuciones concurrentes.
- Antes del envío vuelve a comprobar la vinculación del dispositivo y, para
  Liga, su membresía. Reevalúa si ya registró una sesión para los recordatorios.
  Un aviso de rutina vence a las 20:00 del mismo día. Un aviso de cierre vence en
  el corte semanal. Respeta la vigencia también en los reintentos del worker.

## Prueba de cierre

1. Verifica con reloj simulado domingo, corte de lunes, empate y ejecuciones
   repetidas del mismo intervalo. Comprueba que el resultado del lunes sale de
   la semana cerrada y que el aviso de rutina se omite si la persona ya entrenó.
2. Con dos cuentas de prueba, entra a una liga, verifica que el ingreso avisa al
   dueño y provoca un adelantamiento real. En el Android, toca ambos avisos y
   comprueba que abren Liga.
3. En un Android con una instalación que aún no solicitó permiso, abre Inicio
   con sesión activa y verifica que se muestra directamente el diálogo de
   Android. Con permiso concedido, envía un recordatorio de prueba a una cuenta
   sin liga y verifica que abre Entrenar.
4. Cierra sesión y confirma en el servidor que el worker excluye el dispositivo
   al encolar un aviso posterior.
