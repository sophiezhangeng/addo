// Progress.memory sets private fields from named parameters, which can't
// be initializing formals (named parameters can't be private).
// ignore_for_file: prefer_initializing_formals

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'levels.dart';

/// The player's progress on the level path, saved on the device:
/// stars per finished level, puzzles solved inside an unfinished level,
/// and placement-test skips.
class Progress extends ChangeNotifier {
  Progress._(this._prefs, this._stars, this._partial, this._placementUnit,
      this._answersUnlocked);

  /// In-memory progress (tests, or before anything is saved).
  Progress.memory({
    Map<String, int>? stars,
    int placementUnit = 0,
    bool answersUnlocked = false,
  })  : _prefs = null,
        _stars = {...?stars},
        _partial = {},
        _placementUnit = placementUnit,
        _answersUnlocked = answersUnlocked;

  static const _starsKey = 'level_stars';
  static const _partialKey = 'level_partial';
  static const _placementKey = 'placement_unit';
  static const _fingerprintKey = 'levels_fingerprint';
  static const _answersUnlockedKey = 'answers_unlocked';

  static Future<Progress> load() async {
    final prefs = await SharedPreferences.getInstance();
    // Progress saved against a different set of levels would unlock the
    // wrong ones, so start the path fresh when the levels change.
    // (Purchases are kept.)
    if (prefs.getString(_fingerprintKey) != levelsFingerprint) {
      await prefs.remove(_starsKey);
      await prefs.remove(_partialKey);
      await prefs.remove(_placementKey);
      await prefs.setString(_fingerprintKey, levelsFingerprint);
    }
    final stars = <String, int>{};
    for (final entry in prefs.getStringList(_starsKey) ?? const <String>[]) {
      final parts = entry.split(':');
      if (parts.length == 2) stars[parts[0]] = int.tryParse(parts[1]) ?? 0;
    }
    final partial = <String, List<bool>>{};
    for (final entry in prefs.getStringList(_partialKey) ?? const <String>[]) {
      final parts = entry.split(':');
      if (parts.length == 2 && parts[1].isNotEmpty) {
        partial[parts[0]] = [for (final c in parts[1].split(',')) c == '1'];
      }
    }
    return Progress._(prefs, stars, partial, prefs.getInt(_placementKey) ?? 0,
        prefs.getBool(_answersUnlockedKey) ?? false);
  }

  final SharedPreferences? _prefs;

  /// Finished levels → best stars (0–3). Present means passed.
  final Map<String, int> _stars;

  /// Unfinished levels → puzzles solved so far (true = exact).
  final Map<String, List<bool>> _partial;

  /// Units below this were skipped with a placement test.
  int _placementUnit;
  int get placementUnit => _placementUnit;

  static String _key(int unit, int level) => '$unit-$level';

  int starsFor(int unit, int level) => _stars[_key(unit, level)] ?? 0;

  int get totalStars => _stars.values.fold(0, (a, b) => a + b);

  bool isPassed(int unit, int level) =>
      _stars.containsKey(_key(unit, level)) || unit < _placementUnit;

  bool isUnlocked(int unit, int level) {
    if (unit == 0 && level == 0) return true;
    if (unit < _placementUnit) return true;
    if (unit == _placementUnit && level == 0) return true;
    if (level > 0) return isPassed(unit, level - 1);
    return isPassed(unit - 1, allUnits[unit - 1].levels.length - 1);
  }

  bool isUnitComplete(int unit) {
    final levels = allUnits[unit].levels.length;
    return isPassed(unit, levels - 1);
  }

  /// The furthest unit the player has reached (drives Practice leniency).
  int get furthestUnit {
    var furthest = 0;
    for (var u = 0; u < allUnits.length; u++) {
      if (isUnlocked(u, 0)) furthest = u;
    }
    return furthest;
  }

  /// The next level to play, or null when the whole path is done.
  (int, int)? get currentLevel {
    for (var u = 0; u < allUnits.length; u++) {
      for (var l = 0; l < allUnits[u].levels.length; l++) {
        if (isUnlocked(u, l) && !isPassed(u, l)) return (u, l);
      }
    }
    return null;
  }

  // ---- Inside a level -----------------------------------------------------

  /// Puzzles already solved in an unfinished level (true = exact), so the
  /// player resumes where they left off.
  List<bool> partialFor(int unit, int level) =>
      List.of(_partial[_key(unit, level)] ?? const <bool>[]);

  Future<void> savePartial(int unit, int level, List<bool> solved) async {
    _partial[_key(unit, level)] = List.of(solved);
    notifyListeners();
    await _savePartials();
  }

  Future<void> _savePartials() async {
    await _prefs?.setStringList(_partialKey, [
      for (final e in _partial.entries)
        '${e.key}:${e.value.map((x) => x ? '1' : '0').join(',')}',
    ]);
  }

  /// Marks a level finished (keeping the best stars) and clears its
  /// in-progress record.
  Future<void> recordLevel(int unit, int level, int stars) async {
    final key = _key(unit, level);
    final best = _stars[key];
    if (best == null || stars > best) _stars[key] = stars;
    _partial.remove(key);
    notifyListeners();
    await _prefs?.setStringList(
      _starsKey,
      [for (final e in _stars.entries) '${e.key}:${e.value}'],
    );
    await _savePartials();
  }

  // ---- Placement ----------------------------------------------

  /// A passed placement test unlocks [unit] and everything before it.
  Future<void> placeInto(int unit) async {
    if (unit <= _placementUnit) return;
    _placementUnit = unit;
    notifyListeners();
    await _prefs?.setInt(_placementKey, unit);
  }

  // ---- Purchases ---------------------------------------------------------

  bool _answersUnlocked;

  /// The player bought "Unlock all answers": every best answer opens with
  /// one tap, with no sharing or ads.
  bool get answersUnlocked => _answersUnlocked;

  Future<void> setAnswersUnlocked(bool unlocked) async {
    _answersUnlocked = unlocked;
    notifyListeners();
    await _prefs?.setBool(_answersUnlockedKey, unlocked);
  }

  /// Clears level progress (purchases are kept).
  Future<void> reset() async {
    _stars.clear();
    _partial.clear();
    _placementUnit = 0;
    notifyListeners();
    await _prefs?.remove(_starsKey);
    await _prefs?.remove(_partialKey);
    await _prefs?.remove(_placementKey);
  }
}
