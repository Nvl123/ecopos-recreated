import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'data/cloud/cloud_auth_api.dart';
import 'data/cloud/cloud_auth_controller.dart';
import 'data/cloud/session_store.dart';
import 'data/local/app_database.dart';
import 'data/repositories/repositories.dart';
import 'screens/root_shell.dart';
import 'screens/splash_screen.dart';
import 'state.dart';
import 'theme.dart';

Future<void> main() async {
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

  EcoState? state;
  if (!kIsWeb) {
    final db = AppDatabase();
    final repositories = EcoRepositories(db);
    state = EcoState(
      repositories: repositories,
      closeDatabaseOnDispose: true,
      auth: CloudAuthController(
        api: CloudAuthApi(),
        sessionStore: const SecureSessionStore(),
      ),
    );
    await state.initialize();
    unawaited(state.auth.restoreSession());
  }

  runApp(EcoApp(state: state, ownsState: state != null));
}

class EcoApp extends StatefulWidget {
  const EcoApp({
    super.key,
    this.showSplash = true,
    this.state,
    this.ownsState = false,
  });

  final bool showSplash;
  final EcoState? state;
  final bool ownsState;

  @override
  State<EcoApp> createState() => _EcoAppState();
}

class _EcoAppState extends State<EcoApp> {
  late final EcoState _state;
  late final bool _shouldDisposeState;

  @override
  void initState() {
    super.initState();
    if (widget.state != null) {
      _state = widget.state!;
      _shouldDisposeState = widget.ownsState;
    } else {
      _state = EcoState();
      _shouldDisposeState = true;
    }
  }

  @override
  void dispose() {
    if (_shouldDisposeState) {
      _state.dispose();
    }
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
        home: widget.showSplash ? const SplashScreen() : const RootShell(),
      ),
    );
  }
}
