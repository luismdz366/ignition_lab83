# Ignition lab deployment on Ubuntu

This lab deploys two Ignition gateways (Core and Edge), a Mosquitto MQTT broker,
and Microsoft SQL Server using Docker Compose.

![Architecture diagram](./resources/img/structure.png)

## 1. Prerequisites

- An Ubuntu host with Docker Engine and the Docker Compose plugin. Follow
  [Docker's Ubuntu installation guide](https://docs.docker.com/engine/install/ubuntu/)
  and start the Docker service.
- An Intel or AMD x86-64 host for the
  [SQL Server container](https://learn.microsoft.com/en-us/sql/linux/sql-server-linux-docker-container-deployment?view=sql-server-ver16).
  SQL Server requires at least 2 GB of RAM; allow additional memory for both
  Ignition gateways and the host.
- A local copy of this project. Open a terminal in the project root.

The commands below use `sudo` for Docker access. Verify the installation:

```sh
sudo systemctl enable --now docker
sudo docker version
sudo docker compose version
```

The root `.dockerignore` applies to root build contexts. Each service also has
its own `.dockerignore` for its Compose build context.

## 2. Configure environment files

Compose references all four environment files, even when starting a single
service. Copy the templates without overwriting existing configuration:

```sh
cp -n ignition/core_main/.env.example ignition/core_main/.env
cp -n ignition/edge_node01/.env.example ignition/edge_node01/.env
cp -n mosquitto/secret.env.example secret.env
cp -n mssql/.env.example mssql/.env
chmod 600 ignition/core_main/.env ignition/edge_node01/.env secret.env mssql/.env
```

Edit the files before starting:

- In `secret.env`, set two different MQTT usernames and strong passwords.
- In `mssql/.env`, set `MSSQL_SA_PASSWORD` to a unique password of 8-128
  characters containing at least three of these four categories: uppercase
  letters, lowercase letters, digits, and symbols. The template selects
  Developer edition, which is intended for development and testing.
- Review the Ignition and SQL Server license agreements and the acceptance
  settings in the environment files. Core uses the standard Ignition edition;
  Edge uses the edge edition.

Keep these files private and do not commit them. In Compose environment files,
single-quote values containing `$` to prevent variable interpolation.

## 3. Prepare bind mounts

The Mosquitto container runs as UID/GID 1883 and needs write access to its
configuration, data, and log directories. For a new installation:

```sh
sudo chown 1883:1883 mosquitto/config mosquitto/data mosquitto/log
```

Existing password, persistence, and log files must also be writable by that
user. Check their ownership and permissions before reusing them.

Prepare the Ignition mounts while the corresponding gateways are stopped:

```sh
sudo bash ignition/core_main/scripts/prepare-ignition-mounts.sh gateway_core
sudo bash ignition/core_main/scripts/prepare-ignition-mounts.sh gateway_edge01
```

The script adjusts and checks permissions on the selected gateway's mounted
configuration and project directories.

## 4. Deploy and check

```sh
sudo docker compose config --quiet
sudo docker compose up -d --build
sudo docker compose ps
sudo docker compose logs -f mosquitto
```

Press Ctrl+C to stop following logs. Use `sudo docker compose logs -f` followed
by a service name to inspect another service.

| Service              | Address on the Ubuntu host                        | Address on the Compose network               |
| -------------------- | ------------------------------------------------- | -------------------------------------------- |
| Ignition Core        | `http://localhost:6088`, `https://localhost:6043` | `gateway-core:8088`, `gateway-core:8043`     |
| Ignition Edge        | `http://localhost:7088`, `https://localhost:7043` | `gateway_edge01:8088`, `gateway_edge01:8043` |
| MQTT                 | `localhost:1883`                                  | `mosquitto:1883`                             |
| MQTT over WebSockets | `ws://localhost:9001`                             | `mosquitto:9001`                             |
| SQL Server           | `localhost:1433`                                  | `mssql:1433`                                 |

`gateway-core` is a network alias; the Compose service remains named
`gateway_core`. Recreate that service to apply the alias to an existing deployment:

```sh
sudo docker compose up -d --no-deps --force-recreate gateway_core
```

For remote access, replace `localhost` with the Ubuntu host's address. The
published ports are exposed on host interfaces; restrict network access
appropriately. MQTT and WebSockets do not use TLS in this configuration and
should only be used on a trusted network until TLS is configured.

## 5. Verify MQTT

Both MQTT listeners require one of the accounts in `secret.env`. Run the
subscriber in one terminal:

```sh
sudo docker compose exec mosquitto sh -c 'mosquitto_sub -h localhost -u "$MQTT_USER" -P "$MQTT_PASS" -t lab/test -C 1'
```

From another terminal in the project root, publish a message:

```sh
sudo docker compose exec mosquitto sh -c 'mosquitto_pub -h localhost -u "$MQTT_USER" -P "$MQTT_PASS" -t lab/test -m hello'
```

The subscriber should print `hello`. To verify WebSockets, use a
WebSocket-capable MQTT client with `ws://localhost:9001` and the same
credentials.

## Troubleshoot SQL Server setup

If the logs report `Password validation failed`, edit `mssql/.env` and set
`MSSQL_SA_PASSWORD` to a password meeting the policy above. For example, open
the file with `nano mssql/.env`; do not enter the password in a shell command.
Single-quote the value if it contains `$`, then save the file.

Recreate the service so Compose reads the updated file, and check its logs:

```sh
sudo docker compose up -d --no-deps --force-recreate mssql
sudo docker compose logs -f mssql
```

Look for `SQL Server is now ready for client connections`. The named volume is
preserved. If setup still fails, inspect the new logs before taking further
action. An existing initialized volume uses its stored SA password rather than
the new environment value; do not delete the volume to reset it unless its data
is disposable or has been backed up.

## Operations and persistence

- To restart Mosquitto after changing credentials, run
  `sudo docker compose up -d --force-recreate mosquitto`. The broker updates
  the two configured accounts in `mosquitto/config/passwd` on startup.
- Changing a username does not remove the old account. To revoke old accounts,
  stop the broker with `sudo docker compose stop mosquitto`, remove
  `mosquitto/config/passwd` with `sudo rm -- mosquitto/config/passwd`, and
  start the broker again. This recreates the file with only the two configured
  accounts.
- Mosquitto data and logs persist in `mosquitto/data` and `mosquitto/log`.
  Ignition configuration and projects persist in their respective bind mounts.
- SQL Server data persists in the `mssql-data` named volume. Changing
  `MSSQL_SA_PASSWORD` after initialization does not change the existing SA
  password in the database.
- Stop the stack with `sudo docker compose down`. This keeps bind-mounted files
  and the SQL Server volume. **Do not add `-v` unless you intend to delete the
  named volume and its database data.**

## Ignition Gateway Network Config

To allos the connection need to be dsiabled the ``Require Two Way Auth`` in both servers