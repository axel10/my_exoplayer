import 'dart:async';
import 'package:flutter/services.dart';

class MyExoplayer {
  static const MethodChannel _channel = MethodChannel('my_exoplayer');

  static Future<void> load(String url) async {
    await _channel.invokeMethod('load', {'url': url});
  }

  static Future<void> play() async {
    await _channel.invokeMethod('play');
  }

  static Future<void> pause() async {
    await _channel.invokeMethod('pause');
  }

  static Future<void> seek(int positionMs) async {
    await _channel.invokeMethod('seek', {'position': positionMs});
  }

  static Future<void> setVolume(double volume) async {
    await _channel.invokeMethod('setVolume', {'volume': volume});
  }

  static Future<List<double>> getLatestFft() async {
    try {
      final List<dynamic>? result = await _channel.invokeMethod('getLatestFft');
      if (result == null) return [];
      return result.map((e) => (e as num).toDouble()).toList();
    } catch (e) {
      return [];
    }
  }

  static Future<int> getCurrentPosition() async {
    final int? position = await _channel.invokeMethod('getCurrentPosition');
    return position ?? 0;
  }

  static Future<int> getDuration() async {
    final int? duration = await _channel.invokeMethod('getDuration');
    return duration ?? 0;
  }

  static Future<List<int>> getWaveform(String path) async {
    try {
      final List<dynamic>? result =
          await _channel.invokeMethod('getWaveform', {'path': path});
      if (result == null) return [];
      return result.map((e) => (e as num).toInt()).toList();
    } catch (e) {
      return [];
    }
  }

  static Future<void> setEqualizerConfig({
    required bool enabled,
    required List<double> bandGains,
    required double bassBoostDb,
  }) async {
    await _channel.invokeMethod('setEqualizerConfig', {
      'enabled': enabled,
      'bandGains': bandGains,
      'bassBoostDb': bassBoostDb,
    });
  }

  static Future<void> setCppEqualizerConfig({
    required List<double> bandGains,
  }) async {
    await _channel.invokeMethod('setCppEqualizerConfig', {
      'bandGains': bandGains,
    });
  }

  static Future<void> setCppEqualizerPreAmp(double gainDb) async {
    await _channel.invokeMethod('setCppEqualizerPreAmp', {
      'gainDb': gainDb,
    });
  }

  static Future<void> setCppEqualizerBandCount(int count) async {
    await _channel.invokeMethod('setCppEqualizerBandCount', {'count': count});
  }

  static Future<void> setCppEqualizerEnabled(bool enabled) async {
    await _channel.invokeMethod('setCppEqualizerEnabled', {'enabled': enabled});
  }

  static Future<Map<String, dynamic>?> getSystemEqualizerParams() async {
    final Map<dynamic, dynamic>? result =
        await _channel.invokeMethod('getSystemEqualizerParams');
    return result?.cast<String, dynamic>();
  }

  static Future<void> dispose() async {
    await _channel.invokeMethod('dispose');
  }

  static Future<void> sayHello() async {
    await _channel.invokeMethod('sayHello');
  }

  // To listen to player state changes
  static void setPlayerStateListener(
      Function({
    required String state,
    required bool isPlaying,
    required int durationMs,
    required int positionMs,
  }) onStateChanged) {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onPlayerStateChanged') {
        onStateChanged(
          state: call.arguments['state'],
          isPlaying: call.arguments['isPlaying'] ?? false,
          durationMs: call.arguments['duration'] ?? 0,
          positionMs: call.arguments['position'] ?? 0,
        );
      }
    });
  }
}
