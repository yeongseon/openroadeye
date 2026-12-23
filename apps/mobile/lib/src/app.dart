import 'package:material_ui/material_ui.dart';

import 'home_page.dart';
import 'session_controller.dart';

class OpenRoadEyeApp extends StatelessWidget {
  const OpenRoadEyeApp({required this.controller, super.key});

  final SessionController controller;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'OpenRoadEye',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorSchemeSeed: Colors.teal, useMaterial3: true),
      home: HomePage(controller: controller),
    );
  }
}
