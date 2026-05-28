// lib/services/api_service.dart

import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/video_file.dart';

class ApiService {
  String _baseUrl;

  ApiService(this._baseUrl);

  String get baseUrl => _baseUrl;

  void updateBaseUrl(String url) {
    _baseUrl = url;
  }

  String get downloadBaseUrl => _baseUrl;

  Future<List<VideoFile>> fetchChunks() async {
    final response = await http
        .get(Uri.parse('$_baseUrl/chunks'))
        .timeout(const Duration(seconds: 10));
    if (response.statusCode == 200) {
      final List<dynamic> data = json.decode(response.body);
      final files = data.map((e) => VideoFile.fromJson(e)).toList();
      files.sort((a, b) => b.modified.compareTo(a.modified));
      return files;
    }
    throw Exception('Failed to load chunks: ${response.statusCode}');
  }

  Future<List<VideoFile>> fetchSaved() async {
    final response = await http
        .get(Uri.parse('$_baseUrl/saved'))
        .timeout(const Duration(seconds: 10));
    if (response.statusCode == 200) {
      final List<dynamic> data = json.decode(response.body);
      final files = data.map((e) => VideoFile.fromJson(e)).toList();
      files.sort((a, b) => b.modified.compareTo(a.modified));
      return files;
    }
    throw Exception('Failed to load saved: ${response.statusCode}');
  }

  Future<bool> deleteFile(String filename) async {
    final response = await http
        .delete(Uri.parse('$_baseUrl/delete/$filename'))
        .timeout(const Duration(seconds: 10));
    return response.statusCode == 200;
  }

  String getDownloadUrl(String filename) {
    return '$_baseUrl/download/$filename';
  }

  String getStreamUrl(String filename) {
    return '$_baseUrl/download/$filename';
  }

  Future<List<int>> downloadChunk(String filename) async {
    final response = await http
        .get(Uri.parse('$_baseUrl/download/$filename'))
        .timeout(const Duration(minutes: 5));
    if (response.statusCode == 200) {
      return response.bodyBytes;
    }
    throw Exception(
        'Failed to download chunk $filename: ${response.statusCode}');
  }

  Future<DownloadAllResult> downloadAll() async {
    final response = await http
        .get(Uri.parse('$_baseUrl/download_all'))
        .timeout(const Duration(seconds: 30));
    if (response.statusCode == 200) {
      final filename = _resolveFilename(response.headers);
      return DownloadAllResult(bytes: response.bodyBytes, filename: filename);
    }
    throw Exception('Failed to download: ${response.statusCode}');
  }

  Future<bool> testConnection() async {
    try {
      final response = await http
          .get(Uri.parse('$_baseUrl/chunks'))
          .timeout(const Duration(seconds: 5));
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  String _resolveFilename(Map<String, String> headers) {
    final headerName = headers['x-filename'];
    if (headerName != null && headerName.trim().isNotEmpty) {
      return headerName.trim();
    }
    final cd = headers['content-disposition'];
    final match = RegExp(r'filename="?([^";]+)"?').firstMatch(cd ?? '');
    final cdName = match?.group(1);
    if (cdName != null && cdName.trim().isNotEmpty) {
      return cdName.trim();
    }
    final now = DateTime.now();
    final stamp =
        '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}_'
        '${now.hour.toString().padLeft(2, '0')}${now.minute.toString().padLeft(2, '0')}${now.second.toString().padLeft(2, '0')}';
    return 'thermal_$stamp.mp4';
  }
}

class DownloadAllResult {
  final List<int> bytes;
  final String filename;

  DownloadAllResult({
    required this.bytes,
    required this.filename,
  });
}
