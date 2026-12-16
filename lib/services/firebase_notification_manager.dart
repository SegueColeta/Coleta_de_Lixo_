import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import '../controllers/notification_controller.dart';
import '../views/notification/notification_page.dart';

class FirebaseNotificationManager {
  static final FirebaseNotificationManager instance = FirebaseNotificationManager._internal();
  FirebaseNotificationManager._internal();

  static final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();
  final FirebaseMessaging _messaging = FirebaseMessaging.instance;

  Future<void> inicializar() async {
    await NotificationController.instance.inicializar();
    FirebaseMessaging.onMessage.listen(NotificationController.instance.adicionarNotificacaoFirebase);
    FirebaseMessaging.onMessageOpenedApp.listen((message) {
      NotificationController.instance.adicionarNotificacaoFirebase(message);
      _abrirTelaHistorico();
    });
    await _configurarEntregaRemota();

    final message = await _messaging.getInitialMessage();
    if (message != null) {
      NotificationController.instance.adicionarNotificacaoFirebase(message);
      Future.delayed(const Duration(milliseconds: 500), _abrirTelaHistorico);
    }
  }

  Future<void> _configurarEntregaRemota() async {
    try {
      if (!NotificationController.instance.notificacoesAtivas) {
        await _messaging.unsubscribeFromTopic('garanhuns_coleta');
        return;
      }
      final settings = await _messaging.requestPermission(alert: true, badge: true, sound: true);
      if (settings.authorizationStatus != AuthorizationStatus.denied) {
        await _messaging.subscribeToTopic('garanhuns_coleta');
      } else {
        await _messaging.unsubscribeFromTopic('garanhuns_coleta');
      }
    } catch (error) {
      debugPrint('Falha ao configurar notificações remotas: $error');
    }
  }

  void _abrirTelaHistorico() {
    navigatorKey.currentState?.push(MaterialPageRoute(builder: (_) => const NotificationPage()));
  }
}
