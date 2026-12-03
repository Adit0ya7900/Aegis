import 'package:material_ui/material_ui.dart';

import 'screens/auth_screen.dart';
import 'screens/home_shell.dart';
import 'services/api_service.dart';
import 'services/location_service.dart';
import 'services/socket_service.dart';
import 'theme/aegis_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const AegisApp());
}

class AegisApp extends StatefulWidget {
  const AegisApp({super.key});

  @override
  State<AegisApp> createState() => _AegisAppState();
}

class _AegisAppState extends State<AegisApp> {
  final _api = ApiService();
  final _locationService = LocationService();
  final _socketService = SocketService();

  bool _initializing = true;
  bool _authenticated = false;

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    await _api.init();
    if (_api.isAuthenticated) {
      try {
        final user = await _api.fetchMe();
        _authenticated = user != null;
      } catch (_) {
        _authenticated = false;
      }
    }
    if (mounted) {
      setState(() => _initializing = false);
    }
  }

  @override
  void dispose() {
    _socketService.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Aegis',
      debugShowCheckedModeBanner: false,
      theme: AegisTheme.lightTheme(),
      home: _initializing
          ? const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            )
          : _authenticated
              ? HomeShell(
                  api: _api,
                  locationService: _locationService,
                  socketService: _socketService,
                  onSignedOut: () => setState(() => _authenticated = false),
                )
              : AuthScreen(
                  api: _api,
                  locationService: _locationService,
                  onAuthenticated: () => setState(() => _authenticated = true),
                ),
    );
  }
}
