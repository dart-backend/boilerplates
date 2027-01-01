import 'dart:async';
import 'dart:io';

import 'package:angel3_framework/angel3_framework.dart';
import 'package:angel3_test/angel3_test.dart';
import 'package:file/local.dart';
import 'package:starter_app/src/config/config.dart' as config;
import 'package:starter_app/starter_app.dart';
import 'package:starter_app/src/config/plugins/rethinkdb.dart'
    show connectToRethinkDb;
import 'package:starter_app/src/services/services.dart' as services;
import 'package:test/test.dart';

// Angel3 also includes facilities to make testing easier.
//
// `package:angel3_test` ships a client that can test
// both plain HTTP and WebSockets.
// Tests do not require your server to actually be mounted on a port,
// so they will run faster than they would in other frameworks, where you
// would have to first bind a socket, and then account for network latency.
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

  test('without a database, the services are 503', () async {
    // An application that could not connect to the database, so that no
    // `ConnectionKeeper` is registered.
    var app = Angel();
    await app.configure(services.configureServer);
    var rethinkdb = await connectTo(app);

    for (var path in ['/api/greetings', '/api/greetings/1']) {
      var response = await rethinkdb.get(Uri.parse(path));
      expect(response, hasStatus(503), reason: path);
      expect(response.body, contains('The database is not available.'));
    }
    await rethinkdb.close();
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

  test('an attempt that the server does not answer leaves no socket', () async {
    // On every address, as RETHINKDB_HOST may name another than 127.0.0.1.
    var silent = await ServerSocket.bind(InternetAddress.anyIPv4, 0);
    addTearDown(silent.close);
    var closed = Completer<void>();
    silent.listen((socket) {
      socket.listen(
        (_) {},
        onDone: closed.complete,
        onError: (Object _) => closed.complete(),
      );
    });
    await expectLater(
      connectToRethinkDb({
        'rethinkdb': {
          'host': '127.0.0.1',
          'port': silent.port,
          'timeout_in_seconds': 1,
        },
      }),
      throwsA(isA<TimeoutException>()),
    );
    await closed.future.timeout(const Duration(seconds: 3));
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
