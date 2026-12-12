// Automatic FlutterFlow imports
import '/flutter_flow/flutter_flow_theme.dart';
import '/flutter_flow/flutter_flow_util.dart';
import '/custom_code/widgets/index.dart'; // Imports other custom widgets
import 'package:flutter/material.dart' hide RepeatMode;
// Begin custom widget code
// DO NOT REMOVE OR MODIFY THE CODE ABOVE!

import 'package:flutter/material.dart';

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:purchases_flutter/purchases_flutter.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_wkwebview/webview_flutter_wkwebview.dart';

enum _DeckRoute { home, fmcTrainer, descentCalculator, paywall }

class B737FlightDeckSuite extends StatefulWidget {
  const B737FlightDeckSuite({
    super.key,
    this.width,
    this.height,
    this.initialUrl,
    this.onTermsOfUseTap,
    this.onPrivacyPolicyTap,
    this.onContactUsTap,
  });

  final double? width;
  final double? height;
  final String? initialUrl;
  final Future Function()? onTermsOfUseTap;
  final Future Function()? onPrivacyPolicyTap;
  final Future Function()? onContactUsTap;

  @override
  State<B737FlightDeckSuite> createState() => _B737FlightDeckSuiteState();
}

class _B737FlightDeckSuiteState extends State<B737FlightDeckSuite> {
  // RevenueCat Config (B737 FMC)
  static const String _kAppleApiKey = 'appl_nXzhkeIEoAzFSdothrZDWkeqwyD';
  static const String _kProEntitlementId = 'b737_fmc_pro';
  static const String _kDefaultLifetimePackageId = r'$rc_lifetime';
  static const String _kDirectProductId = 'com.captain.b737flightsuite';

  // Design Palette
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
  _DeckRoute? _pendingTargetRoute;
  WebViewController? _controller;
  String? _allowedHost;
  bool _isWebLoading = true;
  bool _hasWebError = false;

  // RevenueCat State
  bool _isPro = false;
  bool _isLoadingOfferings = false;
  bool _isPurchasing = false;
  bool _isRestoring = false;
  Package? _lifetimePackage;
  StoreProduct? _directProduct;
  String? _livePriceString;
  String? _lastLoadError;

  // Subtle Status Banner State
  String? _toastMessage;
  Color _toastAccent = const Color(0xFFFFFFFF);
  IconData _toastIcon = Icons.info_outline_rounded;
  Timer? _toastTimer;

  // VNAV Top of Descent Calculator State
  double _cruiseAlt = 36000;
  double _targetAlt = 3000;
  double _groundSpeed = 450;
  double _windComponent = 0;

  @override
  void initState() {
    super.initState();
    _initWebViewController();
    _initRevenueCatCheck();
  }

  @override
  void dispose() {
    _toastTimer?.cancel();
    super.dispose();
  }

  // ===========================================================================
  // REVENUECAT BACKGROUND SYNC & ACTIONS
  // ===========================================================================
  Future<bool> _ensureConfigured() async {
    if (kIsWeb) return false;
    try {
      final bool configured = await Purchases.isConfigured;
      if (!configured) {
        await Purchases.configure(
          PurchasesConfiguration(_kAppleApiKey),
        );
      }
      return true;
    } catch (e) {
      _lastLoadError = 'Config error: $e';
      return false;
    }
  }

  Future<void> _initRevenueCatCheck() async {
    if (kIsWeb) return;
    if (!await _ensureConfigured()) return;
    await Future.wait([
      _refreshEntitlementStatus(),
      _loadLifetimeOffering(),
    ]);
  }

  Future<bool> _refreshEntitlementStatus() async {
    if (!await _ensureConfigured()) return _isPro;
    try {
      final CustomerInfo info = await Purchases.getCustomerInfo();
      final bool hasPro =
          info.entitlements.active.containsKey(_kProEntitlementId);
      if (mounted) {
        setState(() => _isPro = hasPro);
      }
      return hasPro;
    } catch (_) {
      return _isPro;
    }
  }

  Future<void> _loadLifetimeOffering() async {
    if (!await _ensureConfigured()) return;
    if (mounted) {
      setState(() {
        _isLoadingOfferings = true;
        _lastLoadError = null;
      });
    }
    try {
      // 1) Try RevenueCat Offerings (current -> default -> any)
      final Offerings offerings = await Purchases.getOfferings();
      final Offering? targetOffering = offerings.current ??
          offerings.getOffering('default') ??
          (offerings.all.values.isNotEmpty ? offerings.all.values.first : null);

      if (targetOffering != null) {
        final Package? pkg = targetOffering.lifetime ??
            targetOffering.getPackage(_kDefaultLifetimePackageId) ??
            (targetOffering.availablePackages.isNotEmpty
                ? targetOffering.availablePackages.first
                : null);

        if (pkg != null && mounted) {
          setState(() {
            _lifetimePackage = pkg;
            _livePriceString = pkg.storeProduct.priceString;
            _lastLoadError = null;
          });
          return;
        }
      }

      // 2) Direct Apple StoreKit Fallback (bypasses Offering config issues)
      final List<StoreProduct> directProducts = await Purchases.getProducts(
        [_kDirectProductId],
        productCategory: ProductCategory.nonSubscription,
      );

      if (directProducts.isNotEmpty && mounted) {
        setState(() {
          _directProduct = directProducts.first;
          _livePriceString = directProducts.first.priceString;
          _lastLoadError = null;
        });
        return;
      }

      _lastLoadError = 'Apple returned 0 products for $_kDirectProductId';
    } on PlatformException catch (e) {
      _lastLoadError = 'RC [${e.code}]: ${e.message ?? e.details}';
    } catch (e) {
      _lastLoadError = 'Load error: $e';
    } finally {
      if (mounted) {
        setState(() => _isLoadingOfferings = false);
      }
    }
  }

  Future<void> _handlePurchaseLifetime() async {
    if (_isPurchasing || _isRestoring) return;

    if (kIsWeb) {
      _showToast('Purchases are available on iOS devices.');
      return;
    }

    HapticFeedback.mediumImpact();
    setState(() => _isPurchasing = true);

    try {
      if (_lifetimePackage == null && _directProduct == null) {
        await _loadLifetimeOffering();
      }

      final Package? pkg = _lifetimePackage;
      final StoreProduct? direct = _directProduct;

      if (pkg == null && direct == null) {
        if (mounted) {
          _showToast(
            _lastLoadError ??
                'Unable to load product right now. Please try again.',
            isError: true,
          );
        }
        return;
      }

      if (pkg != null) {
        await Purchases.purchasePackage(pkg);
      } else {
        await Purchases.purchaseStoreProduct(direct!);
      }

      final bool hasPro = await _refreshEntitlementStatus();

      if (!mounted) return;

      if (hasPro) {
        HapticFeedback.heavyImpact();
        final _DeckRoute destination = _pendingTargetRoute ?? _DeckRoute.home;
        setState(() {
          _isPro = true;
          _pendingTargetRoute = null;
          _currentRoute = destination;
        });
        _showToast(
          'Lifetime Pro unlocked. Welcome aboard.',
          isSuccess: true,
        );
      }
    } on PlatformException catch (e) {
      final PurchasesErrorCode code = PurchasesErrorHelper.getErrorCode(e);
      if (code != PurchasesErrorCode.purchaseCancelledError && mounted) {
        _showToast(
          'Purchase error [${e.code}]: ${e.message ?? 'Please try again.'}',
          isError: true,
        );
      }
    } catch (e) {
      if (mounted) {
        _showToast(
          'Error: $e',
          isError: true,
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isPurchasing = false);
      }
    }
  }

  Future<void> _handleRestorePurchases() async {
    if (_isRestoring || _isPurchasing) return;

    if (kIsWeb) {
      _showToast('Restore is available on iOS devices.');
      return;
    }

    HapticFeedback.lightImpact();
    setState(() => _isRestoring = true);

    try {
      if (!await _ensureConfigured()) return;
      final CustomerInfo info = await Purchases.restorePurchases();
      final bool hasPro =
          info.entitlements.active.containsKey(_kProEntitlementId);

      if (!mounted) return;

      if (hasPro) {
        HapticFeedback.heavyImpact();
        final _DeckRoute destination = _currentRoute == _DeckRoute.paywall
            ? (_pendingTargetRoute ?? _DeckRoute.home)
            : _currentRoute;
        setState(() {
          _isPro = true;
          _pendingTargetRoute = null;
          _currentRoute = destination;
        });
        _showToast(
          'Purchase restored. Full access unlocked.',
          isSuccess: true,
        );
      } else {
        _showToast('No previous purchase found for this account.');
      }
    } catch (_) {
      if (mounted) {
        _showToast(
          'Restore failed. Check your connection and try again.',
          isError: true,
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isRestoring = false);
      }
    }
  }

  void _showToast(
    String message, {
    bool isSuccess = false,
    bool isError = false,
  }) {
    _toastTimer?.cancel();
    if (!mounted) return;
    setState(() {
      _toastMessage = message;
      _toastAccent = isSuccess
          ? _accentEmerald
          : isError
              ? const Color(0xFFFF5252)
              : const Color(0xFFD6E2F0);
      _toastIcon = isSuccess
          ? Icons.check_circle_outline_rounded
          : isError
              ? Icons.error_outline_rounded
              : Icons.info_outline_rounded;
    });
    _toastTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) {
        setState(() => _toastMessage = null);
      }
    });
  }

  // ===========================================================================
  // NAVIGATION & GATING
  // ===========================================================================
  void _openPaywall({_DeckRoute? targetRoute}) {
    if (targetRoute != null) {
      _pendingTargetRoute = targetRoute;
    }
    if (_livePriceString == null && !_isLoadingOfferings && !kIsWeb) {
      _loadLifetimeOffering();
    }
    setState(() {
      _currentRoute = _DeckRoute.paywall;
    });
  }

  Future<void> _handleFmcTrainerTap() async {
    if (_isPro) {
      setState(() => _currentRoute = _DeckRoute.fmcTrainer);
      return;
    }

    if (_livePriceString == null && !_isLoadingOfferings && !kIsWeb) {
      _loadLifetimeOffering();
    }

    HapticFeedback.lightImpact();
    _pendingTargetRoute = _DeckRoute.fmcTrainer;
    await _showUnlockPromptDialog();
  }

  Future<void> _showUnlockPromptDialog() async {
    await showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Unlock Pro',
      barrierColor: const Color(0xB803060B),
      transitionDuration: const Duration(milliseconds: 210),
      pageBuilder: (dialogContext, anim1, anim2) {
        return BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 12, sigmaY: 12),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 360),
                child: Material(
                  color: Colors.transparent,
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(24, 26, 24, 18),
                    decoration: BoxDecoration(
                      color: _surfaceCard,
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(
                        color: _borderSubtle,
                        width: 1,
                      ),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x99000000),
                          blurRadius: 32,
                          offset: Offset(0, 14),
                        ),
                      ],
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Center(
                          child: Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(
                              color: _surfaceElevated,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: _borderSubtle,
                              ),
                            ),
                            child: const Icon(
                              Icons.lock_outline_rounded,
                              color: Colors.white,
                              size: 22,
                            ),
                          ),
                        ),
                        const SizedBox(height: 18),
                        const Text(
                          'FMC / CDU Trainer',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: _textPrimary,
                            fontSize: 19,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.3,
                          ),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Unlock the interactive Smiths B737-800 CDU keypad, scratchpad logic, and guided preflight & VNAV flows.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: _textSecondary,
                            fontSize: 13.5,
                            height: 1.45,
                          ),
                        ),
                        const SizedBox(height: 22),
                        SizedBox(
                          height: 48,
                          child: ElevatedButton(
                            onPressed: () {
                              Navigator.of(dialogContext).pop();
                              _openPaywall(targetRoute: _DeckRoute.fmcTrainer);
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.white,
                              foregroundColor: _bgObsidian,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(13),
                              ),
                            ),
                            child: const Text(
                              'Unlock Lifetime',
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.1,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextButton(
                          onPressed: () => Navigator.of(dialogContext).pop(),
                          style: TextButton.styleFrom(
                            foregroundColor: _textSecondary,
                            padding: const EdgeInsets.symmetric(vertical: 8),
                          ),
                          child: const Text(
                            'Not Now',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
      transitionBuilder: (ctx, anim, secondaryAnim, child) {
        final curved = CurvedAnimation(
          parent: anim,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.94, end: 1.0).animate(curved),
            child: child,
          ),
        );
      },
    );
  }

  // ===========================================================================
  // WEBVIEW INITIALIZATION & LOCK
  // ===========================================================================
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
      ..setBackgroundColor(_bgObsidian)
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

  // ===========================================================================
  // BUILD ROOT
  // ===========================================================================
  @override
  Widget build(BuildContext context) {
    return Container(
      width: widget.width ?? double.infinity,
      height: widget.height ?? double.infinity,
      color: _bgObsidian,
      child: Stack(
        children: [
          Positioned.fill(
            child: SafeArea(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final isTablet = constraints.maxWidth >= 650;
                  return AnimatedSwitcher(
                    duration: const Duration(milliseconds: 200),
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeInCubic,
                    child: _buildCurrentRoute(isTablet),
                  );
                },
              ),
            ),
          ),
          if (_toastMessage != null)
            Positioned(
              left: 20,
              right: 20,
              top: MediaQuery.of(context).padding.top + 12,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Material(
                    color: Colors.transparent,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 11,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xF5101620),
                        borderRadius: BorderRadius.circular(13),
                        border: Border.all(
                          color: _toastAccent.withAlpha(90),
                          width: 1,
                        ),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x66000000),
                            blurRadius: 18,
                            offset: Offset(0, 6),
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            _toastIcon,
                            color: _toastAccent,
                            size: 18,
                          ),
                          const SizedBox(width: 10),
                          Flexible(
                            child: Text(
                              _toastMessage!,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildCurrentRoute(bool isTablet) {
    switch (_currentRoute) {
      case _DeckRoute.home:
        return KeyedSubtree(
          key: const ValueKey('b737_home'),
          child: _buildHomeScreen(isTablet),
        );
      case _DeckRoute.fmcTrainer:
        return KeyedSubtree(
          key: const ValueKey('b737_fmc'),
          child: _buildWebViewScreen(),
        );
      case _DeckRoute.descentCalculator:
        return KeyedSubtree(
          key: const ValueKey('b737_vnav'),
          child: _buildDescentCalculatorScreen(isTablet),
        );
      case _DeckRoute.paywall:
        return KeyedSubtree(
          key: const ValueKey('b737_paywall'),
          child: _buildPaywallScreen(isTablet),
        );
    }
  }

  // ===========================================================================
  // CLEAN MINIMALIST PAYWALL SCREEN
  // ===========================================================================
  Widget _buildPaywallScreen(bool isTablet) {
    return CustomScrollView(
      physics: const ClampingScrollPhysics(),
      slivers: [
        SliverFillRemaining(
          hasScrollBody: false,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              isTablet ? 36 : 24,
              12,
              isTablet ? 36 : 24,
              20,
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Minimal Close Button
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Material(
                          color: Colors.transparent,
                          child: InkWell(
                            onTap: () => setState(
                              () => _currentRoute = _DeckRoute.home,
                            ),
                            borderRadius: BorderRadius.circular(20),
                            child: Container(
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                color: _surfaceCard,
                                shape: BoxShape.circle,
                                border: Border.all(color: _borderSubtle),
                              ),
                              child: const Icon(
                                Icons.close_rounded,
                                color: _textSecondary,
                                size: 18,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),

                    const Spacer(flex: 2),

                    // Clean App Mark & Headline
                    Center(
                      child: Container(
                        width: 56,
                        height: 56,
                        decoration: BoxDecoration(
                          color: _surfaceCard,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: _borderSubtle,
                            width: 1,
                          ),
                        ),
                        child: const Icon(
                          Icons.keyboard_alt_outlined,
                          color: _textPrimary,
                          size: 26,
                        ),
                      ),
                    ),
                    const SizedBox(height: 22),
                    const Text(
                      'B737 FMC Pro',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: _textPrimary,
                        fontSize: 27,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.6,
                        height: 1.15,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Pay once. Own it forever.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: _textSecondary,
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                      ),
                    ),

                    const SizedBox(height: 32),

                    // 4 Concise B737 Features
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: Column(
                        children: [
                          _buildCleanFeatureLine(
                            'Full Smiths B737-800 FMC / CDU keypad',
                          ),
                          const SizedBox(height: 15),
                          _buildCleanFeatureLine(
                            'Guided preflight, route & VNAV flows',
                          ),
                          const SizedBox(height: 15),
                          _buildCleanFeatureLine(
                            'Authentic scratchpad & EXEC flight logic',
                          ),
                          const SizedBox(height: 15),
                          _buildCleanFeatureLine(
                            'One-time payment — all future updates free',
                          ),
                        ],
                      ),
                    ),

                    const Spacer(flex: 3),
                    const SizedBox(height: 28),

                    // Single Clean Lifetime Summary Strip
                    InkWell(
                      onTap: (_livePriceString == null &&
                              !_isLoadingOfferings &&
                              !kIsWeb)
                          ? _loadLifetimeOffering
                          : null,
                      borderRadius: BorderRadius.circular(16),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 16,
                        ),
                        decoration: BoxDecoration(
                          color: _surfaceCard,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: _borderSubtle,
                            width: 1,
                          ),
                        ),
                        child: Row(
                          children: [
                            const Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Lifetime Access',
                                    style: TextStyle(
                                      color: _textPrimary,
                                      fontSize: 15.5,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: -0.2,
                                    ),
                                  ),
                                  SizedBox(height: 3),
                                  Text(
                                    'One-time purchase • No subscription',
                                    style: TextStyle(
                                      color: _textSecondary,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            if (_isLoadingOfferings)
                              const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                    _textSecondary,
                                  ),
                                ),
                              )
                            else if (_livePriceString != null)
                              Text(
                                _livePriceString!,
                                style: const TextStyle(
                                  color: _textPrimary,
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.3,
                                ),
                              )
                            else
                              const Text(
                                'Once',
                                style: TextStyle(
                                  color: _textSecondary,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),

                    const SizedBox(height: 14),

                    // Pure-White Primary CTA Button
                    SizedBox(
                      height: 54,
                      child: ElevatedButton(
                        onPressed:
                            _isPurchasing ? null : _handlePurchaseLifetime,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.white,
                          disabledBackgroundColor: const Color(0xCCFFFFFF),
                          foregroundColor: _bgObsidian,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(15),
                          ),
                        ),
                        child: _isPurchasing
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.2,
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                    _bgObsidian,
                                  ),
                                ),
                              )
                            : Text(
                                _livePriceString != null
                                    ? 'Unlock Lifetime • $_livePriceString'
                                    : 'Unlock Lifetime',
                                style: const TextStyle(
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -0.2,
                                ),
                              ),
                      ),
                    ),

                    const SizedBox(height: 18),

                    // Quiet Minimal Footer Links
                    Wrap(
                      alignment: WrapAlignment.center,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 2,
                      runSpacing: 4,
                      children: [
                        _buildPaywallFooterAction(
                          label: _isRestoring
                              ? 'Restoring...'
                              : 'Restore Purchase',
                          onTap: _isRestoring ? () {} : _handleRestorePurchases,
                        ),
                        _buildFooterDot(),
                        _buildPaywallFooterAction(
                          label: 'Privacy Policy',
                          onTap: () async {
                            await widget.onPrivacyPolicyTap?.call();
                          },
                        ),
                        _buildFooterDot(),
                        _buildPaywallFooterAction(
                          label: 'Terms of Use',
                          onTap: () async {
                            await widget.onTermsOfUseTap?.call();
                          },
                        ),
                        _buildFooterDot(),
                        _buildPaywallFooterAction(
                          label: 'Contact Us',
                          onTap: () async {
                            await widget.onContactUsTap?.call();
                          },
                        ),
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

  Widget _buildCleanFeatureLine(String text) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          width: 22,
          height: 22,
          decoration: BoxDecoration(
            color: _surfaceElevated,
            shape: BoxShape.circle,
            border: Border.all(
              color: _borderSubtle,
              width: 1,
            ),
          ),
          child: const Icon(
            Icons.check_rounded,
            color: _textPrimary,
            size: 13,
          ),
        ),
        const SizedBox(width: 13),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
              color: _textPrimary,
              fontSize: 14.5,
              fontWeight: FontWeight.w500,
              height: 1.3,
              letterSpacing: -0.1,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPaywallFooterAction({
    required String label,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Text(
          label,
          style: const TextStyle(
            color: _textSecondary,
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  Widget _buildFooterDot() {
    return const Padding(
      padding: EdgeInsets.symmetric(horizontal: 2),
      child: Text(
        '•',
        style: TextStyle(
          color: _borderSubtle,
          fontSize: 13,
          fontWeight: FontWeight.bold,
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
                        onTap: _handleFmcTrainerTap,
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
                      onTap: _handleFmcTrainerTap,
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

              // Legal & Restore Links
              Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  TextButton(
                    onPressed: () async {
                      await widget.onTermsOfUseTap?.call();
                    },
                    style: TextButton.styleFrom(
                      foregroundColor: _textSecondary,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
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
                  _buildFooterDot(),
                  TextButton(
                    onPressed: () async {
                      await widget.onPrivacyPolicyTap?.call();
                    },
                    style: TextButton.styleFrom(
                      foregroundColor: _textSecondary,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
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
                  if (!_isPro) ...[
                    _buildFooterDot(),
                    TextButton(
                      onPressed: _isRestoring ? null : _handleRestorePurchases,
                      style: TextButton.styleFrom(
                        foregroundColor: _textSecondary,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                      ),
                      child: Text(
                        _isRestoring ? 'Restoring...' : 'Restore Purchase',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          decoration: TextDecoration.underline,
                          decorationColor: _textSecondary,
                        ),
                      ),
                    ),
                  ],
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
  // TOP OF DESCENT (T/D) & VNAV CALCULATOR SCREEN (FREE TOOL)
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
