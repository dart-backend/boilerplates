import 'package:angel3_configuration/angel3_configuration.dart';
import 'package:angel3_migration_runner/angel3_migration_runner.dart';
import 'package:angel3_migration_runner/mysql.dart';
import 'package:angel3_production/angel3_production.dart' show Runner;
import 'package:file/local.dart';
import 'package:logging/logging.dart';
import 'package:starter_app/models.dart';
import 'package:starter_app/src/config/config.dart' show environmentName;
import 'package:starter_app/src/config/plugins/orm.dart';

void main(List<String> args) async {
  // Enable the logging
  Logger.root.level = Level.INFO;
  Logger.root.onRecord.listen((rec) {
    print('${rec.time}: ${rec.level.name}: ${rec.loggerName}: ${rec.message}');

    if (rec.error != null) {
      print(rec.error);
      print(rec.stackTrace);
    }
  });

  var fs = LocalFileSystem();
  // The settings of production, as in `bin/prod.dart`, unless `ANGEL_ENV` names
  // another environment.
  var configuration = await loadStandaloneConfiguration(
    fs,
    overrideEnvironmentName: environmentName(fs, Runner.environment.value),
  );

  // MySQL database
  var connection = await connectToMySQL(configuration);
  var migrationRunner = MySqlMigrationRunner(
    connection,
    migrations: [GreetingMigration()],
  );

  await runMigrations(migrationRunner, args);
}
