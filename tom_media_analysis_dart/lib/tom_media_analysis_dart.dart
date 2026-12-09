/// Audio analysis in pure Dart: [DartSignalAnalyzer], the signal figures of
/// a sound streamed chunk by chunk (peak, RMS, EBU R128 loudness per
/// channel, true peak, waveform, spectrogram), the meters it is built
/// from, each usable on its own, and [DartMusicAnalyzer], the tempo and
/// key of music as two candidates each.
///
/// No Flutter and no platform code: the same analyzer runs in an
/// application, a command-line tool and on a server.
library;

export 'package:tom_media_analysis/tom_media_analysis.dart';

export 'src/loudness.dart';
export 'src/music_analyzer.dart';
export 'src/signal_analyzer.dart';
export 'src/true_peak.dart';
