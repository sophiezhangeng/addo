import 'package:flutter_test/flutter_test.dart';
import 'package:numbers_round/remote_config.dart';

void main() {
  const doc = {
    'configVersion': 2,
    'defaults': {'showAdBanner': true, 'showWatchAdToUnlock': true},
    'rules': [
      {
        'minAppVersion': '1.0.0',
        'maxAppVersion': '1.0.99',
        'set': {'showAdBanner': false},
      },
      {
        'minAppVersion': '1.2.0',
        'set': {'showWatchAdToUnlock': false},
      },
    ],
  };

  test('rules apply only to matching app versions', () {
    expect(resolveFlags(doc, '1.0.3'),
        {'showAdBanner': false, 'showWatchAdToUnlock': true});
    expect(resolveFlags(doc, '1.1.0'),
        {'showAdBanner': true, 'showWatchAdToUnlock': true});
    expect(resolveFlags(doc, '1.10.0'),
        {'showAdBanner': true, 'showWatchAdToUnlock': false});
  });

  test('versions compare numerically', () {
    expect(compareVersions('1.10.0', '1.9.9'), 1);
    expect(compareVersions('1.0.0+5', '1.0.0'), 0);
    expect(compareVersions('2.0', '2.0.1'), -1);
  });
}
