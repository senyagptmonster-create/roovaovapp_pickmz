import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app/brand.dart';
import '../app/store.dart';
import '../app/theme.dart';

/// Round timer. The whole screen is the clock and it turns red for the rest
/// period, so it reads from across a gym.
class ProductApp extends StatefulWidget {
  const ProductApp({super.key});

  @override
  State<ProductApp> createState() => _ProductAppState();
}

enum _Phase { ready, work, rest, done }

class _ProductAppState extends State<ProductApp> {
  static const _kRounds = 'rt_rounds';
  static const _kWork = 'rt_work';
  static const _kRest = 'rt_rest';

  int _totalRounds = 12;
  int _workSeconds = 180;
  int _restSeconds = 60;

  _Phase _phase = _Phase.ready;
  int _round = 1;
  int _remaining = 0;
  Timer? _ticker;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _restore();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  Future<void> _restore() async {
    final rounds = await Store.getInt(_kRounds, fallback: 12);
    final work = await Store.getInt(_kWork, fallback: 180);
    final rest = await Store.getInt(_kRest, fallback: 60);
    if (!mounted) return;
    setState(() {
      _totalRounds = rounds.clamp(1, 20);
      _workSeconds = work.clamp(30, 900);
      _restSeconds = rest.clamp(10, 300);
      _remaining = _workSeconds;
      _ready = true;
    });
  }

  void _persist() {
    Store.setInt(_kRounds, _totalRounds);
    Store.setInt(_kWork, _workSeconds);
    Store.setInt(_kRest, _restSeconds);
  }

  void _start() {
    if (_phase == _Phase.done) _reset();
    setState(() {
      if (_phase == _Phase.ready) {
        _phase = _Phase.work;
        _remaining = _workSeconds;
      }
    });
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  void _pause() {
    _ticker?.cancel();
    _ticker = null;
    setState(() {});
  }

  void _reset() {
    _ticker?.cancel();
    _ticker = null;
    setState(() {
      _phase = _Phase.ready;
      _round = 1;
      _remaining = _workSeconds;
    });
  }

  void _tick() {
    if (!mounted) return;
    setState(() {
      if (_remaining > 1) {
        _remaining--;
        return;
      }

      // Phase boundary: bell, then either rest or the next round.
      HapticFeedback.heavyImpact();
      if (_phase == _Phase.work) {
        if (_round >= _totalRounds) {
          _phase = _Phase.done;
          _remaining = 0;
          _ticker?.cancel();
          _ticker = null;
          return;
        }
        _phase = _Phase.rest;
        _remaining = _restSeconds;
      } else {
        _phase = _Phase.work;
        _round++;
        _remaining = _workSeconds;
      }
    });
  }

  bool get _running => _ticker != null;

  Color get _stage => switch (_phase) {
    _Phase.rest => cAlt,
    _Phase.done => cAccent2,
    _ => cAccent,
  };

  String get _label => switch (_phase) {
    _Phase.ready => 'READY',
    _Phase.work => 'ROUND $_round / $_totalRounds',
    _Phase.rest => 'REST',
    _Phase.done => 'FINISHED',
  };

  String _clock(int seconds) {
    final m = (seconds ~/ 60).toString().padLeft(2, '0');
    final s = (seconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready) {
      return Scaffold(
        backgroundColor: cBg,
        body: Center(child: CircularProgressIndicator(color: cAccent)),
      );
    }

    final isRest = _phase == _Phase.rest;

    return Scaffold(
      backgroundColor: isRest ? cBgDeep : cBg,
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _running ? _pause : _start,
                onLongPress: _reset,
                child: Container(
                  width: double.infinity,
                  color: isRest
                      ? Color.alphaBlend(cAlt.withValues(alpha: 0.16), cBgDeep)
                      : Colors.transparent,
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        _label,
                        style: TextStyle(
                          fontFamily: kDisplayFont,
                          fontSize: 24,
                          letterSpacing: 4,
                          color: _stage,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.contain,
                          child: Text(
                            _clock(_remaining),
                            style: TextStyle(
                              fontFamily: kDisplayFont,
                              fontSize: 200,
                              height: 1.0,
                              color: AppTheme.textPrimary,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        _running
                            ? 'TAP TO PAUSE  ·  HOLD TO RESET'
                            : 'TAP TO START  ·  HOLD TO RESET',
                        textAlign: TextAlign.center,
                        style: AppTheme.text(
                          11,
                          color: AppTheme.textMuted,
                          spacing: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            _settings(),
          ],
        ),
      ),
    );
  }

  Widget _settings() {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 14),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: AppTheme.border)),
      ),
      child: Row(
        children: [
          Expanded(
            child: _stepper(
              label: 'ROUNDS',
              value: '$_totalRounds',
              onMinus: () => _adjust(rounds: -1),
              onPlus: () => _adjust(rounds: 1),
            ),
          ),
          Expanded(
            child: _stepper(
              label: 'WORK',
              value: _clock(_workSeconds),
              onMinus: () => _adjust(work: -30),
              onPlus: () => _adjust(work: 30),
            ),
          ),
          Expanded(
            child: _stepper(
              label: 'REST',
              value: _clock(_restSeconds),
              onMinus: () => _adjust(rest: -15),
              onPlus: () => _adjust(rest: 15),
            ),
          ),
        ],
      ),
    );
  }

  void _adjust({int rounds = 0, int work = 0, int rest = 0}) {
    // Settings are locked while the clock runs; changing them mid-round would
    // leave the display and the countdown disagreeing.
    if (_running) return;
    setState(() {
      _totalRounds = (_totalRounds + rounds).clamp(1, 20);
      _workSeconds = (_workSeconds + work).clamp(30, 900);
      _restSeconds = (_restSeconds + rest).clamp(10, 300);
      if (_phase == _Phase.ready) _remaining = _workSeconds;
    });
    _persist();
  }

  Widget _stepper({
    required String label,
    required String value,
    required VoidCallback onMinus,
    required VoidCallback onPlus,
  }) {
    final enabled = !_running;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: AppTheme.text(10, color: AppTheme.textMuted, spacing: 1.6),
        ),
        const SizedBox(height: 2),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _tinyButton(Icons.remove, enabled ? onMinus : null),
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  value,
                  style: TextStyle(
                    fontFamily: kDisplayFont,
                    fontSize: 20,
                    color: enabled
                        ? AppTheme.textPrimary
                        : AppTheme.textMuted,
                  ),
                ),
              ),
            ),
            _tinyButton(Icons.add, enabled ? onPlus : null),
          ],
        ),
      ],
    );
  }

  Widget _tinyButton(IconData icon, VoidCallback? onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.all(6),
        child: Icon(
          icon,
          size: 18,
          color: onTap == null ? AppTheme.textMuted : cAccent,
        ),
      ),
    );
  }
}
