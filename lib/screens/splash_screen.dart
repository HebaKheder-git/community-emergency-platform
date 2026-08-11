import 'package:flutter/material.dart';

// Swap this for your theme's actual brand red (e.g.
// Theme.of(context).colorScheme.primary) if app_theme.dart already
// defines this exact shade — kept as a local constant here since
// app_theme.dart wasn't part of what I could see.
const _brandRed = Color(0xFFE0392B);

/// Splash screen shown on every cold start. It's on screen for a fixed
/// [duration] — a pure timer, not gated on any network or session
/// check — and then hands off to whatever [onDone] resolves to.
///
/// [onDone] must only ever do fast, local work (e.g. reading the
/// onboarding flag from shared_preferences) — never a network call.
/// Any real waiting, like confirming the session with the backend,
/// belongs on the screen [onDone] navigates to, with its own loading
/// state — exactly like the app worked before onboarding/splash were
/// added. Because of that split, this splash can never hang.
class SplashScreen extends StatefulWidget {
  const SplashScreen({
    super.key,
    required this.onDone,
    this.duration = const Duration(seconds: 2),
  });

  final Future<Widget> Function() onDone;
  final Duration duration;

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
    final timer = Future.delayed(widget.duration);
    final nextScreen = await widget.onDone();
    await timer; // make sure the splash is shown for the full duration

    if (!mounted) return;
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
            // SizedBox(width: double.infinity) forces the text box to
            // span the full available width BEFORE textAlign centers
            // the glyphs inside it — guarantees dead-center text.
            SizedBox(
              width: double.infinity,
              child: Text(
                'Community Emergency',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: _brandRed,
                  fontWeight: FontWeight.w800,
                  fontSize: (size.width * 0.078).clamp(22.0, 32.0),
                ),
              ),
            ),
            const SizedBox(height: 4),
            SizedBox(
              width: double.infinity,
              child: Text(
                'Response System',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: _brandRed,
                  fontWeight: FontWeight.w400,
                  fontSize: (size.width * 0.052).clamp(16.0, 22.0),
                ),
              ),
            ),
            const Spacer(flex: 6),
            SizedBox(
              width: double.infinity,
              child: Text(
                'Soteria',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: _brandRed,
                  fontWeight: FontWeight.w500,
                  fontSize: (size.width * 0.045).clamp(15.0, 19.0),
                ),
              ),
            ),
            const SizedBox(height: 28),
          ],
        ),
      ),
    );
  }
}