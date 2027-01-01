# Running with Podman

[`compose.yaml`](compose.yaml) runs this project and its database in containers, in production mode on port 3000:

* `db`: RethinkDB 2.4, with its data in the `db-data` volume.
* `migrate`: builds the project's `Containerfile` (native executables in a `scratch` image), runs `bin/migrate up` once the database is ready to create the database and its tables, and exits.
* `app`: the server, of the same image, once the tables exist. It serves both its pages and the files of `web/`, which are built into the image.

## Requirements

* [Podman](https://podman.io/) 4 or later
* [`podman-compose`](https://github.com/containers/podman-compose), or Docker Compose with the Podman socket enabled (`systemctl --user enable --now podman.socket`)

## Usage

From the project's root, set the password of the database in a `.env` file, once. Every `podman-compose` command below needs it, and git ignores the file:

```bash
grep -qs '^DB_PASSWORD=' contrib/deployment/.env ||
  (umask 077; echo "DB_PASSWORD=$(openssl rand -hex 24)" >> contrib/deployment/.env)
```

Then:

```bash
# Build the image, and start the database, the migrations and the server
podman-compose -f contrib/deployment/compose.yaml up --build -d

# Follow the server's logs
podman-compose -f contrib/deployment/compose.yaml logs -f app

# Stop and remove the containers, keeping the database's data
podman-compose -f contrib/deployment/compose.yaml down

# ... and also delete the data
podman-compose -f contrib/deployment/compose.yaml down -v
```

Then open <http://localhost:3000>, the REST API at <http://localhost:3000/api/greetings>, or the WebSockets at `ws://localhost:3000/ws`.

`podman compose` (with a space) works too, but it runs whichever compose provider is installed. If that is Docker Compose, it fails with "failed to connect to the docker API" until the Podman socket is enabled.

## Configuration

Set these in the environment, or in a `.env` file in this folder:

| Variable | Default | |
| --- | --- | --- |
| `DB_PASSWORD` | None: required | The password of RethinkDB's `admin` user |
| `APP_PORT` | `3000` | The host port of the server |

`db` sets the password on its first start only. To change it afterwards, delete the data with `down -v`, or change it in the database. Data made when the password had a default, `App1970#`, still has that password: set it as `DB_PASSWORD='App1970#'` to go on with the data, then change it in both.

The server and the migrations read the `rethinkdb` section of `config/`, except for its `host`, `username` and `password`, which `compose.yaml` overrides with the `RETHINKDB_HOST`, `RETHINKDB_USERNAME` and `RETHINKDB_PASSWORD` environment variables. In a container, `localhost` is the container itself, so `RETHINKDB_HOST` is `db`.

RethinkDB's web UI is not published. It asks for no password, and can read and change everything. To open it at <http://localhost:8080>, in development only, uncomment `ports` of `db` in `compose.yaml`.

## Notes

* **Secrets**: the image includes `config/`, so its `jwt_secret` values. `angel3 init` generates them for a new project; keep `config/production.yaml` out of public repositories, or replace its secret before deploying. Keep the `.env` file out of the repository, as `.gitignore` does.
* **Static files**: the files of `web/` are built into the image, so rebuild it (`up --build`) after changing them. In production, browsers cache them for an hour, and then check them with an ETag. At higher traffic, a reverse proxy such as NGINX can serve them instead.
* **Network**: the server is published on `127.0.0.1` only, and the database not at all. Change `ports` of `app` in `compose.yaml` to `"3000:3000"` to expose the server on every interface.
* **Hardening**: `app` and `migrate` run with a read-only root filesystem, no Linux capabilities and `no-new-privileges`.
