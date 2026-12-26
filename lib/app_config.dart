/// Feature switches for Addo.
///
/// The values here are the built-in defaults. At launch the app also reads
/// `remote_config/addo_config.json` from [remoteConfigUrl] (a file you keep
/// in Git, so every change is versioned) and lets it override them, per app
/// version. See remote_config.dart.
///
/// If every unlock option is off, a missed puzzle's best answer simply
/// opens with one tap ("Reveal best answer").
class AppConfig {
  AppConfig._();

  /// Where the live config lives. Point this at the raw URL of
  /// remote_config/addo_config.json in your GitHub repo, e.g.
  /// https://raw.githubusercontent.com/<you>/addo/main/remote_config/addo_config.json
  /// Leave empty to use only the defaults below.
  static const String remoteConfigUrl =
      'https://raw.githubusercontent.com/SophieW/addo/main/remote_config/addo_config.json';

  /// The banner ad at the bottom of the result page, after a puzzle.
  static bool showAdBanner = false; // Off until real ads are connected.

  /// "Share to unlock": share the puzzle with a friend to see the answer.
  static bool showShareToUnlock = true;

  /// "Watch ad to unlock": watch a short ad to see the answer.
  static bool showWatchAdToUnlock = false; // Off until real ads are connected.

  /// "No ads + free reveals · $2.99": the one-time purchase, both on the
  /// result page and in the ⋮ menu (with "Restore purchase").
  static bool showRemoveAdsPurchase = false; // Off until real purchases are set up.

  /// Which remote config is in effect (its "configVersion"), or null when
  /// running on the built-in defaults.
  static int? activeConfigVersion;

  /// True when at least one way to unlock an answer is switched on.
  static bool get anyUnlockOption =>
      showShareToUnlock || showWatchAdToUnlock || showRemoveAdsPurchase;

  /// Applies resolved flags (unknown keys are ignored, missing keys keep
  /// their current value).
  static void apply(Map<String, bool> flags, {int? configVersion}) {
    showAdBanner = flags['showAdBanner'] ?? showAdBanner;
    showShareToUnlock = flags['showShareToUnlock'] ?? showShareToUnlock;
    showWatchAdToUnlock = flags['showWatchAdToUnlock'] ?? showWatchAdToUnlock;
    showRemoveAdsPurchase =
        flags['showRemoveAdsPurchase'] ?? showRemoveAdsPurchase;
    activeConfigVersion = configVersion ?? activeConfigVersion;
  }
}
