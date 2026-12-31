import 'dart:async';

/// What the person should hear while the current situation lasts.
class VoiceCue {
  /// Something is wrong or the person is not detected.
  const VoiceCue.correction(this.text)
    : after = const Duration(milliseconds: 1000),
      repeatEvery = const Duration(seconds: 8),
      isCorrection = true;

  /// The next step of the movement. It changes several times per rep, so it is
  /// only spoken when the person seems stuck in it.
  const VoiceCue.guidance(this.text)
    : after = const Duration(seconds: 4),
      repeatEvery = const Duration(seconds: 20),
      isCorrection = false;

  final String text;

  /// How long the situation must last before it is spoken.
  final Duration after;
  final Duration repeatEvery;
  final bool isCorrection;
}

/// Decides when to speak. The messages may change on every frame, so it waits
/// for a stable one, never talks over itself and does not repeat a sentence
/// too soon. It knows nothing about the camera or the speech engine.
class TrainingVoiceCoach {
  TrainingVoiceCoach({
    required this.speak,
    required this.stop,
    Duration Function()? elapsed,
  }) : _elapsed = elapsed ?? _stopwatch();

  /// Completes when the sentence ends or is stopped.
  final Future<void> Function(String text) speak;
  final Future<void> Function() stop;
  final Duration Function() _elapsed;

  /// Silence between two sentences.
  static const pause = Duration(milliseconds: 1200);

  /// A sentence must be on screen this long, or its text is just flickering.
  static const stableText = Duration(milliseconds: 600);

  /// An event that could not be spoken by then is no longer relevant.
  static const eventLifetime = Duration(seconds: 2);
  static const eventRepeat = Duration(seconds: 6);

  static const _tick = Duration(milliseconds: 200);

  static Duration Function() _stopwatch() {
    final watch = Stopwatch()..start();
    return () => watch.elapsed;
  }

  Timer? _timer;
  VoiceCue? _cue;
  Duration _situationSince = Duration.zero;
  Duration _textSince = Duration.zero;
  ({String text, Duration at})? _event;
  final _spokenAt = <String, Duration>{};
  Duration? _lastEnded;
  bool _speaking = false;
  int _request = 0;
  bool _closed = false;

  /// Reports the current situation. Null means that there is nothing to say.
  void update(VoiceCue? cue) {
    if (_closed) return;
    final previous = _cue;
    final now = _elapsed();
    if (cue?.text != previous?.text) _textSince = now;
    // Alternating between two corrections is still one lasting problem, but
    // every step of the movement starts its own wait.
    if (cue?.isCorrection != previous?.isCorrection ||
        (cue?.isCorrection == false && cue?.text != previous?.text)) {
      _situationSince = now;
    }
    _cue = cue;
    if (cue != null) _startTimer();
  }

  /// Speaks something that just happened, as soon as the voice is free. With
  /// [interrupt] it replaces a sentence that is no longer true.
  void announce(String text, {bool interrupt = false}) {
    if (_closed) return;
    final now = _elapsed();
    if (!_due(text, eventRepeat, now)) return;
    if (interrupt) {
      _say(text);
      return;
    }
    _event = (text: text, at: now);
    _evaluate();
    _startTimer();
  }

  /// Stops the current sentence and forgets everything pending.
  void silence() {
    _timer?.cancel();
    _timer = null;
    _cue = null;
    _event = null;
    _spokenAt.clear();
    _lastEnded = null;
    if (!_speaking) return;
    _speaking = false;
    _request++;
    unawaited(stop().catchError((Object _) {}));
  }

  void dispose() {
    silence();
    _closed = true;
  }

  void _startTimer() => _timer ??= Timer.periodic(_tick, (_) => _evaluate());

  bool _due(String text, Duration repeatEvery, Duration now) {
    final last = _spokenAt[text];
    return last == null || now - last >= repeatEvery;
  }

  void _evaluate() {
    final now = _elapsed();
    final event = _event;
    if (event != null && now - event.at > eventLifetime) _event = null;
    if (_speaking) return;
    if (_event case final event?) {
      _event = null;
      _say(event.text);
      return;
    }
    final cue = _cue;
    if (cue == null) {
      _timer?.cancel();
      _timer = null;
      return;
    }
    final ended = _lastEnded;
    if (ended != null && now - ended < pause) return;
    if (now - _situationSince >= cue.after &&
        now - _textSince >= stableText &&
        _due(cue.text, cue.repeatEvery, now)) {
      _say(cue.text);
    }
  }

  void _say(String text) {
    final request = ++_request;
    _event = null;
    _speaking = true;
    _spokenAt[text] = _elapsed();
    unawaited(
      speak(text).catchError((Object _) {}).whenComplete(() {
        if (request != _request) return;
        _speaking = false;
        // Repetition counts from the end of the sentence.
        _lastEnded = _spokenAt[text] = _elapsed();
      }),
    );
  }
}
