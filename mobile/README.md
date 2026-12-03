# Junta11 para Android

La app nativa en Flutter comparte las ligas de Supabase con la web. La versión candidata se prepara en el [PR de cierre](https://github.com/NavarroTomas/Junta11/pull/2).

## Instalar el APK de prueba

1. Abrí la ejecución **Android QA** correspondiente a la revisión a evaluar. En **Artifacts**, descargá el ZIP de Junta11 y extraelo. GitHub puede pedirte iniciar sesión.
2. Leé `AMBIENTE.txt`. Si indica que falta el backend, el APK sirve para verificar instalación y arranque. Para probar acceso y partidos necesitás una compilación con el backend de ensayo configurado.
3. En Windows, desde la carpeta extraída, ejecutá `Get-FileHash .\app-debug.apk -Algorithm SHA256` y compará el resultado con `SHA256SUMS` del mismo ZIP.
4. Copiá `app-debug.apk` al teléfono, abrilo y aceptá la instalación desde esa fuente si Android lo solicita. Con un dispositivo de prueba conectado por USB y depuración habilitada también podés ejecutar `adb install -r app-debug.apk`. Un conflicto de firma requiere resolver qué instalación conservar antes de continuar.
5. Abrí Junta11 y anotá la revisión, versión de Android y resultado en QA-29. La firma de esta compilación es de depuración.

## Compilar contra un entorno de ensayo

Usá las versiones de Flutter y Java fijadas en [el flujo Android QA](../.github/workflows/android-qa.yml). Desde `mobile/`, en PowerShell y con las dos variables de entorno configuradas para el proyecto de ensayo:

```powershell
flutter pub get --enforce-lockfile
flutter analyze --no-fatal-infos
flutter test --no-pub
flutter build apk --debug --no-pub --dart-define=JUNTA11_ENV=test "--dart-define=JUNTA11_TEST_SUPABASE_URL=$env:JUNTA11_TEST_SUPABASE_URL" "--dart-define=JUNTA11_TEST_SUPABASE_PUBLISHABLE_KEY=$env:JUNTA11_TEST_SUPABASE_PUBLISHABLE_KEY"
```

El APK queda en `build/app/outputs/flutter-apk/app-debug.apk`. Para compilar en GitHub Actions, el flujo lee variables de repositorio con esos mismos dos nombres. El cliente de ensayo requiere una URL HTTPS de proyecto Supabase distinta de producción y su clave publicable. La web de ensayo debe apuntar al mismo proyecto, con esquema de ligas, migración de sesiones, TOTP y retorno Android configurados según el [procedimiento de publicación](../docs/admin-session-release.md).

## Recorrido reproducible con datos ficticios

| Paso | Acción | Evidencia esperada |
| --- | --- | --- |
| Acceso | Crear la cuenta de ensayo, confirmar el correo en el mismo teléfono, ingresar y vincular el autenticador. | Se abre Inicio. Registrar el resultado sin mostrar credenciales, códigos ni el secreto TOTP. |
| Alta | Crear una liga por equipos con prefijo QA-NAV y agregar Norte y Sur. | La web de ensayo muestra la misma liga y los dos equipos después de actualizar. |
| Android → web | Programar Norte–Sur y guardar un resultado de 2–1 en Android. | La web muestra ese marcador en la misma competencia. |
| Web → Android | Corregir a 0–0 en la web y actualizar la vista móvil. | El encuentro se conserva una sola vez y ambos equipos tienen los puntos de empate configurados. |
| Dos competencias | Cargar un partido en una segunda competencia y alternar el selector en Android. | Cada fixture y sus puntos corresponden a la competencia seleccionada. |
| Reapertura | Forzar el cierre del proceso y volver a abrir la app. | El acceso administrativo vuelve a pedir autenticación. |

Registrar cada resultado en la planilla de aceptación junto con el commit, el ambiente y el dispositivo.
