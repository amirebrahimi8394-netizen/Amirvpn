import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart' as wf;
import 'package:webview_windows/webview_windows.dart' as ww;

import '../../core/api_client.dart';
import '../../core/models.dart';
import '../../core/vpn_controller.dart';
import '../../l10n/app_localizations.dart';
import '../../theme/app_theme.dart';

/// Tracks the single WebView2 environment created per Windows app run so the
/// core's sign-in proxy can rebind the same port on subsequent sign-ins.
bool _windowsEnvironmentReady = false;
int _windowsProxyPort = 0;

/// Handles Mozilla Firefox Accounts (`accounts.firefox.com`) WebChannel
/// messages so the embedded WebView captures `email` and the 64-hex
/// `sessionToken` without ever storing plain-text passwords.
class FxaWebChannel {
  FxaWebChannel({required this.reply, required this.onSession});

  final void Function(String js) reply;
  final void Function(String email, String sessionToken) onSession;

  String _lastToken = '';

  static final RegExp _tokenPattern = RegExp(r'^[0-9a-f]{64}$');

  /// Mozilla FxA sign-in URL that speaks the `fx_desktop_v3` WebChannel.
  static String loginUrl({String email = ''}) => Uri.https(
        'accounts.firefox.com',
        '/',
        <String, String>{
          'context': 'fx_desktop_v3',
          'service': 'sync',
          'action': 'email',
          if (email.trim().isNotEmpty) 'email': email.trim(),
        },
      ).toString();

  /// Firefox User-Agent required by `accounts.firefox.com` to emit WebChannel
  /// events.
  static String userAgent() {
    if (kIsWeb) {
      return 'Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:145.0) '
          'Gecko/20100101 Firefox/145.0';
    }
    if (Platform.isAndroid) {
      return 'Mozilla/5.0 (Android 14; Mobile; rv:145.0) '
          'Gecko/145.0 Firefox/145.0';
    }
    if (Platform.isMacOS) {
      return 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10.15; rv:145.0) '
          'Gecko/20100101 Firefox/145.0';
    }
    return 'Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:145.0) '
        'Gecko/20100101 Firefox/145.0';
  }

  /// JavaScript bridge injected into `accounts.firefox.com` pages.
  static String hookJs(String postStatement) => '''
(function () {
  if (window.__amirvpnHooked) return;
  window.__amirvpnHooked = true;
  var send = function (o) { try { $postStatement } catch (e) {} };
  var onChannel = function (e) {
    var d = e.detail;
    if (typeof d === 'string') { try { d = JSON.parse(d); } catch (e) { return; } }
    if (d && d.message) send({ kind: 'webchannel', detail: d });
  };
  window.addEventListener('WebChannelMessageToChrome', onChannel);
  document.addEventListener('WebChannelMessageToChrome', onChannel);
  window.__amirvpnReply = function (id, messageId, command, data) {
    var detail = { id: id, message: { messageId: messageId, command: command, data: data } };
    window.dispatchEvent(new CustomEvent('WebChannelMessageToContent', { detail: detail }));
    document.dispatchEvent(new CustomEvent('WebChannelMessageToContent', { detail: detail }));
  };
})();
''';

  void handle(Object? raw) {
    Object? message = raw;
    if (message is String) {
      try {
        message = jsonDecode(message);
      } on FormatException {
        return;
      }
    }
    if (message is! Map || message['kind'] != 'webchannel') return;
    _handleWebChannel(message['detail']);
  }

  void _handleWebChannel(Object? detail) {
    if (detail is! Map) return;
    final id = detail['id'];
    final message = detail['message'];
    if (id is! String || message is! Map) return;
    final command = message['command'];
    final messageId = message['messageId'];
    switch (command) {
      case 'fxaccounts:fxa_status':
        _reply(id, messageId, command as String, <String, Object?>{
          'capabilities': <String, Object?>{},
          'signedInUser': null,
        });
      case 'fxaccounts:can_link_account':
        _reply(id, messageId, command as String, <String, Object?>{'ok': true});
      case 'fxaccounts:login' || 'fxaccounts:oauth_login':
        _handleLogin(message['data']);
    }
  }

  void _reply(String id, Object? messageId, String command, Object data) {
    reply(
      'window.__amirvpnReply(${jsonEncode(id)}, ${jsonEncode(messageId)}, '
      '${jsonEncode(command)}, ${jsonEncode(data)})',
    );
  }

  void _handleLogin(Object? data) {
    if (data is! Map) return;
    final token = data['sessionToken'] ?? data['token'];
    if (token is! String) return;
    final normalized = token.trim().toLowerCase();
    if (!_tokenPattern.hasMatch(normalized)) return;
    if (normalized == _lastToken) return;
    _lastToken = normalized;
    final email = data['email'];
    onSession(email is String ? email.trim() : '', normalized);
  }
}

/// Secure Mozilla/Firefox Accounts sign-in page:
/// - Windows: embedded WebView2 (`webview_windows`) routed through the Go
///   core's local sign-in proxy (`POST /api/signin/browser/proxy`) with
///   automatic FxA WebChannel token capture.
/// - Android/iOS/macOS: embedded `webview_flutter` routed through the core's
///   sign-in proxy with automatic FxA WebChannel token capture.
/// - Linux (or fallback when WebView2 is unavailable): direct interactive
///   sign-in via `POST /api/signin` + verification code step over `127.0.0.1`
///   without storing passwords in Flutter.
class FirefoxWebViewSignInPage extends StatefulWidget {
  const FirefoxWebViewSignInPage({
    super.key,
    required this.controller,
    this.initialEmail = '',
  });

  final VpnController controller;
  final String initialEmail;

  @override
  State<FirefoxWebViewSignInPage> createState() =>
      _FirefoxWebViewSignInPageState();
}

class _FirefoxWebViewSignInPageState extends State<FirefoxWebViewSignInPage> {
  late final FxaWebChannel _channel = FxaWebChannel(
    reply: _runJs,
    onSession: _onWebChannelSession,
  );

  ww.WebviewController? _windowsView;
  StreamSubscription<dynamic>? _windowsMessages;
  StreamSubscription<ww.LoadingState>? _windowsLoadingSub;
  wf.WebViewController? _mobileView;

  bool _loading = true;
  bool _proxyOpen = false;
  bool _androidProxySet = false;
  bool _useFallbackForm = false;

  String? _statusMessage;
  String? _error;

  String? _signInId;
  Timer? _pollTimer;
  bool _polling = false;
  SignInSessionState? _fallbackSession;

  late final TextEditingController _emailController =
      TextEditingController(text: widget.initialEmail);
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _codeController = TextEditingController();
  bool _submittingForm = false;

  bool get _supportsWindowsWebView => !kIsWeb && Platform.isWindows;
  bool get _supportsMobileWebView =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS || Platform.isMacOS);

  @override
  void initState() {
    super.initState();
    if (_supportsWindowsWebView || _supportsMobileWebView) {
      unawaited(_initWebView());
    } else {
      _loading = false;
      _useFallbackForm = true;
    }
  }

  @override
  void dispose() {
    _stopPolling(cancel: true);
    _windowsMessages?.cancel();
    _windowsLoadingSub?.cancel();
    _windowsView?.dispose();
    if (_androidProxySet) {
      unawaited(widget.controller.bridge.setAndroidWebViewProxy(null));
    }
    if (_proxyOpen) {
      unawaited(widget.controller.api.closeSignInProxy().catchError((_) {}));
    }
    _emailController.dispose();
    _passwordController.dispose();
    _codeController.dispose();
    super.dispose();
  }

  Future<String?> _openCoreSignInProxy() async {
    try {
      final addr = await widget.controller.api
          .openSignInProxy(port: _windowsProxyPort);
      if (!mounted) {
        unawaited(widget.controller.api.closeSignInProxy().catchError((_) {}));
        return null;
      }
      if (addr.isNotEmpty) {
        _proxyOpen = true;
        return addr;
      }
    } catch (_) {
      // If core proxy is unavailable, WebView will attempt direct connection.
    }
    return null;
  }

  Future<void> _initWebView() async {
    final proxyAddr = await _openCoreSignInProxy();
    if (!mounted) return;
    try {
      if (_supportsWindowsWebView) {
        await _initWindowsWebView(proxyAddr);
      } else {
        await _initMobileWebView(proxyAddr);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  Future<void> _initWindowsWebView(String? proxyAddr) async {
    if (!_windowsEnvironmentReady) {
      _windowsEnvironmentReady = true;
      try {
        await ww.WebviewController.initializeEnvironment(
          additionalArguments:
              proxyAddr == null ? null : '--proxy-server=$proxyAddr',
        );
        if (proxyAddr != null) {
          final colon = proxyAddr.lastIndexOf(':');
          if (colon >= 0) {
            _windowsProxyPort =
                int.tryParse(proxyAddr.substring(colon + 1)) ?? 0;
          }
        }
      } on PlatformException {
        // Environment already created earlier in this process.
      }
    }

    final ctrl = ww.WebviewController();
    await ctrl.initialize();
    await ctrl.setBackgroundColor(Colors.white);
    await ctrl.setPopupWindowPolicy(ww.WebviewPopupWindowPolicy.sameWindow);
    await ctrl.setUserAgent(FxaWebChannel.userAgent());
    await ctrl.addScriptToExecuteOnDocumentCreated(
      FxaWebChannel.hookJs('window.chrome.webview.postMessage(o);'),
    );
    _windowsMessages = ctrl.webMessage.listen(_channel.handle);
    _windowsLoadingSub = ctrl.loadingState.listen((ww.LoadingState state) {
      if (mounted && state == ww.LoadingState.navigationCompleted) {
        setState(() => _loading = false);
      }
    });
    await ctrl.loadUrl(FxaWebChannel.loginUrl(email: widget.initialEmail));
    if (!mounted) {
      await ctrl.dispose();
      return;
    }
    setState(() => _windowsView = ctrl);
  }

  Future<void> _initMobileWebView(String? proxyAddr) async {
    if (proxyAddr != null && Platform.isAndroid) {
      final applied =
          await widget.controller.bridge.setAndroidWebViewProxy(proxyAddr);
      if (!mounted) {
        if (applied) {
          unawaited(widget.controller.bridge.setAndroidWebViewProxy(null));
        }
        return;
      }
      _androidProxySet = applied;
    }

    final hook = FxaWebChannel.hookJs(
      'AmirvpnFxa.postMessage(JSON.stringify(o));',
    );
    late final wf.WebViewController ctrl;
    ctrl = wf.WebViewController()
      ..setJavaScriptMode(wf.JavaScriptMode.unrestricted)
      ..setUserAgent(FxaWebChannel.userAgent())
      ..addJavaScriptChannel(
        'AmirvpnFxa',
        onMessageReceived: (wf.JavaScriptMessage msg) =>
            _channel.handle(msg.message),
      )
      ..setNavigationDelegate(
        wf.NavigationDelegate(
          onPageStarted: (_) => ctrl.runJavaScript(hook),
          onPageFinished: (_) {
            ctrl.runJavaScript(hook);
            if (mounted) setState(() => _loading = false);
          },
        ),
      )
      ..loadRequest(
        Uri.parse(FxaWebChannel.loginUrl(email: widget.initialEmail)),
      );
    setState(() => _mobileView = ctrl);
  }

  void _runJs(String js) {
    _windowsView?.executeScript(js);
    _mobileView?.runJavaScript(js);
  }

  Future<void> _onWebChannelSession(String email, String sessionToken) async {
    final resolvedEmail =
        email.isNotEmpty ? email : widget.initialEmail.trim();
    if (resolvedEmail.isEmpty) {
      if (mounted) {
        setState(() => _error = 'Firefox account email was missing.');
      }
      return;
    }
    _stopPolling(cancel: true);
    if (mounted) {
      setState(() {
        _error = null;
        _statusMessage = 'Completing sign-in for $resolvedEmail...';
      });
    }
    try {
      final started = await widget.controller.api.startBrowserSignIn(
        email: resolvedEmail,
        sessionToken: sessionToken,
      );
      if (!mounted) {
        unawaited(
          widget.controller.api.cancelSignIn(started.id).catchError((_) {}),
        );
        return;
      }
      _startPolling(started.id);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  void _startPolling(String id) {
    _signInId = id;
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => _pollSignIn(id),
    );
  }

  Future<void> _pollSignIn(String id) async {
    if (_polling) return;
    _polling = true;
    try {
      final state = await widget.controller.api.getSignInState(id);
      if (!mounted || id != _signInId) return;

      if (_useFallbackForm) {
        setState(() {
          _fallbackSession = state;
          _statusMessage = state.message.isNotEmpty ? state.message : null;
          if (state.error.isNotEmpty) _error = state.error;
        });
      } else if (state.message.isNotEmpty) {
        setState(() => _statusMessage = state.message);
      }

      if (state.isDone) {
        _stopPolling(cancel: false);
        await widget.controller.refreshAccounts();
        await widget.controller.refreshStatus();
        if (mounted) Navigator.of(context).pop(true);
      } else if (state.isFailed || state.isCancelled) {
        _stopPolling(cancel: false);
        setState(() {
          _submittingForm = false;
          _error = state.error.isNotEmpty
              ? state.error
              : (state.message.isNotEmpty ? state.message : 'Sign-in failed');
        });
      }
    } catch (_) {
      // Retry on next tick.
    } finally {
      _polling = false;
    }
  }

  void _stopPolling({required bool cancel}) {
    _pollTimer?.cancel();
    _pollTimer = null;
    final id = _signInId;
    _signInId = null;
    if (cancel && id != null) {
      unawaited(widget.controller.api.cancelSignIn(id).catchError((_) {}));
    }
  }

  Future<void> _submitFallbackCredentials() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    if (email.isEmpty || password.isEmpty || _submittingForm) return;
    setState(() {
      _submittingForm = true;
      _error = null;
      _statusMessage = null;
    });
    try {
      final started = await widget.controller.api.startPasswordSignIn(
        email: email,
        password: password,
      );
      // Clear password from memory immediately after sending to loopback core.
      _passwordController.clear();
      if (!mounted) return;
      setState(() {
        _fallbackSession = started;
        _statusMessage = started.message;
        _submittingForm = false;
      });
      _startPolling(started.id);
    } catch (e) {
      if (mounted) {
        setState(() {
          _submittingForm = false;
          _error = e.toString();
        });
      }
    }
  }

  Future<void> _submitFallbackCode() async {
    final session = _fallbackSession;
    final code = _codeController.text.trim();
    if (session == null || code.isEmpty || _submittingForm) return;
    setState(() {
      _submittingForm = true;
      _error = null;
    });
    try {
      final updated =
          await widget.controller.api.answerSignIn(session.id, code);
      _codeController.clear();
      if (!mounted) return;
      setState(() {
        _fallbackSession = updated;
        _statusMessage = updated.message;
        _submittingForm = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _submittingForm = false;
          _error = e.toString();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.webViewSignInTitle),
        actions: <Widget>[
          if (!_useFallbackForm &&
              (_supportsWindowsWebView || _supportsMobileWebView))
            TextButton(
              onPressed: () {
                setState(() {
                  _useFallbackForm = true;
                  _error = null;
                });
              },
              child: Text(l10n.signInAction),
            ),
        ],
      ),
      body: _useFallbackForm
          ? _buildFallbackForm(context, l10n, scheme)
          : _buildWebViewBody(context, l10n, scheme),
    );
  }

  Widget _buildWebViewBody(
    BuildContext context,
    AppLocalizations l10n,
    ColorScheme scheme,
  ) {
    if (_error != null) {
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: SurfaceCard(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(Icons.public_off_rounded, size: 42, color: scheme.error),
                  const SizedBox(height: 12),
                  Text(
                    _error!,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    alignment: WrapAlignment.center,
                    children: <Widget>[
                      OutlinedButton(
                        onPressed: () {
                          setState(() {
                            _error = null;
                            _loading = true;
                          });
                          unawaited(_initWebView());
                        },
                        child: Text(l10n.refreshAction),
                      ),
                      FilledButton(
                        onPressed: () {
                          setState(() {
                            _useFallbackForm = true;
                            _error = null;
                          });
                        },
                        child: Text(l10n.completeSignInAction),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final Widget? view = _windowsView != null
        ? ww.Webview(_windowsView!)
        : _mobileView != null
            ? wf.WebViewWidget(controller: _mobileView!)
            : null;

    return Stack(
      children: <Widget>[
        if (view != null) Positioned.fill(child: view),
        if (_loading || view == null)
          const Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: LinearProgressIndicator(),
          ),
        if (_statusMessage != null)
          Positioned(
            left: 16,
            right: 16,
            bottom: 16,
            child: SurfaceCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                children: <Widget>[
                  const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: Text(_statusMessage!)),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildFallbackForm(
    BuildContext context,
    AppLocalizations l10n,
    ColorScheme scheme,
  ) {
    final needsCode = _fallbackSession?.needsInput == true;
    return ListView(
      padding: const EdgeInsets.all(20),
      children: <Widget>[
        SurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                l10n.accountsSubtitle,
                style: Theme.of(context)
                    .textTheme
                    .bodyMedium
                    ?.copyWith(color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 16),
              if (!needsCode) ...<Widget>[
                TextField(
                  controller: _emailController,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    labelText: 'Firefox Email',
                    hintText: 'you@example.com',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _passwordController,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'Password',
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: _submittingForm ? null : _submitFallbackCredentials,
                  icon: const Icon(Icons.verified_user_outlined),
                  label: Text(l10n.signInAction),
                ),
              ] else ...<Widget>[
                if (_statusMessage != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(_statusMessage!),
                  ),
                TextField(
                  controller: _codeController,
                  decoration: const InputDecoration(
                    labelText: 'Verification / TOTP Code',
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: _submittingForm ? null : _submitFallbackCode,
                  icon: const Icon(Icons.check_rounded),
                  label: Text(l10n.confirmAction),
                ),
              ],
              if (_statusMessage != null && !needsCode) ...<Widget>[
                const SizedBox(height: 12),
                Row(
                  children: <Widget>[
                    const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    const SizedBox(width: 10),
                    Expanded(child: Text(_statusMessage!)),
                  ],
                ),
              ],
              if (_error != null) ...<Widget>[
                const SizedBox(height: 12),
                Text(
                  _error!,
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: scheme.error),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
