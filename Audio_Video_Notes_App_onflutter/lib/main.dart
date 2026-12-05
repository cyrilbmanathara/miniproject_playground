import 'package:flutter/material.dart';
import 'package:flutter_edge_ai/flutter_edge_ai.dart';
import 'package:flutter_edge_ai_litertlm/flutter_edge_ai_litertlm.dart';

import 'screens/home_screen.dart';

// Only needed if the AI model download is refused (see the setup notes).
// Pass it when running/building: --dart-define=HUGGINGFACE_TOKEN=hf_xxx
const String _hfToken = String.fromEnvironment('HUGGINGFACE_TOKEN');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await FlutterEdgeAi.initialize(
      inferenceEngines: const [LiteRtLmEngine()],
      huggingFaceToken: _hfToken.isEmpty ? null : _hfToken,
    );
  } catch (e) {
    // The app still works without the AI summary; that feature will show
    // the problem when you try to use it.
    debugPrint('AI engine setup failed: $e');
  }
  runApp(const AvNotesApp());
}

class AvNotesApp extends StatelessWidget {
  const AvNotesApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'AV Notes',
      theme: ThemeData(colorSchemeSeed: Colors.indigo, useMaterial3: true),
      home: const HomeScreen(),
    );
  }
}