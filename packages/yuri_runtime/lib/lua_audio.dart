// Bounded audio features. No path, samples or encoded media leave the host.
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:yuri_runtime/lua_signal_contract.dart';

/// RIFF/WAVE PCM integer 8/16/24/32 or 32-bit IEEE float. No codec plugins.
Map<String, Object?> analyzeLuaWave(Uint8List bytes, int offsetMs) {
  const bad = FormatException('invalid or unsupported WAV');
  if (bytes.length < 44 ||
      bytes.length > luaSignalLimits['wavBytes']! ||
      offsetMs < 0 ||
      offsetMs > 86400000) {
    throw bad;
  }
  final d = ByteData.sublistView(bytes);
  int u16(int i) => d.getUint16(i, Endian.little);
  int u32(int i) => d.getUint32(i, Endian.little);
  if (u32(0) != 0x46464952 || u32(8) != 0x45564157) throw bad;
  final end = u32(4) + 8;
  if (end > bytes.length) throw bad;
  int format = 0, bits = 0, channels = 0, rate = 0, align = 0;
  int start = 0, size = 0, chunks = 0;
  for (int i = 12; i + 8 <= end && ++chunks <= 128;) {
    final tag = u32(i), n = u32(i + 4);
    i += 8;
    if (n + i > end) throw bad;
    if (tag == 0x20746d66) {
      if (n < 16 || format != 0) throw bad;
      format = u16(i);
      channels = u16(i + 2);
      rate = u32(i + 4);
      align = u16(i + 12);
      bits = u16(i + 14);
    } else if (tag == 0x61746164) {
      start = i;
      size = n;
      break;
    }
    i += n + (n & 1);
  }
  if (start == 0 ||
      channels < 1 ||
      channels > 8 ||
      rate < 1000 ||
      rate > 192000 ||
      align != channels * (bits ~/ 8) ||
      !(format == 1 && const {8, 16, 24, 32}.contains(bits) ||
          format == 3 && bits == 32) ||
      size % align != 0) {
    throw bad;
  }
  final offset = rate * offsetMs ~/ 1000;
  final n = math.min(
    rate * luaSignalLimits['audioWindowMs']! ~/ 1000,
    size ~/ align - offset,
  );
  if (n < 64) throw bad;
  return _features(n, rate, channels, offsetMs, (index) {
    final i = start + (offset + index) * align;
    // Use energy across channels, not phase-sensitive mono averaging.
    double peak = 0;
    for (int c = 0; c < channels; c++) {
      final j = i + c * (bits ~/ 8);
      final sample = switch (bits) {
        8 => (d.getUint8(j) - 128) / 128,
        16 => d.getInt16(j, Endian.little) / 32768,
        24 => (u16(j) + d.getInt8(j + 2) * 65536) / 8388608,
        _ =>
          format == 3
              ? d.getFloat32(j, Endian.little)
              : d.getInt32(j, Endian.little) / 2147483648,
      };
      if (!sample.isFinite) throw bad;
      if (sample.abs() > peak.abs()) peak = sample;
    }
    return peak.clamp(-1.0, 1.0);
  });
}

Map<String, Object?> analyzeLuaPcm(Uint8List bytes, int offsetMs) {
  final d = ByteData.sublistView(bytes);
  final n = math.min(8000, bytes.length ~/ 2);
  if (n < 64) throw const FormatException('short PCM');
  return _features(
    n,
    16000,
    1,
    offsetMs,
    (i) => d.getInt16(2 * i, Endian.host) / 32768,
  );
}

Map<String, Object?> _features(
  int samples,
  int rate,
  int channels,
  int offset,
  double Function(int) sample,
) {
  final count = luaSignalLimits['waveformBuckets']!;
  final peaks = List<double>.filled(count, 0);
  final squares = List<double>.filled(count, 0);
  final sizes = List<int>.filled(count, 0);
  double energy = 0, peak = 0;
  int loudest = 0;
  final values = Float64List(samples);
  for (int i = 0; i < samples; i++) {
    final v = values[i] = sample(i);
    energy += v * v;
    final bin = i * count ~/ samples;
    sizes[bin]++;
    squares[bin] += v * v;
    peaks[bin] = math.max(peaks[bin], v.abs());
    if (v.abs() > peak) {
      peak = v.abs();
      loudest = i;
    }
  }
  final duration = (samples * 1000 / rate).round();
  final rms = math.sqrt(energy / samples);
  final silentSpans = <Map<String, int>>[];
  int? from;
  for (int i = 0; i <= count; i++) {
    if (i < count && squares[i] / sizes[i] <= 0.00001) {
      from ??= i;
    } else if (from != null) {
      final a = offset + (duration * from / count).round();
      final b = offset + (duration * i / count).round();
      if (b - a >= 50) silentSpans.add({'startMs': a, 'endMs': b});
      from = null;
    }
  }

  // Hann-window spectrum near the loudest sample. Analyze in a worker
  // isolate. Work and output are bounded independently of the input file.
  int n = 64;
  while (n * 2 <= math.min(4096, samples)) {
    n *= 2;
  }
  final center = (loudest - n ~/ 2).clamp(0, samples - n);
  final real = Float64List(n), imag = Float64List(n);
  for (int i = 0, j = 0; i < n; i++) {
    real[j] = values[center + i] * (.5 - .5 * math.cos(2 * math.pi * i / n));
    int bit = n >> 1;
    while (bit != 0 && j & bit != 0) {
      j ^= bit;
      bit >>= 1;
    }
    j ^= bit;
  }
  for (int size = 2; size <= n; size *= 2) {
    final half = size ~/ 2;
    for (int j = 0; j < half; j++) {
      final a = -2 * math.pi * j / size;
      final c = math.cos(a), s = math.sin(a);
      for (int i = j; i < n; i += size) {
        final k = i + half;
        final r = real[k] * c - imag[k] * s;
        final t = real[k] * s + imag[k] * c;
        real[k] = real[i] - r;
        imag[k] = imag[i] - t;
        real[i] += r;
        imag[i] += t;
      }
    }
  }
  int dominant = 0;
  double maxPower = 0;
  final bands = List<double>.filled(
    math.min(luaSignalLimits['maxSpectrumBands']!, n ~/ 2),
    0,
  );
  for (int i = 0; i < n ~/ 2; i++) {
    final p = real[i] * real[i] + imag[i] * imag[i];
    if (i > 0 && p > maxPower) {
      maxPower = p;
      dominant = i;
    }
    final b = i * bands.length ~/ (n ~/ 2);
    bands[b] = math.max(bands[b], math.sqrt(p) * (i == 0 ? 2 : 4) / n);
  }
  return {
    'available': true,
    'sampleRate': rate,
    'channels': channels,
    'startMs': offset,
    'durationMs': duration,
    'rms': rms,
    'peak': peak,
    'dbfs': rms == 0
        ? -120.0
        : math.max(-120.0, 20 * math.log(rms) / math.ln10),
    'silent': rms * rms <= 0.00001,
    'silence': silentSpans,
    'waveform': peaks,
    'spectrum': bands,
    'bandWidthHz': rate / 2 / bands.length,
    if (rms * rms > 0.00001) 'dominantHz': rate * dominant / n,
  };
}
