import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import '../../data/local/audio_chunk.dart';
import '../../data/models/guidance_session.dart';
import '../transcription/ai_prompts.dart';

class DriveBackupFailure implements Exception {
  const DriveBackupFailure(this.message, {this.needsReconnect = false});

  final String message;
  final bool needsReconnect;

  @override
  String toString() => message;
}

class DriveUploadResult {
  const DriveUploadResult({
    required this.fileId,
    required this.fileName,
    required this.uploadedBytes,
  });

  final String fileId;
  final String fileName;
  final int uploadedBytes;
}

String buildDriveFileName(GuidanceSession session, LocalAudioChunk chunk) {
  final date = session.tanggal;
  final y = date.year.toString().padLeft(4, '0');
  final m = date.month.toString().padLeft(2, '0');
  final d = date.day.toString().padLeft(2, '0');

  final rawTitle = session.topik.trim().isEmpty ? 'catatan' : session.topik.trim();
  final slug = rawTitle
      .replaceAll(RegExp(r'[^a-zA-Z0-9\s-]'), '')
      .trim()
      .replaceAll(RegExp(r'\s+'), '-');
  final safeSlug = slug.isEmpty
      ? 'catatan'
      : (slug.length > 36 ? slug.substring(0, 36) : slug);

  final ext = p.extension(chunk.pathFile).isNotEmpty
      ? p.extension(chunk.pathFile).toLowerCase()
      : '.m4a';
  return '$y-$m-${d}_${safeSlug}_part${chunk.urutan}$ext';
}

bool isDriveAuthExpiredStatus(int statusCode) => statusCode == 401;

abstract class DriveBackupService {
  String? get connectedEmail;
  Future<String?> tryRestoreSession();
  Future<String> connect();
  Future<void> disconnect();

  Future<DriveUploadResult> uploadChunkResumable({
    required GuidanceSession session,
    required LocalAudioChunk chunk,
  });

  Future<void> downloadFile({
    required String driveFileId,
    required String targetPath,
  });
}

class GoogleDriveBackupService implements DriveBackupService {
  GoogleDriveBackupService({http.Client? httpClient})
      : _http = httpClient ?? http.Client();

  static const _driveFileScope = 'https://www.googleapis.com/auth/drive.file';
  static const _folderName = 'Bimora';
  static const _folderMimeType = 'application/vnd.google-apps.folder';

  final http.Client _http;
  bool _initialized = false;
  GoogleSignInAccount? _account;
  String? _cachedFolderId;

  @override
  String? get connectedEmail => _account?.email;

  Future<void> _ensureInitialized() async {
    if (_initialized || kIsWeb) return;
    await GoogleSignIn.instance.initialize();
    _initialized = true;
  }

  @override
  Future<String?> tryRestoreSession() async {
    if (kIsWeb) return null;
    try {
      await _ensureInitialized();
      final future = GoogleSignIn.instance.attemptLightweightAuthentication();
      final account = future != null ? await future : null;
      if (account != null) {
        final auth = await account.authorizationClient
            .authorizationForScopes(const [_driveFileScope]);
        if (auth != null) {
          _account = account;
          return account.email;
        }
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<String> connect() async {
    if (kIsWeb) {
      throw const DriveBackupFailure(
        'Cadangan Google Drive hanya tersedia di aplikasi HP Android.',
      );
    }
    try {
      await _ensureInitialized();
      final account = await GoogleSignIn.instance.authenticate(
        scopeHint: const [_driveFileScope],
      );
      await account.authorizationClient
          .authorizeScopes(const [_driveFileScope]);
      _account = account;
      _cachedFolderId = null;
      return account.email;
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) {
        throw const DriveBackupFailure('Login Google Drive dibatalkan.');
      }
      throw DriveBackupFailure(
        'Gagal menghubungkan Google Drive (${e.code.name}). Pastikan OAuth Android & Drive API sudah aktif di Google Cloud.',
      );
    } catch (e) {
      throw DriveBackupFailure('Gagal menghubungkan Google Drive: $e');
    }
  }

  @override
  Future<void> disconnect() async {
    if (kIsWeb) return;
    try {
      await _ensureInitialized();
      await GoogleSignIn.instance.disconnect();
    } catch (_) {
      try {
        await GoogleSignIn.instance.signOut();
      } catch (_) {}
    } finally {
      _account = null;
      _cachedFolderId = null;
    }
  }

  Future<String> _getAccessToken({bool interactive = true}) async {
    await _ensureInitialized();
    var account = _account;
    if (account == null) {
      final restored = GoogleSignIn.instance.attemptLightweightAuthentication();
      account = restored != null ? await restored : null;
      _account = account;
    }
    if (account == null) {
      if (!interactive) {
        throw const DriveBackupFailure(
          'Google Drive belum terhubung. Hubungkan akun Google terlebih dahulu.',
          needsReconnect: true,
        );
      }
      await connect();
      account = _account;
    }
    if (account == null) {
      throw const DriveBackupFailure(
        'Akun Google belum dipilih.',
        needsReconnect: true,
      );
    }

    var auth = await account.authorizationClient
        .authorizationForScopes(const [_driveFileScope]);
    if (auth == null) {
      if (!interactive) {
        throw const DriveBackupFailure(
          'Sesi Google Drive kedaluwarsa. Sambungkan ulang Google Drive.',
          needsReconnect: true,
        );
      }
      try {
        auth = await account.authorizationClient
            .authorizeScopes(const [_driveFileScope]);
      } catch (_) {
        throw const DriveBackupFailure(
          'Izin akses Google Drive belum diberikan. Coba sambungkan ulang.',
          needsReconnect: true,
        );
      }
    }
    return auth.accessToken;
  }

  Future<void> _invalidateToken(String token) async {
    final account = _account;
    if (account == null) return;
    try {
      await account.authorizationClient
          .clearAuthorizationToken(accessToken: token);
    } catch (_) {}
  }

  Future<String> _ensureBimoraFolder(String accessToken) async {
    if (_cachedFolderId != null) return _cachedFolderId!;

    final query = Uri.encodeQueryComponent(
      "name = '$_folderName' and mimeType = '$_folderMimeType' and trashed = false",
    );
    final listUri = Uri.parse(
      'https://www.googleapis.com/drive/v3/files?q=$query&fields=files(id,name)&spaces=drive',
    );
    final listRes = await _http.get(
      listUri,
      headers: {'Authorization': 'Bearer $accessToken'},
    );

    if (isDriveAuthExpiredStatus(listRes.statusCode)) {
      await _invalidateToken(accessToken);
      throw const DriveBackupFailure(
        'Token Google Drive kedaluwarsa. Tekan Hubungkan Ulang lalu ulangi cadangan.',
        needsReconnect: true,
      );
    }
    if (listRes.statusCode != 200) {
      throw DriveBackupFailure(
        'Gagal mengakses folder Google Drive (HTTP ${listRes.statusCode}).',
      );
    }

    final decoded = jsonDecode(listRes.body) as Map<String, dynamic>;
    final files = decoded['files'] as List<dynamic>? ?? const [];
    if (files.isNotEmpty && files.first is Map) {
      final existingId = (files.first as Map)['id'] as String?;
      if (existingId != null && existingId.isNotEmpty) {
        _cachedFolderId = existingId;
        return existingId;
      }
    }

    final createRes = await _http.post(
      Uri.parse('https://www.googleapis.com/drive/v3/files?fields=id'),
      headers: {
        'Authorization': 'Bearer $accessToken',
        'Content-Type': 'application/json; charset=UTF-8',
      },
      body: jsonEncode({
        'name': _folderName,
        'mimeType': _folderMimeType,
      }),
    );

    if (createRes.statusCode != 200 && createRes.statusCode != 201) {
      throw DriveBackupFailure(
        'Gagal membuat folder Bimora di Google Drive (HTTP ${createRes.statusCode}).',
      );
    }
    final created = jsonDecode(createRes.body) as Map<String, dynamic>;
    final folderId = created['id'] as String?;
    if (folderId == null || folderId.isEmpty) {
      throw const DriveBackupFailure('ID folder Bimora tidak valid dari Google Drive.');
    }
    _cachedFolderId = folderId;
    return folderId;
  }

  @override
  Future<DriveUploadResult> uploadChunkResumable({
    required GuidanceSession session,
    required LocalAudioChunk chunk,
  }) async {
    final file = File(chunk.pathFile);
    if (!await file.exists()) {
      throw const DriveBackupFailure(
        'Berkas audio lokal tidak ditemukan di perangkat ini.',
      );
    }

    final localBytes = await file.length();
    if (localBytes <= 0) {
      throw const DriveBackupFailure('Berkas audio kosong dan tidak dapat diunggah.');
    }

    final accessToken = await _getAccessToken(interactive: true);
    final folderId = await _ensureBimoraFolder(accessToken);
    final fileName = buildDriveFileName(session, chunk);
    final mimeType = detectAudioMimeType(chunk.pathFile);

    // Step 1: initiate resumable upload session.
    final initUri = Uri.parse(
      'https://www.googleapis.com/upload/drive/v3/files?uploadType=resumable&fields=id,size,name',
    );
    final initRes = await _http.post(
      initUri,
      headers: {
        'Authorization': 'Bearer $accessToken',
        'Content-Type': 'application/json; charset=UTF-8',
        'X-Upload-Content-Type': mimeType,
        'X-Upload-Content-Length': '$localBytes',
      },
      body: jsonEncode({
        'name': fileName,
        'parents': [folderId],
      }),
    );

    if (isDriveAuthExpiredStatus(initRes.statusCode)) {
      await _invalidateToken(accessToken);
      throw const DriveBackupFailure(
        'Sesi Google Drive kedaluwarsa. Sambungkan ulang Google Drive lalu coba lagi.',
        needsReconnect: true,
      );
    }
    if (initRes.statusCode != 200 && initRes.statusCode != 201) {
      throw DriveBackupFailure(
        'Gagal memulai unggahan ke Google Drive (HTTP ${initRes.statusCode}).',
      );
    }

    final uploadLocation = initRes.headers['location'];
    if (uploadLocation == null || uploadLocation.isEmpty) {
      throw const DriveBackupFailure(
        'Google Drive tidak mengembalikan URL unggahan resumable.',
      );
    }

    // Step 2: upload file bytes to the resumable session URI.
    final bytes = await file.readAsBytes();
    final putRes = await _http.put(
      Uri.parse(uploadLocation),
      headers: {
        'Content-Type': mimeType,
        'Content-Length': '$localBytes',
      },
      body: bytes,
    );

    if (isDriveAuthExpiredStatus(putRes.statusCode)) {
      await _invalidateToken(accessToken);
      throw const DriveBackupFailure(
        'Token Google Drive kedaluwarsa saat mengunggah. Sambungkan ulang lalu ulangi.',
        needsReconnect: true,
      );
    }
    if (putRes.statusCode != 200 && putRes.statusCode != 201) {
      throw DriveBackupFailure(
        'Unggahan audio ke Google Drive gagal (HTTP ${putRes.statusCode}).',
      );
    }

    final meta = jsonDecode(putRes.body) as Map<String, dynamic>;
    final driveId = meta['id'] as String? ?? '';
    final remoteSize = int.tryParse(meta['size']?.toString() ?? '');
    if (driveId.isEmpty) {
      throw const DriveBackupFailure('Google Drive tidak mengembalikan ID berkas.');
    }
    if (remoteSize != null && remoteSize != localBytes) {
      throw DriveBackupFailure(
        'Ukuran file di Drive ($remoteSize B) tidak cocok dengan file lokal ($localBytes B). Silakan ulangi cadangan.',
      );
    }

    return DriveUploadResult(
      fileId: driveId,
      fileName: meta['name'] as String? ?? fileName,
      uploadedBytes: remoteSize ?? localBytes,
    );
  }

  @override
  Future<void> downloadFile({
    required String driveFileId,
    required String targetPath,
  }) async {
    final accessToken = await _getAccessToken(interactive: true);
    final uri = Uri.parse(
      'https://www.googleapis.com/drive/v3/files/$driveFileId?alt=media',
    );
    final res = await _http.get(
      uri,
      headers: {'Authorization': 'Bearer $accessToken'},
    );

    if (isDriveAuthExpiredStatus(res.statusCode)) {
      await _invalidateToken(accessToken);
      throw const DriveBackupFailure(
        'Sesi Google Drive kedaluwarsa. Sambungkan ulang untuk memutar audio dari Drive.',
        needsReconnect: true,
      );
    }
    if (res.statusCode != 200) {
      throw DriveBackupFailure(
        'Gagal mengunduh audio dari Google Drive (HTTP ${res.statusCode}).',
      );
    }

    final outFile = File(targetPath);
    if (!await outFile.parent.exists()) {
      await outFile.parent.create(recursive: true);
    }
    await outFile.writeAsBytes(res.bodyBytes, flush: true);
  }
}

final driveBackupServiceProvider = Provider<DriveBackupService>(
  (ref) => GoogleDriveBackupService(),
);
