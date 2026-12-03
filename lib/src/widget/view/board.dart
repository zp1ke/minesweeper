import 'dart:async';

import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minezweeper/provider.dart';
import 'package:minezweeper/src/exception/game_over.dart';
import 'package:minezweeper/src/extension/game_event.dart';
import 'package:minezweeper/src/l10n/app_l10n.g.dart';
import 'package:minezweeper/src/model/board.dart';
import 'package:minezweeper/src/model/cell.dart';
import 'package:minezweeper/src/model/config.dart';
import 'package:minezweeper/src/model/event.dart';
import 'package:minezweeper/src/model/game_event.dart';
import 'package:minezweeper/src/service/gaming.dart';
import 'package:minezweeper/src/widget/atom/cell.dart';
import 'package:minezweeper/src/widget/molecule/board_header.dart';
import 'package:minezweeper/theme.dart';

/// The playable grid.
class BoardWidget extends ConsumerStatefulWidget {
  /// Creates a board that listens to [eventHandler].
  const BoardWidget({super.key, required this.eventHandler});

  /// Bus used to reload the board and open scores.
  final EventHandler eventHandler;

  @override
  BoardWidgetState createState() => BoardWidgetState();
}

const _margin = 0.4;
const _padding = 4.0;

/// State for [BoardWidget].
class BoardWidgetState extends ConsumerState<BoardWidget>
    implements EventListener {
  late Board _board;
  Timer? _timer;

  var _secondsStartedMs = 0;
  var _secondsElapsed = 0;
  var _loading = false;
  var _scoreSubmitted = false;

  bool? _winner;
  String? _message;

  AppConfig get _config => ref.read(AppProvider().configProvider).config;

  @override
  void initState() {
    super.initState();
    _board = Board(boardData: _config.boardData)
      ..setMines(_config.boardData.minesCount);
    widget.eventHandler.addListener(this);
    Future.delayed(Duration.zero, _startTimer);
  }

  /// Restarts the elapsed-time clock for a new game.
  void _startTimer() {
    _timer?.cancel();
    _secondsStartedMs = DateTime.now().millisecondsSinceEpoch;
    _secondsElapsed = 0;
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) {
        return;
      }
      final elapsed =
          (DateTime.now().millisecondsSinceEpoch - _secondsStartedMs) / 1000;
      setState(() {
        _secondsElapsed = elapsed.toInt();
      });
    });
    if (mounted) {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final content = LayoutBuilder(
      builder: (context, constraints) => Column(
        children: [
          BoardHeader(
            secondsElapsed: _secondsElapsed,
            minesLeft: _board.minesLeft,
          ),
          _messageLabel(),
          ..._rows(context, width: constraints.maxWidth - _margin),
          if (_timer == null) _toolbar(theme),
        ],
      ),
    );
    if (_loading) {
      return Stack(
        children: [
          content,
          Container(
            width: double.infinity,
            height: double.infinity,
            color: theme.canvasColor.withValues(alpha: .8),
            child: const Center(child: CircularProgressIndicator.adaptive()),
          ),
        ],
      );
    }
    return content;
  }

  Widget _messageLabel() {
    final theme = Theme.of(context);
    var backgroundColor = Colors.transparent;
    var textColor = Colors.transparent;
    if (_winner != null) {
      backgroundColor = _winner!
          ? theme.colorScheme.success
          : theme.colorScheme.error;
      textColor = _winner!
          ? theme.colorScheme.onSuccess
          : theme.colorScheme.onError;
    }
    return Container(
      padding: const EdgeInsets.symmetric(
        vertical: _padding,
        horizontal: _padding * 2,
      ),
      margin: const EdgeInsets.only(bottom: _padding),
      color: backgroundColor,
      child: Center(
        child: Text(
          _message ?? ' ',
          style: TextStyle(fontWeight: FontWeight.w700, color: textColor),
        ),
      ),
    );
  }

  List<Widget> _rows(BuildContext context, {required double width}) {
    final rows = <Widget>[];
    for (var rowIndex = 0; rowIndex < _board.rowsSize; rowIndex++) {
      rows.add(_row(context, rowIndex, width));
    }
    return rows;
  }

  Widget _row(BuildContext context, int rowIndex, double width) {
    final cells = <Widget>[];
    final cellSize =
        width / _board.columnsSize - (_margin * _board.columnsSize + _margin);
    for (var columnIndex = 0; columnIndex < _board.columnsSize; columnIndex++) {
      final cell = _board.cellAt(rowIndex: rowIndex, columnIndex: columnIndex);
      cells.add(cell != null ? _cell(context, cell, cellSize) : Container());
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: _margin * 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: cells,
      ),
    );
  }

  Widget _cell(BuildContext context, Cell cell, double size) => CellWidget(
    cell: cell,
    size: size,
    onTap: _board.isActive
        ? () => _onCellTap(cell, !_config.exploreOnTap)
        : null,
    onLongPress: _board.isActive
        ? () => _onCellTap(cell, _config.exploreOnTap)
        : null,
  );

  Widget _toolbar(ThemeData theme) {
    final l10n = L10n.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [_reloadButton(l10n), _submitScoreButton(l10n, theme)],
      ),
    );
  }

  Widget _reloadButton(L10n l10n) => ElevatedButton(
    onPressed: () {
      onEvent(GameEvent.boardReload);
    },
    child: Text(l10n.restart),
  );

  Widget _submitScoreButton(L10n l10n, ThemeData theme) => ElevatedButton(
    style: ElevatedButton.styleFrom(
      foregroundColor: theme.colorScheme.onSuccess,
      backgroundColor: theme.colorScheme.success,
    ),
    onPressed: (_winner ?? false) && !_scoreSubmitted ? _submitScore : null,
    child: Text(l10n.submitScore),
  );

  void _onCellTap(Cell cell, bool toggle) {
    if (toggle) {
      _toggleClear(cell);
    } else {
      _explore(cell);
    }
  }

  void _explore(Cell cell) {
    try {
      _board.explore(cell);
    } on GameOverEvent catch (e) {
      _onEvent(e);
    }
    setState(() {});
  }

  void _toggleClear(Cell cell) {
    try {
      _board.toggleClear(cell);
    } on GameOverEvent catch (e) {
      _onEvent(e);
    }
    setState(() {});
  }

  void _onEvent(GameOverEvent event) {
    _timer?.cancel();
    _timer = null;
    _winner = event.winner;
    final l10n = L10n.of(context);
    _message = event.winner ? l10n.youWin : gameEventLabel(event.event, l10n);
    setState(() {});
    if (event.winner) {
      _showScoreDialog();
    }
  }

  @override
  void onEvent(GameEvent event) {
    if (event == GameEvent.boardReload) {
      setState(() {
        _board = Board(boardData: _config.boardData)
          ..setMines(_config.boardData.minesCount);
        _winner = null;
        _message = null;
        _scoreSubmitted = false;
        _startTimer();
      });
    }
  }

  @override
  void dispose() {
    widget.eventHandler.removeListener(this);
    _timer?.cancel();
    super.dispose();
  }

  void _showScoreDialog() {
    showDialog<void>(
      context: context,
      builder: (ctx) {
        final l10n = L10n.of(ctx);
        return AlertDialog(
          title: Text(l10n.submitScore),
          content: Text(l10n.confirmToSubmitScore),
          actions: [
            TextButton(
              onPressed: () {
                unawaited(_submitScore());
                Navigator.of(ctx).pop();
              },
              child: Text(l10n.ok),
            ),
            TextButton(
              onPressed: () {
                Navigator.of(ctx).pop();
              },
              child: Text(l10n.cancel),
            ),
          ],
        );
      },
    );
  }

  Future<void> _submitScore() async {
    if (_loading) {
      return;
    }
    setState(() {
      _loading = true;
    });
    var failed = false;
    try {
      _scoreSubmitted = await GamingService().saveScore(
        ref,
        _secondsElapsed,
        _config.boardData,
      );
    } on Object catch (error, stack) {
      failed = true;
      await FirebaseCrashlytics.instance.recordError(
        error,
        stack,
        reason: 'submitScore',
      );
    } finally {
      _loading = false;
      if (mounted) {
        setState(() {});
      }
    }
    if (!mounted) {
      return;
    }
    final scaffoldMessenger = ScaffoldMessenger.of(context);
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    scaffoldMessenger.clearSnackBars();
    if (failed) {
      scaffoldMessenger.showSnackBar(
        SnackBar(
          content: Text(
            l10n.scoreSubmitFailed,
            style: TextStyle(
              color: theme.colorScheme.error,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      );
      return;
    }
    if (_scoreSubmitted) {
      scaffoldMessenger.showSnackBar(
        SnackBar(
          content: Text(
            l10n.scoreSubmitted,
            style: TextStyle(
              color: theme.colorScheme.success,
              fontWeight: FontWeight.w700,
            ),
          ),
          action: SnackBarAction(
            label: l10n.check,
            onPressed: () {
              widget.eventHandler.trigger(GameEvent.checkScores);
            },
          ),
        ),
      );
    }
  }
}
