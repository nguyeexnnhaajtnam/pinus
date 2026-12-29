import 'package:dio/dio.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pinus_mobile/core/network/dio_provider.dart';

final contentApiProvider = Provider<ContentApi>(
  (ref) => ContentApi(ref.watch(authenticatedDioProvider)),
);

/// Bumped after every published change so the feed and Map stay in step.
final contentRevisionProvider = NotifierProvider<ContentRevision, int>(
  ContentRevision.new,
);

class ContentRevision extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state++;
}

class ContentApi {
  ContentApi(this._dio);
  final Dio _dio;

  String _root(String space) => '/spaces/$space';

  Future<Map<String, dynamic>> page(String space, String? cursor) async =>
      (await _dio.get<Map<String, dynamic>>(
        '${_root(space)}/items',
        queryParameters: {'cursor': ?cursor},
      )).data!;

  Future<Map<String, dynamic>> map(String space, String? cursor) async =>
      (await _dio.get<Map<String, dynamic>>(
        '${_root(space)}/map',
        queryParameters: {'cursor': ?cursor},
      )).data!;

  Future<Map<String, dynamic>> getItem(String space, String id) async =>
      (await _dio.get<Map<String, dynamic>>('${_root(space)}/items/$id')).data!;

  Future<void> save(String space, String? id, Map<String, dynamic> body) async {
    if (id == null) {
      await _dio.post<void>('${_root(space)}/items', data: body);
    } else {
      await _dio.patch<void>('${_root(space)}/items/$id', data: body);
    }
  }

  Future<void> delete(String space, String id, int version) =>
      _dio.delete<void>(
        '${_root(space)}/items/$id',
        queryParameters: {'version': version},
      );

  Future<String> access(
    String space,
    String id, {
    bool original = false,
  }) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '${_root(space)}/media/$id/access',
      queryParameters: {'original': original},
    );
    return response.data!['url'] as String;
  }

  Future<String> upload(
    String space,
    XFile file,
    CancelToken cancel,
    ProgressCallback onProgress,
  ) async {
    final extensionMime = switch (file.name.split('.').last.toLowerCase()) {
      'jpg' || 'jpeg' => 'image/jpeg',
      'png' => 'image/png',
      'webp' => 'image/webp',
      'mp4' => 'video/mp4',
      _ => null,
    };
    final mime = extensionMime ?? file.mimeType;
    if (!const {
      'image/jpeg',
      'image/png',
      'image/webp',
      'video/mp4',
    }.contains(mime)) {
      throw const FormatException('Choose a JPEG, PNG, WebP, or MP4 file.');
    }
    final root = '${_root(space)}/media/uploads';
    final result = await _dio.post<Map<String, dynamic>>(
      root,
      data: {'mime_type': mime, 'size': await file.length()},
      cancelToken: cancel,
    );
    final upload = result.data!;
    final isolated = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 10),
        sendTimeout: const Duration(minutes: 2),
        receiveTimeout: const Duration(seconds: 20),
        followRedirects: false,
      ),
    );
    try {
      await isolated.put<void>(
        upload['url'] as String,
        data: file.openRead(),
        options: Options(
          headers: Map<String, dynamic>.from(upload['headers'] as Map),
        ),
        cancelToken: cancel,
        onSendProgress: onProgress,
      );
    } finally {
      isolated.close();
    }
    final id = upload['id'] as String;
    await _dio.post<void>('$root/$id/complete', cancelToken: cancel);
    return id;
  }
}

String contentError(Object error) {
  if (error is FormatException) return error.message;
  if (error is DioException) {
    if (CancelToken.isCancel(error)) {
      return 'Upload canceled. Your draft is still here.';
    }
    return switch (error.response?.statusCode) {
      401 => 'Your session expired. Sign in and try again.',
      404 => 'This memory or Space is no longer available.',
      409 => 'This memory changed. Your draft is still here.',
      422 => 'Check the content and the media file format or size.',
      429 => 'Too many uploads are waiting. Try again later.',
      _ => 'Could not complete the request. Try again.',
    };
  }
  return 'Could not complete the request. Try again.';
}
