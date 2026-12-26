import 'package:material_ui/material_ui.dart';

import 'progress.dart';

/// Buys and restores the one-time "Unlock all answers" purchase.
abstract class PurchaseService {
  /// The price shown in the app until the store reports the real one.
  String get unlockAllPrice;

  /// Completes with true when the purchase went through.
  Future<bool> buyUnlockAll(BuildContext context);

  /// Completes with true when an earlier purchase was found.
  Future<bool> restore(BuildContext context);
}

/// The purchase service the app uses. Swap in a real one (Apple's in-app
/// purchase via the in_app_purchase package, with an "unlock_all_answers"
/// product set up in App Store Connect); nothing else needs to change.
PurchaseService purchases = PlaceholderPurchases();

/// A stand-in until real purchases are set up: buying always succeeds and
/// charges nothing; there is never an earlier purchase to restore.
class PlaceholderPurchases implements PurchaseService {
  @override
  String get unlockAllPrice => r'$2.99';

  @override
  Future<bool> buyUnlockAll(BuildContext context) async => true;

  @override
  Future<bool> restore(BuildContext context) async => false;
}

/// Offers the purchase (with "Restore purchase" for players who already
/// bought it, which Apple requires), then records the result. Returns true
/// when the answers are now unlocked.
Future<bool> buyUnlockAll(BuildContext context, Progress progress) async {
  final messenger = ScaffoldMessenger.of(context);
  final price = purchases.unlockAllPrice;
  final choice = await showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      key: const ValueKey('purchase-dialog'),
      title: const Text('Remove ads + free reveals'),
      content: Text(
        'One-time purchase: $price\n\n'
        '• No ads, ever\n'
        '• Reveal the best answer to any puzzle with one tap, '
        'no sharing or ads needed'
        '${purchases is PlaceholderPurchases ? '\n\n(Test purchase: no money is charged.)' : ''}',
      ),
      actions: [
        TextButton(
          key: const ValueKey('purchase-restore'),
          onPressed: () => Navigator.of(context).pop('restore'),
          child: const Text('Restore purchase'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Not now'),
        ),
        FilledButton(
          key: const ValueKey('purchase-confirm'),
          onPressed: () => Navigator.of(context).pop('buy'),
          child: Text('Buy $price'),
        ),
      ],
    ),
  );
  if (choice == null || !context.mounted) return false;

  final ok = choice == 'buy'
      ? await purchases.buyUnlockAll(context)
      : await purchases.restore(context);
  if (ok) {
    await progress.setAnswersUnlocked(true);
    messenger.showSnackBar(SnackBar(
        content: Text(choice == 'buy'
            ? 'Ads removed and reveals are free. Thanks for your support!'
            : 'Purchase restored. Ads removed and reveals are free.')));
  } else if (choice == 'restore') {
    messenger.showSnackBar(
        const SnackBar(content: Text('No earlier purchase found.')));
  }
  return ok;
}

/// Restores an earlier purchase directly (from the menu).
Future<void> restorePurchases(BuildContext context, Progress progress) async {
  final messenger = ScaffoldMessenger.of(context);
  if (await purchases.restore(context)) {
    await progress.setAnswersUnlocked(true);
    messenger.showSnackBar(const SnackBar(
        content: Text('Purchase restored. Ads removed and reveals are free.')));
  } else {
    messenger.showSnackBar(
        const SnackBar(content: Text('No earlier purchase found.')));
  }
}
