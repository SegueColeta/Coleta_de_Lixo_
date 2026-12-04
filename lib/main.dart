import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'firebase_options.dart';
import 'services/firebase_notification_manager.dart';
import 'views/home/home_page.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const SegueColetaApp());
  WidgetsBinding.instance.addPostFrameCallback((_) {
    unawaited(_initializeRemoteServices());
  });
}

Future<void> _initializeRemoteServices() async {
  try {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
    await FirebaseNotificationManager.instance.inicializar();
  } catch (error) {
    debugPrint('Serviços remotos indisponíveis: $error');
  }
}

class SegueColetaApp extends StatelessWidget {
  const SegueColetaApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'Segue Coleta',
        navigatorKey: FirebaseNotificationManager.navigatorKey,
        home: const HomePage(),
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: const [Locale('pt', 'BR')],
      );
}
