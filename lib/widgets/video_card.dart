// lib/widgets/video_card.dart

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/video_file.dart';

class VideoCard extends StatelessWidget {
  final VideoFile video;
  final VoidCallback onPlay;
  final VoidCallback onDelete;
  final VoidCallback? onDownload;

  const VideoCard({
    super.key,
    required this.video,
    required this.onPlay,
    required this.onDelete,
    this.onDownload,
  });

  @override
  Widget build(BuildContext context) {
    final df = DateFormat('MMM dd, yyyy  HH:mm');
    final isChunk = video.isChunk;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFF141B2D),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isChunk
              ? const Color(0xFF00E5CC).withOpacity(0.15)
              : const Color(0xFF5B8CFF).withOpacity(0.2),
          width: 0.8,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onPlay,
          splashColor: const Color(0xFF00E5CC).withOpacity(0.05),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // Thumbnail placeholder
                Container(
                  width: 64,
                  height: 48,
                  decoration: BoxDecoration(
                    color: const Color(0xFF0A0E17),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: isChunk
                          ? const Color(0xFF00E5CC).withOpacity(0.3)
                          : const Color(0xFF5B8CFF).withOpacity(0.3),
                    ),
                  ),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Icon(
                        Icons.videocam,
                        color: isChunk
                            ? const Color(0xFF00E5CC).withOpacity(0.5)
                            : const Color(0xFF5B8CFF).withOpacity(0.5),
                        size: 22,
                      ),
                      if (isChunk)
                        Positioned(
                          bottom: 4,
                          right: 4,
                          child: Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: const Color(0xFF00E5CC),
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: const Color(0xFF00E5CC),
                                  blurRadius: 4,
                                  spreadRadius: 1,
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _simplifyName(video.name),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontFamily: 'monospace',
                          fontWeight: FontWeight.w600,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(
                            Icons.access_time,
                            size: 10,
                            color: Colors.white38,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            df.format(video.modifiedDate),
                            style: const TextStyle(
                              color: Colors.white38,
                              fontSize: 10,
                              fontFamily: 'monospace',
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          _badge(
                            video.formattedSize,
                            const Color(0xFF1E2A3D),
                            Colors.white54,
                            Icons.storage,
                          ),
                          if (video.duration.isNotEmpty) ...[
                            const SizedBox(width: 6),
                            _badge(
                              video.duration,
                              const Color(0xFF1E2A3D),
                              Colors.white54,
                              Icons.timer_outlined,
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                Column(
                  children: [
                    if (onDownload != null) ...[
                      _actionBtn(
                        Icons.download_outlined,
                        const Color(0xFF5B8CFF),
                        onDownload!,
                        tooltip: 'Download',
                      ),
                      const SizedBox(height: 4),
                    ],
                    _actionBtn(
                      Icons.delete_outline,
                      const Color(0xFFFF4444),
                      onDelete,
                      tooltip: 'Delete',
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _simplifyName(String name) {
    if (name.startsWith('merged_')) {
      return name
          .replaceFirst('merged_', '')
          .replaceAll('_to_', ' → ')
          .replaceAll('.mp4', '');
    }
    return name.replaceAll('.mp4', '');
  }

  Widget _badge(String text, Color bg, Color fg, IconData icon) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 9, color: fg),
          const SizedBox(width: 3),
          Text(
            text,
            style: TextStyle(
              color: fg,
              fontSize: 10,
              fontFamily: 'monospace',
            ),
          ),
        ],
      ),
    );
  }

  Widget _actionBtn(IconData icon, Color color, VoidCallback onTap,
      {String? tooltip}) {
    return Tooltip(
      message: tooltip ?? '',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: color.withOpacity(0.1),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Icon(icon, color: color, size: 16),
        ),
      ),
    );
  }
}