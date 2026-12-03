import 'package:flex_color_scheme/flex_color_scheme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minezweeper/src/model/config.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('load falls back to defaults on corrupt board JSON', () async {
    SharedPreferences.setMockInitialValues({'boardData': '{not json'});

    final config = AppConfig();
    await config.load();

    expect(config.boardData.sameAs(config.boardData.copyWith()), isTrue);
    expect(config.boardData.rowsSize, 9);
    expect(config.boardData.columnsSize, 9);
    expect(config.boardData.minesCount, 10);
  });

  test('load clamps a stored out-of-range board', () async {
    SharedPreferences.setMockInitialValues({
      'boardData': '{"rowsSize":2,"columnsSize":99,"minesCount":0}',
    });

    final config = AppConfig();
    await config.load();

    expect(config.boardData.rowsSize, 6);
    expect(config.boardData.columnsSize, 20);
    expect(
      config.boardData.minesCount,
      greaterThanOrEqualTo(config.boardData.minMinesCount),
    );
  });

  test('load falls back on unknown theme and scheme names', () async {
    SharedPreferences.setMockInitialValues({
      'themeMode': 'auto',
      'flexScheme': 'notAScheme',
    });

    final config = AppConfig();
    await config.load();

    expect(config.themeMode, ThemeMode.system);
    expect(config.flexScheme, FlexScheme.redWine);
  });

  test('load keeps valid saved values and is not dirty afterwards', () async {
    SharedPreferences.setMockInitialValues({
      'exploreOnTap': false,
      'boardData': '{"rowsSize":12,"columnsSize":8,"minesCount":15}',
      'themeMode': 'dark',
      'flexScheme': 'deepBlue',
    });

    final config = AppConfig();
    await config.load();

    expect(config.exploreOnTap, isFalse);
    expect(config.boardData.rowsSize, 12);
    expect(config.boardData.columnsSize, 8);
    expect(config.boardData.minesCount, 15);
    expect(config.themeMode, ThemeMode.dark);
    expect(config.flexScheme, FlexScheme.deepBlue);
    expect(config.dirty, isFalse);
  });

  test('save round-trips through load', () async {
    SharedPreferences.setMockInitialValues({});
    final config = AppConfig()
      ..exploreOnTap = false
      ..themeMode = ThemeMode.light;
    await config.save();

    final reloaded = AppConfig();
    await reloaded.load();

    expect(reloaded.exploreOnTap, isFalse);
    expect(reloaded.themeMode, ThemeMode.light);
  });
}
