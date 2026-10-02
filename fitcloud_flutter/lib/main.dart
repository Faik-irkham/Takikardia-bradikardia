import 'package:flutter/material.dart';

import 'fitcloud_service.dart';
import 'spike_page.dart';

void main() {
  runApp(const FitCloudSpikeApp());
}

class FitCloudSpikeApp extends StatelessWidget {
  const FitCloudSpikeApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'FitCloud Spike',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF0D9488)),
      ),
      home: SpikePage(service: FitCloudService()),
    );
  }
}
