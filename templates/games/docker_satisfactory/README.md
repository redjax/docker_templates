# Dockerized Satisfactory server <!-- omit in toc -->

Selfhost a Satisfactory game server. This stack includes optional [layers](./overlays/), which you can optionall add to your `docker compose` command with `-f overlays/<layer-name>.yml`. Add SFTP for mod management with [`-f overlays/sftp.yml`](./overlays/sftp.yml) or automated backups with [`-f overlays/backup.yml`](./overlays/backup.yml).

## Setup

- Copy the [example `.env` file](./.env.example) to `.env`
- Edit the `.env` file
  - Some values you might want to change:
    - `TZ`: For backup container cron schedules
    - `RAM_LIMIT`, `RAM_RESERVATION`, and `CPU_COUNT`: Set limits on the Satisfactory game server
    - `SERVER_NAME`: Give your server a name
    - `SERVER_PASSWORD`: Require players to enter a password to join
    - `SERVER_ADMIN_PASSWORD`: Used to claim the server. You should change this after claiming
    - `CONFIG_DIR`: If you want to store the files on your filesystem directly instead of in a Docker volume, set a path i.e. `/opt/satisfactory/config`
    - `OFFEN_BACKUP_CRON`: Set a cron schedule for your backups
    - `OFFEN_BACKUP_DIR`: Store your backups in a directory on your host, i.e. `/opt/satisfactory/backups`
- Run the stack with `docker compose up -d`
- If you want to add layers, use:
  - `docker compose -f compose.yml -f overlays/<layer-name>.yml up -d`
  - You can pass multiple layers with `-f`, i.e. `-f overlays/backup.yml -f overlays/sftp.yml`

## Links

- [Github link](https://github.com/robtme/satisfactory-server)
