# Sesiones de administración · candidato del 1 de diciembre de 2026

El navegador y Flutter hablan con Supabase Auth, PostgREST y Storage. El servidor comprueba segundo factor, sesión activa y pertenencia a la liga. Las imágenes privadas pasan por las políticas del bucket. El visitante puede seguir consultando la liga publicada en la web.

## Política propuesta

- El primer acceso administrativo vincula un autenticador TOTP. Un acceso posterior requiere contraseña y código de seis dígitos. Si se pierde el autenticador, el acceso administrativo queda bloqueado. Acordar y ensayar la recuperación de identidad con un propietario antes del despliegue. Un correo de recuperación solo permite iniciar la recuperación de la contraseña.
- El reloj del servidor usa el inicio de la sesión de Auth. Rechaza operaciones al pasar cuatro horas o quince minutos desde la última actividad registrada. La interfaz registra interacción como máximo una vez cada treinta segundos. Un vencimiento exige volver a ingresar. Una renovación del token por sí sola no registra actividad.
- La web retira las credenciales v1 del almacenamiento permanente. Una navegación interna transfiere el acceso a la siguiente página de la misma pestaña durante ocho segundos. Abrir la URL directamente, recargarla manualmente o restaurar normalmente la pestaña exige ingresar otra vez. Si el sistema interrumpe el navegador durante una navegación, rigen también la transferencia de un solo uso y los límites del servidor.
- Android conserva el token en memoria y borra la entrada persistente anterior al iniciar. Finalizar el proceso exige un nuevo acceso. Pasar a otra aplicación para consultar el autenticador conserva el formulario.
- El panel deportivo histórico APA usa otro cliente y un catálogo de permisos distinto. El proyecto activo de Junta11 carece de la RPC get_my_permissions. Antes de habilitar APA con otro backend se debe aplicar y verificar allí una política equivalente.

## Ensayo de publicación

1. Crear una copia de pruebas con el esquema real de ligas, Auth y Storage. Usar dos cuentas ficticias y una liga privada. Verificar que el dueño pueda recuperar su segundo factor siguiendo el circuito acordado.
2. Activar inscripción y verificación TOTP en Auth del entorno de ensayo. Autorizar exactamente ar.junta11.app://auth/callback para el flujo PKCE nativo. Verificar registro y recuperación desde el mismo teléfono donde se solicitaron.
3. Aplicar la migración 20261201000100_admin_mfa.sql en una transacción en la copia. Desplegar la web y el APK candidatos apuntando a esa copia. Desplegar solo uno de los dos lados bloquea el acceso administrativo.
4. Ingresar como propietario, registrar el autenticador, guardar un resultado y cerrar sesión. Intentar volver con un código incorrecto y después con uno válido. Repetir como administrador y verificar que gestionar propietarios sigue restringido.
5. Abrir una liga publicada sin cuenta. Confirmar que una liga privada y su imagen requieren acceso. Validar navegación desde Mis ligas al panel y el regreso por enlace. Cerrar la ventana, restaurar la sesión anterior del navegador y abrir el panel por URL directa. Verificar que pide acceso de nuevo.
6. Dejar el panel abierto y sin interacción quince minutos, volver de una pestaña en segundo plano e intentar guardar. Repetir la comprobación de las cuatro horas con un reloj controlado en el entorno de prueba. Confirmar que el resultado original sigue intacto.
7. Verificar en Android el alta, confirmación, recuperación, desafío, alta de liga, fixture y tabla. Comparar los puntos y el resultado del mismo partido en las dos plataformas. Guardar versión y evidencia sin códigos, claves TOTP ni enlaces del correo.
8. Antes de activar en producción, ensayar la restauración del esquema previo y verificar acceso con la versión previa en la copia. Conservar la versión de ambos clientes y el respaldo bajo control del responsable del entorno. Si una validación crítica falla, mantener el candidato en pruebas.

## Compilación y evidencia

Desde la raíz ejecutar npm ci, npm run typecheck:platform, npm test y npm run build. La CI ejecuta tests/admin-session sobre PostgreSQL desechable. En mobile usar Flutter 3.50.1, flutter pub get --enforce-lockfile, flutter analyze y flutter test. El workflow Android QA genera una compilación de depuración, un SHA-256 y la clasificación del ambiente. Configurar JUNTA11_TEST_SUPABASE_URL y JUNTA11_TEST_SUPABASE_PUBLISHABLE_KEY como variables públicas de QA. Sin configuración, la app muestra la pantalla de configuración pendiente. La distribución comercial requiere custodia de firma de release.

Los casos de integración con correo real, la recuperación por pérdida del dispositivo y la instalación física requieren evidencia separada. La simulación SQL usa identidades sintéticas.

## Evidencia técnica del candidato

| Prueba | Resultado del 01/12/2026 |
|---|---|
| Chromium con Supabase Auth simulado, pantalla de 390 px | Alta TOTP con clave manual, rechazo de código incorrecto, verificación correcta y desafío posterior con el factor existente. La recarga y la restauración simulada de una pestaña vuelven al ingreso. |
| Accesibilidad automática en 320 px | Login, registro, recuperación, demo y landing sin infracciones detectadas por axe en las reglas WCAG 2 A/AA y 2.1 A/AA ejecutadas. El ancho de la demo se redujo de 511 a 320 px al contener la tabla. Quedan lector de pantalla y equipo físico. |
| PostgreSQL aislado | Rechazo con un solo factor, acceso del propietario con TOTP reciente, aislamiento entre ligas, inactividad de 15 minutos, máximo de cuatro horas y revocación comprobados con datos sintéticos. |
| Ensayo de restauración sintética | Se cargó en una segunda instancia PGlite 0.6.1 una copia de los datos de prueba. Se conservaron tres membresías, dos referencias de objetos y la privacidad del bucket. Volvieron a pasar las pruebas de acceso. Faltan la restauración del servicio administrado y la comparación de bytes de los archivos reales. |
| Dependencias y web | npm audit --omit=dev informó cero avisos conocidos. Pasaron npm test, typecheck:platform y la compilación de producción. |

## Datos para la documentación de la tesis

Una cuenta de Auth representa a la persona que ingresa. league_members relaciona su cuenta con una liga y su rol. teams y players representan participantes deportivos. Un jugador puede figurar en una planilla sin tener credenciales. Una temporada contiene divisiones y competencias; cada partido pertenece a su liga y competencia. match_players vincula participantes y estadísticas a un partido. Guardar un resultado afecta la tabla derivada de partidos completados. La noticia tiene su propio estado de publicación. Las pruebas de la tesis pueden usar dos cuentas ficticias, una liga privada, dos equipos y un empate 0–0 para comprobar estas relaciones.

El diagrama corresponde al circuito de administración de Junta11.

```mermaid
flowchart TD
    W["Web o Android"] --> A["Supabase Auth"]
    A --> T["Sesión con TOTP"]
    T --> D["API de datos"]
    T --> S["Storage"]
    D --> R["Permiso de liga y sesión activa"]
    S --> R
    R --> P["Datos privados de la liga"]
```
