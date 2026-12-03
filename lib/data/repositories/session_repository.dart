import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/guidance_session.dart';
import 'auth_repository.dart';

abstract class SessionRepository {
  Stream<List<GuidanceSession>> watchSessions(String uid);
  Future<String> createSession(String uid, GuidanceSession session);
  Future<void> updateSession(String uid, GuidanceSession session);
  Future<void> toggleRevision(
    String uid,
    GuidanceSession session,
    String revisionId,
  );
  Future<void> deleteSession(String uid, String sessionId);
  Future<int> deleteAllSessionsForUser(String uid);
}

class FirestoreSessionRepository implements SessionRepository {
  FirestoreSessionRepository(this._db);

  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> _sessionsRef(String uid) =>
      _db.collection('users').doc(uid).collection('sessions');

  @override
  Stream<List<GuidanceSession>> watchSessions(String uid) {
    return _sessionsRef(uid)
        .orderBy('tanggal', descending: true)
        .snapshots()
        .map(
          (snap) => snap.docs
              .map((doc) => GuidanceSession.fromFirestore(doc))
              .toList(),
        );
  }

  @override
  Future<String> createSession(String uid, GuidanceSession session) async {
    final ref = await _sessionsRef(uid).add(session.toFirestore());
    return ref.id;
  }

  @override
  Future<void> updateSession(String uid, GuidanceSession session) async {
    final updated = session.copyWith(diubah: DateTime.now());
    await _sessionsRef(uid).doc(session.id).update(updated.toFirestoreUpdate());
  }

  @override
  Future<void> toggleRevision(
    String uid,
    GuidanceSession session,
    String revisionId,
  ) async {
    final updatedRevisi = session.revisi
        .map((r) => r.id == revisionId ? r.copyWith(selesai: !r.selesai) : r)
        .toList();
    await _sessionsRef(uid).doc(session.id).update({
      'revisi': updatedRevisi.map((r) => r.toMap()).toList(),
      'diubah': Timestamp.fromDate(DateTime.now()),
    });
  }

  @override
  Future<void> deleteSession(String uid, String sessionId) {
    return _sessionsRef(uid).doc(sessionId).delete();
  }

  @override
  Future<int> deleteAllSessionsForUser(String uid) async {
    final snap = await _sessionsRef(uid).get();
    final docs = snap.docs;
    if (docs.isEmpty) return 0;

    // Firestore limits write batches to 500 operations; use 400 for safety.
    const batchSize = 400;
    for (var i = 0; i < docs.length; i += batchSize) {
      final end = (i + batchSize < docs.length) ? i + batchSize : docs.length;
      final batch = _db.batch();
      for (final doc in docs.sublist(i, end)) {
        batch.delete(doc.reference);
      }
      await batch.commit();
    }
    return docs.length;
  }
}

final sessionRepositoryProvider = Provider<SessionRepository>(
  (ref) => FirestoreSessionRepository(FirebaseFirestore.instance),
);

final sessionsStreamProvider = StreamProvider<List<GuidanceSession>>((ref) {
  final authUser = ref.watch(authStateProvider).asData?.value;
  if (authUser == null) {
    return const Stream.empty();
  }
  return ref.watch(sessionRepositoryProvider).watchSessions(authUser.uid);
});
