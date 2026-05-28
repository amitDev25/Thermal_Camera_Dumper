// lib/models/video_file.dart

class VideoFile {
  final double modified;
  final String name;
  final int size;
  final String type;
  final String? localPath;

  VideoFile({
    required this.modified,
    required this.name,
    required this.size,
    required this.type,
    this.localPath,
  });

  factory VideoFile.fromJson(Map<String, dynamic> json) {
    return VideoFile(
      modified: (json['modified'] as num).toDouble(),
      name: json['name'] as String,
      size: (json['size'] as num).toInt(),
      type: json['type'] as String,
      localPath: null,
    );
  }

  factory VideoFile.fromLocalFile({
    required String path,
    required int size,
    required DateTime modified,
  }) {
    return VideoFile(
      modified: modified.millisecondsSinceEpoch / 1000.0,
      name: _basename(path),
      size: size,
      type: 'saved',
      localPath: path,
    );
  }

  DateTime get modifiedDate =>
      DateTime.fromMillisecondsSinceEpoch((modified * 1000).toInt());

  String get formattedSize {
    if (size < 1024) return '$size B';
    if (size < 1024 * 1024) return '${(size / 1024).toStringAsFixed(1)} KB';
    if (size < 1024 * 1024 * 1024)
      return '${(size / (1024 * 1024)).toStringAsFixed(1)} MB';
    return '${(size / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }

  String get duration {
    // Parse duration from filename pattern: YYYY-MM-DD_HH-MM-SS
    // For merged files: merged_DATE_to_DATE
    if (name.startsWith('merged_')) {
      final parts = name.replaceFirst('merged_', '').split('_to_');
      if (parts.length == 2) {
        try {
          final start = _parseFilenameDate(parts[0]);
          final endName = parts[1].replaceAll('.mp4', '');
          final end = _parseFilenameDate(endName);
          if (start != null && end != null) {
            final diff = end.difference(start);
            return _formatDuration(diff);
          }
        } catch (_) {}
      }
    }
    return '';
  }

  DateTime? _parseFilenameDate(String s) {
    try {
      // Format: 2026-05-07_16-09-25
      final cleaned = s.trim();
      final dateTime = cleaned.split('_');
      if (dateTime.length != 2) return null;
      final dateParts = dateTime[0].split('-');
      final timeParts = dateTime[1].split('-');
      if (dateParts.length != 3 || timeParts.length != 3) return null;
      return DateTime(
        int.parse(dateParts[0]),
        int.parse(dateParts[1]),
        int.parse(dateParts[2]),
        int.parse(timeParts[0]),
        int.parse(timeParts[1]),
        int.parse(timeParts[2]),
      );
    } catch (_) {
      return null;
    }
  }

  String _formatDuration(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    if (d.inHours > 0) {
      return '${d.inHours}h ${m}m ${s}s';
    }
    return '${d.inMinutes}m ${s}s';
  }

  bool get isChunk => type == 'chunk';

  static String _basename(String path) {
    final parts = path.split(RegExp(r'[\\/]+'));
    if (parts.isEmpty) return path;
    return parts.last.isEmpty && parts.length > 1
        ? parts[parts.length - 2]
        : parts.last;
  }
}