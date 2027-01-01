# Change Log

## 1.2.1

### New in 1.2.1

* Every template depends on `angel3_framework` 10.7 and `angel3_static` 10.1.2, which fix several security issues of requests and static files. The Kelicap template also depends on `angel3_proxy` 10.2.

### Fixes in 1.2.1

* **Security:** The `compose.yaml` of the PostgreSQL, MySQL, GraphQL, MongoDB and RethinkDB templates has no default password for the database: set `DB_PASSWORD`, or `podman-compose` stops with an error. A database made with the former default, `App1970#` (`App1970` for MongoDB), keeps it until it is changed in the database. These templates now have a `.gitignore`, which keeps the `.env` file with the password out of the repository.
* **PostgreSQL, GraphQL and MongoDB:** In `compose.yaml`, the migrations and the server wait until a new database is ready. They could start while it was still creating its user, and the MongoDB template then answered `503` until it was restarted.
* `ANGEL_ENV` can be set in `config/.env` again, for the programs in `bin/` of every template. The servers ignored it there since 1.2.0.
* **PostgreSQL, MySQL, GraphQL and RethinkDB:** `bin/migrate.dart` uses `config/production.yaml` when `ANGEL_ENV` is not set, as the production server does, where it used `config/development.yaml`. Run it with `ANGEL_ENV=development` if that file has other settings for the database.
* **MySQL, MongoDB and RethinkDB:** The server reconnects to the database when the connection is lost, as when the database restarts or, in MySQL, when the connection was idle for longer than `wait_timeout` (8 hours by default). Every request failed until the server was restarted.

## 1.2.0

### Breaking changes in 1.2.0

* **Breaking:** The PostgreSQL and GraphQL templates require PostgreSQL 16 or later, as `angel3_orm_postgres` does. It was 14.

### New in 1.2.0

* Every template requires Dart 3.14 or later.
* Every template depends on the latest versions of its packages. The GraphQL template moves to version 9 of the GraphQL packages, and the Kelicap template to Kelicap 2.1.

### Fixes in 1.2.0

* **PostgreSQL, MySQL and GraphQL:** The `Containerfile` builds again. It compiles with `dart build cli`, as `dart compile exe` does not support the SQLite library that `angel3_migration_runner` now depends on. The server in the image is `/app/bin/prod`, which was `/app/bin/server`.
* The production server of every template uses `config/production.yaml` when `ANGEL_ENV` is not set. It ran in production mode, but with the settings of `config/development.yaml`.

## 1.1.0

### New in 1.1.0

* The `basic_kelicap` template: an Angel3 API with a Kelicap web client, which calls it with `angel3_client` and shares its model classes. Its client depends on Kelicap 1.1.4.
* The development and production servers of every template listen on the `host` and `port` of `config/`, which can be read from the environment (`port: $PORT`). The production server's `-a` and `-p` override them, as the `Containerfile`s do, so containers still listen on `0.0.0.0:3000`.

### Fixes in 1.1.0

* **Kelicap:** The greetings form keeps what the user typed while a greeting was being added, and the text of a greeting that could not be added.
* **Kelicap:** Submitting the greetings form again while a greeting is being added no longer adds it twice: the Add button is disabled until the server answers.
* **Kelicap:** The greetings page says "The server could not be reached." only when the request did not reach it. A reply it cannot read shows the server's error, and an error of the app shows "Something went wrong." and is reported in the browser's console.
* **Kelicap:** The README links to the [Kelicap documentation](https://dukefirehawk.gitbook.io/kelicap-docs) site, where it linked to its GitHub repository

## 1.0.0

* Initial version
