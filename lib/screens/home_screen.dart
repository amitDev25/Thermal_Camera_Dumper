// lib/screens/home_screen.dart

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:open_filex/open_filex.dart';
import 'package:permission_handler/permission_handler.dart';
import '../models/video_file.dart';
import '../services/api_service.dart';
import '../services/settings_service.dart';
import '../widgets/video_card.dart';
import 'settings_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late ApiService _apiService;
  final SettingsService _settings = SettingsService();

  List<VideoFile> _serverVideos = [];
  List<VideoFile> _localVideos = [];
  bool _serverLoading = true;
  bool _localLoading = true;
  String? _serverError;
  String? _localError;
  String _serverEmptyMessage = 'No available videos on server';
  String _localEmptyMessage = 'No downloaded videos';
  bool _isConnected = false;
  bool _isDownloadingAll = false;

  @override
  void initState() {
    super.initState();
    _apiService = ApiService('http://${SettingsService.wirelessIp}:8080');
    _init();
  }

  Future<void> _init() async {
    final url = await _settings.getBaseUrl();
    _apiService.updateBaseUrl(url);
    await _refresh();
  }

  Future<void> _refresh() async {
    await Future.wait([
      _loadServerVideos(),
      _loadLocalVideos(),
      _checkConnection(),
    ]);
  }

  Future<void> _loadServerVideos() async {
    setState(() => _serverLoading = true);
    try {
      final chunks = await _apiService.fetchSaved();
      if (!mounted) return;
      setState(() {
        _serverVideos = chunks;
        _serverLoading = false;
        _serverError = null;
        _serverEmptyMessage = 'No available videos on server';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _serverLoading = false;
        _serverError = e.toString();
      });
    }
  }

  Future<void> _loadLocalVideos() async {
    setState(() => _localLoading = true);
    try {
      if (Platform.isAndroid) {
        final storageStatus = await Permission.storage.request();
        final manageStatus = await Permission.manageExternalStorage.request();
        if (!storageStatus.isGranted && !manageStatus.isGranted) {
          if (!mounted) return;
          setState(() {
            _localLoading = false;
            _localError = 'Storage permission is required to read downloads';
          });
          return;
        }
      }

      final basePath = await _settings.getDownloadDirectory();
      if (basePath == null || basePath.trim().isEmpty) {
        if (!mounted) return;
        setState(() {
          _localVideos = [];
          _localLoading = false;
          _localError = null;
          _localEmptyMessage = 'Choose a download folder in settings';
        });
        return;
      }

      final dir = Directory(basePath);
      if (!await dir.exists()) {
        if (!mounted) return;
        setState(() {
          _localVideos = [];
          _localLoading = false;
          _localError = null;
          _localEmptyMessage = 'Download folder not found';
        });
        return;
      }

      final files = <VideoFile>[];
      final stream = dir.list(followLinks: false);
      await for (final entity in stream) {
        if (entity is File && _isVideoFile(entity.path)) {
          final stat = await entity.stat();
          files.add(VideoFile.fromLocalFile(
            path: entity.path,
            size: stat.size,
            modified: stat.modified,
          ));
        }
      }

      files.sort((a, b) => b.modified.compareTo(a.modified));
      if (!mounted) return;
      setState(() {
        _localVideos = files;
        _localLoading = false;
        _localError = null;
        _localEmptyMessage = 'No downloaded videos';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _localLoading = false;
        _localError = e.toString();
      });
    }
  }

  Future<void> _checkConnection() async {
    final ok = await _apiService.testConnection();
    if (!mounted) return;
    setState(() => _isConnected = ok);
  }

  Future<void> _deleteFile(VideoFile video) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF141B2D),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: const Text(
          'Delete File?',
          style: TextStyle(
              color: Colors.white, fontFamily: 'monospace', fontSize: 16),
        ),
        content: Text(
          video.name,
          style: const TextStyle(
              color: Colors.white54, fontFamily: 'monospace', fontSize: 12),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child:
                const Text('Cancel', style: TextStyle(color: Colors.white54)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFFF4444),
              foregroundColor: Colors.white,
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      try {
        if (video.localPath != null) {
          final file = File(video.localPath!);
          if (await file.exists()) {
            await file.delete();
          }
          _showSnack('Deleted successfully', const Color(0xFF00E5CC));
          _loadLocalVideos();
        } else {
          final success = await _apiService.deleteFile(video.name);
          if (success) {
            _showSnack('Deleted successfully', const Color(0xFF00E5CC));
            _refresh();
          } else {
            _showSnack('Delete failed', const Color(0xFFFF4444));
          }
        }
      } catch (e) {
        _showSnack('Error: $e', const Color(0xFFFF4444));
      }
    }
  }

  Future<void> _openExternally(VideoFile video) async {
    if (video.localPath == null) {
      _showSnack('File path not available', const Color(0xFFFF4444));
      return;
    }

    final result = await OpenFilex.open(video.localPath!);
    if (result.type != ResultType.done) {
      _showSnack('Could not open file', const Color(0xFFFF4444));
    }
  }

  Future<void> _downloadAll() async {
    // Kept empty as per request or we can adapt to single download.
    _showSnack('Multi-download removed. Tap a video to download individually.',
        const Color(0xFF00E5CC));
  }

  Future<void> _downloadSingle(VideoFile video) async {
    try {
      if (Platform.isAndroid) {
        final storageStatus = await Permission.storage.request();
        final manageStatus = await Permission.manageExternalStorage.request();
        if (!storageStatus.isGranted && !manageStatus.isGranted) {
           _showSnack('Storage permission is required to save videos', const Color(0xFFFF4444));
           return;
        }
      }

      final dir = await _settings.ensureDownloadDirectory();

      _showSnack('Downloading ${video.name}...', const Color(0xFF00E5CC));

      final bytes = await _apiService.downloadChunk(video.name);

      final outputPath = _joinPath(dir.path, video.name);
      final outputFile = File(outputPath);
      await outputFile.writeAsBytes(bytes);

        _showSnack('Saved ${video.name} to selected folder',
          const Color(0xFF00E5CC));
      _loadLocalVideos();
    } catch (e) {
      _showSnack(
          'Failed to download ${video.name}: $e', const Color(0xFFFF4444));
    }
  }

  bool _isVideoFile(String path) {
    final lower = path.toLowerCase();
    return lower.endsWith('.mp4') ||
        lower.endsWith('.mov') ||
        lower.endsWith('.m4v') ||
        lower.endsWith('.mkv') ||
        lower.endsWith('.avi');
  }

  String _joinPath(String base, String child) {
    final sep = Platform.pathSeparator;
    final trimmed =
        base.endsWith(sep) ? base.substring(0, base.length - 1) : base;
    return '$trimmed$sep$child';
  }

  void _showSnack(String msg, Color color) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg,
          style: const TextStyle(fontFamily: 'monospace', fontSize: 13)),
      backgroundColor: color,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    ));
  }

  @override
  void dispose() {
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: Scaffold(
          backgroundColor: const Color(0xFF0A0E17),
          body: SafeArea(
            child: Column(
              children: [
                _buildHeader(),
                Expanded(
                  child: _buildTabView(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 16, 16, 0),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
              color: const Color(0xFF00E5CC).withOpacity(0.1), width: 1),
        ),
      ),
      child: Column(
        children: [
          Row(
            children: [
              // Pi icon + title
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: const Color(0xFF00E5CC).withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                      color: const Color(0xFF00E5CC).withOpacity(0.3), width: 0.8),
                ),
                child: const Icon(Icons.camera_alt,
                    color: Color(0xFF00E5CC), size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Dumper Vision',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        fontFamily: 'monospace',
                      ),
                    ),
                    Row(
                      children: [
                        Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            color: _isConnected
                                ? const Color(0xFF00E5CC)
                                : const Color(0xFFFF4444),
                            shape: BoxShape.circle,
                            boxShadow: _isConnected
                                ? [
                                    BoxShadow(
                                        color: const Color(0xFF00E5CC),
                                        blurRadius: 4)
                                  ]
                                : null,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          _isConnected ? 'Connected' : 'Disconnected',
                          style: TextStyle(
                            color: _isConnected
                                ? const Color(0xFF00E5CC)
                                : const Color(0xFFFF4444),
                            fontSize: 11,
                            fontFamily: 'monospace',
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: _isDownloadingAll
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Color(0xFF00E5CC),
                        ),
                      )
                    : const Icon(Icons.download_rounded,
                        color: Color(0xFF00E5CC), size: 22),
                onPressed: _isDownloadingAll ? null : _downloadAll,
                tooltip: 'Download All',
              ),
              IconButton(
                icon: const Icon(Icons.refresh_rounded,
                    color: Color(0xFF00E5CC), size: 22),
                onPressed: _refresh,
                tooltip: 'Refresh',
              ),
              IconButton(
                icon: const Icon(Icons.settings_outlined,
                    color: Colors.white54, size: 22),
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => SettingsScreen(
                        apiService: _apiService,
                        onSettingsChanged: () {
                          _refresh();
                        },
                      ),
                    ),
                  );
                },
                tooltip: 'Settings',
              ),
            ],
          ),
          const SizedBox(height: 10),
          TabBar(
            indicatorColor: const Color(0xFF00E5CC),
            labelColor: const Color(0xFF00E5CC),
            unselectedLabelColor: Colors.white54,
            labelStyle: const TextStyle(
              fontFamily: 'monospace',
              fontSize: 12,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.6,
            ),
            tabs: const [
              Tab(text: 'AVAILABLE'),
              Tab(text: 'DOWNLOADED'),
            ],
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }

  Widget _countBadge(int count, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: color.withOpacity(0.2),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        '$count',
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontFamily: 'monospace',
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _buildTabView() {
    return TabBarView(
      children: [
        RefreshIndicator(
          onRefresh: _loadServerVideos,
          color: const Color(0xFF00E5CC),
          backgroundColor: const Color(0xFF141B2D),
          child: ListView(
            padding: const EdgeInsets.only(bottom: 20, top: 4),
            children: [
              _listHeader(
                  '${_serverVideos.length} available video${_serverVideos.length == 1 ? '' : 's'}'),
              _buildServerSection(),
            ],
          ),
        ),
        RefreshIndicator(
          onRefresh: _loadLocalVideos,
          color: const Color(0xFF00E5CC),
          backgroundColor: const Color(0xFF141B2D),
          child: ListView(
            padding: const EdgeInsets.only(bottom: 20, top: 4),
            children: [
              _listHeader(
                  '${_localVideos.length} downloaded video${_localVideos.length == 1 ? '' : 's'}'),
              _buildLocalSection(),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildServerSection() {
    if (_serverLoading) {
      return _sectionLoading('Loading server videos...');
    }
    if (_serverError != null) {
      return _sectionError(_serverError!, () => _loadServerVideos());
    }
    if (_serverVideos.isEmpty) {
      return _sectionEmpty(_serverEmptyMessage, Icons.cloud_off_outlined);
    }
    return Column(
      children: _serverVideos
          .map(
            (video) => VideoCard(
              video: video,
              onPlay: () => _downloadSingle(video),
              onDelete: () => _deleteFile(video),
              onDownload: () => _downloadSingle(video),
            ),
          )
          .toList(),
    );
  }

  Widget _buildLocalSection() {
    if (_localLoading) {
      return _sectionLoading('Loading downloaded videos...');
    }
    if (_localError != null) {
      return _sectionError(_localError!, () => _loadLocalVideos());
    }
    if (_localVideos.isEmpty) {
      return _sectionEmpty(_localEmptyMessage, Icons.video_library_outlined);
    }
    return Column(
      children: _localVideos
          .map(
            (video) => VideoCard(
              video: video,
              onPlay: () => _openExternally(video),
              onDelete: () => _deleteFile(video),
            ),
          )
          .toList(),
    );
  }

  Widget _listHeader(String text) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
      child: Row(
        children: [
          Text(
            text.toUpperCase(),
            style: TextStyle(
              color: Colors.white30,
              fontSize: 10,
              fontFamily: 'monospace',
              letterSpacing: 1.5,
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionLoading(String label) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(
              width: 28,
              height: 28,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: const Color(0xFF00E5CC),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              label,
              style: const TextStyle(
                  color: Colors.white38, fontFamily: 'monospace', fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }

  Widget _loadingView() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox(
            width: 36,
            height: 36,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: const Color(0xFF00E5CC),
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'Loading downloads...',
            style: TextStyle(
                color: Colors.white38, fontFamily: 'monospace', fontSize: 13),
          ),
        ],
      ),
    );
  }

  Widget _sectionError(String error, VoidCallback retry) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      child: Row(
        children: [
          const Icon(Icons.error_outline, color: Color(0xFFFF4444), size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              error,
              style: const TextStyle(
                  color: Colors.white38, fontFamily: 'monospace', fontSize: 11),
            ),
          ),
          TextButton(
            onPressed: retry,
            child: const Text(
              'Retry',
              style: TextStyle(
                  color: Color(0xFF00E5CC), fontFamily: 'monospace'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionEmpty(String message, IconData icon) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 20),
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: Colors.white12, size: 36),
            const SizedBox(height: 8),
            Text(
              message,
              style: const TextStyle(
                  color: Colors.white38, fontFamily: 'monospace', fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }

  Widget _errorView(String error, VoidCallback retry) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.wifi_off_rounded,
                color: Color(0xFFFF4444), size: 48),
            const SizedBox(height: 16),
            const Text(
              'Load Failed',
              style: TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              error,
              style: const TextStyle(
                  color: Colors.white38, fontSize: 12, fontFamily: 'monospace'),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: retry,
              icon: const Icon(Icons.refresh, size: 16),
              label: const Text('Retry',
                  style: TextStyle(fontFamily: 'monospace')),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF00E5CC),
                foregroundColor: const Color(0xFF0A0E17),
                padding:
                    const EdgeInsets.symmetric(horizontal: 28, vertical: 12),
              ),
            ),
            const SizedBox(height: 12),
            TextButton(
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => SettingsScreen(
                      apiService: _apiService,
                      onSettingsChanged: _refresh,
                    ),
                  ),
                );
              },
              child: const Text(
                'Change connection settings →',
                style: TextStyle(
                    color: Color(0xFF00E5CC),
                    fontFamily: 'monospace',
                    fontSize: 12),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _emptyView(String message, IconData icon) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: Colors.white12, size: 56),
          const SizedBox(height: 16),
          Text(
            message,
            style: const TextStyle(
                color: Colors.white38, fontFamily: 'monospace', fontSize: 14),
          ),
          const SizedBox(height: 20),
          TextButton.icon(
            onPressed: _refresh,
            icon: const Icon(Icons.refresh, size: 16, color: Color(0xFF00E5CC)),
            label: const Text(
              'Refresh',
              style:
                  TextStyle(color: Color(0xFF00E5CC), fontFamily: 'monospace'),
            ),
          ),
        ],
      ),
    );
  }
}
