import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

// Swap this for your theme's actual brand red (e.g.
// Theme.of(context).colorScheme.primary) if app_theme.dart already
// defines this exact shade — kept as a local constant here since
// app_theme.dart wasn't part of what I could see.
const _brandRed = AppColors.primaryRed;

/// Splash screen shown on every cold start. It stays on screen for at
/// least [minDuration] AND until [onReady] resolves the widget to
/// navigate to next (Onboarding, SignUp/Login, or Home) — whichever
/// takes longer — so a fast device never flashes the splash for less
/// than [minDuration], and a slow token/session check never cuts it
/// short.
class SplashScreen extends StatefulWidget {
  const SplashScreen({
    super.key,
    required this.onReady,
    this.minDuration = const Duration(seconds: 3),
  });

  /// Resolves to the screen the app should land on once startup
  /// checks (onboarding flag + session validity) complete.
  final Future<Widget> Function() onReady;
  final Duration minDuration;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    final results = await Future.wait<Object>([
      widget.onReady(),
      Future.delayed(widget.minDuration),
    ]);
    if (!mounted) return;
    final nextScreen = results.first as Widget;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => nextScreen),
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final logoSize = (size.width * 0.34).clamp(96.0, 170.0);

    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Column(
          children: [
            const Spacer(flex: 5),
            Image.asset(
              'assets/app_symbol_red.png',
              width: logoSize,
              height: logoSize,
            ),
            const SizedBox(height: 28),
            Text(
              'Community Emergency',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: _brandRed,
                fontWeight: FontWeight.w800,
                fontSize: (size.width * 0.078).clamp(22.0, 32.0),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Response System',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: _brandRed,
                fontWeight: FontWeight.w400,
                fontSize: (size.width * 0.052).clamp(16.0, 22.0),
              ),
            ),
            const Spacer(flex: 6),
            Text(
              'Soteria',
              style: TextStyle(
                color: _brandRed,
                fontWeight: FontWeight.w500,
                fontSize: (size.width * 0.045).clamp(15.0, 19.0),
              ),
            ),
            const SizedBox(height: 28),
          ],
        ),
      ),
    );
  }
}