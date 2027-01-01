// Configuration for this StarterApp instance.

import 'dart:io' show Platform;

import 'package:angel3_configuration/angel3_configuration.dart';
import 'package:angel3_framework/angel3_framework.dart';
import 'package:angel3_jael/angel3_jael.dart';
import 'package:dotenv/dotenv.dart';
import 'package:file/file.dart';

import 'plugins/plugins.dart' as plugins;

/// The environment whose file in `config/` is loaded, as `production.yaml`:
/// `ANGEL_ENV`, which can be set in the environment or in `config/.env`, or
/// [byDefault] when it is in neither.
///
/// The programs in `bin/` all use it, so that they load the same settings.
String environmentName(FileSystem fileSystem, String byDefault) {
  // [byDefault] is made from the environment, so it is that `ANGEL_ENV`.
  if ((Platform.environment['ANGEL_ENV'] ?? '').isNotEmpty) return byDefault;
  var file = fileSystem.directory('config').childFile('.env');
  if (!file.existsSync()) return byDefault;
  var name = (DotEnv(quiet: true)..load([file.path]))['ANGEL_ENV'] ?? '';
  return name.isEmpty ? byDefault : name;
}

/// This is a perfect place to include configuration and load plug-ins.
AngelConfigurer configureServer(FileSystem fileSystem) {
  return (Angel app) async {
    // Load configuration from the `config/` directory: `default.yaml`, then the
    // file of the environment that the app runs in, as `production.yaml`.
    await app.configure(
      configuration(
        fileSystem,
        overrideEnvironmentName: environmentName(
          fileSystem,
          app.environment.value,
        ),
      ),
    );

    // Configure our application to render Jael templates from the `views/` directory.
    await app.configure(jael(fileSystem.directory('views')));

    // Apply another plug-ins, i.e. ones that *you* have written.
    //
    // Typically, the plugins in `lib/src/config/plugins/plugins.dart` are plug-ins
    // that add functionality specific to your application.
    //
    // If you write a plug-in that you plan to use again, or are
    // using one created by the community, include it in
    // `lib/src/config/config.dart`.
    await plugins.configureServer(app);
  };
}
