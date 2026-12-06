import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../core/vpn_controller.dart';
import '../../l10n/app_localizations.dart';
import '../../theme/app_theme.dart';

/// Secure Mozilla/Firefox OAuth sign-in flow.
/// Uses an embedded WebView on Android/iOS and intercepts the OAuth callback
/// URL/code without ever persisting plain-text passwords.
class FirefoxWebViewSignInPage extends StatefulWidget {
  const FirefoxWebViewSignInPage({
    super.key,
    required this.controller,
    this.initialUrl = 'https://accounts.firefox.com/oauth/',
  });

  final VpnController controller;
  final String initialUrl;

  @override
  State<FirefoxWebViewSignInPage> createState() =>
      _FirefoxWebViewSignInPageState();
}

class _FirefoxWebViewSignInPageState extends State<FirefoxWebViewSignInPage> {
  final TextEditingController _callbackController = TextEditingController();
  WebViewController? _webViewController;
  bool _submitting = false;
  bool _pageLoading = false;

  bool get _supportsEmbeddedWebView =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  @override
  void initState() {
    super.initState();
    if (_supportsEmbeddedWebView) {
      _pageLoading = true;
      _webViewController = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setNavigationDelegate(
          NavigationDelegate(
            onPageFinished: (_) {
              if (mounted) setState(() => _pageLoading = false);
            },
            onNavigationRequest: (NavigationRequest request) {
              if (_isOAuthCallback(request.url)) {
                _submitCallback(request.url);
                return NavigationDecision.prevent;
              }
              return NavigationDecision.navigate;
            },
          ),
        )
        ..loadRequest(Uri.parse(widget.initialUrl));
    }
  }

  bool _isOAuthCallback(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null) return false;
    return uri.queryParameters.containsKey('code') &&
        (uri.host.contains('127.0.0.1') ||
            uri.host.contains('localhost') ||
            uri.scheme == 'amirvpn' ||
            uri.path.contains('oauth/success'));
  }

  Future<void> _submitCallback(String value) async {
    if (_submitting || value.trim().isEmpty) return;
    setState(() => _submitting = true);
    final ok = await widget.controller.completeBrowserSignIn(value);
    if (!mounted) return;
    setState(() => _submitting = false);
    if (ok) {
      Navigator.of(context).pop(true);
    } else if (widget.controller.lastError != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(widget.controller.lastError!)),
      );
    }
  }

  @override
  void dispose() {
    _callbackController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.webViewSignInTitle),
      ),
      body: _supportsEmbeddedWebView && _webViewController != null
          ? Stack(
              children: <Widget>[
                WebViewWidget(controller: _webViewController!),
                if (_pageLoading || _submitting)
                  const LinearProgressIndicator(),
              ],
            )
          : ListView(
              padding: const EdgeInsets.all(20),
              children: <Widget>[
                SurfaceCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        l10n.webViewDesktopHint,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        controller: _callbackController,
                        decoration: InputDecoration(
                          labelText: l10n.oauthCallbackLabel,
                          hintText: 'https://127.0.0.1/...?code=...',
                        ),
                      ),
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        onPressed: _submitting
                            ? null
                            : () => _submitCallback(_callbackController.text),
                        icon: const Icon(Icons.verified_user_outlined),
                        label: Text(l10n.completeSignInAction),
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}
