import 'dart:io';

import 'package:angel3_framework/angel3_framework.dart';
import 'package:angel3_test/angel3_test.dart';
import 'package:file/local.dart';
import 'package:graphql_schema2/graphql_schema2.dart';
import 'package:graphql_server2/graphql_server2.dart';
import 'package:starter_app/src/config/config.dart' as config;
import 'package:starter_app/starter_app.dart';
import 'package:starter_app/src/routes/graphql/schema.dart' show createSchema;
import 'package:test/test.dart';

// Angel also includes facilities to make testing easier.
//
// `package:angel_test` ships a client that can test
// both plain HTTP and WebSockets.
//
// Tests do not require your server to actually be mounted on a port,
// so they will run faster than they would in other frameworks, where you
// would have to first bind a socket, and then account for network latency.
//
// See the documentation here:
// https://github.com/angel-dart/test
//
// If you are unfamiliar with Dart's advanced testing library, you can read up
// here:
// https://github.com/dart-lang/test

void main() async {
  late TestClient client;

  setUp(() async {
    var app = Angel();
    await app.configure(configureServer);

    client = await connectTo(app);
  });

  tearDown(() async {
    await client.close();
  });

  test('index returns 200', () async {
    // Request a resource at the given path.
    var response = await client.get(Uri.parse('/'));

    // Expect a 200 response.
    expect(response, hasStatus(200));
  });

  test('without a database, a query is an error that says so', () async {
    // An application without the ORM's executor, as when the server could
    // not connect to the database.
    var graphQL = GraphQL(createSchema(Angel()));
    expect(
      graphQL.parseAndExecute('{ todos { id } }'),
      throwsA(
        isA<GraphQLException>().having(
          (e) => e.errors.single.message,
          'message',
          'The database is not available.',
        ),
      ),
    );
  });

  test('the configuration is that of the environment of the app', () async {
    // `debug` is false in `config/production.yaml`, and true in
    // `config/development.yaml`.
    for (var (environment, debug) in [
      ('production', false),
      ('development', true),
    ]) {
      var app = Angel(environment: AngelEnvironment(environment));
      await app.configure(config.configureServer(const LocalFileSystem()));
      expect(app.configuration['debug'], debug, reason: environment);
      await app.close();
    }
  });

  test('ANGEL_ENV can be set in config/.env', () {
    var previous = Directory.current;
    var project = Directory.systemTemp.createTempSync('starter_app');
    Directory('${project.path}/config').createSync();
    Directory.current = project;
    addTearDown(() {
      Directory.current = previous;
      project.deleteSync(recursive: true);
    });

    const fs = LocalFileSystem();
    expect(config.environmentName(fs, 'production'), 'production');
    File('config/.env').writeAsStringSync('ANGEL_ENV=staging\n');
    expect(config.environmentName(fs, 'production'), 'staging');
  }, skip: Platform.environment.containsKey('ANGEL_ENV') ? 'It is set.' : null);
}
