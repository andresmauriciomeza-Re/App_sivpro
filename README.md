# S.I.V.PRO — App móvil de La Sirena

La app Flutter consulta los datos mediante la API. La variante release usa
`https://sivpro-backend.onrender.com/api`.

## Desarrollo y piloto autorizado

Usa Flutter 3.47 o superior, el SDK de Android y el JDK que indique
`flutter doctor -v`. Ejecuta `flutter pub get` para preparar las dependencias.

El piloto escucha en `127.0.0.1:3001` en el PC. Para un dispositivo Android
conectado por USB usa el túnel ADB. En un emulador usa `10.0.2.2` como host.
Los perfiles de VS Code ya contienen ambas configuraciones.

```powershell
flutter build apk --debug --no-pub --dart-define=API_BASE_URL=http://127.0.0.1:3001/api --dart-define=SIVPRO_PILOT_HEADER=personal-374 --dart-define=SIVPRO_BREB_EJEMPLOS=true --dart-define=GOOGLE_SIGN_IN_ENABLED=true --dart-define=SIVPRO_REVOCACION_HABILITADA=false
adb devices -l
adb reverse tcp:3001 tcp:3001
adb install -r build/app/outputs/flutter-apk/app-debug.apk
adb shell am start -n com.example.sivpro_app/.MainActivity
```

El piloto personal usa la base `sivpro_google_android_378` en el PostgreSQL
local del puerto 55439. El lanzador filtra las rutas y desactiva el avance
automático en lecturas operativas. Las consultas de perfil y SSE responden
`401` sin sesión. Revocación queda fuera de la lista del piloto y responde
`404`. La subida y el registro de comprobantes tampoco figuran entre las
rutas admitidas por ese lanzador.

### Piloto de seguridad

El servidor local de seguridad usa el puerto 3002, la marca
`seguridad-3841` y una base sintética independiente. Para un emulador,
sustituye `127.0.0.1` por `10.0.2.2`. En un dispositivo USB usa el mismo
puerto en los dos extremos del túnel.

```powershell
curl.exe -fsS -i http://127.0.0.1:3002/api/health
flutter build apk --debug --no-pub --dart-define=API_BASE_URL=http://127.0.0.1:3002/api --dart-define=SIVPRO_PILOT_HEADER=seguridad-3841 --dart-define=SIVPRO_BREB_EJEMPLOS=true --dart-define=GOOGLE_SIGN_IN_ENABLED=false --dart-define=SIVPRO_REVOCACION_HABILITADA=true
adb reverse tcp:3002 tcp:3002
adb install -r build/app/outputs/flutter-apk/app-debug.apk
adb shell am start -n com.example.sivpro_app/.MainActivity
```

Verifica que salud devuelva `200` con `X-SIVPRO-Piloto: seguridad-3841`.
La revocación solo se habilita en debug contra este piloto. Google se
mantiene deshabilitado en el puerto 3002. Coordina con el equipo del backend
el momento de las pruebas que cambian permisos, contratos o pagos de las
cuentas sintéticas. Para los comprobantes usa el proveedor de ensayo de
ese servidor.

### Transferencias Bre-B

Nequi y Bancolombia se habilitan de forma independiente. El piloto
puede mostrar las llaves de ejemplo del checkout React con una indicación
visible de prueba. Los destinos de demostración que React usa en sus QR
dinámicos requieren permanecer fuera del APK.

En release, cada medio requiere `SIVPRO_<MEDIO>_LLAVE` y
`SIVPRO_<MEDIO>_QR_HTTPS` autorizados. Los prefijos son `SIVPRO_NEQUI` y
`SIVPRO_BANCOLOMBIA`. `_CUENTA` y `_TITULAR` son campos opcionales de
presentación. La persona responsable confirma que el QR escanea y coincide
con el titular, la llave y el método oficiales sin completar una transferencia.

## Firma de producción

1. Al recibir autorización, custodia el almacén de firma en una ubicación
   restringida fuera del repositorio. Usa el alias aprobado y conserva una
   copia cifrada recuperable en una ubicación independiente. La pérdida del
   almacén impediría firmar actualizaciones compatibles.
2. Crea `android/key.properties` local con los campos `storeFile`,
   `storePassword`, `keyAlias` y `keyPassword`. Usa una ruta absoluta con
   barras hacia adelante en Windows. Gradle verifica el archivo y configura la
   variante release. Git excluye ese archivo y los formatos de almacén.
3. Obtén SHA-1 y SHA-256 del certificado. El responsable registra ambas
   huellas en Firebase `sivpro-77efe` para `com.example.sivpro_app`,
   verifica el cliente OAuth Android correspondiente y descarga el
   `android/app/google-services.json` actualizado, excluido de Git.

Ejemplos para la persona autorizada, sin incluir contraseñas en la consola:

```powershell
keytool -genkeypair -storetype PKCS12 -keystore <ruta-segura> -alias <alias-aprobado> -keyalg RSA -keysize 3072 -validity 10000
keytool -list -v -keystore <ruta-segura> -alias <alias-aprobado>
```

Tras aprobar los contratos de seguridad y los datos de negocio, incrementa
el código de versión. Prepara un archivo JSON local de parámetros de
compilación con las llaves y URLs oficiales, y
`GOOGLE_SIGN_IN_ENABLED=true` si Google ya está habilitado y verificado
para el certificado. La opción de revocación de esta fase se habilita
exclusivamente en debug del entorno local comprobado.

```powershell
flutter build apk --release --build-number=<codigo-mayor> --dart-define-from-file=<ruta-json-local>
apksigner verify --verbose --print-certs build/app/outputs/flutter-apk/app-release.apk
apkanalyzer manifest print build/app/outputs/flutter-apk/app-release.apk
adb install -r build/app/outputs/flutter-apk/app-release.apk
```

Compara las huellas con el certificado aprobado y comprueba en el manifiesto
del APK el identificador, la exclusión de respaldo, el tráfico HTTP
deshabilitado y la ausencia de depuración. Para una actualización, usa un
dispositivo con una instalación anterior firmada con el mismo certificado.
Una instalación con firma debug requiere un dispositivo de pruebas separado
o retirar previamente esa instalación con autorización.

## Prueba física de aceptación

1. **Administrador.** Consulta dashboard, indicadores, incluida la vista de
   Devoluciones, notificaciones y detalles de Compras, Producción y Ventas.
   Ejerce los cambios de estado existentes solo con fixtures de escritura.
2. **Empleado.** Comprueba el dashboard, los indicadores autorizados y la
   lectura de Ventas y Clientes. En el entorno aislado, retira un permiso
   desde el mecanismo del backend con un detalle y un diálogo abiertos.
   Repite al vencer un contrato, en primer plano y al regresar. Comprueba que
   desaparecen vistas, contadores y avisos que perdieron autorización.
3. **Cliente.** Ingresa con contraseña y luego con Google con una cuenta de
   prueba ya vinculada. Abre catálogo y pedidos. Interrumpe y recupera la
   conexión o vuelve de segundo plano y comprueba que los datos se releen.
   Cierra sesión y abre otra cuenta del mismo rol. Comprueba que el carrito,
   los pedidos, los avisos y los detalles anteriores desaparecen.
4. **Dos sesiones.** Solo en el servidor aislado con la ruta verificada,
   usa una cuenta en dos dispositivos. Primero verifica que el cierre local
   deja la otra sesión activa. Vuelve a iniciar y elige «Cerrar todas las
   sesiones». Una contraseña incorrecta debe conservar ambas sesiones.
   Al confirmar con la contraseña válida, el JWT anterior debe dejar de
   servir y ambas sesiones deben cerrarse al recibir SSE o un `401`.
5. **Pagos.** En pago inicial y complementario, copia cada llave Bre-B y
   compara el texto exacto. Usa exclusivamente pedidos y archivos de
   prueba y detente antes de transferir dinero. Con el servidor aislado,
   prueba JPG, PNG, WEBP y PDF íntegros, un archivo truncado, uno de más
   de 5 MiB y los errores `400`, `413`, `415` y `502`. Desde otro Cliente,
   comprueba que el detalle ajeno devuelve `403` y que sus pagos y el
   registro de un comprobante ajeno devuelven `404`. La descarga privada
   y la caducidad de los comprobantes siguen pendientes del backend.

Para las opciones de firma y exclusión de respaldo, consulta
[Flutter Android](https://docs.flutter.dev/deployment/android) y
[Respaldo de Android](https://developer.android.com/identity/data/autobackup).
