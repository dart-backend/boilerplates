import 'dart:async';

import 'package:angel3_orm/angel3_orm.dart';
import 'package:angel3_orm_mysql/angel3_orm_mysql.dart';
import 'package:logging/logging.dart';
import 'package:mysql_dart/mysql_dart.dart';

/// A `MariaDbExecutor` that opens a new connection when its own was lost, as
/// when the database restarts, or closes a connection that was idle for longer
/// than its `wait_timeout` (8 hours by default).
///
/// The connection is checked before each query and transaction. One that is
/// running when the connection is lost fails, and is not run again, as the
/// database may have run it already.
class ReconnectingExecutor extends QueryExecutor {
  /// Opens a new connection.
  final Future<MySQLConnection> Function() connect;
  final Logger logger;

  MariaDbExecutor _executor;
  Future<MariaDbExecutor>? _reconnecting;
  bool _closed = false;

  ReconnectingExecutor(
    MySQLConnection connection, {
    required this.connect,
    required this.logger,
  }) : _executor = MariaDbExecutor(connection, logger: logger);

  @override
  Dialect get dialect => _executor.dialect;

  @override
  QueryError? classifyError(Object error) => _executor.classifyError(error);

  @override
  Future<List<List>> query(
    String tableName,
    String query,
    Map<String, dynamic> substitutionValues, {
    String returningQuery = '',
    String resultQuery = '',
    List<String> returningFields = const [],
  }) async {
    var executor = await _connected();
    return executor.query(
      tableName,
      query,
      substitutionValues,
      returningQuery: returningQuery,
      resultQuery: resultQuery,
      returningFields: returningFields,
    );
  }

  @override
  Future<T> transaction<T>(FutureOr<T> Function(QueryExecutor) f) async {
    var executor = await _connected();
    return executor.transaction(f);
  }

  /// The executor, of a new connection if the last one was lost. Queries that
  /// need a new one at the same time share it.
  Future<MariaDbExecutor> _connected() async {
    if (_closed || _executor.rawConnection.connected) return _executor;
    return await (_reconnecting ??= _reconnect());
  }

  Future<MariaDbExecutor> _reconnect() async {
    try {
      logger.warning('The connection to MySQL was lost: reconnecting.');
      var connection = await connect();
      if (_closed) {
        // The server was stopped in the meantime.
        await connection.close();
        throw StateError('The executor is closed.');
      }
      return _executor = MariaDbExecutor(connection, logger: logger);
    } finally {
      _reconnecting = null;
    }
  }

  /// Closes the connection, once the queries still running have completed.
  Future<void> close() async {
    _closed = true;
    if (_executor.rawConnection.connected) await _executor.close();
  }
}
