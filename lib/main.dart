import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

// CuisineCore Pro — APK igual al Space una-sola-version-mas-potente
// Estado 2026-12-27 21:03: Todos 19 / Operativo 10 / Administrativo 9,
// My Recipes 338, 938 recetas (Adara 77 / GO DELI 861), 3,220 insumos,
// 5,716 escandallo, eventos 0. Guardado en el teléfono (SharedPreferences).

const verde = Color(0xFF16A34A);
const verdeClaro = Color(0xFF84CC16);
const verdeOscuro = Color(0xFF166534);

class Modulo {
  final String id, nombre, sub, cat;
  final IconData icono;
  const Modulo(this.id, this.nombre, this.sub, this.cat, this.icono);
}

const modulos = <Modulo>[
  // Operativo (10)
  Modulo('recetas', 'Recetas', 'Adara · GO DELI', 'Operativo', Icons.menu_book),
  Modulo('myrecipes', 'My Recipes', 'Mis recetas', 'Operativo', Icons.favorite),
  Modulo('eventos_godeli', 'Eventos GO DELI', 'Light · Balanceado · Alto Rendimiento', 'Operativo', Icons.event),
  Modulo('eventos_adara', 'Eventos Adara', 'Por pax / porciones', 'Operativo', Icons.celebration),
  Modulo('produccion', 'Producción', 'Órdenes y partidas', 'Operativo', Icons.soup_kitchen),
  Modulo('pos', 'POS', 'Órdenes y cobro', 'Operativo', Icons.point_of_sale),
  Modulo('cocina', 'Cocina/KDS', 'Estados de orden', 'Operativo', Icons.restaurant),
  Modulo('calendario', 'Calendario', 'Tareas y entregas', 'Operativo', Icons.calendar_month),
  Modulo('menus', 'Menús/QR', 'Cartas y secciones', 'Operativo', Icons.qr_code_2),
  Modulo('miseenplace', 'Mise en Place', 'Fichas y subrecetas', 'Operativo', Icons.checklist),
  // Administrativo (9)
  Modulo('dashboard', 'Dashboard', 'Analítica', 'Administrativo', Icons.dashboard),
  Modulo('ingreso', 'Ingreso', 'Usuarios y roles', 'Administrativo', Icons.login),
  Modulo('insumos', 'Insumos', 'Catálogo y precios', 'Administrativo', Icons.inventory_2),
  Modulo('compras', 'Compras', 'Órdenes por proveedor', 'Administrativo', Icons.shopping_cart),
  Modulo('inventario', 'Inventario', 'Existencias y caducidades', 'Administrativo', Icons.warehouse),
  Modulo('proveedores', 'Proveedores', 'Contactos', 'Administrativo', Icons.local_shipping),
  Modulo('caja', 'Caja', 'Ingresos y egresos', 'Administrativo', Icons.payments),
  Modulo('reportes', 'Reportes', 'Costos y gráficas', 'Administrativo', Icons.bar_chart),
  Modulo('configuracion', 'Configuración', 'Negocio y redes', 'Administrativo', Icons.settings),
];

class Store extends ChangeNotifier {
  SharedPreferences? _p;
  bool dark = false;
  bool cargado = false;
  List<dynamic> recetas = [];
  List<dynamic> insumos = [];
  Map<String, dynamic> registros = {}; // modulo -> [registros]
  List<dynamic> usuarios = [
    {'nombre': 'Cristhian', 'rol': 'Admin', 'pin': '1991', 'activo': true}
  ];
  Map<String, String> redes = {'facebook': '', 'instagram': '', 'twitter': '', 'pinterest': '', 'whatsapp': ''};
  String usuarioActual = '';

  Map<int, dynamic> get insumoPorId => {for (var i in insumos) (i['id'] as num).toInt(): i};

  Future<void> cargar() async {
    _p = await SharedPreferences.getInstance();
    final raw = await rootBundle.loadString('assets/data.json');
    final data = jsonDecode(raw) as Map<String, dynamic>;
    recetas = List<dynamic>.from(data['recetas']);
    insumos = List<dynamic>.from(data['insumos']);
    dark = _p!.getBool('dark') ?? false;
    // aplicar ediciones guardadas en el teléfono
    final precios = jsonDecode(_p!.getString('precios') ?? '{}') as Map;
    for (var i in insumos) {
      final v = precios['${i['id']}'];
      if (v != null) i['precio'] = v;
    }
    final cant = jsonDecode(_p!.getString('cantidades') ?? '{}') as Map;
    for (var r in recetas) {
      final lista = cant['${r['id']}'];
      if (lista is List) {
        for (var j = 0; j < lista.length && j < (r['ingredientes'] as List).length; j++) {
          r['ingredientes'][j]['cantidad'] = lista[j];
          r['ingredientes'][j]['cantidadEstimada'] = false;
        }
      }
    }
    final nuevas = jsonDecode(_p!.getString('nuevasRecetas') ?? '[]') as List;
    recetas.addAll(nuevas);
    final elim = (jsonDecode(_p!.getString('recetasEliminadas') ?? '[]') as List).map((e) => '$e').toSet();
    recetas.removeWhere((r) => elim.contains('${r['id']}'));
    registros = Map<String, dynamic>.from(jsonDecode(_p!.getString('registros') ?? '{}'));
    final us = _p!.getString('usuarios');
    if (us != null) usuarios = List<dynamic>.from(jsonDecode(us));
    final rd = _p!.getString('redes');
    if (rd != null) redes = Map<String, String>.from(jsonDecode(rd));
    cargado = true;
    notifyListeners();
  }

  void guardar(String clave, Object valor) => _p?.setString(clave, jsonEncode(valor));
  void setDark(bool v) { dark = v; _p?.setBool('dark', v); notifyListeners(); }

  void guardarPrecio(dynamic insumo, double precio) {
    insumo['precio'] = precio;
    final precios = jsonDecode(_p!.getString('precios') ?? '{}') as Map;
    precios['${insumo['id']}'] = precio;
    guardar('precios', precios);
    notifyListeners();
  }

  void guardarCantidades(dynamic receta) {
    final cant = jsonDecode(_p!.getString('cantidades') ?? '{}') as Map;
    cant['${receta['id']}'] = [for (var i in receta['ingredientes']) i['cantidad']];
    guardar('cantidades', cant);
    notifyListeners();
  }

  void agregarReceta(Map<String, dynamic> r) {
    recetas.insert(0, r);
    final nuevas = jsonDecode(_p!.getString('nuevasRecetas') ?? '[]') as List;
    nuevas.insert(0, r);
    guardar('nuevasRecetas', nuevas);
    notifyListeners();
  }

  List<dynamic> listaDe(String modulo) =>
      List<dynamic>.from(registros[modulo] ?? []);
  void guardarLista(String modulo, List<dynamic> lista) {
    registros[modulo] = lista;
    guardar('registros', registros);
    notifyListeners();
  }

  double costoReceta(dynamic r) {
    final porId = insumoPorId;
    double total = 0;
    for (var ing in (r['ingredientes'] as List)) {
      final ins = ing['insumoId'] == null ? null : porId[(ing['insumoId'] as num).toInt()];
      if (ins == null) continue;
      final precio = (ins['precio'] as num?)?.toDouble() ?? 0;
      var cant = (ing['cantidad'] as num?)?.toDouble() ?? 0;
      final u = '${ing['unidad']}'.toLowerCase();
      final ui = '${ins['unidad']}'.toLowerCase();
      if ((u == 'g' && ui == 'kg') || (u == 'ml' && ui == 'l')) cant /= 1000;
      if ((u == 'kg' && ui == 'g') || (u == 'l' && ui == 'ml')) cant *= 1000;
      total += cant * precio;
    }
    return total;
  }

  int get totalEscandallo =>
      recetas.fold(0, (a, r) => a + (r['ingredientes'] as List).length);
  List<dynamic> get adara => recetas.where((r) => '${r['categoria']}'.contains('Adara')).toList();
  List<dynamic> get godeli => recetas.where((r) => !'${r['categoria']}'.contains('Adara')).toList();
  List<dynamic> get misRecetas => recetas.where((r) => r['categoria'] == 'Mis recetas').toList();
}

final store = Store();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await store.cargar();
  runApp(const App());
}

class App extends StatelessWidget {
  const App({super.key});
  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: store,
      builder: (_, __) => MaterialApp(
        title: 'CuisineCore Pro',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          brightness: store.dark ? Brightness.dark : Brightness.light,
          colorSchemeSeed: verde,
          scaffoldBackgroundColor: store.dark ? const Color(0xFF111111) : const Color(0xFFF2F2F2),
          useMaterial3: true,
        ),
        home: const Login(),
      ),
    );
  }
}

Widget logoCircular(double size, bool oscuro) {
  final img = Image.asset('assets/logo_circular.png', width: size, height: size, fit: BoxFit.cover);
  if (oscuro) return ClipOval(child: img);
  return ClipOval(
    child: ColorFiltered(
      colorFilter: const ColorFilter.matrix([-1,0,0,0,255, 0,-1,0,0,255, 0,0,-1,0,255, 0,0,0,1,0]),
      child: img,
    ),
  );
}

Widget redesSociales(BuildContext context, {required bool oscuro}) {
  final items = [
    ('facebook', Icons.facebook, 'Facebook'),
    ('instagram', Icons.camera_alt, 'Instagram'),
    ('twitter', Icons.alternate_email, 'Twitter'),
    ('pinterest', Icons.push_pin, 'Pinterest'),
  ];
  return Row(mainAxisSize: MainAxisSize.min, children: [
    for (var (clave, icono, nombre) in items)
      Padding(
        padding: const EdgeInsets.only(right: 8),
        child: InkWell(
          onTap: () async {
            final url = store.redes[clave] ?? '';
            if (url.isEmpty) {
              ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('$nombre: carga el enlace en Configuración > Mis redes')));
            } else {
              await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
            }
          },
          child: Opacity(
            opacity: (store.redes[clave] ?? '').isEmpty ? 0.45 : 1,
            child: CircleAvatar(
              radius: 16,
              backgroundColor: oscuro ? Colors.white : Colors.black,
              child: Icon(icono, size: 17, color: oscuro ? Colors.black : Colors.white),
            ),
          ),
        ),
      ),
  ]);
}

Widget botonTema({bool vertical = false}) {
  return GestureDetector(
    onTap: () => store.setDark(!store.dark),
    child: Container(
      width: vertical ? 22 : 44,
      height: vertical ? 44 : 22,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: store.dark ? Colors.white54 : Colors.black54),
        color: store.dark ? Colors.white10 : Colors.black.withOpacity(0.06),
      ),
      child: Stack(children: [
        Center(child: Container(
          width: vertical ? 2 : 34, height: vertical ? 34 : 2,
          color: store.dark ? Colors.white38 : Colors.black38)),
        AnimatedAlign(
          duration: const Duration(milliseconds: 250),
          alignment: store.dark
              ? (vertical ? Alignment.topCenter : Alignment.centerLeft)
              : (vertical ? Alignment.bottomCenter : Alignment.centerRight),
          child: Container(
            width: 18, height: 18, margin: const EdgeInsets.all(2),
            decoration: BoxDecoration(shape: BoxShape.circle,
                color: store.dark ? const Color(0xFF333333) : const Color(0xFFC4C4C4),
                border: Border.all(color: store.dark ? Colors.white : Colors.black)),
          ),
        ),
      ]),
    ),
  );
}

class Login extends StatefulWidget {
  const Login({super.key});
  @override
  State<Login> createState() => _LoginState();
}

class _LoginState extends State<Login> {
  bool registro = false;
  final pin = TextEditingController();
  final nombre = TextEditingController();
  String rol = 'Cocinero';
  String usuario = 'Cristhian';

  void entrar() {
    final u = store.usuarios.where((e) => e['nombre'] == usuario && e['activo'] == true).toList();
    if (u.isNotEmpty && '${u.first['pin']}' == pin.text.trim()) {
      store.usuarioActual = usuario;
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const Opciones()));
    } else {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('PIN incorrecto')));
    }
  }

  void registrarse() {
    if (nombre.text.trim().isEmpty || pin.text.trim().length < 4) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Escribe tu nombre y un PIN de 4 dígitos')));
      return;
    }
    store.usuarios.add({'nombre': nombre.text.trim(), 'rol': rol, 'pin': pin.text.trim(), 'activo': false});
    store.guardar('usuarios', store.usuarios);
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Cuenta creada, pendiente de que el administrador la active en Ingreso')));
    setState(() => registro = false);
  }

  @override
  Widget build(BuildContext context) {
    final oscuro = store.dark;
    final fg = oscuro ? Colors.white : Colors.black;
    final ahora = DateTime.now();
    final hora = '${ahora.hour.toString().padLeft(2, '0')}:${ahora.minute.toString().padLeft(2, '0')}';
    final activos = store.usuarios.where((e) => e['activo'] == true).toList();
    return Scaffold(
      body: Stack(children: [
        Positioned.fill(child: Image.asset(
          oscuro ? 'assets/textura_oscura.jpg' : 'assets/textura_clara.jpg',
          repeat: ImageRepeat.repeat, fit: BoxFit.none, scale: 2.5)),
        SafeArea(
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                Text('Ingreso', style: TextStyle(color: fg, fontSize: 12)),
                Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text(hora, style: TextStyle(color: fg, fontSize: 15, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 4),
                  botonTema(),
                ]),
              ]),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 28),
                child: Column(children: [
                  const SizedBox(height: 18),
                  Text('CUISINECORE PRO',
                      style: TextStyle(color: fg, fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: 1)),
                  const SizedBox(height: 8),
                  logoCircular(72, oscuro),
                  const SizedBox(height: 12),
                  Text('Bienvenido', style: TextStyle(color: fg, fontSize: 16)),
                  Text('Todos tus libros en una sola versión · una sola sesión',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: fg.withOpacity(0.7), fontSize: 11)),
                  const SizedBox(height: 18),
                  Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    for (var (t, v) in [('Iniciar sesión', false), ('Registrarse', true)])
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: ChoiceChip(
                          label: Text(t, style: const TextStyle(fontSize: 12)),
                          selected: registro == v,
                          selectedColor: verde,
                          onSelected: (_) => setState(() => registro = v),
                        ),
                      ),
                  ]),
                  const SizedBox(height: 16),
                  if (!registro) ...[
                    Align(alignment: Alignment.centerLeft,
                        child: Text('¿Quién entra?', style: TextStyle(color: fg, fontSize: 12))),
                    DropdownButton<String>(
                      value: activos.any((e) => e['nombre'] == usuario) ? usuario : null,
                      isExpanded: true,
                      dropdownColor: oscuro ? const Color(0xFF222222) : Colors.white,
                      style: TextStyle(color: fg),
                      items: [for (var u in activos)
                        DropdownMenuItem(value: '${u['nombre']}',
                            child: Text('${u['nombre']} · ${u['rol']}'))],
                      onChanged: (v) => setState(() => usuario = v ?? usuario),
                    ),
                  ] else ...[
                    TextField(controller: nombre, style: TextStyle(color: fg),
                        decoration: InputDecoration(labelText: 'Nombre',
                            labelStyle: TextStyle(color: fg.withOpacity(0.7)))),
                    DropdownButton<String>(
                      value: rol, isExpanded: true,
                      dropdownColor: oscuro ? const Color(0xFF222222) : Colors.white,
                      style: TextStyle(color: fg),
                      items: const [
                        DropdownMenuItem(value: 'Compras', child: Text('Compras')),
                        DropdownMenuItem(value: 'Cocinero', child: Text('Cocinero')),
                      ],
                      onChanged: (v) => setState(() => rol = v ?? rol),
                    ),
                  ],
                  const SizedBox(height: 10),
                  TextField(
                    controller: pin,
                    keyboardType: TextInputType.number,
                    obscureText: false,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: verde, fontSize: 24, letterSpacing: 8, fontWeight: FontWeight.bold),
                    decoration: InputDecoration(
                      labelText: 'PIN',
                      labelStyle: TextStyle(color: fg.withOpacity(0.7), letterSpacing: 0),
                    ),
                    onSubmitted: (_) => registro ? registrarse() : entrar(),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      style: FilledButton.styleFrom(backgroundColor: verde),
                      onPressed: registro ? registrarse : entrar,
                      child: Text(registro ? 'Registrarse' : 'Entrar'),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text('© 2026 Cristhian Linares · Versión 1.0',
                      style: TextStyle(color: fg.withOpacity(0.6), fontSize: 10)),
                ]),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
              child: Align(alignment: Alignment.centerLeft,
                  child: redesSociales(context, oscuro: oscuro)),
            ),
          ]),
        ),
      ]),
    );
  }
}

// ---------- Shell: barra izquierda + menú superior + pie ----------
class Shell extends StatelessWidget {
  final String titulo;
  final String filtro;
  final ValueChanged<String> onFiltro;
  final Widget child;
  const Shell({super.key, required this.titulo, required this.filtro,
      required this.onFiltro, required this.child});

  @override
  Widget build(BuildContext context) {
    final oscuro = store.dark;
    final fg = oscuro ? Colors.white : Colors.black;
    return Scaffold(
      endDrawer: Drawer(
        child: SafeArea(child: ListView(children: [
          const Padding(padding: EdgeInsets.all(14),
              child: Text('Menú', style: TextStyle(fontWeight: FontWeight.bold))),
          for (var m in modulos.where((m) => filtro == 'Todos' || m.cat == filtro))
            ListTile(
              leading: Icon(m.icono, color: m.cat == 'Administrativo' ? verde : null),
              title: Text(m.nombre, style: const TextStyle(fontSize: 13)),
              subtitle: Text(m.sub, style: const TextStyle(fontSize: 10)),
              onTap: () {
                Navigator.pop(context);
                abrirModulo(context, m);
              },
            ),
        ])),
      ),
      body: Stack(children: [
        if (!oscuro)
          Positioned.fill(child: Image.asset('assets/fondo_puntos.jpg',
              repeat: ImageRepeat.repeat, fit: BoxFit.none, scale: 2)),
        SafeArea(
          child: Row(children: [
            // Barra izquierda: Operativo / Administrativo sin icono
            Container(
              width: 46,
              decoration: BoxDecoration(
                color: (oscuro ? Colors.black : Colors.white).withOpacity(0.55),
                border: Border(right: BorderSide(color: fg.withOpacity(0.12))),
              ),
              child: Column(children: [
                const SizedBox(height: 10),
                for (var f in ['Todos', 'Operativo', 'Administrativo'])
                  InkWell(
                    onTap: () => onFiltro(f),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      child: RotatedBox(
                        quarterTurns: 3,
                        child: Text(f,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: filtro == f ? FontWeight.bold : FontWeight.normal,
                              color: filtro == f ? verde : fg.withOpacity(0.65),
                            )),
                      ),
                    ),
                  ),
                const Spacer(),
                botonTema(vertical: true),
                const SizedBox(height: 12),
                IconButton(
                  tooltip: 'Cerrar sesión',
                  icon: Icon(Icons.logout, size: 19, color: fg),
                  onPressed: () => Navigator.pushAndRemoveUntil(context,
                      MaterialPageRoute(builder: (_) => const Login()), (_) => false),
                ),
                const SizedBox(height: 8),
              ]),
            ),
            Expanded(
              child: Column(children: [
                // Menú superior: logo izquierda semitransparente
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 8, 4),
                  child: Row(children: [
                    Opacity(opacity: 0.55, child: Row(mainAxisSize: MainAxisSize.min, children: [
                      logoCircular(26, oscuro),
                      const SizedBox(width: 6),
                      Text('CUISINECORE PRO',
                          style: TextStyle(color: fg, fontSize: 11, fontWeight: FontWeight.w800)),
                    ])),
                    const Spacer(),
                    Builder(builder: (ctx) => IconButton(
                      tooltip: 'Menú lateral derecho',
                      icon: Icon(Icons.add_circle_outline, color: fg),
                      onPressed: () => Scaffold.of(ctx).openEndDrawer(),
                    )),
                  ]),
                ),
                Align(alignment: Alignment.centerLeft,
                  child: Padding(padding: const EdgeInsets.only(left: 12),
                    child: Text(titulo,
                        style: TextStyle(color: fg, fontSize: 17, fontWeight: FontWeight.bold)))),
                Expanded(child: child),
                // Pie
                Container(
                  padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
                  decoration: BoxDecoration(
                    color: (oscuro ? Colors.black : Colors.white).withOpacity(0.45),
                    border: Border(top: BorderSide(color: fg.withOpacity(0.1))),
                  ),
                  child: Row(children: [
                    redesSociales(context, oscuro: oscuro),
                    const Spacer(),
                    Text('© 2026 Cristhian Linares · v1.0',
                        style: TextStyle(color: fg.withOpacity(0.6), fontSize: 9)),
                  ]),
                ),
              ]),
            ),
          ]),
        ),
      ]),
    );
  }
}

void abrirModulo(BuildContext context, Modulo m) {
  Navigator.push(context, MaterialPageRoute(builder: (_) => PantallaModulo(modulo: m)));
}

class Opciones extends StatefulWidget {
  const Opciones({super.key});
  @override
  State<Opciones> createState() => _OpcionesState();
}

class _OpcionesState extends State<Opciones> {
  String filtro = 'Todos';
  int conteo(Modulo m) => switch (m.id) {
        'recetas' => store.recetas.length,
        'myrecipes' => store.misRecetas.length,
        'insumos' => store.insumos.length,
        'eventos_godeli' || 'eventos_adara' => store.listaDe(m.id).length,
        _ => store.listaDe(m.id).length,
      };

  @override
  Widget build(BuildContext context) {
    final lista = modulos.where((m) => filtro == 'Todos' || m.cat == filtro).toList();
    final columnas = filtro == 'Operativo' ? 3 : 6;
    return Shell(
      titulo: '¿A dónde quieres ir?',
      filtro: filtro,
      onFiltro: (f) => setState(() => filtro = f),
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
          child: Row(children: [
            for (var f in ['Todos', 'Operativo', 'Administrativo'])
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(
                  label: Text('$f ${f == 'Todos' ? 19 : f == 'Operativo' ? 10 : 9}',
                      style: const TextStyle(fontSize: 11)),
                  selected: filtro == f,
                  selectedColor: verde,
                  onSelected: (_) => setState(() => filtro = f),
                ),
              ),
          ]),
        ),
        Expanded(
          child: GridView.builder(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columnas, crossAxisSpacing: 6, mainAxisSpacing: 6,
              childAspectRatio: columnas == 6 ? 0.72 : 0.95),
            itemCount: lista.length,
            itemBuilder: (_, i) {
              final m = lista[i];
              final negro = m.cat == 'Administrativo';
              final fg = negro ? Colors.white : (store.dark ? Colors.white : Colors.black);
              return InkWell(
                onTap: () => abrirModulo(context, m),
                child: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: negro ? Colors.black : (store.dark ? const Color(0xFF1E1E1E) : Colors.white),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: fg.withOpacity(0.12)),
                  ),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Icon(m.icono, size: columnas == 6 ? 18 : 26, color: verde),
                    const SizedBox(height: 4),
                    Text(m.nombre, textAlign: TextAlign.center, maxLines: 2,
                        style: TextStyle(color: fg, fontSize: columnas == 6 ? 8.5 : 12,
                            fontWeight: FontWeight.bold)),
                    if (columnas == 3)
                      Text(m.sub, textAlign: TextAlign.center, maxLines: 2,
                          style: TextStyle(color: fg.withOpacity(0.6), fontSize: 9)),
                    const SizedBox(height: 3),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                      decoration: BoxDecoration(color: verde.withOpacity(0.18),
                          borderRadius: BorderRadius.circular(10)),
                      child: Text('${conteo(m)}',
                          style: const TextStyle(color: verde, fontSize: 9, fontWeight: FontWeight.bold)),
                    ),
                  ]),
                ),
              );
            },
          ),
        ),
      ]),
    );
  }
}

// ---------- Gráficas verdes ----------
class GraficaBarras extends StatelessWidget {
  final List<double> valores;
  final List<String> etiquetas;
  const GraficaBarras({super.key, required this.valores, required this.etiquetas});
  @override
  Widget build(BuildContext context) {
    final maxV = valores.isEmpty ? 1.0 : valores.reduce(max);
    final tonos = [verdeOscuro, verde, verdeClaro, const Color(0xFF4ADE80), const Color(0xFF22C55E)];
    return SizedBox(height: 130, child: Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (var i = 0; i < valores.length; i++)
          Expanded(child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
            Text(valores[i].toStringAsFixed(0), style: const TextStyle(fontSize: 9)),
            const SizedBox(height: 3),
            Container(
              height: maxV == 0 ? 4 : 78 * (valores[i] / maxV) + 4,
              margin: const EdgeInsets.symmetric(horizontal: 5),
              decoration: BoxDecoration(color: tonos[i % tonos.length],
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(6))),
            ),
            const SizedBox(height: 4),
            Text(etiquetas[i], style: const TextStyle(fontSize: 8), maxLines: 1,
                overflow: TextOverflow.ellipsis),
          ])),
      ],
    ));
  }
}

class DonaVerde extends StatelessWidget {
  final List<double> valores;
  final String centro;
  const DonaVerde({super.key, required this.valores, required this.centro});
  @override
  Widget build(BuildContext context) {
    return SizedBox(width: 130, height: 130, child: Stack(alignment: Alignment.center, children: [
      CustomPaint(size: const Size(130, 130), painter: _DonaPainter(valores)),
      Text(centro, textAlign: TextAlign.center,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
    ]));
  }
}

class _DonaPainter extends CustomPainter {
  final List<double> valores;
  _DonaPainter(this.valores);
  @override
  void paint(Canvas canvas, Size size) {
    final tonos = [verdeOscuro, verde, verdeClaro, const Color(0xFF4ADE80), const Color(0xFFBBF7D0)];
    final total = valores.fold(0.0, (a, b) => a + b);
    final rect = Offset.zero & size;
    var inicio = -pi / 2;
    for (var i = 0; i < valores.length; i++) {
      final barrido = total == 0 ? 0.0 : (valores[i] / total) * 2 * pi;
      canvas.drawArc(rect.deflate(14), inicio, barrido, false,
          Paint()..color = tonos[i % tonos.length]..style = PaintingStyle.stroke..strokeWidth = 22);
      inicio += barrido;
    }
  }
  @override
  bool shouldRepaint(covariant CustomPainter old) => true;
}

Widget tarjeta(String titulo, Widget child) => Card(
      margin: const EdgeInsets.fromLTRB(12, 6, 12, 6),
      child: Padding(padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(titulo, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
          const SizedBox(height: 8),
          child,
        ])),
    );

// ---------- Pantalla de módulo ----------
class PantallaModulo extends StatefulWidget {
  final Modulo modulo;
  const PantallaModulo({super.key, required this.modulo});
  @override
  State<PantallaModulo> createState() => _PantallaModuloState();
}

class _PantallaModuloState extends State<PantallaModulo> {
  String filtro = 'Todos';
  String busqueda = '';
  String bloque = 'GO DELI';

  @override
  Widget build(BuildContext context) {
    final m = widget.modulo;
    return Shell(
      titulo: m.nombre, filtro: filtro,
      onFiltro: (f) => setState(() => filtro = f),
      child: AnimatedBuilder(animation: store, builder: (_, __) => _contenido(m)),
    );
  }

  Widget _contenido(Modulo m) {
    switch (m.id) {
      case 'dashboard': return _dashboard();
      case 'reportes': return _reportes();
      case 'insumos': return _insumos();
      case 'recetas': return _recetas(false);
      case 'myrecipes': return _recetas(true);
      case 'miseenplace': return _miseenplace();
      case 'ingreso': return _ingreso();
      case 'configuracion': return _config();
      case 'cocina': return _cocina();
      case 'caja': return _caja();
      default: return _generico(m);
    }
  }

  Widget _buscador(String hint) => Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
        child: TextField(
          decoration: InputDecoration(hintText: hint, prefixIcon: const Icon(Icons.search),
              isDense: true, border: OutlineInputBorder(borderRadius: BorderRadius.circular(24))),
          onChanged: (v) => setState(() => busqueda = v.toLowerCase()),
        ),
      );

  Widget _dashboard() {
    final caja = store.listaDe('caja');
    double ingresos = 0, egresos = 0;
    for (var c in caja) {
      final monto = double.tryParse('${c['monto']}') ?? 0;
      if ('${c['tipo']}'.toLowerCase().startsWith('i')) { ingresos += monto; } else { egresos += monto; }
    }
    return ListView(children: [
      tarjeta('Balance total', Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('\$${(ingresos - egresos).toStringAsFixed(2)}',
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: verde)),
        Text(caja.isEmpty
            ? 'Sin movimientos reales todavía: captura en Caja, POS, Compras o Eventos.'
            : 'Ingresos \$${ingresos.toStringAsFixed(2)} · Egresos \$${egresos.toStringAsFixed(2)}',
            style: const TextStyle(fontSize: 11)),
      ])),
      tarjeta('Recetas por bloque', Row(children: [
        DonaVerde(valores: [store.godeli.length.toDouble(), store.adara.length.toDouble()],
            centro: '${store.recetas.length}\nrecetas'),
        const SizedBox(width: 14),
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('GO DELI · ${store.godeli.length}'),
          Text('Adara · ${store.adara.length}'),
          Text('My Recipes · ${store.misRecetas.length}'),
          Text('Insumos · ${store.insumos.length}'),
          Text('Escandallo · ${store.totalEscandallo} renglones'),
          Text('Eventos · ${store.listaDe('eventos_godeli').length + store.listaDe('eventos_adara').length}'),
        ]),
      ])),
      tarjeta('Actividad por módulo', GraficaBarras(
        valores: [for (var id in ['compras', 'produccion', 'pos', 'caja', 'eventos_godeli'])
          store.listaDe(id).length.toDouble()],
        etiquetas: const ['Compras', 'Producción', 'POS', 'Caja', 'Eventos'],
      )),
      tarjeta('Insumos en \$0',
          Text('${store.insumos.where((i) => ((i['precio'] as num?) ?? 0) == 0).length} de ${store.insumos.length} insumos en \$0')),
    ]);
  }

  Widget _reportes() {
    final cats = <String, int>{};
    for (var r in store.recetas) cats['${r['categoria']}'] = (cats['${r['categoria']}'] ?? 0) + 1;
    final top = cats.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    return ListView(children: [
      tarjeta('Recetas por categoría', GraficaBarras(
        valores: [for (var e in top.take(6)) e.value.toDouble()],
        etiquetas: [for (var e in top.take(6)) e.key.split(' ').first],
      )),
      tarjeta('Resumen', Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (var e in top) Text('${e.key}: ${e.value}'),
        const Divider(),
        Text('Insumos: ${store.insumos.length} · Escandallo: ${store.totalEscandallo}'),
      ])),
    ]);
  }

  Widget _insumos() {
    final lista = store.insumos.where((i) =>
        busqueda.isEmpty || '${i['nombre']}'.toLowerCase().contains(busqueda)).toList();
    return Column(children: [
      _buscador('Buscar insumo (${store.insumos.length})'),
      Expanded(child: ListView.builder(
        itemCount: lista.length,
        itemBuilder: (_, i) {
          final ins = lista[i];
          final precio = (ins['precio'] as num?)?.toDouble() ?? 0;
          return ListTile(
            dense: true,
            title: Text('${ins['nombre']}', style: const TextStyle(fontSize: 12)),
            subtitle: Text('${ins['categoria']} · ${ins['unidad']}'
                '${ins['precioWeb'] == true ? ' · precio web · por confirmar' : ''}',
                style: const TextStyle(fontSize: 10)),
            trailing: Text('\$${precio.toStringAsFixed(2)}',
                style: TextStyle(color: precio == 0 ? null : verde, fontWeight: FontWeight.bold)),
            onTap: () => _editarInsumo(ins),
          );
        },
      )),
    ]);
  }

  void _editarInsumo(dynamic ins) {
    final ctrl = TextEditingController(text: '${ins['precio']}');
    showDialog(context: context, builder: (_) => AlertDialog(
      title: Text('${ins['nombre']}', style: const TextStyle(fontSize: 14)),
      content: TextField(controller: ctrl, keyboardType: TextInputType.number,
          decoration: InputDecoration(labelText: 'Precio por ${ins['unidad']} (MXN)')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: verde),
          onPressed: () {
            store.guardarPrecio(ins, double.tryParse(ctrl.text) ?? 0);
            Navigator.pop(context);
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                content: Text('Precio guardado en el teléfono; recostea las recetas que lo usan')));
          },
          child: const Text('Guardar cambios'),
        ),
      ],
    ));
  }

  Widget _recetas(bool soloMis) {
    var base = soloMis ? store.misRecetas : (bloque == 'Adara' ? store.adara : store.godeli);
    final lista = base.where((r) =>
        busqueda.isEmpty || '${r['nombre']}'.toLowerCase().contains(busqueda)).toList();
    return Column(children: [
      if (!soloMis)
        Padding(padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: Row(children: [
            for (var b in ['GO DELI', 'Adara'])
              Padding(padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(
                  label: Text('$b ${b == 'Adara' ? store.adara.length : store.godeli.length}',
                      style: const TextStyle(fontSize: 11)),
                  selected: bloque == b, selectedColor: verde,
                  onSelected: (_) => setState(() => bloque = b),
                )),
            const Spacer(),
            IconButton(tooltip: 'Nueva receta', icon: const Icon(Icons.add_circle, color: verde),
                onPressed: _nuevaReceta),
          ])),
      _buscador(soloMis ? 'Buscar en My Recipes (${store.misRecetas.length})' : 'Buscar receta'),
      Expanded(child: ListView.builder(
        itemCount: lista.length,
        itemBuilder: (_, i) {
          final r = lista[i];
          return ListTile(
            dense: true,
            leading: const Icon(Icons.restaurant_menu, color: verde, size: 20),
            title: Text('${r['nombre']}', style: const TextStyle(fontSize: 12)),
            subtitle: Text('${r['categoria']} · ${r['codigo'] ?? ''} · ${(r['ingredientes'] as List).length} ingredientes',
                style: const TextStyle(fontSize: 10)),
            trailing: Text('\$${store.costoReceta(r).toStringAsFixed(2)}',
                style: const TextStyle(color: verde, fontWeight: FontWeight.bold, fontSize: 12)),
            onTap: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => DetalleReceta(receta: r))),
          );
        },
      )),
    ]);
  }

  void _nuevaReceta() {
    final nombre = TextEditingController();
    showDialog(context: context, builder: (_) => AlertDialog(
      title: const Text('Nueva receta'),
      content: TextField(controller: nombre, decoration: const InputDecoration(labelText: 'Nombre')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: verde),
          onPressed: () {
            if (nombre.text.trim().isEmpty) return;
            store.agregarReceta({
              'id': DateTime.now().millisecondsSinceEpoch,
              'nombre': nombre.text.trim(), 'categoria': 'Mis recetas',
              'codigo': '', 'descripcion': '', 'porciones': 1,
              'preparacion': '', 'notas': '', 'alergenos': '',
              'favorita': false, 'precioVenta': null, 'rendimiento': '',
              'ingredientes': [],
            });
            Navigator.pop(context);
          },
          child: const Text('Guardar'),
        ),
      ],
    ));
  }

  Widget _miseenplace() {
    final lista = store.recetas.where((r) =>
        '${r['categoria']}'.contains('Mise en Place') &&
        (busqueda.isEmpty || '${r['nombre']}'.toLowerCase().contains(busqueda))).toList();
    return Column(children: [
      _buscador('Buscar ficha / subreceta (${lista.length})'),
      Expanded(child: ListView.builder(
        itemCount: lista.length,
        itemBuilder: (_, i) => ListTile(
          dense: true,
          title: Text('${lista[i]['nombre']}', style: const TextStyle(fontSize: 12)),
          subtitle: Text('${lista[i]['categoria']} · ${lista[i]['codigo'] ?? ''}',
              style: const TextStyle(fontSize: 10)),
          onTap: () => Navigator.push(context,
              MaterialPageRoute(builder: (_) => DetalleReceta(receta: lista[i]))),
        ),
      )),
    ]);
  }

  Widget _ingreso() {
    return ListView(children: [
      tarjeta('Usuarios', Column(children: [
        for (var u in store.usuarios)
          ListTile(
            dense: true,
            leading: const Icon(Icons.person, color: verde),
            title: Text('${u['nombre']} · ${u['rol']}'),
            subtitle: Text(u['activo'] == true ? 'Activo' : 'Pendiente de activación'),
            trailing: u['activo'] == true ? null : FilledButton(
              style: FilledButton.styleFrom(backgroundColor: verde),
              onPressed: () {
                u['activo'] = true;
                store.guardar('usuarios', store.usuarios);
                setState(() {});
              },
              child: const Text('Activar'),
            ),
          ),
      ])),
      tarjeta('Sesión', Text('Entró: ${store.usuarioActual} · Admin activa cuentas pendientes aquí.')),
    ]);
  }

  Widget _config() {
    final ctrls = {for (var k in store.redes.keys) k: TextEditingController(text: store.redes[k])};
    return ListView(children: [
      tarjeta('Negocio', const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('CuisineCore Pro · Cristhian Linares'),
        Text('Moneda: MXN · Impuesto: 16% · Versión 1.0'),
      ])),
      tarjeta('Mis redes', Column(children: [
        for (var k in ['facebook', 'instagram', 'twitter', 'pinterest', 'whatsapp'])
          Padding(padding: const EdgeInsets.only(bottom: 8),
            child: TextField(controller: ctrls[k],
                decoration: InputDecoration(labelText: k, isDense: true))),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: verde),
          onPressed: () {
            for (var k in ctrls.keys) store.redes[k] = ctrls[k]!.text.trim();
            store.guardar('redes', store.redes);
            setState(() {});
            ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Redes guardadas en el teléfono')));
          },
          child: const Text('Guardar redes'),
        ),
      ])),
      tarjeta('Tema', Row(children: [
        const Text('Claro / oscuro  '), botonTema(),
      ])),
    ]);
  }

  Widget _cocina() {
    final ordenes = store.listaDe('pos');
    if (ordenes.isEmpty) {
      return const Center(child: Padding(padding: EdgeInsets.all(24),
        child: Text('Sin órdenes todavía. Crea una en POS y aparece aquí para Cocina/KDS.',
            textAlign: TextAlign.center)));
    }
    return ListView(children: [
      for (var i = 0; i < ordenes.length; i++)
        tarjeta('Orden ${i + 1} · ${ordenes[i]['mesa'] ?? ''}', Column(
          crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${ordenes[i]['platillo'] ?? ''} · estado: ${ordenes[i]['estado'] ?? 'Pendiente'}'),
            Wrap(spacing: 6, children: [
              for (var e in ['Pendiente', 'En preparación', 'Lista', 'Entregada'])
                ChoiceChip(label: Text(e, style: const TextStyle(fontSize: 10)),
                  selected: ordenes[i]['estado'] == e, selectedColor: verde,
                  onSelected: (_) {
                    ordenes[i]['estado'] = e;
                    store.guardarLista('pos', ordenes);
                  }),
            ]),
          ])),
    ]);
  }

  Widget _caja() => _generico(modulos.firstWhere((m) => m.id == 'caja'));

  // CRUD genérico persistente para el resto de módulos
  Widget _generico(Modulo m) {
    final campos = _camposDe(m.id);
    final lista = store.listaDe(m.id);
    return Column(children: [
      Padding(padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
        child: Row(children: [
          Expanded(child: Text(m.sub, style: const TextStyle(fontSize: 11))),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: verde),
            icon: const Icon(Icons.add, size: 16),
            label: const Text('Nuevo'),
            onPressed: () => _formulario(m, campos, null),
          ),
        ])),
      Expanded(child: lista.isEmpty
          ? Center(child: Padding(padding: const EdgeInsets.all(24),
              child: Text('Sin registros todavía en ${m.nombre}. Toca Nuevo para capturar; se guarda en el teléfono.',
                  textAlign: TextAlign.center)))
          : ListView.builder(
              itemCount: lista.length,
              itemBuilder: (_, i) {
                final r = lista[i] as Map;
                return Card(
                  margin: const EdgeInsets.fromLTRB(12, 4, 12, 4),
                  child: ListTile(
                    dense: true,
                    title: Text('${r[campos.first] ?? 'Registro'}',
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                    subtitle: Text(
                        [for (var c in campos.skip(1)) if ('${r[c] ?? ''}'.isNotEmpty) '$c: ${r[c]}'].join(' · '),
                        style: const TextStyle(fontSize: 10)),
                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                      IconButton(icon: const Icon(Icons.edit, color: verde, size: 18),
                          onPressed: () => _formulario(m, campos, i)),
                      IconButton(icon: const Icon(Icons.delete_outline, size: 18),
                          onPressed: () {
                            lista.removeAt(i);
                            store.guardarLista(m.id, lista);
                          }),
                    ]),
                  ),
                );
              },
            )),
    ]);
  }

  List<String> _camposDe(String id) => switch (id) {
        'eventos_godeli' => ['cliente', 'fecha', 'plan', 'comidas', 'precio', 'anticipo', 'whatsapp', 'notas'],
        'eventos_adara' => ['cliente', 'fecha', 'pax', 'precio', 'anticipo', 'whatsapp', 'notas'],
        'produccion' => ['orden', 'fecha', 'partida', 'receta', 'porciones', 'estado'],
        'pos' => ['mesa', 'platillo', 'cantidad', 'precio', 'estado'],
        'calendario' => ['titulo', 'fecha', 'hora', 'nota'],
        'menus' => ['nombre', 'seccion', 'precio', 'url_qr'],
        'compras' => ['proveedor', 'fecha', 'insumo', 'cantidad', 'precio', 'estado'],
        'inventario' => ['insumo', 'existencia', 'minimo', 'zona', 'caducidad'],
        'proveedores' => ['nombre', 'contacto', 'telefono', 'whatsapp', 'correo'],
        'caja' => ['concepto', 'tipo', 'fecha', 'metodo', 'monto'],
        _ => ['nombre', 'nota'],
      };

  void _formulario(Modulo m, List<String> campos, int? indice) {
    final lista = store.listaDe(m.id);
    final actual = indice == null ? <String, dynamic>{} : Map<String, dynamic>.from(lista[indice]);
    final ctrls = {for (var c in campos) c: TextEditingController(text: '${actual[c] ?? ''}')};
    if (m.id == 'eventos_godeli' && ctrls['plan']!.text.isEmpty) ctrls['plan']!.text = 'Balanceado';
    showDialog(context: context, builder: (_) => AlertDialog(
      title: Text('${indice == null ? 'Nuevo' : 'Editar'} · ${m.nombre}',
          style: const TextStyle(fontSize: 14)),
      content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        if (m.id == 'eventos_godeli')
          const Padding(padding: EdgeInsets.only(bottom: 8),
            child: Text('Plan: Light / Balanceado / Alto Rendimiento',
                style: TextStyle(fontSize: 11, color: verde))),
        for (var c in campos)
          Padding(padding: const EdgeInsets.only(bottom: 8),
            child: TextField(controller: ctrls[c],
                decoration: InputDecoration(labelText: c, isDense: true))),
      ])),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: verde),
          onPressed: () {
            final r = {for (var c in campos) c: ctrls[c]!.text.trim()};
            if (indice == null) { lista.insert(0, r); } else { lista[indice] = r; }
            store.guardarLista(m.id, lista);
            Navigator.pop(context);
          },
          child: const Text('Guardar'),
        ),
      ],
    ));
  }
}

// ---------- Detalle / ficha de receta ----------
class DetalleReceta extends StatefulWidget {
  final dynamic receta;
  const DetalleReceta({super.key, required this.receta});
  @override
  State<DetalleReceta> createState() => _DetalleRecetaState();
}

class _DetalleRecetaState extends State<DetalleReceta> {
  double escala = 1;
  @override
  Widget build(BuildContext context) {
    final r = widget.receta;
    final porId = store.insumoPorId;
    final costo = store.costoReceta(r);
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Text(
          '${r['nombre']}',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          softWrap: true,
          style: const TextStyle(fontSize: 14, height: 1.15),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 820),
            child: ListView(
              padding: const EdgeInsets.only(top: 4, bottom: 24),
              children: [
        tarjeta('Ficha técnica', Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${r['nombre']}',
              softWrap: true,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, height: 1.2)),
          const SizedBox(height: 6),
          Text('${r['categoria']} · ${r['codigo'] ?? ''}', softWrap: true),
          if ('${r['descripcion'] ?? ''}'.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text('${r['descripcion']}', softWrap: true),
          ],
          const SizedBox(height: 6),
          Text('Porciones: ${r['porciones'] ?? 1} · Costo escandallo: \$${costo.toStringAsFixed(2)}',
              softWrap: true,
              style: const TextStyle(color: verde, fontWeight: FontWeight.bold)),
          if ('${r['alergenos'] ?? ''}'.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text('Alérgenos: ${r['alergenos']}', softWrap: true),
          ],
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text('Escalar a:'),
              for (var e in [1.0, 2.0, 5.0, 10.0])
                ChoiceChip(
                  label: Text('x${e.toStringAsFixed(0)}'),
                  selected: escala == e,
                  selectedColor: verde,
                  visualDensity: VisualDensity.compact,
                  onSelected: (_) => setState(() => escala = e),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text('Costo escalado: \$${(costo * escala).toStringAsFixed(2)}',
              style: const TextStyle(color: verde)),
        ])),
        tarjeta('Escandallo', Column(children: [
          for (var ing in (r['ingredientes'] as List))
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              minLeadingWidth: 0,
              title: Text(
                ing['insumoId'] != null && porId[(ing['insumoId'] as num).toInt()] != null
                    ? '${porId[(ing['insumoId'] as num).toInt()]['nombre']}'
                    : '${ing['nombreLibre']}',
                softWrap: true,
                style: const TextStyle(fontSize: 12, height: 1.2)),
              subtitle: Text(
                  '${(((ing['cantidad'] as num?) ?? 0) * escala).toStringAsFixed(3)} ${ing['unidad']}'
                  '${ing['cantidadEstimada'] == true ? ' · estimada web · por confirmar' : ''}',
                  softWrap: true,
                  style: const TextStyle(fontSize: 10, height: 1.2)),
              trailing: IconButton(
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                icon: const Icon(Icons.edit, color: verde, size: 17),
                onPressed: () => _editarCantidad(r, ing),
              ),
            ),
          if ((r['ingredientes'] as List).isEmpty)
            const Text('Sin escandallo capturado · pendiente'),
        ])),
        if ('${r['preparacion'] ?? ''}'.isNotEmpty)
          tarjeta('Preparación', Text('${r['preparacion']}', softWrap: true)),
        if ('${r['notas'] ?? ''}'.isNotEmpty)
          tarjeta('Notas', Text('${r['notas']}', softWrap: true)),
        Padding(padding: const EdgeInsets.all(12),
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: verde,
              minimumSize: const Size.fromHeight(48),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            ),
            icon: const Icon(Icons.shopping_cart),
            label: const Text('Usar receta · agregar a Compras',
                softWrap: true, textAlign: TextAlign.center),
            onPressed: () {
              final compras = store.listaDe('compras');
              for (var ing in (r['ingredientes'] as List)) {
                final nombre = ing['insumoId'] != null &&
                        porId[(ing['insumoId'] as num).toInt()] != null
                    ? '${porId[(ing['insumoId'] as num).toInt()]['nombre']}'
                    : '${ing['nombreLibre']}';
                compras.insert(0, {
                  'proveedor': '', 'fecha': '', 'insumo': nombre,
                  'cantidad': '${(((ing['cantidad'] as num?) ?? 0) * escala).toStringAsFixed(3)} ${ing['unidad']}',
                  'precio': '', 'estado': 'Pendiente',
                });
              }
              store.guardarLista('compras', compras);
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                  content: Text('Ingredientes agregados a Compras, guardado en el teléfono')));
            },
          )),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _editarCantidad(dynamic r, dynamic ing) {
    final ctrl = TextEditingController(text: '${ing['cantidad']}');
    showDialog(context: context, builder: (_) => AlertDialog(
      title: const Text('Cantidad', style: TextStyle(fontSize: 14)),
      content: TextField(controller: ctrl, keyboardType: TextInputType.number,
          decoration: InputDecoration(labelText: 'Cantidad (${ing['unidad']})')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: verde),
          onPressed: () {
            ing['cantidad'] = double.tryParse(ctrl.text) ?? ing['cantidad'];
            ing['cantidadEstimada'] = false;
            store.guardarCantidades(r);
            setState(() {});
            Navigator.pop(context);
          },
          child: const Text('Guardar'),
        ),
      ],
    ));
  }
}
