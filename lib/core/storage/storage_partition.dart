import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'secure_storage.dart';

/// Keeps each environment's session apart on one installation.
///
/// Everything Kora keeps on the phone (the JWT, welcome progress, reminders,
/// favourites, results waiting to be sent, push installation) lives in the
/// secure storage, and the per-user keys use the backend's user id, which means
/// nothing in another backend. So the storage records which environment wrote
/// it ([scopeKey], e.g. `develop|https://…/api/v1`), and before the app starts:
///
/// - same scope, or nothing stored yet: nothing changes;
/// - no scope recorded but data present (installations from before this
///   partition): the data is adopted by the current environment, as it was the
///   only one that installation ever used;
/// - **another scope**: everything is deleted, so a token or a pending result
///   obtained from one backend is never sent to another (staging and production
///   never share a session).
///
/// A staging build also has its own Android application ID
/// (`pe.fit.kora.staging`), so on a phone with both apps the system already
/// keeps their storages apart; this covers switching environments on one app.
class StoragePartition {
  const StoragePartition([this._storage = appSecureStorage]);
  final FlutterSecureStorage _storage;

  static const scopeKey = 'kora_storage_scope';

  /// Makes the storage belong to [scope]. Returns true when the data of
  /// another environment was deleted.
  Future<bool> ensure(String scope) async {
    try {
      final stored = await _storage.read(key: scopeKey);
      if (stored == scope) return false;
      if (stored == null) {
        await _storage.write(key: scopeKey, value: scope);
        return false;
      }
      await _storage.deleteAll();
      await _storage.write(key: scopeKey, value: scope);
      // Only the environment names: never a token or a user.
      debugPrint('Kora: sesión de otro entorno descartada (${stored.split('|').first} → ${scope.split('|').first}).');
      return true;
    } catch (e) {
      // An unreadable storage cannot mix sessions: the app starts signed out.
      try {
        await _storage.deleteAll();
        await _storage.write(key: scopeKey, value: scope);
      } catch (_) {}
      return true;
    }
  }
}
