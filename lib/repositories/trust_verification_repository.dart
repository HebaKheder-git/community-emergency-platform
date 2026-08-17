// lib/repositories/trust_verification_repository.dart
//
// One method per request in the Postman collection's "App (Member)" folder
// for /trust-verification.
//
// NOTE on PUT vs PATCH: the Postman requests for "update pending" and
// "resubmit rejected" both spoof `_method: PUT` (not PATCH). ApiClient
// .patchMultipart hardcodes `_method: 'PATCH'` (which /profile wants), so
// rather than touch that shared helper, this repository builds its own
// FormData and calls ApiClient.postMultipart directly with `_method: 'PUT'`
// appended — matching exactly what's been tested in Postman.
//
// NOTE on required files: the Flutter step 1/2 screens always ask the user
// to (re)capture all five images/photos, so submit() and resubmit() below
// treat national_id, verification_birth_date, id_card_front, id_card_back,
// verification_photo and holding_id_photo as always required. The
// backend's "update pending" request technically allows leaving images
// untouched (they're `disabled` fields in that one Postman request), but
// there's no local file path to reuse for an existing server-side image,
// so this simplified flow always re-sends fresh captures on edit too.
//
// CHANGED (this pass) — the app now captures two genuinely distinct
// photos in Step 1 (a plain face photo and a separate "holding your ID"
// photo), so each is sent under its own already-existing field:
// [facePhotoPath] → `verification_photo`, [idHoldingPhotoPath] →
// `holding_id_photo`. Previously the same selfie file was duplicated
// under both keys because Step 1 only captured one photo.
//
// A note on "dedicated endpoint": the Postman collection this repository
// was built from only exposes a single combined endpoint (POST
// /trust-verification, or the PUT-spoofed /trust-verification/me) with
// separate *fields* for these two images — there's no evidence of two
// separate URL endpoints for them. If your backend has since added
// distinct endpoints for the face photo and the ID-holding photo, let me
// know their paths and I'll split submit()/resubmit() into separate calls
// instead of two fields on one call.

import 'package:dio/dio.dart';
import '../core/api_client.dart';
import '../core/api_exception.dart';
import '../models/trust_verification.dart';

class TrustVerificationRepository {
  TrustVerificationRepository({ApiClient? apiClient})
      : _api = apiClient ?? ApiClient();

  final ApiClient _api;

  /// GET /trust-verification/me
  /// Returns `TrustVerificationModel.none()` when the user hasn't submitted
  /// a request yet.
  Future<TrustVerificationModel> getMine() async {
    try {
      final res = await _api.get('/trust-verification/me');
      return TrustVerificationModel.fromJson(res);
    } on ApiException catch (e) {
      if (e.statusCode == 404) return const TrustVerificationModel.none();
      rethrow;
    }
  }

  String _formatDob(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<FormData> _buildFormData({
    required String nationalId,
    required DateTime birthDate,
    required String idCardFrontPath,
    required String idCardBackPath,
    required String facePhotoPath,
    required String idHoldingPhotoPath, // NEW
  }) async {
    return FormData.fromMap({
      'national_id': nationalId,
      'verification_birth_date': _formatDob(birthDate),
      'id_card_front': await MultipartFile.fromFile(idCardFrontPath),
      'id_card_back': await MultipartFile.fromFile(idCardBackPath),
      // CHANGED — each photo now goes to its own dedicated field instead
      // of one selfie being duplicated under both keys.
      'verification_photo': await MultipartFile.fromFile(facePhotoPath),
      'holding_id_photo': await MultipartFile.fromFile(idHoldingPhotoPath),
    });
  }

  /// POST /trust-verification — first-time submission.
  /// 422 if a pending or approved request already exists — surfaced to the
  /// UI as ApiException.message like any other validation error.
  Future<TrustVerificationModel> submit({
    required String nationalId,
    required DateTime birthDate,
    required String idCardFrontPath,
    required String idCardBackPath,
    required String facePhotoPath,
    required String idHoldingPhotoPath, // NEW
  }) async {
    final formData = await _buildFormData(
      nationalId: nationalId,
      birthDate: birthDate,
      idCardFrontPath: idCardFrontPath,
      idCardBackPath: idCardBackPath,
      facePhotoPath: facePhotoPath,
      idHoldingPhotoPath: idHoldingPhotoPath, // NEW
    );
    final res = await _api.postMultipart('/trust-verification', formData);
    return TrustVerificationModel.fromJson(res);
  }

  /// PUT (spoofed) /trust-verification/me — used both to edit a `pending`
  /// request and to resubmit after `rejected` (the backend decides which
  /// based on the current status; the request shape is identical either
  /// way).
  Future<TrustVerificationModel> resubmit({
    required String nationalId,
    required DateTime birthDate,
    required String idCardFrontPath,
    required String idCardBackPath,
    required String facePhotoPath,
    required String idHoldingPhotoPath, // NEW
  }) async {
    final formData = await _buildFormData(
      nationalId: nationalId,
      birthDate: birthDate,
      idCardFrontPath: idCardFrontPath,
      idCardBackPath: idCardBackPath,
      facePhotoPath: facePhotoPath,
      idHoldingPhotoPath: idHoldingPhotoPath, // NEW
    );
    formData.fields.add(const MapEntry('_method', 'PUT'));
    final res = await _api.postMultipart('/trust-verification/me', formData);
    return TrustVerificationModel.fromJson(res);
  }

  /// DELETE /trust-verification/me — only allowed while `pending`.
  Future<void> deleteMine() => _api.delete('/trust-verification/me');
}