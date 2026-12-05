import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'dev/shot_api.dart';
import 'screens/login_screen.dart';
import 'screens/shell.dart';
import 'state/session.dart';
import 'theme.dart';

class AiZhangguiApp extends ConsumerWidget {
  const AiZhangguiApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final loggedIn = ref.watch(sessionProvider.select((s) => s.loggedIn));
    return MaterialApp(
      title: 'AI掌柜',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      locale: const Locale('zh', 'CN'),
      supportedLocales: const [Locale('zh', 'CN')],
      localizationsDelegates: [...FLocalizations.localizationsDelegates],
      builder: (context, child) => FTheme(
        data: buildFTheme(),
        child: FToaster(
          child: RepaintBoundary(key: shotBoundary, child: child),
        ),
      ),
      home: loggedIn ? const Shell() : const LoginScreen(),
    );
  }
}
