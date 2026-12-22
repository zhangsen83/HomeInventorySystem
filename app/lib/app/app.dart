import 'package:flutter/material.dart';

import '../core/theme/theme.dart';

class SimpanApp extends StatelessWidget {
  const SimpanApp({super.key, required this.home});

  final Widget home;

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Simpan',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        home: home,
      );
}
