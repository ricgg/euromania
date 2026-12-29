import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'domain.dart';
import 'stats.dart';
import 'store.dart';

/// What the page in assets/chart is given (`ChartInput` in chart-web/src/host.ts).
Map<String, Object?> chartInput(List<ValuePoint> history, Span span, {required String title, required String drawings, required bool dark}) => {
  'title': title,
  'points': [for (final p in history) {'time': DateTime.utc(p.day.year, p.day.month, p.day.day).millisecondsSinceEpoch ~/ 1000, 'value': p.potential, 'face': p.facial}],
  'drawings': jsonDecode(drawings), 'range': span.code, 'theme': dark ? 'dark' : 'light', 'lang': isEnglish ? 'en' : 'es',
};

/// The value of the collection full screen, on TradingView's Lightweight Charts with Eraria's drawing tools. See chart-web/.
class FullChartPage extends StatefulWidget {
  const FullChartPage(this.store, this.history, this.span, {super.key});
  final Store store;
  final List<ValuePoint> history;
  final Span span;
  @override
  State<FullChartPage> createState() => _FullChartPageState();
}

class _FullChartPageState extends State<FullChartPage> {
  late final WebViewController web = WebViewController()
    ..setJavaScriptMode(JavaScriptMode.unrestricted)
    // It is all in the app: the page has nowhere to go.
    ..setNavigationDelegate(NavigationDelegate(onNavigationRequest: (r) => r.url.startsWith('file:') ? NavigationDecision.navigate : NavigationDecision.prevent))
    ..addJavaScriptChannel('Host', onMessageReceived: (m) => _receive(jsonDecode(m.message) as Map));
  bool started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    web.setBackgroundColor(Theme.of(context).colorScheme.surface);
    if (!started) { started = true; web.loadFlutterAsset('assets/chart/index.html'); }
  }

  void _receive(Map m) {
    if (!mounted) return;
    switch (m['type']) {
      case 'ready':
        final input = chartInput(widget.history, widget.span, title: t('Valor de mi colección', 'Value of my collection'), drawings: widget.store.drawings, dark: Theme.of(context).brightness == Brightness.dark);
        web.runJavaScript('window.startChart(${jsonEncode(input)})');
      case 'drawings': widget.store.setDrawings(jsonEncode(m['drawings']));
      case 'close': Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (done, _) async {
      if (done) return;
      final navigator = Navigator.of(context);
      // First it puts away what is open in the chart; only then does it close.
      final Object? used;
      try { used = await web.runJavaScriptReturningResult('!!(window.onHostBack && window.onHostBack())'); } catch (_) { if (mounted) navigator.pop(); return; }
      if (mounted && '$used' != 'true' && '$used' != '1') navigator.pop();
    },
    child: Scaffold(body: SafeArea(child: WebViewWidget(controller: web))),
  );
}
