import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:terron/core/theme/app_theme.dart';
import 'package:terron/core/router/app_router.dart';
import 'package:terron/core/services/firebase_service.dart';
import 'package:terron/core/state/terron_state.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await FirebaseService.instance.initialize();
  unawaited(TerronState.instance.loadFarmsFromFirestore());
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
    ),
  );
  runApp(const TerronApp());
}

class TerronApp extends StatelessWidget {
  const TerronApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'TERRON',
      debugShowCheckedModeBanner: false,
      theme: TerronTheme.dark,
      routerConfig: TerronRouter.router,
    );
  }
}
