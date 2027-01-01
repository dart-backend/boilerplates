// Declare services here!
import 'dart:async';

import 'package:angel3_framework/angel3_framework.dart';
import 'package:angel3_rethinkdb/angel3_rethinkdb.dart';
import 'package:belatuk_rethinkdb/belatuk_rethinkdb.dart';

import '../config/plugins/rethinkdb.dart' show ConnectionKeeper;

/// The tables of the services, which `bin/migrate.dart up` creates, as
/// RethinkDB does not create them when they are first written to.
const tables = ['greetings'];

/// Configure our application to use *services*.
/// Services must be wired to the app via `app.use`.
///
/// They provide many benefits, such as instant REST API generation,
/// and respond to both REST and WebSockets.
///
/// Read more here:
/// * https://angel3-docs.dukefirehawk.com/guides/service-basics
/// * https://pub.dev/packages/angel3_rethinkdb
Future configureServer(Angel app) async {
  // The greetings, stored in the `greetings` table: `GET`, `POST`, `PATCH`,
  // `PUT` and `DELETE` on `/api/greetings` and `/api/greetings/:id`.
  //
  // The service also listens to the table's changefeed, so a change made by
  // anyone, in any instance of the server, fires the `afterCreated`,
  // `afterUpdated` and `afterRemoved` events of
  // `app.findHookedService('api/greetings')`, e.g. to push it to clients over
  // WebSockets with `angel3_websocket`.
  if (app.container.has<ConnectionKeeper>()) {
    var r = app.container.make<RethinkDb>();
    var keeper = app.container.make<ConnectionKeeper>();
    app.use(
      '/api/greetings',
      reconnectingService(keeper, r.table('greetings')),
    );
  } else {
    // The server could not connect to the database when it started (see
    // `config/plugins/rethinkdb.dart`).
    Never unavailable(RequestContext req, ResponseContext res) =>
        throw AngelHttpException(
          statusCode: 503,
          message: 'The database is not available.',
        );
    app
      ..all('/api/greetings', unavailable)
      ..all('/api/greetings/:id', unavailable);
  }
}

/// A `RethinkService` that goes on when the connection to the database is
/// lost and replaced, as when the database restarts. Use it for the services
/// you add, as a `RethinkService` keeps the connection it is given.
///
/// It is returned as a `RethinkService`, as `app.use` takes the type of the
/// service's events from it, and those of a changefeed are of that type.
RethinkService reconnectingService(ConnectionKeeper keeper, Table table) =>
    _ReconnectingService(keeper, table);

class _ReconnectingService extends RethinkService {
  final ConnectionKeeper keeper;
  StreamSubscription<void>? _reconnections;

  _ReconnectingService(this.keeper, Table table)
    : super(keeper.connection, table);

  /// The current connection, which every query of the service runs on.
  @override
  Connection get connection => keeper.connection;

  @override
  void onHooked(HookedService hookedService) {
    super.onHooked(hookedService);
    // The changefeed ended with the connection: listen again, once the table
    // is ready.
    _reconnections = keeper.reconnected.listen((_) async {
      try {
        await (table as Table).wait().run(connection);
        await listenToQuery(table, hookedService);
      } catch (e, st) {
        app.logger.warning('Listening to a table again failed.', e, st);
      }
    });
  }

  @override
  void close() {
    _reconnections?.cancel();
    super.close();
  }
}
