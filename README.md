# TACACS+ GUI

Manage TACACS+ users, groups, access lists and command policies for routers and
switches. The web interface generates and validates the server configuration.
Docker Compose runs the Flask backend, MySQL, cron and `tac_plus` in one container.

The image builds the [classic TACACS+ daemon](https://github.com/tacplus-ng/event-driven-servers/tree/f69cfa5942f767e30073c11ca5fcbd59e68e54db/tac_plus)
with `./configure tac_plus`, `make` and `make install`. The build checks that
`/usr/local/sbin/tac_plus` and `/etc/init.d/tac_plus` are executable and
rejects an installation containing `tac_plus-ng`.

## Deploy on macOS or Ubuntu

Start Docker Desktop on macOS or Docker Engine with the Compose plugin on
Ubuntu. From the repository root, run these commands with a user that can
access Docker.

```sh
docker compose up --build -d --wait
docker compose ps
docker compose exec tacacsgui cat /var/lib/mysql/.gui-admin-password
```

Docker runs `deployment/deploy.sh --container` inside the container on each
start. It initializes an empty database once and reuses it on later starts.
It also creates `access`, `accounting` and `authentication` under
`/var/log/tac_plus` on the persistent log volume. The daemon starts once
there is a deployed configuration.

Open [the GUI](http://127.0.0.1:8080/) and sign in as `admin` with the generated
password. Set the shared key under **System** before creating a configuration.
Choose **Build and verify**, then **Deploy**. The scheduler can also deploy
the first configuration automatically. Allow up to a minute for cron to apply
a staged file, then check the daemon.

```sh
docker compose exec tacacsgui /etc/init.d/tac_plus status
```

Both TCP ports default to loopback. To accept connections from switches,
put `TACACS_BIND=192.0.2.10:49` in a local `.env` file, replacing the example
address with your host's management IP. Keep the server port at 49 in the GUI.
To change the web port, set `TACACSGUI_BIND=127.0.0.1:8081`. Rerun the
deployment command to apply changes. MySQL uses a private Unix socket.

Use `docker compose logs -f` for diagnostics and `docker compose down` to stop.
Named volumes preserve the database, session key, live configuration and logs
across rebuilds. Adding `-v` to `down` deletes those volumes.
