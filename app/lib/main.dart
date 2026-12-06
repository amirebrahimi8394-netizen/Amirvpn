import 'package:flutter/material.dart';

import 'app.dart';
import 'core/api_client.dart';
import 'core/vpn_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final controller = VpnController(apiClient: AmirvpnApiClient());
  await controller.initialize();
  runApp(AmirvpnApp(controller: controller));
}
