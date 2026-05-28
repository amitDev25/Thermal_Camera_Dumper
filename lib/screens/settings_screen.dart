// lib/screens/settings_screen.dart

import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import '../services/settings_service.dart';
import '../services/api_service.dart';

class SettingsScreen extends StatefulWidget {
  final ApiService apiService;
  final VoidCallback onSettingsChanged;

  const SettingsScreen({
    super.key,
    required this.apiService,
    required this.onSettingsChanged,
  });

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final SettingsService _settings = SettingsService();
  String _selectedMode = SettingsService.wirelessMode;
  final TextEditingController _customIpController = TextEditingController();

  String? _downloadDirectory;
  bool _isChoosingFolder = false;

  // Test connection state
  bool _isTesting = false;
  String? _testResult;
  bool _testSuccess = false;

  // USB auto-detect state
  bool _isDetecting = false;
  String? _detectStatus;
  String? _detectedIp;
  String? _detectError;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final mode = await _settings.getIpMode();
    final customIp = await _settings.getCustomIp();
    final detectedUsb = await _settings.getDetectedUsbIp();
    final downloadDir = await _settings.getDownloadDirectory();
    setState(() {
      _selectedMode = mode;
      _customIpController.text = customIp;
      _downloadDirectory = downloadDir;
      if (detectedUsb != null && detectedUsb.isNotEmpty) {
        _detectedIp = detectedUsb;
      }
    });
  }

  Future<void> _chooseDownloadFolder() async {
    if (_isChoosingFolder) return;
    setState(() => _isChoosingFolder = true);
    try {
      if (Platform.isAndroid) {
        var videosStatus = await Permission.videos.status;
        var storageStatus = await Permission.storage.status;

        if (!videosStatus.isGranted) {
          videosStatus = await Permission.videos.request();
        }
        if (!storageStatus.isGranted) {
          storageStatus = await Permission.storage.request();
        }

        final granted = videosStatus.isGranted || storageStatus.isGranted;
        if (!granted) {
          if (!mounted) return;
          final openSettings =
              videosStatus.isPermanentlyDenied || storageStatus.isPermanentlyDenied;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(openSettings
                  ? 'Storage permission permanently denied. Open settings to allow.'
                  : 'Storage permission is required.'),
              backgroundColor: const Color(0xFFFF4444),
              behavior: SnackBarBehavior.floating,
              action: openSettings
                  ? SnackBarAction(
                      label: 'Settings',
                      textColor: Colors.white,
                      onPressed: openAppSettings,
                    )
                  : null,
            ),
          );
          return;
        }
      }

      final path = await FilePicker.platform.getDirectoryPath();
      if (path == null || path.trim().isEmpty) return;

      await _settings.setDownloadDirectory(path);
      if (!mounted) return;
      setState(() => _downloadDirectory = path);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Download folder updated'),
          backgroundColor: Color(0xFF00E5CC),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _isChoosingFolder = false);
    }
  }

  Future<void> _autoDetectUsbIp() async {
    setState(() {
      _isDetecting = true;
      _detectStatus = 'Starting detection...';
      _detectError = null;
      _detectedIp = null;
      _testResult = null;
    });

    final result = await _settings.autoDetectUsbIp(
      onStatus: (s) {
        if (mounted) setState(() => _detectStatus = s);
      },
    );

    if (!mounted) return;
    setState(() {
      _isDetecting = false;
      _detectStatus = null;
      if (result.success) {
        _detectedIp = result.ip;
        _detectError = null;
      } else {
        _detectError = result.error;
        _detectedIp = null;
      }
    });
  }

  Future<void> _saveAndApply() async {
    await _settings.setIpMode(_selectedMode);
    if (_selectedMode == SettingsService.customMode) {
      await _settings.setCustomIp(_customIpController.text.trim());
    }
    try {
      final url = await _settings.getBaseUrl();
      widget.apiService.updateBaseUrl(url);
      widget.onSettingsChanged();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Settings saved'),
            backgroundColor: Color(0xFF00E5CC),
            behavior: SnackBarBehavior.floating,
          ),
        );
        Navigator.pop(context);
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString()),
          backgroundColor: const Color(0xFFFF4444),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _testConnection() async {
    setState(() {
      _isTesting = true;
      _testResult = null;
    });

    String testUrl;
    switch (_selectedMode) {
      case SettingsService.wirelessMode:
        testUrl =
            'http://${SettingsService.wirelessIp}:${SettingsService.defaultPort}';
        break;
      case SettingsService.usbMode:
        if (_detectedIp == null) {
          await _autoDetectUsbIp();
        }
        if (_detectedIp == null) {
          if (!mounted) return;
          setState(() {
            _isTesting = false;
            _testSuccess = false;
            _testResult = 'No USB IP detected. Tap Detect and try again.';
          });
          return;
        }
        testUrl = 'http://${_detectedIp!}:${SettingsService.defaultPort}';
        break;
      default:
        testUrl =
            'http://${_customIpController.text.trim()}:${SettingsService.defaultPort}';
    }

    final ok = await ApiService(testUrl).testConnection();
    if (!mounted) return;
    setState(() {
      _isTesting = false;
      _testSuccess = ok;
      _testResult = ok ? 'Connected successfully!' : 'Connection failed';
    });
  }

  @override
  void dispose() {
    _customIpController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0A0E17),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0A0E17),
        foregroundColor: Colors.white,
        title: const Text(
          'CONNECTION SETTINGS',
          style: TextStyle(
            fontSize: 14,
            fontFamily: 'monospace',
            fontWeight: FontWeight.bold,
            letterSpacing: 2,
            color: Color(0xFF00E5CC),
          ),
        ),
        elevation: 0,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(
              height: 1,
              color: const Color(0xFF00E5CC).withOpacity(0.2)),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _sectionLabel('NETWORK MODE'),
            const SizedBox(height: 12),
            _modeCard(
              mode: SettingsService.wirelessMode,
              label: 'WiFi / Wireless',
              subtitle: 'IP: ${SettingsService.wirelessIp}',
              icon: Icons.wifi,
            ),
            const SizedBox(height: 8),
            _modeCard(
              mode: SettingsService.usbMode,
              label: 'USB Tethering',
              subtitle: _selectedMode == SettingsService.usbMode && _detectedIp != null
                  ? 'Detected: $_detectedIp'
                  : 'Tap detect to find Pi IP',
              icon: Icons.usb,
            ),

            // USB auto-detect panel — only shown when USB mode selected
            if (_selectedMode == SettingsService.usbMode) ...[
              const SizedBox(height: 10),
              _usbDetectPanel(),
            ],

            const SizedBox(height: 8),
            _modeCard(
              mode: SettingsService.customMode,
              label: 'Custom IP',
              subtitle: 'Enter your own IP address',
              icon: Icons.edit_outlined,
            ),

            if (_selectedMode == SettingsService.customMode) ...[
              const SizedBox(height: 16),
              _sectionLabel('CUSTOM IP ADDRESS'),
              const SizedBox(height: 8),
              TextField(
                controller: _customIpController,
                style: const TextStyle(
                  color: Colors.white,
                  fontFamily: 'monospace',
                  fontSize: 16,
                ),
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  hintText: '192.168.x.x',
                  hintStyle: const TextStyle(color: Colors.white30),
                  filled: true,
                  fillColor: const Color(0xFF141B2D),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide:
                        const BorderSide(color: Color(0xFF00E5CC), width: 0.5),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(
                        color: const Color(0xFF00E5CC).withOpacity(0.3),
                        width: 0.5),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide:
                        const BorderSide(color: Color(0xFF00E5CC), width: 1),
                  ),
                  prefixText: 'http://',
                  prefixStyle: TextStyle(
                    color: const Color(0xFF00E5CC).withOpacity(0.7),
                    fontFamily: 'monospace',
                  ),
                  suffixText: ':8080',
                  suffixStyle: TextStyle(
                    color: const Color(0xFF00E5CC).withOpacity(0.7),
                    fontFamily: 'monospace',
                  ),
                ),
              ),
            ],

            const SizedBox(height: 20),
            _sectionLabel('DOWNLOAD FOLDER'),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFF141B2D),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: const Color(0xFF1E2A3D),
                  width: 0.8,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _downloadDirectory ?? 'Not set',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white70,
                      fontFamily: 'monospace',
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Videos will be saved directly in this folder',
                    style: TextStyle(
                      color: Colors.white30,
                      fontFamily: 'monospace',
                      fontSize: 11,
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: _isChoosingFolder ? null : _chooseDownloadFolder,
                      icon: _isChoosingFolder
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Color(0xFF00E5CC),
                              ),
                            )
                          : const Icon(Icons.folder_open, size: 16),
                      label: Text(
                        _isChoosingFolder ? 'Opening...' : 'Choose Folder',
                        style: const TextStyle(fontFamily: 'monospace'),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFF00E5CC),
                        side: const BorderSide(
                            color: Color(0xFF00E5CC), width: 0.8),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 28),

            // Test result banner
            if (_testResult != null)
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: _testSuccess
                      ? const Color(0xFF00E5CC).withOpacity(0.1)
                      : const Color(0xFFFF4444).withOpacity(0.1),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: _testSuccess
                        ? const Color(0xFF00E5CC).withOpacity(0.4)
                        : const Color(0xFFFF4444).withOpacity(0.4),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      _testSuccess
                          ? Icons.check_circle_outline
                          : Icons.error_outline,
                      color: _testSuccess
                          ? const Color(0xFF00E5CC)
                          : const Color(0xFFFF4444),
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      _testResult!,
                      style: TextStyle(
                        color: _testSuccess
                            ? const Color(0xFF00E5CC)
                            : const Color(0xFFFF4444),
                        fontFamily: 'monospace',
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),

            // Test + Save buttons
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _isTesting ? null : _testConnection,
                    icon: _isTesting
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Color(0xFF00E5CC),
                            ),
                          )
                        : const Icon(Icons.network_check, size: 16),
                    label: Text(_isTesting ? 'Testing...' : 'Test'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF00E5CC),
                      side: const BorderSide(
                          color: Color(0xFF00E5CC), width: 0.8),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: ElevatedButton(
                    onPressed: _saveAndApply,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF00E5CC),
                      foregroundColor: const Color(0xFF0A0E17),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8)),
                    ),
                    child: const Text(
                      'SAVE & APPLY',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// The USB auto-detect expandable panel shown below the USB card
  Widget _usbDetectPanel() {
    return Container(
      margin: const EdgeInsets.only(left: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF0D1321),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
            color: const Color(0xFF00E5CC).withOpacity(0.15), width: 0.8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.search, color: Color(0xFF00E5CC), size: 15),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'AUTO-DETECT PI IP',
                  style: TextStyle(
                    color: Color(0xFF00E5CC),
                    fontSize: 11,
                    fontFamily: 'monospace',
                    letterSpacing: 1.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              // Detect / Refresh button
              SizedBox(
                height: 32,
                child: ElevatedButton.icon(
                  onPressed: _isDetecting ? null : _autoDetectUsbIp,
                  icon: _isDetecting
                      ? const SizedBox(
                          width: 12,
                          height: 12,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Color(0xFF0A0E17),
                          ),
                        )
                      : const Icon(Icons.refresh_rounded, size: 14),
                  label: Text(
                    _isDetecting ? 'Scanning...' : (_detectedIp != null ? 'Re-scan' : 'Detect'),
                    style: const TextStyle(
                        fontSize: 12,
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.bold),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF00E5CC),
                    foregroundColor: const Color(0xFF0A0E17),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(6)),
                    elevation: 0,
                  ),
                ),
              ),
            ],
          ),

          // Scanning status
          if (_isDetecting && _detectStatus != null) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                const SizedBox(
                  width: 12,
                  height: 12,
                  child: CircularProgressIndicator(
                    strokeWidth: 1.5,
                    color: Color(0xFF00E5CC),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _detectStatus!,
                    style: const TextStyle(
                      color: Colors.white54,
                      fontSize: 12,
                      fontFamily: 'monospace',
                    ),
                  ),
                ),
              ],
            ),
          ],

          // Detected IP result
          if (!_isDetecting && _detectedIp != null) ...[
            const SizedBox(height: 12),
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFF00E5CC).withOpacity(0.08),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                    color: const Color(0xFF00E5CC).withOpacity(0.3),
                    width: 0.8),
              ),
              child: Row(
                children: [
                  const Icon(Icons.check_circle,
                      color: Color(0xFF00E5CC), size: 16),
                  const SizedBox(width: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _detectedIp!,
                        style: const TextStyle(
                          color: Color(0xFF00E5CC),
                          fontFamily: 'monospace',
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const Text(
                        'Pi server detected',
                        style: TextStyle(
                          color: Colors.white38,
                          fontFamily: 'monospace',
                          fontSize: 10,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],

          // Error result
          if (!_isDetecting && _detectError != null) ...[
            const SizedBox(height: 12),
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFFF4444).withOpacity(0.08),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                    color: const Color(0xFFFF4444).withOpacity(0.3),
                    width: 0.8),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.error_outline,
                      color: Color(0xFFFF4444), size: 16),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _detectError!,
                      style: const TextStyle(
                        color: Color(0xFFFF4444),
                        fontFamily: 'monospace',
                        fontSize: 11,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          // Hint when idle and no IP yet
          if (!_isDetecting && _detectedIp == null && _detectError == null) ...[
            const SizedBox(height: 10),
            const Text(
              'Press Detect to automatically find the Pi\'s IP address on the USB tethering network.',
              style: TextStyle(
                color: Colors.white30,
                fontSize: 11,
                fontFamily: 'monospace',
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _sectionLabel(String text) {
    return Text(
      text,
      style: TextStyle(
        color: const Color(0xFF00E5CC).withOpacity(0.6),
        fontSize: 11,
        fontFamily: 'monospace',
        letterSpacing: 2,
        fontWeight: FontWeight.bold,
      ),
    );
  }

  Widget _modeCard({
    required String mode,
    required String label,
    required String subtitle,
    required IconData icon,
  }) {
    final isSelected = _selectedMode == mode;
    return GestureDetector(
      onTap: () => setState(() {
        _selectedMode = mode;
        _testResult = null;
      }),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: isSelected
              ? const Color(0xFF00E5CC).withOpacity(0.08)
              : const Color(0xFF141B2D),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isSelected
                ? const Color(0xFF00E5CC)
                : const Color(0xFF1E2A3D),
            width: isSelected ? 1.2 : 0.8,
          ),
        ),
        child: Row(
          children: [
            Icon(
              icon,
              color: isSelected ? const Color(0xFF00E5CC) : Colors.white38,
              size: 22,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      color: isSelected ? Colors.white : Colors.white70,
                      fontWeight: FontWeight.w600,
                      fontSize: 15,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: TextStyle(
                      color: isSelected && mode == SettingsService.usbMode && _detectedIp != null
                          ? const Color(0xFF00E5CC).withOpacity(0.8)
                          : Colors.white38,
                      fontSize: 12,
                      fontFamily: 'monospace',
                    ),
                  ),
                ],
              ),
            ),
            if (isSelected)
              const Icon(Icons.check_circle,
                  color: Color(0xFF00E5CC), size: 18),
          ],
        ),
      ),
    );
  }
}