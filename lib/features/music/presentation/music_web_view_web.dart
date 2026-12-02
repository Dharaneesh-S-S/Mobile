// ignore: depend_on_referenced_packages
import 'dart:ui_web' as ui_web;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
// ignore: depend_on_referenced_packages
import 'package:web/web.dart' as web;

bool _musicViewRegistered = false;

Widget buildMusicWebView() {
  const viewType = 'aurabeat-music-frame';

  if (!_musicViewRegistered) {
    ui_web.platformViewRegistry.registerViewFactory(
      viewType,
      (int viewId) {
        final iframe = web.HTMLIFrameElement()
          ..src = kDebugMode ? 'http://127.0.0.1:5177/' : '/music/index.html?v=20261202'
          ..style.border = 'none'
          ..style.width = '100%'
          ..style.height = '100%';
        return iframe;
      },
    );
    _musicViewRegistered = true;
  }

  return const HtmlElementView(viewType: viewType);
}
