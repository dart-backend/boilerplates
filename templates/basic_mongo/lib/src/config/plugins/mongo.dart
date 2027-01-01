import 'dart:async';
import 'dart:io';

import 'package:angel3_framework/angel3_framework.dart';
import 'package:logging/logging.dart';
import 'package:mongo_dart/mongo_dart.dart';

/// Opens the MongoDB database and registers its `Db` in the app's container,
/// for the services of `services/services.dart`. If it cannot be opened, the
/// server still starts, and the services answer `503 Service Unavailable`. A
/// connection that is lost later, as when the database restarts, is opened
/// again.
Future<void> configureServer(Angel app) async {
  try {
    var db = await connectToMongo(app.configuration);
    var keeper = ConnectionKeeper(
      db,
      timeout: _timeout(app.configuration),
      logger: app.logger,
    );

    app
      ..container.registerSingleton<Db>(db)
      ..shutdownHooks.add((_) => keeper.close());
  } catch (e, st) {
    app.logger.severe(
      'Failed to connect to MongoDB. Database disabled.',
      e,
      st,
    );
  }
}

/// Opens [db] again whenever its connection is lost, as `mongo_dart` does not:
/// without it, every query fails until the server is restarted.
///
/// The same [Db] is opened again, so the services and collections that hold it
/// go on with it. Queries fail while the database is away.
class ConnectionKeeper {
  final Db db;

  /// How long an attempt may take.
  final Duration timeout;
  final Logger logger;

  late final Timer _timer;
  var _reconnecting = false;
  var _closed = false;

  ConnectionKeeper(this.db, {required this.timeout, required this.logger}) {
    _timer = Timer.periodic(_interval, (_) => _check());
  }

  /// The time between checks, and between attempts.
  static const _interval = Duration(seconds: 1);

  Future<void> _check() async {
    if (_closed || _reconnecting || db.isConnected) return;
    _reconnecting = true;
    logger.warning('The connection to MongoDB was lost: reconnecting.');
    try {
      while (!_closed && !db.isConnected) {
        try {
          // What is left of the lost connection, or of an attempt that timed
          // out, which `open` would refuse to replace.
          await _closeDb();
          await db.open().timeout(timeout);
          if (!_closed) logger.info('Reconnected to MongoDB.');
        } catch (e) {
          logger.fine('Reconnecting to MongoDB failed.', e);
          await Future<void>.delayed(_interval);
        }
      }
    } finally {
      _reconnecting = false;
      // Closed while it was reconnecting.
      if (_closed) await _closeDb();
    }
  }

  Future<void> _closeDb() async {
    try {
      await db.close();
    } catch (_) {
      // The connection is lost already.
    }
  }

  /// Closes [db] for good.
  Future<void> close() async {
    _closed = true;
    _timer.cancel();
    await _closeDb();
  }
}

// MongoDB database, of `url` in the `mongo` section of the configuration. The
// MONGO_URL environment variable overrides it, as in a container, so that a
// password in it need not be kept in a file.
Future<Db> connectToMongo(Map configuration) async {
  var mongoConfig = configuration['mongo'] as Map? ?? {};
  var url =
      Platform.environment['MONGO_URL'] ??
      mongoConfig['url'] as String? ??
      'mongodb://localhost:27017/appdb';

  // `mongo_dart` has no timeout of its own, so a host that does not answer
  // would hold up the server's start for as long as the system's.
  var timeout = _timeout(configuration);

  var db = Db(url);
  try {
    await db.open().timeout(timeout);
  } catch (_) {
    try {
      await db.close();
    } catch (_) {}
    rethrow;
  }
  return db;
}

/// How long connecting may take, of `timeout_in_seconds` in the `mongo`
/// section of the configuration.
Duration _timeout(Map configuration) {
  var mongoConfig = configuration['mongo'] as Map? ?? {};
  return Duration(seconds: mongoConfig['timeout_in_seconds'] as int? ?? 30);
}
