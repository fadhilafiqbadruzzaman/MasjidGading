// Halaman WebView Midtrans Snap untuk menyelesaikan pembayaran online.
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../../../Inti/Tema/TemaAplikasi.dart';

class MidtransSnapScreen extends StatefulWidget {
  final String snapToken;
  final String title;
  final String orderId;

  const MidtransSnapScreen({
    super.key,
    required this.snapToken,
    this.title = 'Pembayaran Aman Midtrans',
    required this.orderId,
  });

  @override
  State<MidtransSnapScreen> createState() => _MidtransSnapScreenState();
}

class _MidtransSnapScreenState extends State<MidtransSnapScreen> {
  WebViewController? _controller;
  bool _isLoading = true;
  bool _hasPopped = false;
  late final String _snapUrl;

  @override
  void initState() {
    super.initState();
    _snapUrl = 'https://app.sandbox.midtrans.com/snap/v2/vtweb/${widget.snapToken}';
    if (kIsWeb) {
      _isLoading = false;
      return;
    }

    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (url) {
            if (mounted) setState(() => _isLoading = true);
          },
          onPageFinished: (url) {
            if (mounted) setState(() => _isLoading = false);
            _handleUrlNavigation(url);
          },
          onNavigationRequest: (request) {
            if (_handleUrlNavigation(request.url)) {
              return NavigationDecision.prevent;
            }
            return NavigationDecision.navigate;
          },
        ),
      )
      ..loadRequest(Uri.parse(_snapUrl));
  }

  bool _handleUrlNavigation(String url) {
    if (_hasPopped) return true;
    final low = url.toLowerCase();
    final isCallback = low.contains('payment_finish') || low.contains('example.com');
    String? result;
    if (low.contains('transaction_status=expire') || low.contains('expire') || low.contains('error') || low.contains('cancel') || low.contains('deny')) {
      result = 'failed';
    } else if (low.contains('unfinish') || low.contains('status_code=201')) {
      result = 'pending';
    } else if (low.contains('finish') || low.contains('status_code=200') || low.contains('transaction_status=settlement') || isCallback) {
      result = 'success';
    }
    if (result != null && mounted) {
      _hasPopped = true;
      Navigator.pop(context, result);
      return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          if (!kIsWeb)
            IconButton(
              icon: const Icon(Icons.refresh),
              tooltip: 'Muat Ulang Halaman Pembayaran',
              onPressed: () => _controller?.reload(),
            ),
        ],
      ),
      body: kIsWeb
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.payment_rounded, size: 56, color: AppTheme.primary),
                    const SizedBox(height: 16),
                    const Text(
                      'Lanjutkan Pembayaran di Tab Baru',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Klik tombol di bawah untuk membuka halaman pembayaran aman Midtrans.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 20),
                    ElevatedButton.icon(
                      onPressed: () => launchUrl(
                        Uri.parse(_snapUrl),
                        webOnlyWindowName: '_blank',
                      ),
                      icon: const Icon(Icons.open_in_new),
                      label: const Text('Buka Midtrans'),
                    ),
                  ],
                ),
              ),
            )
          : Stack(
              children: [
                if (_controller != null) WebViewWidget(controller: _controller!),
                if (_isLoading)
            const Center(
              child: Card(
                child: Padding(
                  padding: EdgeInsets.all(20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircularProgressIndicator(color: AppTheme.primary),
                      SizedBox(height: 12),
                      Text('Menghubungkan ke Midtrans...', style: TextStyle(fontWeight: FontWeight.bold)),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
      bottomNavigationBar: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.06),
              blurRadius: 10,
              offset: const Offset(0, -2),
            ),
          ],
        ),
        child: Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => Navigator.pop(context, 'pending'),
                child: const Text('Bayar Nanti'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: ElevatedButton(
                onPressed: () => Navigator.pop(context, 'check_status'),
                child: const Text('Cek Status Pembayaran'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
