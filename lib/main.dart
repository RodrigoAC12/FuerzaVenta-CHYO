import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

const String kApiBaseUrl = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'http://10.0.2.2:8003',
);

void main() {
  runApp(const CajaHuancayoFuerzaVentasApp());
}

class CajaHuancayoFuerzaVentasApp extends StatefulWidget {
  const CajaHuancayoFuerzaVentasApp({super.key});

  @override
  State<CajaHuancayoFuerzaVentasApp> createState() => _CajaHuancayoFuerzaVentasAppState();
}

class _CajaHuancayoFuerzaVentasAppState extends State<CajaHuancayoFuerzaVentasApp> {
  late final AppController controller;

  @override
  void initState() {
    super.initState();
    controller = AppController(ApiClient(kApiBaseUrl));
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppScope(
      controller: controller,
      child: AnimatedBuilder(
        animation: controller,
        builder: (context, _) {
          return MaterialApp(
            title: 'Caja Huancayo Fuerza de Ventas',
            debugShowCheckedModeBanner: false,
            theme: AppTheme.lightTheme,
            home: controller.isLoggedIn ? const HomeShell() : const LoginScreen(),
          );
        },
      ),
    );
  }
}

class AppColors {
  static const red = Color(0xFFE30613);
  static const darkRed = Color(0xFFB0000B);
  static const softRed = Color(0xFFFFECEE);
  static const gray900 = Color(0xFF1F2933);
  static const gray700 = Color(0xFF4B5563);
  static const gray100 = Color(0xFFF3F4F6);
  static const success = Color(0xFF198754);
  static const warning = Color(0xFFFFB020);
  static const danger = Color(0xFFDC3545);
}

class AppTheme {
  static ThemeData get lightTheme {
    final scheme = ColorScheme.fromSeed(
      seedColor: AppColors.red,
      primary: AppColors.red,
      secondary: AppColors.darkRed,
      surface: Colors.white,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: AppColors.gray100,
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.red,
        foregroundColor: Colors.white,
        centerTitle: false,
        elevation: 0,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.red,
          foregroundColor: Colors.white,
          minimumSize: const Size.fromHeight(48),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Color(0xFFD6DADF)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.red, width: 1.4),
        ),
        filled: true,
        fillColor: Colors.white,
      ),
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 0,
        margin: const EdgeInsets.symmetric(vertical: 8),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: Color(0xFFE7E9ED)),
        ),
      ),
    );
  }
}

class ApiException implements Exception {
  ApiException(this.message, {this.statusCode});
  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

class ApiClient {
  ApiClient(this.baseUrl);
  final String baseUrl;
  final HttpClient _client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
  String? token;

  void setToken(String? value) {
    token = value;
  }

  Future<dynamic> get(String path, {Map<String, dynamic>? query}) {
    return _request('GET', path, query: query);
  }

  Future<dynamic> post(String path, {Map<String, dynamic>? body}) {
    return _request('POST', path, body: body);
  }

  Future<dynamic> patch(String path, {Map<String, dynamic>? body}) {
    return _request('PATCH', path, body: body);
  }

  Future<dynamic> _request(
    String method,
    String path, {
    Map<String, dynamic>? body,
    Map<String, dynamic>? query,
  }) async {
    final uri = Uri.parse('$baseUrl$path').replace(
      queryParameters: query?.map((key, value) => MapEntry(key, '$value')),
    );
    final request = await _client.openUrl(method, uri).timeout(const Duration(seconds: 20));
    request.headers.set(HttpHeaders.acceptHeader, 'application/json');
    request.headers.set(HttpHeaders.contentTypeHeader, 'application/json');
    if (token != null && token!.isNotEmpty) {
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
    }
    if (body != null) {
      request.write(jsonEncode(body));
    }
    final response = await request.close().timeout(const Duration(seconds: 25));
    final raw = await response.transform(utf8.decoder).join();
    dynamic decoded;
    if (raw.trim().isNotEmpty) {
      try {
        decoded = jsonDecode(raw);
      } catch (_) {
        decoded = raw;
      }
    }
    if (response.statusCode >= 400) {
      final detail = decoded is Map && decoded['detail'] != null
          ? decoded['detail'].toString()
          : 'Error HTTP ${response.statusCode}';
      throw ApiException(detail, statusCode: response.statusCode);
    }
    return decoded;
  }

  void close() {
    _client.close(force: true);
  }
}

class AppController extends ChangeNotifier {
  AppController(this.api);
  final ApiClient api;

  UserSession? session;
  bool loading = false;
  String? lastError;
  List<CarteraItem> cartera = <CarteraItem>[];
  List<SolicitudItem> solicitudes = <SolicitudItem>[];
  List<Map<String, dynamic>> reportes = <Map<String, dynamic>>[];
  List<PendingAction> pending = <PendingAction>[];

  bool get isLoggedIn => session != null;

  Future<void> login(String username, String password) async {
    loading = true;
    lastError = null;
    notifyListeners();
    try {
      final data = await api.post('/auth/login', body: <String, dynamic>{
        'username': username,
        'password': password,
      }) as Map<String, dynamic>;
      session = UserSession.fromJson(data);
      api.setToken(session!.token);
      await refreshAll();
    } catch (e) {
      lastError = readableError(e);
      rethrow;
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  void logout() {
    session = null;
    api.setToken(null);
    cartera = <CarteraItem>[];
    solicitudes = <SolicitudItem>[];
    reportes = <Map<String, dynamic>>[];
    notifyListeners();
  }

  Future<void> refreshAll() async {
    await Future.wait(<Future<void>>[
      fetchCartera(),
      fetchSolicitudes(),
      fetchReportes(),
    ]);
  }

  Future<void> fetchCartera() async {
    final data = await api.get('/cartera');
    cartera = asList(data).map(CarteraItem.fromJson).toList();
    notifyListeners();
  }

  Future<Map<String, dynamic>> fetchFicha(String clienteId) async {
    final data = await api.get('/clientes/$clienteId/ficha');
    return asMap(data);
  }

  Future<void> registrarVisita(
    CarteraItem item,
    String resultado,
    String observacion, {
    double? lat,
    double? lng,
    double? precisionGps,
  }) async {
    final body = <String, dynamic>{
      'resultado': resultado,
      'tipo_visita': 'campo',
      'observacion': observacion,
      'lat': lat,
      'lng': lng,
      'precision_gps': precisionGps,
    };
    try {
      await api.post('/cartera/${item.id}/visita', body: body);
      await fetchCartera();
    } catch (e) {
      pending.add(PendingAction('visita', '/cartera/${item.id}/visita', body));
      notifyListeners();
      throw ApiException('No se pudo registrar en línea. Se guardó como pendiente de sincronización.');
    }
  }

  Future<void> actualizarUbicacionNegocio(
    CarteraItem item, {
    required double lat,
    required double lng,
    double? precisionGps,
    String fuente = 'asesor_mapa',
  }) async {
    final body = <String, dynamic>{
      'lat_negocio': lat,
      'lng_negocio': lng,
      'precision_ubicacion_metros': precisionGps,
      'fuente_ubicacion': fuente,
      'ubicacion_verificada': true,
    };
    await api.patch('/clientes/${item.clienteId}/ubicacion', body: body);
    await fetchCartera();
  }

  Future<Map<String, dynamic>> crearSolicitud(Map<String, dynamic> body) async {
    try {
      final data = await api.post('/solicitudes', body: body);
      await fetchSolicitudes();
      return asMap(data);
    } catch (e) {
      pending.add(PendingAction('solicitud', '/solicitudes', body));
      notifyListeners();
      throw ApiException('No se pudo enviar en línea. La solicitud quedó pendiente de sincronización.');
    }
  }

  Future<void> fetchSolicitudes() async {
    final data = await api.get('/solicitudes');
    solicitudes = asList(data).map(SolicitudItem.fromJson).toList();
    notifyListeners();
  }

  Future<Map<String, dynamic>> preEvaluar(Map<String, dynamic> body) async {
    final data = await api.post('/pre-evaluar', body: body);
    return asMap(data);
  }

  Future<Map<String, dynamic>> consultarBuro(Map<String, dynamic> body) async {
    final data = await api.post('/buro/consulta', body: body);
    return asMap(data);
  }

  Future<void> fetchReportes() async {
    try {
      final data = await api.get('/reportes/productividad');
      reportes = asList(data);
    } catch (_) {
      reportes = <Map<String, dynamic>>[];
    }
    notifyListeners();
  }

  Future<void> syncPending() async {
    final failures = <PendingAction>[];
    for (final action in pending) {
      try {
        await api.post(action.path, body: action.body);
      } catch (_) {
        failures.add(action);
      }
    }
    pending = failures;
    await refreshAll();
  }

  @override
  void dispose() {
    api.close();
    super.dispose();
  }
}

class AppScope extends InheritedNotifier<AppController> {
  const AppScope({super.key, required AppController controller, required super.child}) : super(notifier: controller);

  static AppController of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'AppScope no encontrado');
    return scope!.notifier!;
  }
}

class UserSession {
  UserSession({required this.token, required this.user});
  final String token;
  final Map<String, dynamic> user;

  String get fullName {
    final asesorName = '${user['nombres'] ?? ''} ${user['apellidos'] ?? ''}'.trim();
    return asesorName.isNotEmpty ? asesorName : user['username']?.toString() ?? 'Asesor';
  }

  String get rol => user['rol']?.toString() ?? 'asesor';

  factory UserSession.fromJson(Map<String, dynamic> json) {
    return UserSession(
      token: json['access_token']?.toString() ?? '',
      user: asMap(json['user']),
    );
  }
}

class PendingAction {
  PendingAction(this.type, this.path, this.body);
  final String type;
  final String path;
  final Map<String, dynamic> body;
}

class CarteraItem {
  CarteraItem({
    required this.id,
    required this.clienteId,
    required this.clienteNombre,
    required this.documento,
    required this.tipoGestion,
    required this.prioridad,
    required this.score,
    required this.monto,
    required this.estadoVisita,
    this.telefono,
    this.negocio,
    this.tipoNegocio,
    this.direccionNegocio,
    this.referenciaNegocio,
    this.direccionDomicilio,
    this.referenciaDomicilio,
    this.lat,
    this.lng,
    this.ubicacionVerificada = false,
    this.fuenteUbicacion,
    this.precisionUbicacionMetros,
  });

  final String id;
  final String clienteId;
  final String clienteNombre;
  final String documento;
  final String tipoGestion;
  final String prioridad;
  final int score;
  final double monto;
  final String estadoVisita;
  final String? telefono;
  final String? negocio;
  final String? tipoNegocio;
  final String? direccionNegocio;
  final String? referenciaNegocio;
  final String? direccionDomicilio;
  final String? referenciaDomicilio;
  final double? lat;
  final double? lng;
  final bool ubicacionVerificada;
  final String? fuenteUbicacion;
  final double? precisionUbicacionMetros;

  bool get hasLocation => lat != null && lng != null;

  LatLng? get latLng => hasLocation ? LatLng(lat!, lng!) : null;

  String get coordenadas => hasLocation ? '${lat!.toStringAsFixed(6)}, ${lng!.toStringAsFixed(6)}' : 'Sin ubicación registrada';

  factory CarteraItem.fromJson(Map<String, dynamic> json) {
    return CarteraItem(
      id: textValue(json['id']),
      clienteId: textValue(json['cliente_id']),
      clienteNombre: textValue(json['cliente_nombre'], fallback: 'Cliente'),
      documento: textValue(json['numero_documento'], fallback: textValue(json['documento'])),
      tipoGestion: textValue(json['tipo_gestion'], fallback: 'NUEVA_SOLICITUD'),
      prioridad: textValue(json['prioridad'], fallback: 'normal'),
      score: intValue(json['score_prioridad']),
      monto: doubleValue(json['monto_referencial'] ?? json['monto_credito']),
      estadoVisita: textValue(json['estado_visita'], fallback: 'pendiente'),
      telefono: nullableText(json['telefono']),
      negocio: nullableText(json['nombre_negocio']),
      tipoNegocio: nullableText(json['tipo_negocio']),
      direccionNegocio: nullableText(json['direccion_negocio']),
      referenciaNegocio: nullableText(json['referencia_negocio']),
      direccionDomicilio: nullableText(json['direccion_domicilio'] ?? json['direccion']),
      referenciaDomicilio: nullableText(json['referencia_direccion']),
      lat: nullableDouble(json['lat_negocio'] ?? json['lat'] ?? json['lat_visita']),
      lng: nullableDouble(json['lng_negocio'] ?? json['lng'] ?? json['lng_visita']),
      ubicacionVerificada: boolValue(json['ubicacion_verificada']),
      fuenteUbicacion: nullableText(json['fuente_ubicacion']),
      precisionUbicacionMetros: nullableDouble(json['precision_ubicacion_metros']),
    );
  }
}

class SolicitudItem {
  SolicitudItem({
    required this.id,
    required this.expediente,
    required this.cliente,
    required this.estado,
    required this.monto,
    required this.plazo,
    this.createdAt,
  });

  final String id;
  final String expediente;
  final String cliente;
  final String estado;
  final double monto;
  final int plazo;
  final String? createdAt;

  factory SolicitudItem.fromJson(Map<String, dynamic> json) {
    return SolicitudItem(
      id: textValue(json['id']),
      expediente: textValue(json['numero_expediente'], fallback: 'EXP'),
      cliente: textValue(json['cliente_nombre'], fallback: 'Cliente'),
      estado: textValue(json['estado'], fallback: 'enviado'),
      monto: doubleValue(json['monto_solicitado']),
      plazo: intValue(json['plazo_meses']),
      createdAt: nullableText(json['created_at']),
    );
  }
}

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final username = TextEditingController(text: '0001');
  final password = TextEditingController(text: '1234');
  bool loading = false;
  String? error;

  @override
  void dispose() {
    username.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (username.text.trim().isEmpty || password.text.trim().isEmpty) {
      setState(() => error = 'Ingrese usuario y contraseña.');
      return;
    }
    setState(() {
      loading = true;
      error = null;
    });
    try {
      await AppScope.of(context).login(username.text.trim(), password.text.trim());
    } catch (e) {
      setState(() => error = readableError(e));
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(22),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 430),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Image.asset('assets/images/logo_caja_huancayo.png', height: 92, fit: BoxFit.contain),
                      const SizedBox(height: 18),
                      const Text('Fuerza de Ventas', textAlign: TextAlign.center, style: TextStyle(fontSize: 25, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 6),
                      Text('CMAC Huancayo · Créditos en campo', textAlign: TextAlign.center, style: TextStyle(color: Colors.grey.shade700)),
                      const SizedBox(height: 22),
                      TextField(
                        controller: username,
                        decoration: const InputDecoration(labelText: 'Código de asesor', prefixIcon: Icon(Icons.badge_outlined)),
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: password,
                        obscureText: true,
                        decoration: const InputDecoration(labelText: 'Contraseña', prefixIcon: Icon(Icons.lock_outline)),
                        onSubmitted: (_) => submit(),
                      ),
                      const SizedBox(height: 18),
                      if (error != null) ErrorBox(message: error!),
                      FilledButton.icon(
                        onPressed: loading ? null : submit,
                        icon: loading ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.login),
                        label: Text(loading ? 'Ingresando...' : 'Ingresar'),
                      ),
                      const SizedBox(height: 10),
                      const Text('Demo local: asesor 0001 / 1234', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: AppColors.gray700)),
                      const SizedBox(height: 4),
                      Text(kApiBaseUrl, textAlign: TextAlign.center, style: const TextStyle(fontSize: 11, color: AppColors.gray700)),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int index = 0;

  final pages = const <Widget>[
    DashboardPage(),
    CarteraPage(),
    MapaCarteraPage(),
    SolicitudesPage(),
    ReportesPage(),
  ];

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Caja Huancayo · Fuerza de Ventas'),
        actions: <Widget>[
          IconButton(
            tooltip: 'Sincronización',
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const SyncPage())),
            icon: Badge.count(
              count: controller.pending.length,
              isLabelVisible: controller.pending.isNotEmpty,
              child: const Icon(Icons.sync),
            ),
          ),
        ],
      ),
      drawer: const AppDrawer(),
      body: RefreshIndicator(
        onRefresh: () => controller.refreshAll(),
        child: pages[index],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: index,
        onDestinationSelected: (value) => setState(() => index = value),
        destinations: const <NavigationDestination>[
          NavigationDestination(icon: Icon(Icons.dashboard_outlined), selectedIcon: Icon(Icons.dashboard), label: 'Inicio'),
          NavigationDestination(icon: Icon(Icons.groups_outlined), selectedIcon: Icon(Icons.groups), label: 'Cartera'),
          NavigationDestination(icon: Icon(Icons.map_outlined), selectedIcon: Icon(Icons.map), label: 'Mapa'),
          NavigationDestination(icon: Icon(Icons.assignment_outlined), selectedIcon: Icon(Icons.assignment), label: 'Solicitudes'),
          NavigationDestination(icon: Icon(Icons.bar_chart_outlined), selectedIcon: Icon(Icons.bar_chart), label: 'Reportes'),
        ],
      ),
      floatingActionButton: index == 1
          ? FloatingActionButton.extended(
              backgroundColor: AppColors.red,
              foregroundColor: Colors.white,
              onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const NuevaSolicitudPage())),
              icon: const Icon(Icons.add),
              label: const Text('Solicitud'),
            )
          : null,
    );
  }
}

class AppDrawer extends StatelessWidget {
  const AppDrawer({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    return Drawer(
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Container(
              padding: const EdgeInsets.all(18),
              color: AppColors.red,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Image.asset('assets/images/logo_caja_huancayo.png', height: 60, fit: BoxFit.contain),
                  const SizedBox(height: 12),
                  Text(controller.session?.fullName ?? 'Asesor', style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
                  Text(controller.session?.rol ?? 'asesor', style: const TextStyle(color: Colors.white70)),
                ],
              ),
            ),
            ListTile(
              leading: const Icon(Icons.assignment_add),
              title: const Text('Nueva solicitud'),
              onTap: () {
                Navigator.pop(context);
                Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const NuevaSolicitudPage()));
              },
            ),
            ListTile(
              leading: const Icon(Icons.map_outlined),
              title: const Text('Mapa de visitas'),
              onTap: () {
                Navigator.pop(context);
                Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const MapaCarteraPage()));
              },
            ),
            ListTile(
              leading: const Icon(Icons.fact_check_outlined),
              title: const Text('Pre-evaluación'),
              onTap: () {
                Navigator.pop(context);
                Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const PreevaluacionPage()));
              },
            ),
            ListTile(
              leading: const Icon(Icons.account_balance_outlined),
              title: const Text('Consulta de buró'),
              onTap: () {
                Navigator.pop(context);
                Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const BuroPage()));
              },
            ),
            ListTile(
              leading: const Icon(Icons.sync),
              title: const Text('Pendientes de sincronización'),
              trailing: Text('${controller.pending.length}'),
              onTap: () {
                Navigator.pop(context);
                Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const SyncPage()));
              },
            ),
            const Spacer(),
            ListTile(
              leading: const Icon(Icons.logout, color: AppColors.red),
              title: const Text('Cerrar sesión'),
              onTap: () => controller.logout(),
            ),
          ],
        ),
      ),
    );
  }
}

class DashboardPage extends StatelessWidget {
  const DashboardPage({super.key});

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final visitados = c.cartera.where((e) => e.estadoVisita != 'pendiente').length;
    final pendientes = c.cartera.length - visitados;
    final solicitudesMes = c.solicitudes.length;
    final monto = c.cartera.fold<double>(0, (sum, e) => sum + e.monto);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: <Widget>[
        PageTitle(
          title: 'Panel del asesor',
          subtitle: 'Cartera, visitas, solicitudes y productividad diaria.',
          action: IconButton(onPressed: () => c.refreshAll(), icon: const Icon(Icons.refresh)),
        ),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: <Widget>[
            StatCard(title: 'Clientes asignados', value: '${c.cartera.length}', icon: Icons.groups),
            StatCard(title: 'Pendientes', value: '$pendientes', icon: Icons.schedule),
            StatCard(title: 'Visitados', value: '$visitados', icon: Icons.check_circle),
            StatCard(title: 'Solicitudes', value: '$solicitudesMes', icon: Icons.assignment),
            StatCard(title: 'Monto potencial', value: money(monto), icon: Icons.savings),
          ],
        ),
        const SizedBox(height: 16),
        const SectionHeader('Accesos rápidos'),
        QuickActionGrid(actions: <QuickAction>[
          QuickAction('Nueva solicitud', Icons.assignment_add, () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const NuevaSolicitudPage()))),
          QuickAction('Pre-evaluar', Icons.fact_check, () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const PreevaluacionPage()))),
          QuickAction('Buró', Icons.account_balance, () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const BuroPage()))),
          QuickAction('Mapa visitas', Icons.map, () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const MapaCarteraPage()))),
          QuickAction('Sincronizar', Icons.sync, () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const SyncPage()))),
        ]),
        const SizedBox(height: 16),
        const SectionHeader('Últimas solicitudes'),
        if (c.solicitudes.isEmpty) const EmptyState(message: 'Todavía no hay solicitudes registradas.') else ...c.solicitudes.take(4).map((s) => SolicitudTile(item: s)),
      ],
    );
  }
}

class CarteraPage extends StatefulWidget {
  const CarteraPage({super.key});

  @override
  State<CarteraPage> createState() => _CarteraPageState();
}

class _CarteraPageState extends State<CarteraPage> {
  String query = '';
  String filtro = 'todos';

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final items = c.cartera.where((e) {
      final matchesQuery = query.trim().isEmpty ||
          e.clienteNombre.toLowerCase().contains(query.toLowerCase()) ||
          e.documento.contains(query);
      final matchesFilter = filtro == 'todos' || e.estadoVisita == filtro || e.prioridad == filtro || e.tipoGestion == filtro;
      return matchesQuery && matchesFilter;
    }).toList();
    return ListView(
      padding: const EdgeInsets.all(16),
      children: <Widget>[
        PageTitle(title: 'Cartera diaria', subtitle: 'Clientes asignados para gestión en campo.', action: IconButton(icon: const Icon(Icons.refresh), onPressed: () => c.fetchCartera())),
        TextField(
          onChanged: (value) => setState(() => query = value),
          decoration: const InputDecoration(prefixIcon: Icon(Icons.search), labelText: 'Buscar por cliente o DNI'),
        ),
        const SizedBox(height: 10),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: <Widget>[
              FilterChip(label: const Text('Todos'), selected: filtro == 'todos', onSelected: (_) => setState(() => filtro = 'todos')),
              const SizedBox(width: 8),
              FilterChip(label: const Text('Alta'), selected: filtro == 'alta', onSelected: (_) => setState(() => filtro = 'alta')),
              const SizedBox(width: 8),
              FilterChip(label: const Text('Pendiente'), selected: filtro == 'pendiente', onSelected: (_) => setState(() => filtro = 'pendiente')),
              const SizedBox(width: 8),
              FilterChip(label: const Text('Visitado'), selected: filtro == 'visitado', onSelected: (_) => setState(() => filtro = 'visitado')),
              const SizedBox(width: 8),
              FilterChip(label: const Text('Mora'), selected: filtro == 'RECUPERACION_MORA', onSelected: (_) => setState(() => filtro = 'RECUPERACION_MORA')),
            ],
          ),
        ),
        const SizedBox(height: 10),
        if (items.isEmpty) const EmptyState(message: 'No hay clientes para mostrar.') else ...items.map((item) => CarteraCard(item: item)),
      ],
    );
  }
}

class CarteraCard extends StatelessWidget {
  const CarteraCard({super.key, required this.item});
  final CarteraItem item;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(child: Text(item.clienteNombre, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800))),
                StatusBadge(text: item.estadoVisita),
              ],
            ),
            const SizedBox(height: 8),
            Text('DNI: ${item.documento} · ${item.tipoGestion}', style: const TextStyle(color: AppColors.gray700)),
            if (item.negocio != null) Text('Negocio: ${item.negocio}', style: const TextStyle(color: AppColors.gray700)),
            if (item.direccionNegocio != null) Text('Dirección: ${item.direccionNegocio}', style: const TextStyle(color: AppColors.gray700)),
            if (item.referenciaNegocio != null) Text('Referencia: ${item.referenciaNegocio}', style: const TextStyle(color: AppColors.gray700, fontSize: 12)),
            Text('Ubicación: ${item.coordenadas}', style: const TextStyle(color: AppColors.gray700, fontSize: 12)),
            const SizedBox(height: 8),
            Row(
              children: <Widget>[
                Expanded(child: InfoPill(icon: Icons.priority_high, text: 'Prioridad ${item.prioridad}')),
                Expanded(child: InfoPill(icon: Icons.score, text: 'Score ${item.score}')),
                Expanded(child: InfoPill(icon: Icons.savings, text: money(item.monto))),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                OutlinedButton.icon(
                  onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => FichaClientePage(item: item))),
                  icon: const Icon(Icons.person_search),
                  label: const Text('Ficha 360'),
                ),
                OutlinedButton.icon(
                  onPressed: item.hasLocation ? () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ClienteMapaPage(item: item))) : null,
                  icon: const Icon(Icons.map_outlined),
                  label: const Text('Mapa'),
                ),
                OutlinedButton.icon(
                  onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => RegistrarVisitaPage(item: item))),
                  icon: const Icon(Icons.location_on_outlined),
                  label: const Text('Visita'),
                ),
                FilledButton.icon(
                  onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => NuevaSolicitudPage(item: item))),
                  icon: const Icon(Icons.assignment_add),
                  label: const Text('Solicitud'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}


class MapaCarteraPage extends StatefulWidget {
  const MapaCarteraPage({super.key});

  @override
  State<MapaCarteraPage> createState() => _MapaCarteraPageState();
}

class _MapaCarteraPageState extends State<MapaCarteraPage> {
  Future<Position?>? currentFuture;

  @override
  void initState() {
    super.initState();
    currentFuture = LocationService.safeCurrentPosition();
  }

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final items = controller.cartera.where((item) => item.hasLocation).toList();
    final center = items.isNotEmpty ? items.first.latLng! : const LatLng(-12.068600, -75.210300);
    return Scaffold(
      appBar: AppBar(title: const Text('Mapa de visitas')),
      body: FutureBuilder<Position?>(
        future: currentFuture,
        builder: (context, snapshot) {
          final current = snapshot.data;
          final mapCenter = current == null ? center : LatLng(current.latitude, current.longitude);
          return Column(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: <Widget>[
                    Expanded(child: Text('${items.length} negocios con ubicación registrada', style: const TextStyle(fontWeight: FontWeight.w800))),
                    IconButton(
                      tooltip: 'Actualizar GPS',
                      onPressed: () => setState(() => currentFuture = LocationService.safeCurrentPosition()),
                      icon: const Icon(Icons.my_location),
                    ),
                  ],
                ),
              ),
              Expanded(
                flex: 2,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(0),
                  child: FlutterMap(
                    options: MapOptions(initialCenter: mapCenter, initialZoom: 13),
                    children: <Widget>[
                      TileLayer(
                        urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                        userAgentPackageName: 'pe.cmac.huancayo.fuerzaventas',
                      ),
                      MarkerLayer(
                        markers: <Marker>[
                          if (current != null)
                            Marker(
                              point: LatLng(current.latitude, current.longitude),
                              width: 46,
                              height: 46,
                              child: const Icon(Icons.my_location, color: Colors.blue, size: 34),
                            ),
                          ...items.map((item) => Marker(
                                point: item.latLng!,
                                width: 46,
                                height: 46,
                                child: GestureDetector(
                                  onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ClienteMapaPage(item: item))),
                                  child: const Icon(Icons.storefront, color: AppColors.red, size: 34),
                                ),
                              )),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(
                flex: 2,
                child: items.isEmpty
                    ? const EmptyState(message: 'No hay clientes con coordenadas registradas.')
                    : ListView.builder(
                        padding: const EdgeInsets.all(12),
                        itemCount: items.length,
                        itemBuilder: (context, index) {
                          final item = items[index];
                          final distance = current == null ? null : LocationService.distanceLabel(current.latitude, current.longitude, item.lat!, item.lng!);
                          return Card(
                            child: ListTile(
                              leading: const CircleAvatar(backgroundColor: AppColors.softRed, child: Icon(Icons.storefront, color: AppColors.red)),
                              title: Text(item.clienteNombre, style: const TextStyle(fontWeight: FontWeight.w800)),
                              subtitle: Text('${item.negocio ?? 'Negocio'} · ${item.direccionNegocio ?? 'Sin dirección'} · ${distance ?? item.coordenadas}'),
                              trailing: IconButton(
                                icon: const Icon(Icons.directions, color: AppColors.red),
                                onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ClienteMapaPage(item: item))),
                              ),
                              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ClienteMapaPage(item: item))),
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class ClienteMapaPage extends StatefulWidget {
  const ClienteMapaPage({super.key, required this.item});
  final CarteraItem item;

  @override
  State<ClienteMapaPage> createState() => _ClienteMapaPageState();
}

class _ClienteMapaPageState extends State<ClienteMapaPage> {
  Future<RouteViewData>? routeFuture;

  @override
  void initState() {
    super.initState();
    routeFuture = _loadRoute();
  }

  Future<RouteViewData> _loadRoute() async {
    final target = widget.item.latLng;
    if (target == null) {
      return const RouteViewData(current: null, route: null, warning: 'Este cliente no tiene ubicación registrada.');
    }

    final current = await LocationService.safeCurrentPosition();
    if (current == null) {
      return const RouteViewData(
        current: null,
        route: null,
        warning: 'No se pudo obtener el GPS del asesor. Active ubicación y permiso de la app.',
      );
    }

    final origin = LatLng(current.latitude, current.longitude);
    try {
      final route = await RoutingService.fetchDrivingRoute(origin, target);
      return RouteViewData(current: current, route: route, warning: null);
    } catch (_) {
      final fallback = RouteResult.direct(origin, target);
      return RouteViewData(
        current: current,
        route: fallback,
        warning: 'No se pudo calcular la ruta vial. Se muestra una línea directa referencial.',
      );
    }
  }

  LatLng _centerFor(Position? current, LatLng target) {
    if (current == null) return target;
    return LatLng((current.latitude + target.latitude) / 2, (current.longitude + target.longitude) / 2);
  }

  @override
  Widget build(BuildContext context) {
    final target = widget.item.latLng;
    return Scaffold(
      appBar: AppBar(title: const Text('Ruta del cliente')),
      body: target == null
          ? const Center(child: ErrorBox(message: 'Este cliente no tiene ubicación registrada.'))
          : FutureBuilder<RouteViewData>(
              future: routeFuture,
              builder: (context, snapshot) {
                final data = snapshot.data;
                final current = data?.current;
                final route = data?.route;
                final mapCenter = _centerFor(current, target);
                final polylinePoints = route?.points ?? <LatLng>[];

                return ListView(
                  padding: EdgeInsets.zero,
                  children: <Widget>[
                    SizedBox(
                      height: 390,
                      child: FlutterMap(
                        options: MapOptions(initialCenter: mapCenter, initialZoom: current == null ? 15 : 13),
                        children: <Widget>[
                          TileLayer(
                            urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                            userAgentPackageName: 'pe.cmac.huancayo.fuerzaventas',
                          ),
                          if (polylinePoints.length >= 2)
                            PolylineLayer(
                              polylines: <Polyline>[
                                Polyline(
                                  points: polylinePoints,
                                  strokeWidth: 5,
                                  color: route?.isDirect == true ? Colors.orange : AppColors.red,
                                ),
                              ],
                            ),
                          MarkerLayer(
                            markers: <Marker>[
                              Marker(
                                point: target,
                                width: 54,
                                height: 54,
                                child: const Icon(Icons.storefront, color: AppColors.red, size: 40),
                              ),
                              if (current != null)
                                Marker(
                                  point: LatLng(current.latitude, current.longitude),
                                  width: 54,
                                  height: 54,
                                  child: const Icon(Icons.my_location, color: Colors.blue, size: 36),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          PageTitle(title: widget.item.clienteNombre, subtitle: widget.item.negocio ?? 'Negocio del cliente'),
                          if (snapshot.connectionState == ConnectionState.waiting)
                            const Card(
                              child: Padding(
                                padding: EdgeInsets.all(14),
                                child: Row(
                                  children: <Widget>[
                                    SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
                                    SizedBox(width: 12),
                                    Expanded(child: Text('Calculando ruta desde la ubicación actual...')),
                                  ],
                                ),
                              ),
                            ),
                          if (data?.warning != null) WarningBox(message: data!.warning!),
                          InfoCard(title: 'Ubicación del negocio', rows: <String, String>{
                            'DNI': widget.item.documento,
                            'Tipo de negocio': widget.item.tipoNegocio ?? 'No registrado',
                            'Dirección': widget.item.direccionNegocio ?? 'No registrada',
                            'Referencia': widget.item.referenciaNegocio ?? 'No registrada',
                            'Coordenadas': widget.item.coordenadas,
                            'Ubicación verificada': widget.item.ubicacionVerificada ? 'Sí' : 'Pendiente de verificación',
                            'Precisión registrada': widget.item.precisionUbicacionMetros == null ? 'No registrada' : '${widget.item.precisionUbicacionMetros!.toStringAsFixed(1)} m',
                            'Distancia directa': current == null ? 'GPS del asesor no disponible' : LocationService.distanceLabel(current.latitude, current.longitude, widget.item.lat!, widget.item.lng!),
                            'Ruta estimada': route?.distanceLabel ?? 'No disponible',
                            'Tiempo estimado': route?.durationLabel ?? 'No disponible',
                          }),
                          FilledButton.icon(
                            onPressed: () => setState(() => routeFuture = _loadRoute()),
                            icon: const Icon(Icons.route),
                            label: const Text('Actualizar ruta dentro de la app'),
                          ),
                          const SizedBox(height: 10),
                          OutlinedButton.icon(
                            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => VerificarUbicacionPage(item: widget.item))),
                            icon: const Icon(Icons.edit_location_alt_outlined),
                            label: const Text('Corregir ubicación del negocio'),
                          ),
                          const SizedBox(height: 10),
                          OutlinedButton.icon(
                            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => RegistrarVisitaPage(item: widget.item))),
                            icon: const Icon(Icons.location_on_outlined),
                            label: const Text('Registrar visita con GPS'),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
    );
  }
}


class VerificarUbicacionPage extends StatefulWidget {
  const VerificarUbicacionPage({super.key, required this.item});
  final CarteraItem item;

  @override
  State<VerificarUbicacionPage> createState() => _VerificarUbicacionPageState();
}

class _VerificarUbicacionPageState extends State<VerificarUbicacionPage> {
  final MapController mapController = MapController();
  Future<Position?>? currentFuture;
  bool saving = false;
  LatLng? selectedPoint;

  @override
  void initState() {
    super.initState();
    currentFuture = LocationService.safeCurrentPosition();
    selectedPoint = widget.item.latLng;
  }

  LatLng _initialCenter(Position? current) {
    if (selectedPoint != null) return selectedPoint!;
    if (widget.item.latLng != null) return widget.item.latLng!;
    if (current != null) return LatLng(current.latitude, current.longitude);
    return const LatLng(-12.068600, -75.210300);
  }

  Future<void> _guardarPunto(LatLng point, {double? precision, String fuente = 'asesor_mapa'}) async {
    setState(() => saving = true);
    try {
      await AppScope.of(context).actualizarUbicacionNegocio(
        widget.item,
        lat: point.latitude,
        lng: point.longitude,
        precisionGps: precision,
        fuente: fuente,
      );
      if (!mounted) return;
      showOk(context, 'Ubicación del negocio actualizada.');
      Navigator.pop(context);
    } catch (e) {
      if (mounted) showError(context, readableError(e));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> _usarGpsActual() async {
    setState(() => saving = true);
    try {
      final position = await LocationService.currentPosition();
      final point = LatLng(position.latitude, position.longitude);
      setState(() => selectedPoint = point);
      await AppScope.of(context).actualizarUbicacionNegocio(
        widget.item,
        lat: point.latitude,
        lng: point.longitude,
        precisionGps: position.accuracy,
        fuente: 'asesor_gps_en_negocio',
      );
      if (!mounted) return;
      showOk(context, 'Ubicación verificada con GPS actual.');
      Navigator.pop(context);
    } catch (e) {
      if (mounted) showError(context, readableError(e));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Verificar ubicación')),
      body: FutureBuilder<Position?>(
        future: currentFuture,
        builder: (context, snapshot) {
          final current = snapshot.data;
          final initial = _initialCenter(current);
          return Column(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(widget.item.clienteNombre, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
                    const SizedBox(height: 4),
                    Text(widget.item.negocio ?? 'Negocio del cliente', style: const TextStyle(color: AppColors.gray700)),
                    const SizedBox(height: 8),
                    Text(widget.item.direccionNegocio ?? 'Dirección no registrada', style: const TextStyle(color: AppColors.gray700)),
                    const SizedBox(height: 8),
                    const WarningBox(message: 'Para una ubicación exacta, coloca el marcador sobre la puerta o punto real del negocio. También puedes usar el GPS actual si estás físicamente en el negocio.'),
                  ],
                ),
              ),
              Expanded(
                child: Stack(
                  alignment: Alignment.center,
                  children: <Widget>[
                    FlutterMap(
                      mapController: mapController,
                      options: MapOptions(
                        initialCenter: initial,
                        initialZoom: 17,
                        onPositionChanged: (camera, hasGesture) {
                          selectedPoint = camera.center;
                        },
                      ),
                      children: <Widget>[
                        TileLayer(
                          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                          userAgentPackageName: 'pe.cmac.huancayo.fuerzaventas',
                        ),
                        MarkerLayer(markers: <Marker>[
                          if (current != null)
                            Marker(
                              point: LatLng(current.latitude, current.longitude),
                              width: 44,
                              height: 44,
                              child: const Icon(Icons.my_location, color: Colors.blue, size: 32),
                            ),
                        ]),
                      ],
                    ),
                    const IgnorePointer(
                      child: Icon(Icons.location_pin, color: AppColors.red, size: 48),
                    ),
                    Positioned(
                      left: 12,
                      right: 12,
                      bottom: 12,
                      child: Card(
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: <Widget>[
                              Text('Centro del mapa: ${(selectedPoint ?? initial).latitude.toStringAsFixed(6)}, ${(selectedPoint ?? initial).longitude.toStringAsFixed(6)}', style: const TextStyle(fontWeight: FontWeight.w700)),
                              const SizedBox(height: 10),
                              FilledButton.icon(
                                onPressed: saving ? null : () => _guardarPunto(mapController.camera.center, fuente: 'asesor_mapa'),
                                icon: const Icon(Icons.save),
                                label: Text(saving ? 'Guardando...' : 'Guardar punto seleccionado'),
                              ),
                              const SizedBox(height: 8),
                              OutlinedButton.icon(
                                onPressed: saving ? null : _usarGpsActual,
                                icon: const Icon(Icons.gps_fixed),
                                label: const Text('Usar mi GPS actual'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class RouteViewData {
  const RouteViewData({required this.current, required this.route, required this.warning});
  final Position? current;
  final RouteResult? route;
  final String? warning;
}

class RouteResult {
  const RouteResult({required this.points, required this.distanceMeters, required this.durationSeconds, required this.isDirect});

  factory RouteResult.direct(LatLng origin, LatLng target) {
    final distance = Geolocator.distanceBetween(origin.latitude, origin.longitude, target.latitude, target.longitude);
    return RouteResult(points: <LatLng>[origin, target], distanceMeters: distance, durationSeconds: null, isDirect: true);
  }

  final List<LatLng> points;
  final double distanceMeters;
  final double? durationSeconds;
  final bool isDirect;

  String get distanceLabel {
    if (distanceMeters >= 1000) return '${(distanceMeters / 1000).toStringAsFixed(2)} km';
    return '${distanceMeters.toStringAsFixed(0)} m';
  }

  String get durationLabel {
    final seconds = durationSeconds;
    if (seconds == null) return 'No disponible';
    final minutes = (seconds / 60).round();
    if (minutes < 60) return '$minutes min';
    final hours = minutes ~/ 60;
    final remaining = minutes % 60;
    return remaining == 0 ? '$hours h' : '$hours h $remaining min';
  }
}

class RoutingService {
  const RoutingService._();

  static Future<RouteResult> fetchDrivingRoute(LatLng origin, LatLng target) async {
    final uri = Uri.parse(
      'https://router.project-osrm.org/route/v1/driving/'
      '${origin.longitude},${origin.latitude};${target.longitude},${target.latitude}'
      '?overview=full&geometries=geojson&steps=false',
    );

    final client = HttpClient();
    try {
      final request = await client.getUrl(uri).timeout(const Duration(seconds: 12));
      request.headers.set(HttpHeaders.userAgentHeader, 'pe.cmac.huancayo.fuerzaventas');
      final response = await request.close().timeout(const Duration(seconds: 15));
      final body = await utf8.decodeStream(response).timeout(const Duration(seconds: 15));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ApiException('No se pudo calcular la ruta.');
      }

      final decoded = jsonDecode(body);
      final routes = decoded is Map ? decoded['routes'] : null;
      if (routes is! List || routes.isEmpty) {
        throw ApiException('No se encontró una ruta disponible.');
      }

      final first = asMap(routes.first);
      final geometry = asMap(first['geometry']);
      final coordinates = geometry['coordinates'];
      if (coordinates is! List || coordinates.isEmpty) {
        throw ApiException('La ruta no contiene coordenadas válidas.');
      }

      final points = <LatLng>[];
      for (final item in coordinates) {
        if (item is List && item.length >= 2) {
          points.add(LatLng(doubleValue(item[1]), doubleValue(item[0])));
        }
      }
      if (points.length < 2) {
        throw ApiException('La ruta calculada no es válida.');
      }

      return RouteResult(
        points: points,
        distanceMeters: doubleValue(first['distance']),
        durationSeconds: nullableDouble(first['duration']),
        isDirect: false,
      );
    } finally {
      client.close(force: true);
    }
  }
}

class LocationSummaryCard extends StatelessWidget {
  const LocationSummaryCard({super.key, required this.item});
  final CarteraItem item;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Text('Ubicación para visita', style: TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            Text(item.direccionNegocio ?? 'Dirección de negocio no registrada.', style: const TextStyle(color: AppColors.gray700)),
            if (item.referenciaNegocio != null) Text('Referencia: ${item.referenciaNegocio}', style: const TextStyle(color: AppColors.gray700, fontSize: 12)),
            Text(item.hasLocation ? item.coordenadas : 'Este cliente no tiene coordenadas registradas.', style: const TextStyle(color: AppColors.gray700)),
            const SizedBox(height: 10),
            Row(
              children: <Widget>[
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: item.hasLocation ? () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ClienteMapaPage(item: item))) : null,
                    icon: const Icon(Icons.map_outlined),
                    label: const Text('Ver mapa'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => VerificarUbicacionPage(item: item))),
                    icon: const Icon(Icons.edit_location_alt_outlined),
                    label: const Text('Verificar'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class LocationService {
  const LocationService._();

  static Future<Position> currentPosition() async {
    final enabled = await Geolocator.isLocationServiceEnabled();
    if (!enabled) {
      throw ApiException('El GPS está desactivado. Active la ubicación del celular.');
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied) {
      throw ApiException('Permiso de ubicación denegado.');
    }
    if (permission == LocationPermission.deniedForever) {
      throw ApiException('El permiso de ubicación está bloqueado. Active el permiso desde Ajustes de Android.');
    }
    return Geolocator.getCurrentPosition(
      desiredAccuracy: LocationAccuracy.high,
      timeLimit: const Duration(seconds: 15),
    );
  }

  static Future<Position?> safeCurrentPosition() async {
    try {
      return await currentPosition();
    } catch (_) {
      return null;
    }
  }

  static String distanceLabel(double fromLat, double fromLng, double toLat, double toLng) {
    final meters = Geolocator.distanceBetween(fromLat, fromLng, toLat, toLng);
    if (meters >= 1000) return '${(meters / 1000).toStringAsFixed(2)} km';
    return '${meters.toStringAsFixed(0)} m';
  }

}

class FichaClientePage extends StatefulWidget {
  const FichaClientePage({super.key, required this.item});
  final CarteraItem item;

  @override
  State<FichaClientePage> createState() => _FichaClientePageState();
}

class _FichaClientePageState extends State<FichaClientePage> {
  Future<Map<String, dynamic>>? future;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    future ??= AppScope.of(context).fetchFicha(widget.item.clienteId);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Ficha 360 del cliente')),
      body: FutureBuilder<Map<String, dynamic>>(
        future: future,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
          if (snapshot.hasError) return Center(child: ErrorBox(message: readableError(snapshot.error)));
          final ficha = snapshot.data ?? <String, dynamic>{};
          final cliente = asMap(ficha['cliente']);
          final negocio = asMap(ficha['negocio']);
          final cuentas = asList(ficha['cuentas']);
          final creditos = asList(ficha['creditos']);
          final solicitudes = asList(ficha['solicitudes']);
          final movimientos = asList(ficha['movimientos']);
          final visitas = asList(ficha['visitas']);
          return ListView(
            padding: const EdgeInsets.all(16),
            children: <Widget>[
              PageTitle(title: textValue('${cliente['nombres'] ?? ''} ${cliente['apellidos'] ?? ''}', fallback: widget.item.clienteNombre), subtitle: 'DNI: ${cliente['numero_documento'] ?? widget.item.documento}'),
              InfoCard(title: 'Datos del negocio', rows: <String, String>{
                'Nombre': textValue(negocio['nombre_negocio'], fallback: 'No registrado'),
                'Tipo': textValue(negocio['tipo_negocio'], fallback: 'No registrado'),
                'Dirección': textValue(negocio['direccion_negocio'], fallback: textValue(cliente['direccion'], fallback: 'No registrado')),
                'Referencia': textValue(negocio['referencia_negocio'], fallback: textValue(cliente['referencia_direccion'], fallback: 'No registrado')),
                'Coordenadas negocio': '${textValue(negocio['lat'], fallback: '-')}, ${textValue(negocio['lng'], fallback: '-')}',
                'Ingresos estimados': money(doubleValue(negocio['ingresos_estimados'])),
                'Antigüedad': '${intValue(negocio['antiguedad_meses'])} meses',
              }),
              LocationSummaryCard(item: widget.item),
              InfoCard(title: 'Posición financiera', rows: <String, String>{
                'Cuentas': '${cuentas.length}',
                'Créditos': '${creditos.length}',
                'Solicitudes': '${solicitudes.length}',
                'Últimos movimientos': '${movimientos.length}',
                'Visitas registradas': '${visitas.length}',
              }),
              const SectionHeader('Créditos'),
              if (creditos.isEmpty) const EmptyState(message: 'Sin créditos activos.') else ...creditos.map((m) => MiniDataCard(data: m, primary: 'numero_credito', secondary: 'producto', amount: 'saldo_total')),
              const SectionHeader('Solicitudes'),
              if (solicitudes.isEmpty) const EmptyState(message: 'Sin solicitudes.') else ...solicitudes.map((m) => MiniDataCard(data: m, primary: 'numero_expediente', secondary: 'estado', amount: 'monto_solicitado')),
              const SectionHeader('Últimas visitas'),
              if (visitas.isEmpty)
                const EmptyState(message: 'Sin visitas registradas.')
              else
                ...visitas.map((v) => InfoCard(title: textValue(v['resultado'], fallback: 'Visita'), rows: <String, String>{
                      'Fecha': textValue(v['fecha_visita'], fallback: '-'),
                      'Asesor': textValue(v['asesor_nombre'], fallback: '-'),
                      'Precisión GPS': '${doubleValue(v['precision_gps']).toStringAsFixed(1)} m',
                      'Distancia al negocio': '${doubleValue(v['distancia_negocio_metros']).toStringAsFixed(1)} m',
                    })),
            ],
          );
        },
      ),
    );
  }
}

class RegistrarVisitaPage extends StatefulWidget {
  const RegistrarVisitaPage({super.key, required this.item});
  final CarteraItem item;

  @override
  State<RegistrarVisitaPage> createState() => _RegistrarVisitaPageState();
}

class _RegistrarVisitaPageState extends State<RegistrarVisitaPage> {
  String resultado = 'visitado';
  final observacion = TextEditingController();
  bool loading = false;
  bool locating = false;
  Position? currentPosition;
  String? locationError;

  @override
  void dispose() {
    observacion.dispose();
    super.dispose();
  }

  Future<void> obtenerGpsActual() async {
    setState(() {
      locating = true;
      locationError = null;
    });
    try {
      final position = await LocationService.currentPosition();
      if (!mounted) return;
      setState(() => currentPosition = position);
      showOk(context, 'GPS capturado correctamente.');
    } catch (e) {
      if (!mounted) return;
      setState(() => locationError = readableError(e));
      showError(context, readableError(e));
    } finally {
      if (mounted) setState(() => locating = false);
    }
  }

  Future<void> submit() async {
    setState(() => loading = true);
    try {
      Position? position = currentPosition;
      if (position == null) {
        position = await LocationService.currentPosition();
        if (mounted) setState(() => currentPosition = position);
      }
      await AppScope.of(context).registrarVisita(
        widget.item,
        resultado,
        observacion.text.trim(),
        lat: position.latitude,
        lng: position.longitude,
        precisionGps: position.accuracy,
      );
      if (mounted) {
        showOk(context, 'Visita registrada correctamente.');
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) showError(context, readableError(e));
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Registrar visita')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          PageTitle(title: widget.item.clienteNombre, subtitle: 'DNI: ${widget.item.documento}'),
          LocationSummaryCard(item: widget.item),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const Text('GPS del asesor', style: TextStyle(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  Text(
                    currentPosition == null
                        ? 'Aún no se capturó la ubicación actual.'
                        : '${currentPosition!.latitude.toStringAsFixed(6)}, ${currentPosition!.longitude.toStringAsFixed(6)} · precisión ${currentPosition!.accuracy.toStringAsFixed(1)} m',
                    style: const TextStyle(color: AppColors.gray700),
                  ),
                  if (locationError != null) ...<Widget>[
                    const SizedBox(height: 6),
                    Text(locationError!, style: const TextStyle(color: AppColors.danger)),
                  ],
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: locating ? null : obtenerGpsActual,
                    icon: locating ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.my_location),
                    label: Text(locating ? 'Capturando...' : 'Capturar GPS actual'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          DropdownButtonFormField<String>(
            value: resultado,
            decoration: const InputDecoration(labelText: 'Resultado de visita'),
            items: const <DropdownMenuItem<String>>[
              DropdownMenuItem(value: 'visitado', child: Text('Visitado')),
              DropdownMenuItem(value: 'no_encontrado', child: Text('No encontrado')),
              DropdownMenuItem(value: 'reagendado', child: Text('Reagendado')),
              DropdownMenuItem(value: 'negocio_cerrado', child: Text('Negocio cerrado')),
            ],
            onChanged: (value) => setState(() => resultado = value ?? 'visitado'),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: observacion,
            minLines: 4,
            maxLines: 6,
            decoration: const InputDecoration(labelText: 'Observación del asesor'),
          ),
          const SizedBox(height: 18),
          FilledButton.icon(onPressed: loading ? null : submit, icon: const Icon(Icons.save), label: Text(loading ? 'Guardando...' : 'Guardar visita')),
        ],
      ),
    );
  }
}

class NuevaSolicitudPage extends StatefulWidget {
  const NuevaSolicitudPage({super.key, this.item});
  final CarteraItem? item;

  @override
  State<NuevaSolicitudPage> createState() => _NuevaSolicitudPageState();
}

class _NuevaSolicitudPageState extends State<NuevaSolicitudPage> {
  final dni = TextEditingController();
  final nombres = TextEditingController();
  final apellidos = TextEditingController();
  final telefono = TextEditingController();
  final monto = TextEditingController(text: '3000');
  final plazo = TextEditingController(text: '12');
  final destino = TextEditingController(text: 'Capital de trabajo');
  bool loading = false;

  @override
  void initState() {
    super.initState();
    final item = widget.item;
    if (item != null) {
      dni.text = item.documento;
      final parts = item.clienteNombre.split(' ');
      if (parts.isNotEmpty) nombres.text = parts.first;
      if (parts.length > 1) apellidos.text = parts.skip(1).join(' ');
      telefono.text = item.telefono ?? '';
      if (item.monto > 0) monto.text = item.monto.toStringAsFixed(0);
    }
  }

  @override
  void dispose() {
    dni.dispose();
    nombres.dispose();
    apellidos.dispose();
    telefono.dispose();
    monto.dispose();
    plazo.dispose();
    destino.dispose();
    super.dispose();
  }

  double cuotaEstimada() {
    final m = double.tryParse(monto.text.trim()) ?? 0;
    final p = int.tryParse(plazo.text.trim()) ?? 12;
    return p <= 0 ? 0 : (m * 1.25) / p;
  }

  Future<void> submit() async {
    final montoValue = double.tryParse(monto.text.trim()) ?? 0;
    final plazoValue = int.tryParse(plazo.text.trim()) ?? 0;
    if (widget.item == null && dni.text.trim().isEmpty) {
      showError(context, 'Debe ingresar DNI o iniciar desde un cliente de cartera.');
      return;
    }
    if (montoValue <= 0 || plazoValue <= 0) {
      showError(context, 'El monto y plazo deben ser mayores a cero.');
      return;
    }
    setState(() => loading = true);
    final body = <String, dynamic>{
      'cliente_id': widget.item?.clienteId,
      'numero_documento': widget.item == null ? dni.text.trim() : null,
      'nombres': nombres.text.trim(),
      'apellidos': apellidos.text.trim(),
      'telefono': telefono.text.trim(),
      'monto_solicitado': montoValue,
      'plazo_meses': plazoValue,
      'destino_credito': destino.text.trim(),
      'cuota_estimada': cuotaEstimada(),
      'tea_referencial': 60.0,
      'canal': 'asesor',
      'lat_captura': widget.item?.lat,
      'lng_captura': widget.item?.lng,
    };
    body.removeWhere((_, value) => value == null || value == '');
    try {
      final result = await AppScope.of(context).crearSolicitud(body);
      if (mounted) {
        showOk(context, 'Solicitud creada: ${result['numero_expediente'] ?? ''}');
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) showError(context, readableError(e));
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Nueva solicitud')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          const PageTitle(title: 'Solicitud de crédito', subtitle: 'Registro desde fuerza de ventas.'),
          TextField(controller: dni, enabled: widget.item == null, decoration: const InputDecoration(labelText: 'DNI del cliente')),
          const SizedBox(height: 12),
          Row(children: <Widget>[
            Expanded(child: TextField(controller: nombres, decoration: const InputDecoration(labelText: 'Nombres'))),
            const SizedBox(width: 10),
            Expanded(child: TextField(controller: apellidos, decoration: const InputDecoration(labelText: 'Apellidos'))),
          ]),
          const SizedBox(height: 12),
          TextField(controller: telefono, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Teléfono')),
          const SizedBox(height: 12),
          Row(children: <Widget>[
            Expanded(child: TextField(controller: monto, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Monto solicitado'))),
            const SizedBox(width: 10),
            Expanded(child: TextField(controller: plazo, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Plazo meses'))),
          ]),
          const SizedBox(height: 12),
          TextField(controller: destino, decoration: const InputDecoration(labelText: 'Destino del crédito')),
          const SizedBox(height: 16),
          AnimatedBuilder(
            animation: Listenable.merge(<Listenable>[monto, plazo]),
            builder: (context, _) => InfoCard(title: 'Cálculo referencial', rows: <String, String>{
              'Cuota estimada': money(cuotaEstimada()),
              'TEA referencial': '60.00%',
            }),
          ),
          FilledButton.icon(onPressed: loading ? null : submit, icon: const Icon(Icons.send), label: Text(loading ? 'Enviando...' : 'Enviar al core')),
        ],
      ),
    );
  }
}

class PreevaluacionPage extends StatefulWidget {
  const PreevaluacionPage({super.key, this.item});
  final CarteraItem? item;

  @override
  State<PreevaluacionPage> createState() => _PreevaluacionPageState();
}

class _PreevaluacionPageState extends State<PreevaluacionPage> {
  final ingresos = TextEditingController(text: '2500');
  final gastos = TextEditingController(text: '900');
  final monto = TextEditingController(text: '3000');
  final plazo = TextEditingController(text: '12');
  Map<String, dynamic>? result;
  bool loading = false;

  @override
  void dispose() {
    ingresos.dispose();
    gastos.dispose();
    monto.dispose();
    plazo.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    final controller = AppScope.of(context);
    final clienteBase = widget.item ?? (controller.cartera.isNotEmpty ? controller.cartera.first : null);
    if (clienteBase == null) {
      showError(context, 'No hay cliente disponible para evaluar. Actualice la cartera.');
      return;
    }
    setState(() {
      loading = true;
      result = null;
    });
    try {
      final response = await controller.preEvaluar(<String, dynamic>{
        'cliente_id': clienteBase.clienteId,
        'numero_documento': clienteBase.documento,
        'ingresos_estimados': double.tryParse(ingresos.text.trim()) ?? 0,
        'gastos_estimados': double.tryParse(gastos.text.trim()) ?? 0,
        'monto_solicitado': double.tryParse(monto.text.trim()) ?? 0,
        'plazo_meses': int.tryParse(plazo.text.trim()) ?? 12,
      });
      setState(() => result = response);
    } catch (e) {
      if (mounted) showError(context, readableError(e));
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Pre-evaluación')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          const PageTitle(title: 'Capacidad de pago', subtitle: 'Regla académica conectada al Core FastAPI.'),
          Row(children: <Widget>[
            Expanded(child: TextField(controller: ingresos, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Ingresos'))),
            const SizedBox(width: 10),
            Expanded(child: TextField(controller: gastos, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Gastos'))),
          ]),
          const SizedBox(height: 12),
          Row(children: <Widget>[
            Expanded(child: TextField(controller: monto, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Monto solicitado'))),
            const SizedBox(width: 10),
            Expanded(child: TextField(controller: plazo, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Plazo'))),
          ]),
          const SizedBox(height: 16),
          FilledButton.icon(onPressed: loading ? null : submit, icon: const Icon(Icons.fact_check), label: Text(loading ? 'Evaluando...' : 'Evaluar')),
          if (result != null) ...<Widget>[
            const SizedBox(height: 16),
            ResultCard(result: result!),
          ],
        ],
      ),
    );
  }
}

class BuroPage extends StatefulWidget {
  const BuroPage({super.key});

  @override
  State<BuroPage> createState() => _BuroPageState();
}

class _BuroPageState extends State<BuroPage> {
  final dni = TextEditingController(text: '44455667');
  Map<String, dynamic>? result;
  bool loading = false;

  @override
  void dispose() {
    dni.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (dni.text.trim().length < 8) {
      showError(context, 'Ingrese un DNI válido.');
      return;
    }
    final controller = AppScope.of(context);
    final clienteBase = controller.cartera.where((e) => e.documento == dni.text.trim()).isNotEmpty
        ? controller.cartera.where((e) => e.documento == dni.text.trim()).first
        : (controller.cartera.isNotEmpty ? controller.cartera.first : null);
    if (clienteBase == null) {
      showError(context, 'No hay cliente disponible para registrar la consulta. Actualice la cartera.');
      return;
    }
    setState(() {
      loading = true;
      result = null;
    });
    try {
      final response = await controller.consultarBuro(<String, dynamic>{
        'dni': dni.text.trim(),
        'cliente_id': clienteBase.clienteId,
      });
      setState(() => result = response);
    } catch (e) {
      if (mounted) showError(context, readableError(e));
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Consulta de buró')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          const PageTitle(title: 'Buró crediticio', subtitle: 'Consulta simulada para producto académico.'),
          TextField(controller: dni, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'DNI del cliente')),
          const SizedBox(height: 16),
          FilledButton.icon(onPressed: loading ? null : submit, icon: const Icon(Icons.search), label: Text(loading ? 'Consultando...' : 'Consultar')),
          if (result != null) ...<Widget>[
            const SizedBox(height: 16),
            InfoCard(title: 'Resultado', rows: result!.map((key, value) => MapEntry(key, '$value'))),
          ],
        ],
      ),
    );
  }
}

class SolicitudesPage extends StatelessWidget {
  const SolicitudesPage({super.key});

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: <Widget>[
        PageTitle(title: 'Solicitudes', subtitle: 'Expedientes generados por fuerza de ventas.', action: IconButton(onPressed: () => c.fetchSolicitudes(), icon: const Icon(Icons.refresh))),
        if (c.solicitudes.isEmpty) const EmptyState(message: 'No hay solicitudes registradas.') else ...c.solicitudes.map((s) => SolicitudTile(item: s)),
      ],
    );
  }
}

class ReportesPage extends StatelessWidget {
  const ReportesPage({super.key});

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: <Widget>[
        PageTitle(title: 'Reportes', subtitle: 'Productividad por asesor.', action: IconButton(onPressed: () => c.fetchReportes(), icon: const Icon(Icons.refresh))),
        if (c.reportes.isEmpty)
          const EmptyState(message: 'No hay datos de productividad.')
        else
          ...c.reportes.map((r) => InfoCard(title: textValue(r['asesor_nombre'], fallback: 'Asesor'), rows: <String, String>{
                'Solicitudes enviadas': '${r['enviadas'] ?? 0}',
                'Aprobadas': '${r['aprobadas'] ?? 0}',
                'Monto total': money(doubleValue(r['monto_total'])),
                'Tasa aprobación': '${r['tasa_aprobacion'] ?? 0}%',
              })),
      ],
    );
  }
}

class SyncPage extends StatefulWidget {
  const SyncPage({super.key});

  @override
  State<SyncPage> createState() => _SyncPageState();
}

class _SyncPageState extends State<SyncPage> {
  bool loading = false;

  Future<void> sync() async {
    setState(() => loading = true);
    try {
      await AppScope.of(context).syncPending();
      if (mounted) showOk(context, 'Sincronización finalizada.');
    } catch (e) {
      if (mounted) showError(context, readableError(e));
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Sincronización')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          const PageTitle(title: 'Pendientes locales', subtitle: 'Visitas o solicitudes guardadas si la conexión falló.'),
          StatCard(title: 'Pendientes', value: '${c.pending.length}', icon: Icons.sync_problem),
          const SizedBox(height: 14),
          if (c.pending.isEmpty)
            const EmptyState(message: 'No hay elementos pendientes.')
          else
            ...c.pending.map((p) => InfoCard(title: p.type.toUpperCase(), rows: <String, String>{'Ruta': p.path, 'Payload': jsonEncode(p.body)})),
          const SizedBox(height: 12),
          FilledButton.icon(onPressed: loading || c.pending.isEmpty ? null : sync, icon: const Icon(Icons.cloud_upload), label: Text(loading ? 'Sincronizando...' : 'Sincronizar ahora')),
        ],
      ),
    );
  }
}

class StatCard extends StatelessWidget {
  const StatCard({super.key, required this.title, required this.value, required this.icon});
  final String title;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 170,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Icon(icon, color: AppColors.red),
              const SizedBox(height: 10),
              Text(value, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
              Text(title, style: const TextStyle(color: AppColors.gray700)),
            ],
          ),
        ),
      ),
    );
  }
}

class PageTitle extends StatelessWidget {
  const PageTitle({super.key, required this.title, required this.subtitle, this.action});
  final String title;
  final String subtitle;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(title, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: AppColors.gray900)),
                const SizedBox(height: 4),
                Text(subtitle, style: const TextStyle(color: AppColors.gray700)),
              ],
            ),
          ),
          if (action != null) action!,
        ],
      ),
    );
  }
}

class SectionHeader extends StatelessWidget {
  const SectionHeader(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 8),
      child: Text(text, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
    );
  }
}

class QuickAction {
  QuickAction(this.title, this.icon, this.onTap);
  final String title;
  final IconData icon;
  final VoidCallback onTap;
}

class QuickActionGrid extends StatelessWidget {
  const QuickActionGrid({super.key, required this.actions});
  final List<QuickAction> actions;

  @override
  Widget build(BuildContext context) {
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisSpacing: 10,
      mainAxisSpacing: 10,
      childAspectRatio: 2.2,
      children: actions.map((a) {
        return InkWell(
          onTap: a.onTap,
          borderRadius: BorderRadius.circular(18),
          child: Card(
            child: Center(
              child: ListTile(
                leading: Icon(a.icon, color: AppColors.red),
                title: Text(a.title, style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }
}

class SolicitudTile extends StatelessWidget {
  const SolicitudTile({super.key, required this.item});
  final SolicitudItem item;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        leading: const CircleAvatar(backgroundColor: AppColors.softRed, child: Icon(Icons.assignment, color: AppColors.red)),
        title: Text(item.expediente, style: const TextStyle(fontWeight: FontWeight.w800)),
        subtitle: Text('${item.cliente} · ${item.plazo} meses'),
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: <Widget>[
            Text(money(item.monto), style: const TextStyle(fontWeight: FontWeight.w800)),
            StatusBadge(text: item.estado),
          ],
        ),
      ),
    );
  }
}

class InfoCard extends StatelessWidget {
  const InfoCard({super.key, required this.title, required this.rows});
  final String title;
  final Map<String, String> rows;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            const Divider(),
            ...rows.entries.map((e) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Expanded(child: Text(e.key, style: const TextStyle(color: AppColors.gray700))),
                      const SizedBox(width: 10),
                      Expanded(child: Text(e.value, textAlign: TextAlign.right, style: const TextStyle(fontWeight: FontWeight.w700))),
                    ],
                  ),
                )),
          ],
        ),
      ),
    );
  }
}

class MiniDataCard extends StatelessWidget {
  const MiniDataCard({super.key, required this.data, required this.primary, required this.secondary, required this.amount});
  final Map<String, dynamic> data;
  final String primary;
  final String secondary;
  final String amount;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        title: Text(textValue(data[primary]), style: const TextStyle(fontWeight: FontWeight.w800)),
        subtitle: Text(textValue(data[secondary])),
        trailing: Text(money(doubleValue(data[amount])), style: const TextStyle(fontWeight: FontWeight.w800)),
      ),
    );
  }
}

class ResultCard extends StatelessWidget {
  const ResultCard({super.key, required this.result});
  final Map<String, dynamic> result;

  @override
  Widget build(BuildContext context) {
    final resultado = textValue(result['resultado'], fallback: 'REVISAR');
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(resultado == 'APTO' ? Icons.check_circle : resultado == 'NO_PROCEDE' ? Icons.cancel : Icons.warning, color: badgeColor(resultado)),
                const SizedBox(width: 10),
                Text(resultado, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: badgeColor(resultado))),
              ],
            ),
            const SizedBox(height: 10),
            Text(textValue(result['motivo'])),
            const SizedBox(height: 10),
            InfoCard(title: 'Detalle', rows: <String, String>{
              'Puntaje': '${result['puntaje'] ?? 0}',
              'Calificación': textValue(result['calificacion']),
              'Capacidad pago': money(doubleValue(result['capacidad_pago'])),
              'Ratio endeudamiento': '${result['ratio_endeudamiento'] ?? 0}',
            }),
          ],
        ),
      ),
    );
  }
}

class StatusBadge extends StatelessWidget {
  const StatusBadge({super.key, required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: badgeColor(text).withOpacity(0.12), borderRadius: BorderRadius.circular(999)),
      child: Text(text.replaceAll('_', ' '), style: TextStyle(color: badgeColor(text), fontWeight: FontWeight.w700, fontSize: 11)),
    );
  }
}

class InfoPill extends StatelessWidget {
  const InfoPill({super.key, required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Icon(icon, size: 16, color: AppColors.red),
        const SizedBox(width: 4),
        Flexible(child: Text(text, style: const TextStyle(fontSize: 12, color: AppColors.gray700), overflow: TextOverflow.ellipsis)),
      ],
    );
  }
}

class ErrorBox extends StatelessWidget {
  const ErrorBox({super.key, required this.message});
  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: AppColors.danger.withOpacity(0.1), borderRadius: BorderRadius.circular(12)),
      child: Text(message, style: const TextStyle(color: AppColors.danger, fontWeight: FontWeight.w700)),
    );
  }
}


class WarningBox extends StatelessWidget {
  const WarningBox({super.key, required this.message});
  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: AppColors.warning.withOpacity(0.18), borderRadius: BorderRadius.circular(12)),
      child: Text(message, style: const TextStyle(color: AppColors.gray900, fontWeight: FontWeight.w700)),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.message});
  final String message;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: <Widget>[
            Icon(Icons.inbox_outlined, size: 42, color: Colors.grey.shade500),
            const SizedBox(height: 8),
            Text(message, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.gray700)),
          ],
        ),
      ),
    );
  }
}

Color badgeColor(String raw) {
  final value = raw.toLowerCase();
  if (value.contains('apto') || value.contains('aprobado') || value.contains('visitado') || value.contains('procesada')) return AppColors.success;
  if (value.contains('rechaz') || value.contains('no_procede') || value.contains('cerrado') || value.contains('perdida')) return AppColors.danger;
  if (value.contains('pendiente') || value.contains('revisar') || value.contains('enviado') || value.contains('evaluacion')) return AppColors.warning;
  return AppColors.red;
}

String money(num value) => 'S/ ${value.toStringAsFixed(2)}';

String readableError(Object? e) {
  if (e is ApiException) return e.message;
  return e?.toString().replaceFirst('Exception: ', '') ?? 'Error inesperado';
}

void showError(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(backgroundColor: AppColors.danger, content: Text(message)));
}

void showOk(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(backgroundColor: AppColors.success, content: Text(message)));
}

Map<String, dynamic> asMap(dynamic value) {
  if (value is Map<String, dynamic>) return value;
  if (value is Map) return value.map((key, val) => MapEntry('$key', val));
  return <String, dynamic>{};
}

List<Map<String, dynamic>> asList(dynamic value) {
  if (value is List) return value.map(asMap).toList();
  return <Map<String, dynamic>>[];
}

String textValue(dynamic value, {String fallback = ''}) {
  final text = value?.toString() ?? '';
  return text.trim().isEmpty ? fallback : text;
}

String? nullableText(dynamic value) {
  final text = value?.toString();
  if (text == null || text.trim().isEmpty || text == 'null') return null;
  return text;
}

double doubleValue(dynamic value) {
  if (value is num) return value.toDouble();
  return double.tryParse(value?.toString() ?? '') ?? 0;
}

bool boolValue(dynamic value) {
  if (value is bool) return value;
  if (value is num) return value != 0;
  final text = '$value'.trim().toLowerCase();
  return text == 'true' || text == '1' || text == 'si' || text == 'sí';
}

double? nullableDouble(dynamic value) {
  if (value == null) return null;
  if (value is num) return value.toDouble();
  return double.tryParse(value.toString());
}

int intValue(dynamic value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '') ?? 0;
}
