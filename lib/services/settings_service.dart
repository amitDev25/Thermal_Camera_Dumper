// lib/services/settings_service.dart

import 'dart:async';
import 'dart:io';
import 'package:shared_preferences/shared_preferences.dart';
import 'api_service.dart';

class SettingsService {
  static const String _ipModeKey = 'ip_mode';
  static const String _customIpKey = 'custom_ip';
  static const String _detectedUsbIpKey = 'detected_usb_ip';
  static const String _downloadDirKey = 'download_dir';

  static const String wirelessIp = '10.42.0.1';

  // Common USB tethering gateway IPs the Pi might use
  static const List<String> _usbCandidateIps = [
    '192.168.137.1', // Windows USB tethering
    '192.168.2.1',   // macOS USB tethering
    '192.168.2.2',   // macOS USB tethering (alt)
    '172.20.10.1',   // iPhone hotspot style
    '192.168.45.1',  // Android hotspot alt
    '192.168.42.1',  // Linux rndis
  ];

  static const String wirelessMode = 'wireless';
  static const String usbMode = 'usb';
  static const String customMode = 'custom';

  static const int defaultPort = 8080;

  Future<String> getIpMode() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_ipModeKey) ?? wirelessMode;
  }

  Future<void> setIpMode(String mode) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_ipModeKey, mode);
  }

  Future<String> getCustomIp() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_customIpKey) ?? '';
  }

  Future<void> setCustomIp(String ip) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_customIpKey, ip);
  }

  Future<String?> getDetectedUsbIp() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_detectedUsbIpKey);
  }

  Future<void> setDetectedUsbIp(String ip) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_detectedUsbIpKey, ip);
  }

  Future<String?> getDownloadDirectory() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_downloadDirKey);
  }

  Future<void> setDownloadDirectory(String path) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_downloadDirKey, path);
  }

  Future<Directory> ensureDownloadDirectory() async {
    final path = await getDownloadDirectory();
    if (path == null || path.trim().isEmpty) {
      throw StateError('Download folder not set');
    }
    final dir = Directory(path);
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  /// Auto-detect the Pi IP on the USB tethering network.
  /// Phase 1: try known candidate IPs concurrently.
  /// Phase 2: scan local interface subnets for .1 / .2 / .100.
  Future<UsbDetectResult> autoDetectUsbIp({
    void Function(String status)? onStatus,
  }) async {
    onStatus?.call('Trying known USB gateway addresses...');

    final phase1 = await _raceCandidates(_usbCandidateIps);
    if (phase1 != null) {
      await setDetectedUsbIp(phase1);
      return UsbDetectResult(ip: phase1, method: 'Known gateway');
    }

    onStatus?.call('Scanning local interfaces...');
    final subnets = await _localSubnets();

    if (subnets.isEmpty) {
      return UsbDetectResult(
          error:
              'No USB network found. Make sure USB tethering is enabled on your phone.');
    }

    final candidates = <String>[];
    for (final s in subnets) {
      candidates.addAll([
        '$s.1',
        '$s.2',
        '$s.10',
        '$s.20',
        '$s.50',
        '$s.100',
        '$s.101',
        '$s.200',
        '$s.254',
      ]);
    }

    onStatus?.call('Probing ${candidates.length} addresses...');
    final phase2 = await _raceCandidates(candidates);
    if (phase2 != null) {
      await setDetectedUsbIp(phase2);
      return UsbDetectResult(ip: phase2, method: 'Subnet scan');
    }

    for (final s in subnets) {
      onStatus?.call('Deep scan $s.1-$s.254...');
      final ip = await _scanSubnetRange(s, start: 2, end: 254);
      if (ip != null) {
        await setDetectedUsbIp(ip);
        return UsbDetectResult(ip: ip, method: 'Full subnet scan');
      }
    }

    return UsbDetectResult(
        error:
            'Pi server not found. Check the USB cable, tethering, and that the server is running.');
  }

  /// Probe all IPs concurrently; return first that successfully hits /chunks
  Future<String?> _raceCandidates(List<String> ips) async {
    if (ips.isEmpty) return null;

    final completer = Completer<String?>();
    var remaining = ips.length;

    for (final ip in ips) {
      () async {
        final ok = await _probeIp(ip);
        if (ok && !completer.isCompleted) {
          completer.complete(ip);
          return;
        }
        remaining -= 1;
        if (remaining == 0 && !completer.isCompleted) {
          completer.complete(null);
        }
      }();
    }

    return Future.any([
      completer.future,
      Future.delayed(const Duration(seconds: 10), () => null),
    ]);
  }

  Future<String?> _scanSubnetRange(
    String subnet, {
    required int start,
    required int end,
    int concurrency = 30,
  }) async {
    final completer = Completer<String?>();
    var next = start;

    Future<void> worker() async {
      while (!completer.isCompleted) {
        final current = next;
        if (current > end) {
          return;
        }
        next += 1;
        final ip = '$subnet.$current';
        final ok = await _probeIp(ip);
        if (ok && !completer.isCompleted) {
          completer.complete(ip);
          return;
        }
      }
    }

    final workers = List.generate(concurrency, (_) => worker());
    Future.wait(workers).then((_) {
      if (!completer.isCompleted) {
        completer.complete(null);
      }
    });

    return Future.any([
      completer.future,
      Future.delayed(const Duration(seconds: 90), () => null),
    ]);
  }

  Future<bool> _probeIp(String ip) async {
    final client = HttpClient();
    client.connectionTimeout = const Duration(seconds: 2);
    try {
      final request = await client
          .getUrl(Uri.parse('http://$ip:$defaultPort/chunks'))
          .timeout(const Duration(seconds: 2));
      final response =
          await request.close().timeout(const Duration(seconds: 2));
      return response.statusCode == 200;
    } catch (_) {
      return false;
    } finally {
      client.close(force: true);
    }
  }

  /// Get unique /24 subnet prefixes from active non-loopback IPv4 interfaces
  Future<List<String>> _localSubnets() async {
    final preferred = <String>{};
    final fallback = <String>{};
    final wifi = <String>{};
    try {
      final ifaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLoopback: false,
      );
      for (final iface in ifaces) {
        final n = iface.name.toLowerCase();
        if (n.contains('docker') || n.contains('br-') || n.contains('veth')) {
          continue;
        }
        final isUsb = n.contains('usb') ||
            n.contains('rndis') ||
            n.contains('tether') ||
            n.contains('eth');
        final isWifi = n.contains('wlan') || n.contains('wifi');
        for (final addr in iface.addresses) {
          final p = addr.address.split('.');
          if (p.length != 4) continue;
          if (p[0] == '127') continue;
          // Skip wireless mode subnet (10.42.x.x) to avoid false positives
          if (p[0] == '10' && p[1] == '42') continue;
          final subnet = '${p[0]}.${p[1]}.${p[2]}';
          if (isUsb) {
            preferred.add(subnet);
          } else if (!isWifi) {
            fallback.add(subnet);
          } else {
            wifi.add(subnet);
          }
        }
      }
    } catch (_) {}
    if (preferred.isNotEmpty) return preferred.toList();
    if (fallback.isNotEmpty) return fallback.toList();
    return wifi.toList();
  }

  Future<String> getBaseUrl() async {
    final mode = await getIpMode();
    switch (mode) {
      case wirelessMode:
        return 'http://$wirelessIp:$defaultPort';
      case usbMode:
        var detected = await getDetectedUsbIp();
        if (detected == null || detected.isEmpty) {
          final result = await autoDetectUsbIp();
          if (!result.success || result.ip == null) {
            throw StateError(result.error ?? 'USB IP not detected');
          }
          detected = result.ip;
        }
        return 'http://$detected:$defaultPort';
      case customMode:
        final ip = await getCustomIp();
        return 'http://$ip:$defaultPort';
      default:
        return 'http://$wirelessIp:$defaultPort';
    }
  }

  
}

class UsbDetectResult {
  final String? ip;
  final String? error;
  final String? method;

  UsbDetectResult({this.ip, this.error, this.method});

  bool get success => ip != null && error == null;
}