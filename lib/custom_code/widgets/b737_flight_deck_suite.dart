// Automatic FlutterFlow imports
import '/flutter_flow/flutter_flow_theme.dart';
import '/flutter_flow/flutter_flow_util.dart';
import '/custom_code/widgets/index.dart'; // Imports other custom widgets
import 'package:flutter/material.dart' hide RepeatMode;
// Begin custom widget code
// DO NOT REMOVE OR MODIFY THE CODE ABOVE!

import 'package:flutter/material.dart';

import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_wkwebview/webview_flutter_wkwebview.dart';

enum _DeckRoute { home, fmcTrainer, descentCalculator }

class B737FlightDeckSuite extends StatefulWidget {
  const B737FlightDeckSuite({
    super.key,
    this.width,
    this.height,
    this.initialUrl,
    this.onTermsOfUseTap,
    this.onPrivacyPolicyTap,
  });

  final double? width;
  final double? height;
  final String? initialUrl;
  final Future Function()? onTermsOfUseTap;
  final Future Function()? onPrivacyPolicyTap;

  @override
  State<B737FlightDeckSuite> createState() => _B737FlightDeckSuiteState();
}

class _B737FlightDeckSuiteState extends State<B737FlightDeckSuite> {
  static const Color _bgObsidian = Color(0xFF080B10);
  static const Color _surfaceCard = Color(0xFF101620);
  static const Color _surfaceElevated = Color(0xFF161F2D);
  static const Color _borderSubtle = Color(0xFF222E40);
  static const Color _accentCyan = Color(0xFF00E5FF);
  static const Color _accentEmerald = Color(0xFF00E676);
  static const Color _accentAmber = Color(0xFFFFB300);
  static const Color _textPrimary = Color(0xFFF1F5F9);
  static const Color _textSecondary = Color(0xFF8B9BB4);

  _DeckRoute _currentRoute = _DeckRoute.home;
  WebViewController? _controller;
  String? _allowedHost;
  bool _isWebLoading = true;
  bool _hasWebError = false;

  // VNAV Top of Descent Calculator State
  double _cruiseAlt = 36000;
  double _targetAlt = 3000;
  double _groundSpeed = 450;
  double _windComponent = 0;

  @override
  void initState() {
    super.initState();
    _initWebViewController();
  }

  void _initWebViewController() {
    if (kIsWeb || WebViewPlatform.instance == null) {
      _controller = null;
      _isWebLoading = false;
      _hasWebError = false;
      return;
    }

    late final PlatformWebViewControllerCreationParams params;
    if (WebViewPlatform.instance is WebKitWebViewPlatform) {
      params = WebKitWebViewControllerCreationParams(
        allowsInlineMediaPlayback: true,
        mediaTypesRequiringUserAction: const <PlaybackMediaTypes>{},
      );
    } else {
      params = const PlatformWebViewControllerCreationParams();
    }

    final controller = WebViewController.fromPlatformCreationParams(params);
    _controller = controller;

    final url = widget.initialUrl;
    final initialUri =
        (url != null && url.isNotEmpty) ? Uri.tryParse(url) : null;
    _allowedHost = initialUri?.host;

    controller
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFF080B10))
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (_) {
            if (mounted) {
              setState(() {
                _isWebLoading = true;
                _hasWebError = false;
              });
            }
          },
          onPageFinished: (_) async {
            await _lockWebViewBehavior();
            if (mounted) {
              setState(() => _isWebLoading = false);
            }
          },
          onNavigationRequest: (NavigationRequest request) {
            if (_allowedHost == null || _allowedHost!.isEmpty) {
              return NavigationDecision.navigate;
            }
            final targetUri = Uri.tryParse(request.url);
            if (targetUri == null) {
              return NavigationDecision.prevent;
            }
            if (targetUri.host == _allowedHost ||
                request.url.startsWith('about:') ||
                request.url.startsWith('data:')) {
              return NavigationDecision.navigate;
            }
            // Prevent leaving the trainer to any external link
            return NavigationDecision.prevent;
          },
          onWebResourceError: (WebResourceError error) {
            if ((error.isForMainFrame ?? true) && mounted) {
              setState(() {
                _hasWebError = true;
                _isWebLoading = false;
              });
            }
          },
        ),
      );

    if (initialUri != null) {
      controller.loadRequest(initialUri).then((_) async {
        await controller.enableZoom(false);
      });
    } else {
      controller.enableZoom(false);
      _isWebLoading = false;
    }
  }

  Future<void> _lockWebViewBehavior() async {
    final controller = _controller;
    if (controller == null) return;

    try {
      await controller.enableZoom(false);
    } catch (_) {}

    const jsLockScript = '''
      (function() {
        var meta = document.querySelector('meta[name="viewport"]');
        if (!meta) {
          meta = document.createElement('meta');
          meta.name = 'viewport';
          document.head.appendChild(meta);
        }
        meta.setAttribute('content', 'width=device-width, initial-scale=1.0, maximum-scale=1.0, minimum-scale=1.0, user-scalable=no');
        var style = document.createElement('style');
        style.innerHTML = 'html, body { touch-action: manipulation !important; -webkit-touch-callout: none !important; -webkit-user-select: none !important; user-select: none !important; }';
        document.head.appendChild(style);
        document.addEventListener('gesturestart', function(e) { e.preventDefault(); }, { passive: false });
        document.addEventListener('gesturechange', function(e) { e.preventDefault(); }, { passive: false });
        document.addEventListener('gestureend', function(e) { e.preventDefault(); }, { passive: false });
        document.addEventListener('contextmenu', function(e) { e.preventDefault(); }, { passive: false });
        document.addEventListener('touchmove', function(e) {
          if (e.touches && e.touches.length > 1) {
            e.preventDefault();
          }
        }, { passive: false });
      })();
    ''';

    try {
      await controller.runJavaScript(jsLockScript);
    } catch (_) {}
  }

  void _reloadWebView() {
    final controller = _controller;
    if (controller == null) return;

    setState(() {
      _hasWebError = false;
      _isWebLoading = true;
    });

    final url = widget.initialUrl;
    if (url != null && url.isNotEmpty) {
      final uri = Uri.tryParse(url);
      if (uri != null) {
        _allowedHost = uri.host;
        controller.loadRequest(uri).then((_) async {
          await controller.enableZoom(false);
        });
        return;
      }
    }
    controller.reload();
  }

  @override
  void didUpdateWidget(covariant B737FlightDeckSuite oldWidget) {
    super.didUpdateWidget(oldWidget);
    final controller = _controller;
    if (controller != null &&
        widget.initialUrl != oldWidget.initialUrl &&
        widget.initialUrl != null &&
        widget.initialUrl!.isNotEmpty) {
      final uri = Uri.tryParse(widget.initialUrl!);
      if (uri != null) {
        _allowedHost = uri.host;
        setState(() {
          _hasWebError = false;
          _isWebLoading = true;
        });
        controller.loadRequest(uri).then((_) async {
          await controller.enableZoom(false);
        });
      }
    }
  }

  void _resetDescentValues() {
    setState(() {
      _cruiseAlt = 36000;
      _targetAlt = 3000;
      _groundSpeed = 450;
      _windComponent = 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: widget.width ?? double.infinity,
      height: widget.height ?? double.infinity,
      color: _bgObsidian,
      child: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isTablet = constraints.maxWidth >= 650;
            switch (_currentRoute) {
              case _DeckRoute.home:
                return _buildHomeScreen(isTablet);
              case _DeckRoute.fmcTrainer:
                return _buildWebViewScreen();
              case _DeckRoute.descentCalculator:
                return _buildDescentCalculatorScreen(isTablet);
            }
          },
        ),
      ),
    );
  }

  // ===========================================================================
  // HOME SCREEN (EFB LAUNCHPAD)
  // ===========================================================================
  Widget _buildHomeScreen(bool isTablet) {
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: isTablet ? 780 : double.infinity,
        ),
        child: SingleChildScrollView(
          padding: EdgeInsets.symmetric(
            horizontal: isTablet ? 28 : 20,
            vertical: isTablet ? 24 : 16,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top Avionics Status Header
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: _surfaceCard,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: _borderSubtle),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 9,
                          height: 9,
                          decoration: const BoxDecoration(
                            color: _accentEmerald,
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: Color(0x6600E676),
                                blurRadius: 8,
                                spreadRadius: 1,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        const Text(
                          'EFB AVIONICS SUITE',
                          style: TextStyle(
                            color: _textSecondary,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.4,
                          ),
                        ),
                      ],
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: _accentCyan.withAlpha(30),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: _accentCyan.withAlpha(90),
                        ),
                      ),
                      child: const Text(
                        'B737-800 • FMC U10',
                        style: TextStyle(
                          color: _accentCyan,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.8,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              SizedBox(height: isTablet ? 28 : 22),

              // Hero Title Block
              const Text(
                'Flight Deck\nTraining & VNAV',
                style: TextStyle(
                  color: _textPrimary,
                  fontSize: 30,
                  fontWeight: FontWeight.w800,
                  height: 1.15,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                'Interactive CDU procedural trainer and precision vertical navigation descent planner.',
                style: TextStyle(
                  color: _textSecondary,
                  fontSize: 14,
                  height: 1.45,
                ),
              ),

              SizedBox(height: isTablet ? 28 : 22),

              // Flight Path Telemetry Banner
              _buildCockpitTelemetryBanner(),

              SizedBox(height: isTablet ? 28 : 22),

              // Primary Launch Cards
              if (isTablet)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: _buildModuleLaunchCard(
                        title: 'FMC / CDU Trainer',
                        subtitle:
                            'Full Smiths CDU keypad, scratchpad logic, preflight & in-flight guided flows.',
                        badge: 'INTERACTIVE BOX',
                        accentColor: _accentEmerald,
                        icon: Icons.keyboard_alt_outlined,
                        onTap: () => setState(
                          () => _currentRoute = _DeckRoute.fmcTrainer,
                        ),
                      ),
                    ),
                    const SizedBox(width: 18),
                    Expanded(
                      child: _buildModuleLaunchCard(
                        title: 'Top of Descent (T/D)',
                        subtitle:
                            '3:1 VNAV descent distance, wind correction, required FPM & vertical profile.',
                        badge: 'VNAV PLANNER',
                        accentColor: _accentCyan,
                        icon: Icons.trending_down_rounded,
                        onTap: () => setState(
                          () => _currentRoute = _DeckRoute.descentCalculator,
                        ),
                      ),
                    ),
                  ],
                )
              else
                Column(
                  children: [
                    _buildModuleLaunchCard(
                      title: 'FMC / CDU Trainer',
                      subtitle:
                          'Full Smiths CDU keypad, scratchpad logic, preflight & in-flight guided flows.',
                      badge: 'INTERACTIVE BOX',
                      accentColor: _accentEmerald,
                      icon: Icons.keyboard_alt_outlined,
                      onTap: () => setState(
                        () => _currentRoute = _DeckRoute.fmcTrainer,
                      ),
                    ),
                    const SizedBox(height: 16),
                    _buildModuleLaunchCard(
                      title: 'Top of Descent (T/D)',
                      subtitle:
                          '3:1 VNAV descent distance, wind correction, required FPM & vertical profile.',
                      badge: 'VNAV PLANNER',
                      accentColor: _accentCyan,
                      icon: Icons.trending_down_rounded,
                      onTap: () => setState(
                        () => _currentRoute = _DeckRoute.descentCalculator,
                      ),
                    ),
                  ],
                ),

              const SizedBox(height: 28),

              // Educational Disclaimer Footer
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: _surfaceCard.withAlpha(165),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: _borderSubtle),
                ),
                child: const Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.info_outline_rounded,
                      color: _textSecondary,
                      size: 16,
                    ),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'For educational simulation and cockpit familiarization only. Not certified for real-world flight navigation or affiliated with Boeing.',
                        style: TextStyle(
                          color: _textSecondary,
                          fontSize: 11.5,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 14),

              // Legal Action Links (Terms of Use & Privacy Policy)
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  TextButton(
                    onPressed: () async {
                      await widget.onTermsOfUseTap?.call();
                    },
                    style: TextButton.styleFrom(
                      foregroundColor: _textSecondary,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                    ),
                    child: const Text(
                      'Terms of Use',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        decoration: TextDecoration.underline,
                        decorationColor: _textSecondary,
                      ),
                    ),
                  ),
                  Container(
                    width: 4,
                    height: 4,
                    margin: const EdgeInsets.symmetric(horizontal: 6),
                    decoration: const BoxDecoration(
                      color: _borderSubtle,
                      shape: BoxShape.circle,
                    ),
                  ),
                  TextButton(
                    onPressed: () async {
                      await widget.onPrivacyPolicyTap?.call();
                    },
                    style: TextButton.styleFrom(
                      foregroundColor: _textSecondary,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                    ),
                    child: const Text(
                      'Privacy Policy',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        decoration: TextDecoration.underline,
                        decorationColor: _textSecondary,
                      ),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCockpitTelemetryBanner() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF101824), Color(0xFF0C121B)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _borderSubtle),
      ),
      child: Row(
        children: [
          Expanded(
            child: _buildMiniSpecItem('AIRFRAME', 'B737-800W', _textPrimary),
          ),
          Container(width: 1, height: 28, color: _borderSubtle),
          Expanded(
            child:
                _buildMiniSpecItem('FMS MODEL', 'SMITHS U10', _accentEmerald),
          ),
          Container(width: 1, height: 28, color: _borderSubtle),
          Expanded(
            child: _buildMiniSpecItem('DES PROFILE', '3.0° / 3:1', _accentCyan),
          ),
        ],
      ),
    );
  }

  Widget _buildMiniSpecItem(String label, String value, Color valueColor) {
    return Column(
      children: [
        Text(
          label,
          style: const TextStyle(
            color: _textSecondary,
            fontSize: 10,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.0,
          ),
        ),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            value,
            style: TextStyle(
              color: valueColor,
              fontSize: 13,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.5,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildModuleLaunchCard({
    required String title,
    required String subtitle,
    required String badge,
    required Color accentColor,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Ink(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: _surfaceCard,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: accentColor.withAlpha(90),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: accentColor.withAlpha(16),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: accentColor.withAlpha(36),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: accentColor.withAlpha(76),
                      ),
                    ),
                    child: Icon(icon, color: accentColor, size: 26),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: _surfaceElevated,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: _borderSubtle),
                    ),
                    child: Text(
                      badge,
                      style: TextStyle(
                        color: accentColor,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.0,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Text(
                title,
                style: const TextStyle(
                  color: _textPrimary,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.2,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                subtitle,
                style: const TextStyle(
                  color: _textSecondary,
                  fontSize: 13.5,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 18),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: accentColor.withAlpha(36),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'LAUNCH MODULE',
                      style: TextStyle(
                        color: accentColor,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.1,
                      ),
                    ),
                    Icon(
                      Icons.arrow_forward_rounded,
                      color: accentColor,
                      size: 18,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ===========================================================================
  // FMC WEBVIEW SCREEN (ZERO URL EXPOSURE + NO ZOOM + OFFLINE ERROR SHIELD)
  // ===========================================================================
  Widget _buildWebViewScreen() {
    final controller = _controller;

    return Column(
      children: [
        Container(
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: const BoxDecoration(
            color: _surfaceCard,
            border: Border(
              bottom: BorderSide(color: _borderSubtle, width: 1),
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              TextButton.icon(
                onPressed: () =>
                    setState(() => _currentRoute = _DeckRoute.home),
                style: TextButton.styleFrom(
                  foregroundColor: _accentCyan,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                ),
                icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 16),
                label: const Text(
                  'Deck',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5,
                  ),
                ),
              ),
              const Row(
                children: [
                  Icon(
                    Icons.flight_takeoff_rounded,
                    color: _accentEmerald,
                    size: 15,
                  ),
                  SizedBox(width: 6),
                  Text(
                    'B737 FMC / CDU',
                    style: TextStyle(
                      color: _textPrimary,
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.9,
                    ),
                  ),
                ],
              ),
              IconButton(
                onPressed: controller != null ? _reloadWebView : null,
                tooltip: 'Reload CDU',
                icon: const Icon(
                  Icons.refresh_rounded,
                  color: _textSecondary,
                  size: 20,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: controller == null
              ? Container(color: _bgObsidian)
              : Stack(
                  children: [
                    Positioned.fill(
                      child: WebViewWidget(controller: controller),
                    ),
                    if (_hasWebError)
                      Container(
                        color: _bgObsidian,
                        padding: const EdgeInsets.all(24),
                        child: Center(
                          child: Container(
                            constraints: const BoxConstraints(maxWidth: 360),
                            padding: const EdgeInsets.all(22),
                            decoration: BoxDecoration(
                              color: _surfaceCard,
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(color: _borderSubtle),
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.wifi_off_rounded,
                                  color: _accentAmber,
                                  size: 38,
                                ),
                                const SizedBox(height: 14),
                                const Text(
                                  'Connection Required',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: _textPrimary,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                const Text(
                                  'Unable to load the FMC trainer right now. Please check your internet connection and try again.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: _textSecondary,
                                    fontSize: 13,
                                    height: 1.45,
                                  ),
                                ),
                                const SizedBox(height: 18),
                                SizedBox(
                                  width: double.infinity,
                                  child: ElevatedButton.icon(
                                    onPressed: _reloadWebView,
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: _accentEmerald,
                                      foregroundColor: _bgObsidian,
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 12,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                    ),
                                    icon: const Icon(
                                      Icons.refresh_rounded,
                                      size: 18,
                                    ),
                                    label: const Text(
                                      'Retry',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 13.5,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    if (_isWebLoading && !_hasWebError)
                      Container(
                        color: _bgObsidian,
                        child: const Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              CircularProgressIndicator(
                                color: _accentEmerald,
                                strokeWidth: 2.5,
                              ),
                              SizedBox(height: 14),
                              Text(
                                'INITIALIZING FMC...',
                                style: TextStyle(
                                  color: _accentEmerald,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 1.4,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }

  // ===========================================================================
  // TOP OF DESCENT (T/D) & VNAV CALCULATOR SCREEN
  // ===========================================================================
  Widget _buildDescentCalculatorScreen(bool isTablet) {
    final double altToLose = math.max(0, _cruiseAlt - _targetAlt);
    final double baseDistanceNm = (altToLose / 1000.0) * 3.0;
    final double windAdjustmentNm = _windComponent / 10.0;
    final double todDistanceNm =
        altToLose == 0 ? 0.0 : math.max(0.0, baseDistanceNm + windAdjustmentNm);

    final double eteMinutes = (_groundSpeed > 0 && todDistanceNm > 0)
        ? (todDistanceNm / _groundSpeed) * 60.0
        : 0.0;
    final double requiredFpm =
        (eteMinutes > 0) ? (altToLose / eteMinutes) : 0.0;

    final int wholeMinutes = eteMinutes.floor();
    final int remainingSeconds = ((eteMinutes - wholeMinutes) * 60).round();
    final String formattedTime =
        '${wholeMinutes.toString().padLeft(2, '0')}m ${remainingSeconds.toString().padLeft(2, '0')}s';

    final bool isHighDescentRate = requiredFpm > 3200;

    return Column(
      children: [
        Container(
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: const BoxDecoration(
            color: _surfaceCard,
            border: Border(
              bottom: BorderSide(color: _borderSubtle, width: 1),
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              TextButton.icon(
                onPressed: () =>
                    setState(() => _currentRoute = _DeckRoute.home),
                style: TextButton.styleFrom(
                  foregroundColor: _accentCyan,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                ),
                icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 16),
                label: const Text(
                  'Deck',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5,
                  ),
                ),
              ),
              const Text(
                'VNAV T/D PLANNER',
                style: TextStyle(
                  color: _textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.0,
                ),
              ),
              TextButton(
                onPressed: _resetDescentValues,
                style: TextButton.styleFrom(
                  foregroundColor: _accentAmber,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                ),
                child: const Text(
                  'Reset',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: isTablet ? 780 : double.infinity,
              ),
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  isTablet ? 28 : 16,
                  16,
                  isTablet ? 28 : 16,
                  28,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      height: isTablet ? 195 : 170,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: _surfaceCard,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: _borderSubtle),
                      ),
                      child: CustomPaint(
                        painter: _VnavProfilePainter(
                          cruiseAlt: _cruiseAlt,
                          targetAlt: _targetAlt,
                          todDistanceNm: todDistanceNm,
                          requiredFpm: requiredFpm,
                          isHighRate: isHighDescentRate,
                        ),
                        child: const SizedBox.expand(),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: _buildOutputMetricCard(
                            label: 'T/D DISTANCE',
                            value: '${todDistanceNm.toStringAsFixed(1)} NM',
                            subLabel: 'Before Target',
                            accentColor: _accentCyan,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _buildOutputMetricCard(
                            label: 'TARGET V/S',
                            value: requiredFpm == 0
                                ? '0 FPM'
                                : '-${requiredFpm.round()}',
                            subLabel: isHighDescentRate
                                ? 'High Rate (Drag)'
                                : 'FPM Descent',
                            accentColor: isHighDescentRate
                                ? _accentAmber
                                : _accentEmerald,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _buildOutputMetricCard(
                            label: 'DESCENT TIME',
                            value: formattedTime,
                            subLabel:
                                '${(altToLose / 1000).toStringAsFixed(1)}k ft drop',
                            accentColor: _textPrimary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    _buildSliderControlCard(
                      title: 'CRUISE ALTITUDE',
                      valueLabel:
                          'FL${(_cruiseAlt / 100).round().toString().padLeft(3, '0')}  •  ${_cruiseAlt.round()} FT',
                      accentColor: _accentCyan,
                      value: _cruiseAlt,
                      min: 5000,
                      max: 43000,
                      divisions: 76,
                      onChanged: (val) {
                        setState(() {
                          _cruiseAlt = val;
                          if (_targetAlt > _cruiseAlt) {
                            _targetAlt = _cruiseAlt;
                          }
                        });
                      },
                      onStepDown: () {
                        setState(() {
                          _cruiseAlt = math.max(5000, _cruiseAlt - 500);
                          if (_targetAlt > _cruiseAlt) {
                            _targetAlt = _cruiseAlt;
                          }
                        });
                      },
                      onStepUp: () {
                        setState(() {
                          _cruiseAlt = math.min(43000, _cruiseAlt + 500);
                        });
                      },
                      presets: const [
                        _PresetChip('FL240', 24000),
                        _PresetChip('FL310', 31000),
                        _PresetChip('FL360', 36000),
                        _PresetChip('FL390', 39000),
                      ],
                    ),
                    const SizedBox(height: 12),
                    _buildSliderControlCard(
                      title: 'TARGET / MCP ALTITUDE',
                      valueLabel:
                          '${_targetAlt.round()} FT  (FL${(_targetAlt / 100).round().toString().padLeft(3, '0')})',
                      accentColor: _accentEmerald,
                      value: _targetAlt,
                      min: 0,
                      max: 35000,
                      divisions: 70,
                      onChanged: (val) {
                        setState(() {
                          _targetAlt = math.min(val, _cruiseAlt);
                        });
                      },
                      onStepDown: () {
                        setState(() {
                          _targetAlt = math.max(0, _targetAlt - 500);
                        });
                      },
                      onStepUp: () {
                        setState(() {
                          _targetAlt = math.min(_cruiseAlt, _targetAlt + 500);
                        });
                      },
                      presets: const [
                        _PresetChip('Sea Level', 0),
                        _PresetChip('3,000 ft', 3000),
                        _PresetChip('10,000 ft', 10000),
                        _PresetChip('FL180', 18000),
                      ],
                    ),
                    const SizedBox(height: 12),
                    _buildSliderControlCard(
                      title: 'GROUND SPEED (GS)',
                      valueLabel: '${_groundSpeed.round()} KT',
                      accentColor: _textPrimary,
                      value: _groundSpeed,
                      min: 180,
                      max: 560,
                      divisions: 76,
                      onChanged: (val) => setState(() => _groundSpeed = val),
                      onStepDown: () => setState(
                        () => _groundSpeed = math.max(180, _groundSpeed - 5),
                      ),
                      onStepUp: () => setState(
                        () => _groundSpeed = math.min(560, _groundSpeed + 5),
                      ),
                      presets: const [
                        _PresetChip('250 kt', 250),
                        _PresetChip('320 kt', 320),
                        _PresetChip('420 kt', 420),
                        _PresetChip('480 kt', 480),
                      ],
                    ),
                    const SizedBox(height: 12),
                    _buildSliderControlCard(
                      title: 'WIND COMPONENT',
                      valueLabel: _windComponent == 0
                          ? 'CALM (0 KT)'
                          : _windComponent > 0
                              ? '+${_windComponent.round()} KT TAILWIND'
                              : '${_windComponent.round()} KT HEADWIND',
                      accentColor: _windComponent > 0
                          ? _accentAmber
                          : _windComponent < 0
                              ? _accentCyan
                              : _textSecondary,
                      value: _windComponent,
                      min: -80,
                      max: 80,
                      divisions: 32,
                      onChanged: (val) => setState(() => _windComponent = val),
                      onStepDown: () => setState(
                        () =>
                            _windComponent = math.max(-80, _windComponent - 5),
                      ),
                      onStepUp: () => setState(
                        () => _windComponent = math.min(80, _windComponent + 5),
                      ),
                      presets: const [
                        _PresetChip('-40 Head', -40),
                        _PresetChip('Calm', 0),
                        _PresetChip('+30 Tail', 30),
                        _PresetChip('+60 Tail', 60),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildOutputMetricCard({
    required String label,
    required String value,
    required String subLabel,
    required Color accentColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
      decoration: BoxDecoration(
        color: _surfaceCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: accentColor.withAlpha(76),
        ),
      ),
      child: Column(
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              style: const TextStyle(
                color: _textSecondary,
                fontSize: 10,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.9,
              ),
            ),
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: TextStyle(
                color: accentColor,
                fontSize: 19,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.3,
              ),
            ),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              subLabel,
              style: const TextStyle(
                color: _textSecondary,
                fontSize: 10.5,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSliderControlCard({
    required String title,
    required String valueLabel,
    required Color accentColor,
    required double value,
    required double min,
    required double max,
    required int divisions,
    required ValueChanged<double> onChanged,
    required VoidCallback onStepDown,
    required VoidCallback onStepUp,
    required List<_PresetChip> presets,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _surfaceCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: _textSecondary,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.0,
                ),
              ),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    valueLabel,
                    style: TextStyle(
                      color: accentColor,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              _buildStepButton(Icons.remove_rounded, onStepDown),
              Expanded(
                child: SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    activeTrackColor: accentColor,
                    inactiveTrackColor: _surfaceElevated,
                    thumbColor: accentColor,
                    overlayColor: accentColor.withAlpha(40),
                    trackHeight: 4,
                    thumbShape:
                        const RoundSliderThumbShape(enabledThumbRadius: 8),
                  ),
                  child: Slider(
                    value: value.clamp(min, max),
                    min: min,
                    max: max,
                    divisions: divisions,
                    onChanged: onChanged,
                  ),
                ),
              ),
              _buildStepButton(Icons.add_rounded, onStepUp),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: presets.map((preset) {
              final isSelected = (value - preset.value).abs() < 1;
              return GestureDetector(
                onTap: () => onChanged(preset.value),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? accentColor.withAlpha(46)
                        : _surfaceElevated,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: isSelected
                          ? accentColor.withAlpha(153)
                          : _borderSubtle,
                    ),
                  ),
                  child: Text(
                    preset.label,
                    style: TextStyle(
                      color: isSelected ? accentColor : _textSecondary,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildStepButton(IconData icon, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          color: _surfaceElevated,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: _borderSubtle),
        ),
        child: Icon(icon, color: _textPrimary, size: 18),
      ),
    );
  }
}

class _PresetChip {
  const _PresetChip(this.label, this.value);
  final String label;
  final double value;
}

// =============================================================================
// CUSTOM PAINTER: VNAV DESCENT PROFILE DIAGRAM
// =============================================================================
class _VnavProfilePainter extends CustomPainter {
  _VnavProfilePainter({
    required this.cruiseAlt,
    required this.targetAlt,
    required this.todDistanceNm,
    required this.requiredFpm,
    required this.isHighRate,
  });

  final double cruiseAlt;
  final double targetAlt;
  final double todDistanceNm;
  final double requiredFpm;
  final bool isHighRate;

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = const Color(0xFF1D283A)
      ..strokeWidth = 1;

    for (int i = 1; i <= 3; i++) {
      final y = size.height * (i / 4);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    const leftPad = 14.0;
    const rightPad = 18.0;
    const topY = 30.0;
    final bottomY = size.height - 24.0;

    final altRatio = ((cruiseAlt - targetAlt) / 43000.0).clamp(0.15, 1.0);
    final targetY = topY + (bottomY - topY) * altRatio;

    final todX = size.width * 0.34;
    final endX = size.width - rightPad;

    final areaPath = Path()
      ..moveTo(leftPad, topY)
      ..lineTo(todX, topY)
      ..lineTo(endX, targetY)
      ..lineTo(endX, bottomY)
      ..lineTo(leftPad, bottomY)
      ..close();

    final areaPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Color(0x2400E5FF),
          Color(0x0300E5FF),
        ],
      ).createShader(Rect.fromLTWH(0, topY, size.width, bottomY - topY));
    canvas.drawPath(areaPath, areaPaint);

    final cruisePaint = Paint()
      ..color = const Color(0xFF00E676)
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(leftPad, topY), Offset(todX, topY), cruisePaint);

    final descentPaint = Paint()
      ..color = isHighRate ? const Color(0xFFFFB300) : const Color(0xFF00E5FF)
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(todX, topY), Offset(endX, targetY), descentPaint);

    final guidePaint = Paint()
      ..color = const Color(0xFF33445E)
      ..strokeWidth = 1;
    canvas.drawLine(Offset(todX, topY), Offset(todX, bottomY), guidePaint);

    final glowPaint = Paint()..color = const Color(0x4D00E676);
    canvas.drawCircle(Offset(todX, topY), 9, glowPaint);

    final dotPaint = Paint()..color = const Color(0xFF00E676);
    canvas.drawCircle(Offset(todX, topY), 4.5, dotPaint);

    final targetPaint = Paint()..color = const Color(0xFF00E5FF);
    canvas.drawCircle(Offset(endX, targetY), 4.5, targetPaint);

    _drawText(
      canvas,
      'CRZ FL${(cruiseAlt / 100).round()}',
      Offset(leftPad, topY - 18),
      const Color(0xFF00E676),
      10.5,
      FontWeight.w700,
    );

    _drawText(
      canvas,
      'T/D',
      Offset(todX - 10, topY - 20),
      const Color(0xFFF1F5F9),
      11,
      FontWeight.w800,
    );

    _drawText(
      canvas,
      '${todDistanceNm.toStringAsFixed(1)} NM TO TGT',
      Offset((todX + endX) / 2 - 42, bottomY + 6),
      const Color(0xFF00E5FF),
      10.5,
      FontWeight.w700,
    );

    _drawText(
      canvas,
      '${targetAlt.round()} FT',
      Offset(endX - 48, math.max(topY + 8, targetY - 18)),
      const Color(0xFFF1F5F9),
      10.5,
      FontWeight.w700,
    );
  }

  void _drawText(
    Canvas canvas,
    String text,
    Offset offset,
    Color color,
    double fontSize,
    FontWeight weight,
  ) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontSize: fontSize,
          fontWeight: weight,
        ),
      ),
      textDirection: ui.TextDirection.ltr,
    )..layout();
    tp.paint(canvas, offset);
  }

  @override
  bool shouldRepaint(covariant _VnavProfilePainter oldDelegate) {
    return oldDelegate.cruiseAlt != cruiseAlt ||
        oldDelegate.targetAlt != targetAlt ||
        oldDelegate.todDistanceNm != todDistanceNm ||
        oldDelegate.requiredFpm != requiredFpm ||
        oldDelegate.isHighRate != isHighRate;
  }
}
