import 'dart:async';
import 'dart:io';

import 'package:angel3_framework/angel3_framework.dart';
import 'package:belatuk_rethinkdb/belatuk_rethinkdb.dart';
import 'package:logging/logging.dart';

/// Connects to RethinkDB and registers the `Connection`, and the `RethinkDb`
/// that builds queries, in the app's container, for the services of
/// `services/services.dart`. If it cannot connect, the server still starts,
/// and the services answer `503 Service Unavailable`. A connection that is
/// lost later, as when the database restarts, is opened again.
Future<void> configureServer(Angel app) async {
  try {
    var connection = await connectToRethinkDb(app.configuration);
    var keeper = ConnectionKeeper(
      connection,
      timeout: _timeout(app.configuration),
      logger: app.logger,
    );

    app
      ..container.registerSingleton<RethinkDb>(RethinkDb())
      ..container.registerSingleton<Connection>(connection)
      ..container.registerSingleton<ConnectionKeeper>(keeper)
      ..shutdownHooks.add((_) => keeper.close());
  } catch (e, st) {
    app.logger.severe(
      'Failed to connect to RethinkDB. Database disabled.',
      e,
      st,
    );
  }
}

/// Opens [connection] again whenever it is lost, as `belatuk_rethinkdb` does
/// not: without it, every query fails until the server is restarted.
///
/// The same [Connection] is opened again, so whatever holds it goes on with
/// it. Its changefeeds have ended: listen to [reconnected] to start them
/// again. Queries fail while the database is away.
class ConnectionKeeper {
  final Connection connection;

  /// How long an attempt may take.
  final Duration timeout;
  final Logger logger;

  late final Timer _timer;
  final _reconnected = StreamController<void>.broadcast();
  var _reconnecting = false;
  var _closed = false;

  ConnectionKeeper(
    this.connection, {
    required this.timeout,
    required this.logger,
  }) {
    _timer = Timer.periodic(_interval, (_) => _check());
  }

  /// Tells each time the connection was opened again.
  Stream<void> get reconnected => _reconnected.stream;

  Future<void> _check() async {
    if (_closed || _reconnecting || !connection.isClosed) return;
    _reconnecting = true;
    logger.warning('The connection to RethinkDB was lost: reconnecting.');
    try {
      while (!_closed && connection.isClosed) {
        try {
          await connection.reconnect().timeout(timeout);
          if (_closed) break;
          logger.info('Reconnected to RethinkDB.');
          _reconnected.add(null);
        } catch (e) {
          // An attempt that timed out may have left its socket open.
          connection.close();
          logger.fine('Reconnecting to RethinkDB failed.', e);
          await Future<void>.delayed(_interval);
        }
      }
    } finally {
      _reconnecting = false;
      // Closed while it was reconnecting.
      if (_closed) connection.close();
    }
  }

  /// The time between checks, and between attempts.
  static const _interval = Duration(seconds: 1);

  /// Closes [connection] for good.
  void close() {
    _closed = true;
    _timer.cancel();
    _reconnected.close();
    connection.close();
  }
}

// RethinkDB connection, of the `rethinkdb` section of the configuration. The
// RETHINKDB_HOST, RETHINKDB_USERNAME and RETHINKDB_PASSWORD environment
// variables override its `host`, `username` and `password`, as in a container,
// so they need not be kept in a file.
Future<Connection> connectToRethinkDb(Map configuration) async {
  var rethinkConfig = configuration['rethinkdb'] as Map? ?? {};

  // `belatuk_rethinkdb` has no timeout of its own, so a host that does not
  // answer would hold up the server's start for as long as the system's.
  var timeout = _timeout(configuration);

  return RethinkDb()
      .connect(
        db: databaseName(configuration),
        host:
            Platform.environment['RETHINKDB_HOST'] ??
            rethinkConfig['host'] as String? ??
            'localhost',
        port: rethinkConfig['port'] as int? ?? 28015,
        user:
            Platform.environment['RETHINKDB_USERNAME'] ??
            rethinkConfig['username'] as String? ??
            'admin',
        password:
            Platform.environment['RETHINKDB_PASSWORD'] ??
            rethinkConfig['password'] as String? ??
            '',
      )
      .timeout(timeout);
}

/// How long connecting may take, of `timeout_in_seconds` in the `rethinkdb`
/// section of the configuration.
Duration _timeout(Map configuration) {
  var rethinkConfig = configuration['rethinkdb'] as Map? ?? {};
  return Duration(seconds: rethinkConfig['timeout_in_seconds'] as int? ?? 30);
}

/// The database of the application's tables, of `database_name` in the
/// `rethinkdb` section of the configuration.
String databaseName(Map configuration) {
  var rethinkConfig = configuration['rethinkdb'] as Map? ?? {};
  return rethinkConfig['database_name'] as String? ?? 'appdb';
}
