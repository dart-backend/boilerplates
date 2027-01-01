import 'dart:async';
import 'dart:io';

import 'package:angel3_framework/angel3_framework.dart';
import 'package:belatuk_rethinkdb/belatuk_rethinkdb.dart';
import 'package:logging/logging.dart';

/// Connects to RethinkDB and registers the `Connection`, and the `RethinkDb`
/// that builds queries, in the app's container, for the services of
/// `services/services.dart`. If it cannot connect, the server still starts,
/// and the services answer `503 Service Unavailable`. A connection that is
/// lost later, as when the database restarts, is replaced by a new one: see
/// [ConnectionKeeper].
Future<void> configureServer(Angel app) async {
  try {
    var connection = await connectToRethinkDb(app.configuration);
    var keeper = ConnectionKeeper(
      connection,
      connect: () => connectToRethinkDb(app.configuration),
      logger: app.logger,
    );

    app
      ..container.registerSingleton<RethinkDb>(RethinkDb())
      ..container.registerFactory<Connection>((_) => keeper.connection)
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

/// Replaces the connection to RethinkDB when it is lost, as `belatuk_rethinkdb`
/// does not: without it, every query fails until the server is restarted.
///
/// [connection] is the current one: ask for it each time, rather than keep it.
/// A lost connection is not opened again, but replaced once the new one has
/// logged in, as a query sent during the login would make it fail. Changefeeds
/// end with their connection: listen to [reconnected] to start them again.
/// Queries fail while the database is away.
class ConnectionKeeper {
  /// Opens a new connection.
  final Future<Connection> Function() connect;
  final Logger logger;

  Connection _connection;
  late final Timer _timer;
  final _reconnected = StreamController<void>.broadcast();
  var _reconnecting = false;
  var _closed = false;

  ConnectionKeeper(
    this._connection, {
    required this.connect,
    required this.logger,
  }) {
    _timer = Timer.periodic(_interval, (_) => _check());
  }

  /// The current connection.
  Connection get connection => _connection;

  /// Tells each time the connection was replaced.
  Stream<void> get reconnected => _reconnected.stream;

  /// The time between checks, and between attempts.
  static const _interval = Duration(seconds: 1);

  Future<void> _check() async {
    if (_closed || _reconnecting || !_connection.isClosed) return;
    _reconnecting = true;
    logger.warning('The connection to RethinkDB was lost: reconnecting.');
    while (!_closed && _connection.isClosed) {
      try {
        var connection = await connect();
        if (_closed) {
          // The server was stopped in the meantime.
          connection.close();
          break;
        }
        _connection = connection;
        logger.info('Reconnected to RethinkDB.');
        _reconnected.add(null);
      } catch (e) {
        logger.fine('Reconnecting to RethinkDB failed.', e);
        await Future<void>.delayed(_interval);
      }
    }
    _reconnecting = false;
  }

  /// Closes the connection for good.
  void close() {
    _closed = true;
    _timer.cancel();
    _reconnected.close();
    _connection.close();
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
  var timeout = Duration(
    seconds: rethinkConfig['timeout_in_seconds'] as int? ?? 30,
  );

  // Made directly, not by `RethinkDb.connect`, so that it can be closed while
  // it is connecting.
  var connection = Connection(
    databaseName(configuration),
    Platform.environment['RETHINKDB_HOST'] ??
        rethinkConfig['host'] as String? ??
        'localhost',
    rethinkConfig['port'] as int? ?? 28015,
    Platform.environment['RETHINKDB_USERNAME'] ??
        rethinkConfig['username'] as String? ??
        'admin',
    Platform.environment['RETHINKDB_PASSWORD'] ??
        rethinkConfig['password'] as String? ??
        '',
    null,
  );
  var connecting = connection.connect();
  return connecting.timeout(
    timeout,
    onTimeout: () {
      // Closed, or a server that accepts connections but does not answer
      // would keep one more open at each attempt. One whose socket is not
      // open yet cannot be closed: it is when it opens.
      connection.close(false);
      var closing = Timer.periodic(timeout, (_) => connection.close(false));
      connecting
          .then((_) => connection.close(false))
          .whenComplete(closing.cancel)
          .ignore();
      throw TimeoutException('RethinkDB did not answer.', timeout);
    },
  );
}

/// The database of the application's tables, of `database_name` in the
/// `rethinkdb` section of the configuration.
String databaseName(Map configuration) {
  var rethinkConfig = configuration['rethinkdb'] as Map? ?? {};
  return rethinkConfig['database_name'] as String? ?? 'appdb';
}
