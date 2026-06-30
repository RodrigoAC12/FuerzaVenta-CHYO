# Caja Huancayo - App Fuerza de Ventas

App móvil académica en **Flutter** para asesores de crédito de CMAC Huancayo. Está preparada para conectarse al **Core Caja Huancayo FastAPI** desarrollado en el proyecto principal.

## Funciones incluidas

- Login de asesor contra `POST /auth/login`.
- Dashboard con métricas de cartera, visitas, solicitudes y monto potencial.
- Cartera diaria desde `GET /cartera`.
- Ficha 360 del cliente desde `GET /clientes/{cliente_id}/ficha`.
- Registro de visita con `POST /cartera/{cartera_id}/visita`.
- Nueva solicitud de crédito con `POST /solicitudes`.
- Lista de solicitudes desde `GET /solicitudes`.
- Pre-evaluación con `POST /pre-evaluar`.
- Consulta de buró simulada con `POST /buro/consulta`.
- Reportes de productividad con `GET /reportes/productividad`.
- Cola local en memoria para visitas/solicitudes pendientes si falla la conexión.
- Identidad visual basada en rojo y blanco de Caja Huancayo.

## Credenciales demo

Con el seed del Core:

```text
Asesor: 0001
Clave: 1234
```

## Ejecutar localmente

Primero levanta el Core:

```bash
cd CajaHuancayo_Core/01_core_banco
# Levantar PostgreSQL local y backend según el README del Core
```

Luego ejecuta la app:

```bash
cd CajaHuancayo_FuerzaVentas
flutter pub get
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8003
```

Para teléfono físico en la misma red:

```bash
flutter run --dart-define=API_BASE_URL=http://IP_DE_TU_PC:8003
```

Para nube Render:

```bash
flutter run --dart-define=API_BASE_URL=https://api-caja-huancayo.onrender.com
```

## Nota sobre Android

Se incluye una carpeta Android mínima. Si tu Flutter SDK requiere regenerar plataforma, puedes ejecutar:

```bash
flutter create . --platforms=android
```

y luego volver a ejecutar:

```bash
flutter pub get
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8003
```

## Estructura

```text
CajaHuancayo_FuerzaVentas/
├── lib/main.dart
├── assets/images/logo_caja_huancayo.png
├── android/
├── web/
├── docs/
├── pubspec.yaml
└── README.md
```

## Endpoints usados

```text
POST /auth/login
GET  /cartera
POST /cartera/{cartera_id}/visita
GET  /clientes/{cliente_id}/ficha
GET  /solicitudes
POST /solicitudes
POST /pre-evaluar
POST /buro/consulta
GET  /reportes/productividad
```

## Módulo GPS y mapa de visitas

Esta versión incluye ubicación de negocios y soporte de campo:

- Pestaña **Mapa** con clientes de cartera que tienen latitud y longitud.
- Vista de ruta por cliente.
- Botón para abrir la ruta en Google Maps.
- Captura del GPS actual del asesor al registrar una visita.
- Registro de `lat` y `lng` en el endpoint `/cartera/{id}/visita`.

### Permisos Android

El proyecto declara en `AndroidManifest.xml`:

```xml
<uses-permission android:name="android.permission.INTERNET" />
<uses-permission android:name="android.permission.ACCESS_FINE_LOCATION" />
<uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION" />
```

En el Redmi 11, al abrir el módulo de mapa o registrar visita, acepta el permiso de ubicación. Para pruebas reales, mantén el GPS activo.

### Ejecución en celular físico

```powershell
flutter pub get
flutter run --dart-define=API_BASE_URL=http://TU_IP_PC:8003
```

O mediante USB con ADB reverse:

```powershell
& "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe" reverse tcp:8003 tcp:8003
flutter run --dart-define=API_BASE_URL=http://127.0.0.1:8003
```

## Módulo GPS y mapa de visitas

Esta versión consume la ubicación oficial del cliente/negocio desde el Core y captura el GPS real del asesor al registrar la visita.

Funciones agregadas:

- Mapa de cartera diaria con marcadores de negocios.
- Ubicación actual del asesor mediante GPS del Redmi 11.
- Botón para abrir ruta en Google Maps.
- Registro de visita con latitud, longitud y precisión GPS.
- Envío al endpoint `POST /cartera/{id}/visita`.
- Visualización de dirección, referencia y coordenadas del negocio.

Para probar en celular físico por USB:

```powershell
cd D:\CajaHuancayo_Ecosistema\CajaHuancayo_FuerzaVentas
flutter pub get
& "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe" reverse tcp:8003 tcp:8003
flutter run --dart-define=API_BASE_URL=http://127.0.0.1:8003
```

Al abrir la app, conceder el permiso **Permitir mientras se usa la app** para ubicación.
