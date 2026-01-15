import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'firebase_options.dart';
import 'src/data/providers.dart';
import 'src/presentation/screens/gallery_screen.dart';
import 'src/presentation/screens/login_screen.dart';
import 'src/presentation/theme/theme.dart';
import 'src/presentation/widgets/notification_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (Firebase.apps.isEmpty) {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  }
  await NotificationService.instance.init();
  runApp(const ProviderScope(child: ArtLabApp()));
}

class ArtLabApp extends ConsumerWidget {
  const ArtLabApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authStateProvider);

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'ArtLab',
      theme: AppTheme.light,
      home: auth.when(
        data: (user) => user == null ? const LoginScreen() : const GalleryScreen(),
        loading: () => const Scaffold(
          body: Center(child: CircularProgressIndicator()),
        ),
        error: (e, _) => Scaffold(
          body: Center(child: Text('Auth error: $e')),
        ),
      ),
    );
  }
}
