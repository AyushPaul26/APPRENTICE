import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Status of the google/gemma-4-E2B-it model file on device.
enum GemmaDownloadStatus {
  notDownloaded,
  downloading,
  downloaded,
  failed,
}

/// Download progress state.
class GemmaDownloadProgress {
  final GemmaDownloadStatus status;
  final double progress; // 0.0 to 1.0
  final int downloadedBytes;
  final int totalBytes;
  final String speedText;
  final String? errorMessage;
  final String modelName;

  const GemmaDownloadProgress({
    required this.status,
    this.progress = 0.0,
    this.downloadedBytes = 0,
    this.totalBytes = 0,
    this.speedText = '',
    this.errorMessage,
    this.modelName = 'google/gemma-4-E2B-it',
  });

  GemmaDownloadProgress copyWith({
    GemmaDownloadStatus? status,
    double? progress,
    int? downloadedBytes,
    int? totalBytes,
    String? speedText,
    String? errorMessage,
    String? modelName,
  }) {
    return GemmaDownloadProgress(
      status: status ?? this.status,
      progress: progress ?? this.progress,
      downloadedBytes: downloadedBytes ?? this.downloadedBytes,
      totalBytes: totalBytes ?? this.totalBytes,
      speedText: speedText ?? this.speedText,
      errorMessage: errorMessage ?? this.errorMessage,
      modelName: modelName ?? this.modelName,
    );
  }
}

/// Downloader service for google/gemma-4-E2B-it model weights.
class GemmaDownloader extends StateNotifier<GemmaDownloadProgress> {
  static const String modelName = 'google/gemma-4-E2B-it';
  static const String _prefKey = 'gemma_4_E2B_it_downloaded';
  static const String _modelFileName = 'gemma-4-E2B-it.litertlm';

  // Direct public download URL for official google/gemma-4-E2B-it model weights hosted by user
  static const String _modelUrl =
      'https://huggingface.co/ayushpaul26/gemma-4-mobile/resolve/main/gemma-4-E2B-it.litertlm?download=true';

  CancelToken? _cancelToken;

  GemmaDownloader()
      : super(const GemmaDownloadProgress(
          status: GemmaDownloadStatus.notDownloaded,
          modelName: modelName,
        )) {
    checkModelStatus();
  }

  /// Get absolute path where google/gemma-4-E2B-it model is saved.
  Future<File> getModelFile() async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/$_modelFileName');
  }

  /// Check if the google/gemma-4-E2B-it model file is present and valid.
  Future<bool> checkModelStatus() async {
    try {
      final file = await getModelFile();
      final prefs = await SharedPreferences.getInstance();

      if (await file.exists()) {
        final length = await file.length();
        if (length > 10 * 1024 * 1024) { // Existing model weights file detected (>10MB)
          await prefs.setBool(_prefKey, true);
          state = GemmaDownloadProgress(
            status: GemmaDownloadStatus.downloaded,
            progress: 1.0,
            totalBytes: length,
            downloadedBytes: length,
            modelName: modelName,
          );
          return true;
        }
      }

      state = const GemmaDownloadProgress(
        status: GemmaDownloadStatus.notDownloaded,
        modelName: modelName,
      );
      return false;
    } catch (e) {
      state = GemmaDownloadProgress(
        status: GemmaDownloadStatus.notDownloaded,
        errorMessage: e.toString(),
        modelName: modelName,
      );
      return false;
    }
  }

  /// Start downloading google/gemma-4-E2B-it model weights with live progress.
  Future<void> startDownload() async {
    if (state.status == GemmaDownloadStatus.downloading) return;

    try {
      final file = await getModelFile();
      _cancelToken = CancelToken();

      state = const GemmaDownloadProgress(
        status: GemmaDownloadStatus.downloading,
        progress: 0.0,
        modelName: modelName,
      );

      final dio = Dio(BaseOptions(
        followRedirects: true,
        maxRedirects: 10,
        validateStatus: (status) => status != null && status < 400,
      ));
      final startTime = DateTime.now();

      await dio.download(
        _modelUrl,
        file.path,
        cancelToken: _cancelToken,
        options: Options(
          followRedirects: true,
          validateStatus: (status) => status != null && status < 400,
        ),
        onReceiveProgress: (received, total) {
          if (total != -1) {
            final progress = received / total;

            // Calculate speed
            final elapsedSec =
                DateTime.now().difference(startTime).inMilliseconds / 1000.0;
            final mbPerSec =
                elapsedSec > 0 ? (received / (1024 * 1024)) / elapsedSec : 0.0;
            final speed = '${mbPerSec.toStringAsFixed(1)} MB/s';

            state = GemmaDownloadProgress(
              status: GemmaDownloadStatus.downloading,
              progress: progress,
              downloadedBytes: received,
              totalBytes: total,
              speedText: speed,
              modelName: modelName,
            );
          } else {
            state = state.copyWith(
              downloadedBytes: received,
              progress: 0.5,
              speedText: 'Downloading...',
            );
          }
        },
      );

      // Save download completion marker
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefKey, true);

      state = GemmaDownloadProgress(
        status: GemmaDownloadStatus.downloaded,
        progress: 1.0,
        downloadedBytes: await file.length(),
        totalBytes: await file.length(),
        modelName: modelName,
      );
    } catch (e) {
      if (e is DioException && CancelToken.isCancel(e)) {
        state = const GemmaDownloadProgress(
          status: GemmaDownloadStatus.notDownloaded,
          modelName: modelName,
        );
      } else {
        state = GemmaDownloadProgress(
          status: GemmaDownloadStatus.failed,
          errorMessage: 'Download failed: ${e.toString()}',
          modelName: modelName,
        );
      }
    }
  }

  /// Cancel ongoing download.
  void cancelDownload() {
    _cancelToken?.cancel();
    state = const GemmaDownloadProgress(
      status: GemmaDownloadStatus.notDownloaded,
      modelName: modelName,
    );
  }

  /// Delete model file to reset download.
  Future<void> deleteModel() async {
    try {
      final file = await getModelFile();
      if (await file.exists()) {
        await file.delete();
      }
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefKey, false);
      state = const GemmaDownloadProgress(
        status: GemmaDownloadStatus.notDownloaded,
        modelName: modelName,
      );
    } catch (_) {}
  }
}

/// Global provider for GemmaDownloader.
final gemmaDownloaderProvider =
    StateNotifierProvider<GemmaDownloader, GemmaDownloadProgress>((ref) {
  return GemmaDownloader();
});

