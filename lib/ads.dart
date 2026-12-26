import 'dart:async';

import 'package:material_ui/material_ui.dart';

/// Shows a rewarded ad. Completes with true when the player watched it
/// through (and so earned the reward).
abstract class RewardedAdService {
  Future<bool> show(BuildContext context);
}

/// The ad service the app uses. Swap in a real provider (for example
/// Google AdMob via the google_mobile_ads package) once there's an ad
/// account and ad unit IDs; nothing else in the app needs to change.
RewardedAdService rewardedAds = PlaceholderRewardedAds();

/// A stand-in until real ads are wired up: a 5-second "ad" screen.
class PlaceholderRewardedAds implements RewardedAdService {
  PlaceholderRewardedAds({this.seconds = 5});

  final int seconds;

  @override
  Future<bool> show(BuildContext context) async {
    final watched = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _PlaceholderAd(seconds: seconds),
    );
    return watched ?? false;
  }
}

class _PlaceholderAd extends StatefulWidget {
  const _PlaceholderAd({required this.seconds});

  final int seconds;

  @override
  State<_PlaceholderAd> createState() => _PlaceholderAdState();
}

class _PlaceholderAdState extends State<_PlaceholderAd> {
  late int _left = widget.seconds;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      setState(() => _left--);
      if (_left <= 0) t.cancel();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final done = _left <= 0;
    return AlertDialog(
      key: const ValueKey('placeholder-ad'),
      title: const Text('Advertisement'),
      content: SizedBox(
        height: 140,
        child: Center(
          child: Text(
            done ? 'Thanks for watching!' : 'Your ad plays here… $_left',
            textAlign: TextAlign.center,
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Skip'),
        ),
        FilledButton(
          key: const ValueKey('ad-done'),
          onPressed: done ? () => Navigator.of(context).pop(true) : null,
          child: const Text('Reveal answer'),
        ),
      ],
    );
  }
}


/// A banner ad slot pinned to the bottom of result screens (after the
/// player finishes a puzzle). Hidden for players who bought "Remove ads".
/// Placeholder until a real provider (e.g. AdMob BannerAd) is wired up.
class AdBanner extends StatelessWidget {
  const AdBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return SafeArea(
      top: false,
      child: Container(
        key: const ValueKey('ad-banner'),
        height: 56,
        margin: const EdgeInsets.fromLTRB(12, 4, 12, 8),
        decoration: BoxDecoration(
          color: scheme.surface.withValues(alpha: 0.85),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: scheme.outlineVariant),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: scheme.secondaryContainer,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text('Ad', style: text.labelSmall),
            ),
            const SizedBox(width: 8),
            Text('Your banner ad shows here',
                style: text.bodyMedium
                    ?.copyWith(color: scheme.onSurfaceVariant)),
          ],
        ),
      ),
    );
  }
}
