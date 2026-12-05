import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';
import 'package:planext4u_storage/planext4u_storage.dart';

import 'account_export_save.dart';
import 'account_exports_api.dart';

enum AccountExportSaveNotice {
  unavailable,
  verificationFailed,
  reauthRequired,
  saved,
  cancelled,
}

enum AccountExportNotice {
  integrityFailed,
  storageUnavailable,
  reauthRequired,
  loadFailed,
  detailFailed,
  requestUnconfirmed,
  resumeUnavailable,
  resumeUnconfirmed,
  noPendingRequest,
  recoveryUnconfirmed,
  expired,
  failed,
  ready,
  checkSignIn,
  requested,
  acknowledged,
  verificationFailed,
  saveUnconfirmed,
}

enum AccountExportProgress {
  loadMore,
  load,
  checkStatus,
  request,
  resume,
  recover,
  checkSave,
  download,
  chooseFolder,
}

/// Metadata loads are read-only. Requests are journaled before POST and their
/// original keys survive unknown ACKs; only a correlated successful response
/// acknowledges the local request. ZIP network/storage/OS saving requires an
/// explicit user Save action and fresh account/job authority after the picker.
final class AccountExportController extends ChangeNotifier {
  AccountExportController({
    required AccountExportRemote remote,
    required ScopedAccountExportStore store,
    required AccountExportSaver saver,
    bool Function()? isScopeActive,
    DateTime Function()? clock,
  }) : _remote = remote,
       _store = store,
       _saver = saver,
       _active = isScopeActive ?? _always,
       _clock = clock ?? _now;
  final AccountExportRemote _remote;
  final ScopedAccountExportStore _store;
  final AccountExportSaver _saver;
  final bool Function() _active;
  final DateTime Function() _clock;
  List<AccountExportJob> _jobs = const [];
  AccountExportCommand? _pending;
  String _cursor = '';
  final _seenCursors = <String>{};
  bool _busy = false, _loaded = false, _disposed = false, _pendingRead = false;
  AccountExportNotice? _notice;
  AccountExportProgress? _progress;
  AccountExportSaveNotice? _saveNotice;
  bool _error = false;
  ApiCancellationToken? _downloadCancellation;
  Future<void>? _closing;
  String get country => _store.country;
  List<AccountExportJob> get jobs => _jobs;
  bool get busy => _busy;
  bool get loaded => _loaded;
  bool get hasMore => _cursor.isNotEmpty;
  bool get hasPendingRequest => _pending != null;
  bool get canCreate =>
      _current &&
      !_busy &&
      !_error &&
      _loaded &&
      _pendingRead &&
      _pending == null;
  bool get isDisposed => _disposed;
  AccountExportNotice? get notice => _notice;
  AccountExportProgress? get progress => _progress;
  AccountExportSaveNotice? get saveNotice => _saveNotice;
  bool get hasError => _error;
  bool get _current {
    try {
      return !_disposed && _active();
    } catch (_) {
      return false;
    }
  }

  AccountExportJob? jobFor(String id) {
    for (final job in _jobs) {
      if (job.id == id) return job;
    }
    return null;
  }

  void _notify() {
    if (_current) notifyListeners();
  }

  void _begin(AccountExportProgress progress) {
    _busy = true;
    _notice = null;
    _saveNotice = null;
    _error = false;
    _progress = progress;
    _notify();
  }

  void _finish() {
    _busy = false;
    _progress = null;
    _notify();
  }

  void _fail(Object error, AccountExportNotice fallback) {
    if (!_current) return;
    _error = true;
    _notice = error is AccountExportIntegrityFailure
        ? AccountExportNotice.integrityFailed
        : error is AccountExportStorageUnavailable
        ? AccountExportNotice.storageUnavailable
        : _authorityRejected(error)
        ? AccountExportNotice.reauthRequired
        : fallback;
    if (_authorityRejected(error)) {
      // Retain the original durable command, but hide metadata whose account
      // authority was rejected. Discovery must succeed before another request.
      _jobs = const [];
      _cursor = '';
      _seenCursors.clear();
      _loaded = false;
      _pendingRead = false;
      _downloadCancellation?.cancel();
    }
  }

  bool _authorityRejected(Object error) =>
      error is ApiAuthenticationFailure ||
      error is ApiAuthorizationFailure ||
      error is ApiFailure &&
          (error.statusCode == 401 || error.statusCode == 403);

  Future<bool> _readPending() async {
    final saved = await _store.readCommand();
    if (!_current) return false;
    if (_pending != null && saved != null && !_pending!.sameAs(saved)) {
      throw const AccountExportStorageUnavailable();
    }
    // Empty metadata/discovery is never proof that an in-flight request failed.
    _pending ??= saved;
    _pendingRead = true;
    return true;
  }

  void _upsert(AccountExportJob job) {
    _jobs = List<AccountExportJob>.unmodifiable(
      <AccountExportJob>[job, ..._jobs.where((j) => j.id != job.id)]
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt)),
    );
  }

  Future<void> loadJobs({bool more = false}) async {
    if (!_current || _busy || more && (_cursor.isEmpty || !_loaded)) return;
    _begin(more ? AccountExportProgress.loadMore : AccountExportProgress.load);
    try {
      if (!await _readPending()) return;
      final after = more ? _cursor : '';
      final page = await _remote.list(after: after);
      if (!_current) return;
      if (!more) _seenCursors.clear();
      if (page.nextCursor.isNotEmpty &&
          (page.nextCursor == after || !_seenCursors.add(page.nextCursor))) {
        throw const FormatException('Export pages repeated.');
      }
      final byId = {
        if (more)
          for (final j in _jobs) j.id: j,
        for (final j in page.items) j.id: j,
      };
      _jobs = List.unmodifiable(
        byId.values.toList()
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt)),
      );
      _cursor = page.nextCursor;
      _loaded = true;
    } catch (error) {
      _fail(error, AccountExportNotice.loadFailed);
    } finally {
      _finish();
    }
  }

  Future<AccountExportJob?> loadJob(String id) async {
    if (!_current || _busy) return null;
    _begin(AccountExportProgress.checkStatus);
    try {
      final job = await _remote.detail(id);
      if (!_current) return null;
      if (job.id != id) {
        throw const FormatException('Export reference changed.');
      }
      _upsert(job);
      return job;
    } catch (error) {
      _fail(error, AccountExportNotice.detailFailed);
      return null;
    } finally {
      _finish();
    }
  }

  Future<AccountExportJob?> create() async {
    if (!canCreate) return null;
    _begin(AccountExportProgress.request);
    try {
      if (!await _readPending() || _pending != null) return null;
      final attempt = AccountExportCommand(key: IdempotencyKey.generate());
      _pending = attempt;
      return await _submit(attempt);
    } catch (error) {
      _fail(error, AccountExportNotice.requestUnconfirmed);
      return null;
    } finally {
      _finish();
    }
  }

  Future<AccountExportJob?> resume(String id) async {
    if (!_current || _busy) return null;
    _begin(AccountExportProgress.resume);
    try {
      if (!await _readPending() || _pending != null) return null;
      final current = await _remote.detail(id);
      if (!_current) return null;
      if (current.id != id) {
        throw const FormatException('Export reference changed.');
      }
      _upsert(current);
      if (!current.canResume || hasExpired(current)) {
        _notice = AccountExportNotice.resumeUnavailable;
        return null;
      }
      final attempt = AccountExportCommand(
        key: IdempotencyKey.generate(),
        jobId: id,
      );
      _pending = attempt;
      return await _submit(attempt);
    } catch (error) {
      _fail(error, AccountExportNotice.resumeUnconfirmed);
      return null;
    } finally {
      _finish();
    }
  }

  Future<AccountExportJob?> recoverRequest() async {
    if (!_current || _busy) return null;
    _begin(AccountExportProgress.recover);
    try {
      if (!await _readPending()) return null;
      final attempt = _pending;
      if (attempt == null) {
        _notice = AccountExportNotice.noPendingRequest;
        return null;
      }
      return await _submit(attempt);
    } catch (error) {
      _fail(error, AccountExportNotice.recoveryUnconfirmed);
      return null;
    } finally {
      _finish();
    }
  }

  Future<AccountExportJob?> _submit(AccountExportCommand attempt) async {
    await _store.saveCommand(attempt);
    if (!_current) return null;
    final job = attempt.jobId == null
        ? await _remote.create(attempt.key)
        : await _remote.resume(attempt.jobId!, attempt.key);
    if (!_current) return null;
    if (attempt.jobId != null && job.id != attempt.jobId) {
      throw const FormatException('Export acknowledgement changed.');
    }
    await _store.acknowledgeCommand(attempt, job.id);
    if (!_current) return null;
    _pending = null;
    _upsert(job);
    _notice = switch (job.status) {
      AccountExportJobStatus.expired => AccountExportNotice.expired,
      AccountExportJobStatus.failed => AccountExportNotice.failed,
      AccountExportJobStatus.ready => AccountExportNotice.ready,
      AccountExportJobStatus.authRequired => AccountExportNotice.checkSignIn,
      _ =>
        attempt.jobId == null
            ? AccountExportNotice.requested
            : AccountExportNotice.acknowledged,
    };
    return job;
  }

  bool canSave(AccountExportJob job) =>
      job.status == AccountExportJobStatus.ready &&
      job.canDownload &&
      job.artifact != null &&
      !hasExpired(job);

  DateTime expiryOf(AccountExportJob job) {
    final artifactExpiry = job.artifact?.expiresAt;
    return artifactExpiry != null && artifactExpiry.isBefore(job.expiresAt)
        ? artifactExpiry
        : job.expiresAt;
  }

  bool hasExpired(AccountExportJob job) =>
      job.status == AccountExportJobStatus.expired ||
      !expiryOf(job).isAfter(_clock());

  Future<bool> saveZip(
    String id, {
    required bool Function() isInteractionCurrent,
  }) async {
    if (!_current || _busy || !isInteractionCurrent()) return false;
    bool current() => _current && isInteractionCurrent();
    _begin(AccountExportProgress.checkSave);
    final cancellation = ApiCancellationToken();
    _downloadCancellation = cancellation;
    try {
      final job = await _remote.detail(id);
      if (!current()) return false;
      if (job.id != id) {
        throw const FormatException('Export reference changed.');
      }
      _upsert(job);
      if (!canSave(job)) {
        _unavailableSave();
        return false;
      }
      final artifact = job.artifact!;
      var bytes = await _store.readArchive(
        jobId: id,
        sha256: artifact.sha256,
        byteLength: artifact.byteLength,
      );
      if (!current()) return false;
      if (bytes == null) {
        _progress = AccountExportProgress.download;
        _notify();
        bytes = await _remote.download(job, cancellation);
        if (!current()) return false;
        await _store.writeArchive(
          jobId: id,
          sha256: artifact.sha256,
          byteLength: artifact.byteLength,
          expiresAt: expiryOf(job),
          bytes: bytes,
        );
        if (!current()) return false;
        // Read back the committed encrypted chunks before portable export.
        bytes = await _store.readArchive(
          jobId: id,
          sha256: artifact.sha256,
          byteLength: artifact.byteLength,
        );
      }
      if (!current() || bytes == null) {
        return false;
      }
      if (!canSave(job)) {
        _unavailableSave();
        return false;
      }
      _progress = AccountExportProgress.chooseFolder;
      _notify();
      var authorityDenied = false;
      Object? verificationError;
      final saved = await _saver.save(
        bytes: bytes,
        fileName: artifact.fileName,
        sha256: artifact.sha256,
        expiresAt: expiryOf(job),
        authorize: () async {
          if (!current()) return false;
          try {
            final fresh = await _remote.detail(id);
            if (!current()) return false;
            if (fresh.id != id) {
              throw const FormatException('Export reference changed.');
            }
            _upsert(fresh);
            authorityDenied =
                !canSave(fresh) ||
                expiryOf(fresh) != expiryOf(job) ||
                !artifact.sameAs(fresh.artifact!);
            return !authorityDenied;
          } catch (error) {
            verificationError = error;
            return false;
          }
        },
      );
      if (!current()) return false;
      if (saved) {
        _saveNotice = AccountExportSaveNotice.saved;
      } else if (verificationError != null) {
        _saveNotice = _authorityRejected(verificationError!)
            ? AccountExportSaveNotice.reauthRequired
            : AccountExportSaveNotice.verificationFailed;
        _fail(verificationError!, AccountExportNotice.verificationFailed);
      } else if (authorityDenied || hasExpired(job)) {
        _unavailableSave();
      } else {
        _saveNotice = AccountExportSaveNotice.cancelled;
      }
      return saved;
    } catch (error) {
      _fail(error, AccountExportNotice.saveUnconfirmed);
      return false;
    } finally {
      if (identical(_downloadCancellation, cancellation)) {
        _downloadCancellation = null;
      }
      _finish();
    }
  }

  void _unavailableSave() {
    _saveNotice = AccountExportSaveNotice.unavailable;
    _error = true;
  }

  Future<void> close() {
    dispose();
    return _closing ?? Future<void>.value();
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _downloadCancellation?.cancel();
    final cache = _store.closeAndPurgeDownloads(), saver = _saver.close();
    final closing = Future.wait([cache, saver]).then((_) {});
    _closing = closing;
    unawaited(
      closing.catchError((Object _) {
        /* Authority is already invalidated synchronously. */
      }),
    );
    super.dispose();
  }
}

bool _always() => true;
DateTime _now() => DateTime.now().toUtc();
