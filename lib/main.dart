import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'screens/root_shell.dart';
import 'state.dart';
import 'theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
      statusBarBrightness: Brightness.light,
      systemNavigationBarColor: Colors.white,
      systemNavigationBarIconBrightness: Brightness.dark,
    ),
  );
  runApp(const EcoApp());
}

class EcoApp extends StatefulWidget {
  const EcoApp({super.key});

  @override
  State<EcoApp> createState() => _EcoAppState();
}

class _EcoAppState extends State<EcoApp> {
  late final EcoState _state;

  @override
  void initState() {
    super.initState();
    _state = EcoState();
  }

  @override
  void dispose() {
    _state.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return EcoScope(
      state: _state,
      child: MaterialApp(
        title: 'ECO POS',
        debugShowCheckedModeBanner: false,
        theme: buildEcoTheme(),
        home: const RootShell(),
      ),
    );
  }
}
