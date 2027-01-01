import 'dart:async';
import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:webview_windows/webview_windows.dart';

class MapboxBridgePage extends StatefulWidget {
  const MapboxBridgePage({
    this.accessToken,
    this.styleUrl = 'mapbox://styles/mapbox/streets-v12',
    this.center = const [21.0122, 52.2297],
    this.zoom = 11,
    super.key,
  });

  final String? accessToken;
  final String styleUrl;
  final List<double> center;
  final double zoom;

  @override
  State<MapboxBridgePage> createState() => _MapboxBridgePageState();
}

class _MapboxBridgePageState extends State<MapboxBridgePage> {
  final WebviewController _controller = WebviewController();
  StreamSubscription<dynamic>? _messageSub;
  bool _ready = false;
  String _lastEvent = 'Oczekiwanie na mapę...';

  static const String _token = String.fromEnvironment('MAPBOX_ACCESS_TOKEN');

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    if (_token.isEmpty || !_token.startsWith('pk.')) {
      setState(() => _lastEvent = 'Błąd: ustaw MAPBOX_ACCESS_TOKEN (pk....)');
      return;
    }

    await _controller.initialize();
    await _controller.setPopupWindowPolicy(WebviewPopupWindowPolicy.deny);

    _messageSub = _controller.webMessage.listen(_handleWebMessage);

    final html = await rootBundle.loadString('assets/mapbox_bridge_page.html');
    await _controller.loadStringContent(html);

    // Wyślij token i konfigurację dopiero po załadowaniu dokumentu
    await _sendInitMap();

    if (mounted) {
      setState(() => _ready = true);
    }
  }

  Future<void> _sendInitMap() async {
    final message = jsonEncode({
      'type': 'INIT_MAP',
      'payload': {
        'token': _token,
        'style': widget.styleUrl,
        'center': widget.center,
        'zoom': widget.zoom,
      },
    });

    // Bezpieczne przekazanie literału JSON przez executeScript (lub postWebMessage w nowszym API)
    final jsLiteral = jsonEncode(message);
    await _controller.executeScript('''
      window.dispatchEvent(new MessageEvent("message", { data: $jsLiteral }));
    ''');
  }

  void _handleWebMessage(dynamic raw) {
    if (raw is! String) return;

    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return;

      final type = decoded['type'];
      if (!mounted) return;

      setState(() {
        switch (type) {
          case 'load':
            _lastEvent = 'Mapa załadowana';
            break;
          case 'click':
            _lastEvent = 'Kliknięcie: ${decoded['lat']}, ${decoded['lng']}';
            break;
          case 'moveend':
            _lastEvent =
                'Widok: ${decoded['lat']}, ${decoded['lng']} (zoom ${decoded['zoom']})';
            break;
          case 'error':
            _lastEvent = 'Błąd mapy: ${decoded['message']}';
            break;
          default:
            break;
        }
      });
    } catch (_) {
      // Ignoruj niepoprawne ramki
    }
  }

  @override
  void dispose() {
    _messageSub?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(8),
          child: Text(_lastEvent),
        ),
        Expanded(
          child: _ready
              ? Webview(_controller)
              : const Center(child: CircularProgressIndicator()),
        ),
      ],
    );
  }
}