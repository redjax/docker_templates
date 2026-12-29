# OpenBao <!-- omit in toc -->

[OpenBao](https://openbao.org) is an open-source fork of Hashicorp Vault.

## Table of Contents <!-- omit in toc -->

- [Setup Steps](#setup-steps)
  - [Create non-root admin user](#create-non-root-admin-user)
  - [Machine access (AppRole)](#machine-access-approle)
- [Configure Auto-Unseal](#configure-auto-unseal)
  - [Before You Start](#before-you-start)
  - [Create the Key](#create-the-key)
  - [Create Backup of Key](#create-backup-of-key)
  - [Give the Container Access to the Key](#give-the-container-access-to-the-key)
  - [Enable Secrets Directory Mount \& Edit bao.hcl](#enable-secrets-directory-mount--edit-baohcl)
  - [Restart and Migrate](#restart-and-migrate)
  - [Verify](#verify)
  - [Auto-Unseal Notes](#auto-unseal-notes)
- [Backups](#backups)
- [Offen Backups](#offen-backups)
  - [Overview](#overview)
  - [Configure](#configure)
  - [Run a Backup](#run-a-backup)
  - [Restore from an Offsite Archive](#restore-from-an-offsite-archive)
- [Key/Token Rotation](#keytoken-rotation)
  - [Rotate unseal keys](#rotate-unseal-keys)
  - [Rotate admin token](#rotate-admin-token)
  - [Rotate root token](#rotate-root-token)
  - [Rotation Checklist](#rotation-checklist)
- [Upgrading and downgrading OpenBao](#upgrading-and-downgrading-openbao)
  - [Upgrade](#upgrade)
  - [Rollback or downgrade](#rollback-or-downgrade)
    - [Option A: restore the data folder copy](#option-a-restore-the-data-folder-copy)
    - [Option B: restore the snapshot into a fresh instance](#option-b-restore-the-snapshot-into-a-fresh-instance)
  - [Before every change](#before-every-change)
- [Fix Data Directory Permission Error](#fix-data-directory-permission-error)
- [Notes](#notes)
- [Links](#links)

## Setup Steps

- Copy the [example `.env` file](./.env.example) to `.env`. Set `OPENBAO_VERSION` to a pinned release tag (required), plus any other overrides.
- Create the bind-mounted directories and make the ones the container writes to accessible by its user (UID 100 in the official image):

  ```shell
  mkdir -p data logs backups
  sudo chown 100 data logs backups
  ```

- Run `docker compose up -d`

> [!NOTE]
> You can use the [`bootstrap.sh` script](./scripts/bootstrap.sh) to run through the steps on a new host instead of having to run each step by hand.
> If you use the bootstrap script, you should not need to complete the steps below again.

- Initialize OpenBao operator:

  ```shell
  ./scripts/init.sh
  ## or manually:
  docker compose exec -it openbao bao operator init -key-shares=5 -key-threshold=3
  ```

  - You will see 5 unseal keys and a root token. They are shown only once.
  - **IMPORTANT**: Save each key in a different location (password manager, printed copy, second device or trusted person).
    - If you lose access to 3 of the 5 keys, you will be locked out of your vault permanently, and backups can't help.

After initializing OpenBao, you can use the following steps to unseal the vault.

> [!NOTE]
> You will need to do this each time you restart the container unless you enable auto-unseal.

- Unseal the vault. The script reads the threshold from `bao status` and prompts for that many keys:

  ```shell
  ./scripts/unseal-and-login.sh
  ## or manually, 3 times, with a different key each time:
  docker compose exec -it openbao bao operator unseal
  ```

- Log into the vault (use `./scripts/unseal-and-login.sh --login` to do both steps at once):

  ```shell
  docker compose exec -it openbao bao login
  ```

> [!NOTE]
> `bao login` stores the token inside the container. It disappears if the container is recreated.

Now that the vault is unsealed, you should be able to access the web UI. The compose file publishes the port on `127.0.0.1` by default. To reach it from other machines, either put a TLS reverse proxy in front, or set `OPENBAO_PORT=0.0.0.0:8200` in `.env` for LAN-only testing. Then browse to `http(s)://ip-or-fqdn:8200`.

Enable the KV v2 mount and an audit log. Do both once, right after the first login:

```shell
## The secret/ mount does not exist by default; enable it first
docker compose exec -it openbao bao secrets enable -path=secret kv-v2

## Audit log (written to ./logs/audit.log on the host)
docker compose exec -it openbao bao audit enable file file_path=/openbao/logs/audit.log
```

You can then store secrets from the CLI:

```shell
docker compose exec -it openbao bao kv put secret/hello value="Hello World"
docker compose exec -it openbao bao kv get secret/hello
```

### Create non-root admin user

The root token should *rarely* be used (basically only in emergencies). You should create a non-root admin user for management tasks, and per-app/script tokens.

First, create a [`superuser.hcl` policy](./config/policies/superuser.hcl):

```hcl
path "*" {
  capabilities = ["create", "read", "update", "delete", "list", "sudo"]
}
```

Load the policies (this installs everything in `config/policies/` except files with `example` in the name; it needs `BAO_TOKEN` set to your current token):

```shell
export BAO_TOKEN=
./scripts/install-policies.sh -f

## or just the superuser policy:
docker compose exec -it openbao bao policy write superuser /etc/openbao/policies/superuser.hcl
```

Create a new token using the policy:

```shell
docker compose exec -it openbao bao token create -policy=superuser -orphan
```

Log in with the new token, and stop using the root token for login via CLI or the web UI:

```shell
docker compose exec -it openbao bao login
```

Once you've confirmed the admin token works, revoke the initial root token. Generate a replacement only when you need one (see [Rotate root token](#rotate-root-token)).

```shell
## While logged in as root:
docker compose exec -it openbao bao token revoke -self
```

> [!NOTE]
> Tokens expire. Check the admin token's lifetime with `bao token lookup` and replace or renew it before then. For daily human logins, switch to OIDC with authentik.

### Machine access (AppRole)

Each app, cron job or compose service gets its own AppRole and policy:

```shell
export BAO_TOKEN=<YOUR TOKEN>
## writes .approle/app1/{role_id,secret_id}
./scripts/approle-create.sh app1
./scripts/bao-run.sh -d .approle/app1 app1/prod -- ./myscript.sh
```

## Configure Auto-Unseal

> [!WARNING]
> This step is optional, and not generally recommended in a production environment. Anyone who has access to both the data volume and the key file can unseal the vault.

By default OpenBao starts sealed and needs three of your five unseal keys after every restart. Static auto-unseal lets it unseal itself from a key file on the host. It is optional and off by default.

### Before You Start

- Ensure the vault is initialized and unsealed, and you have your unseal keys (3 of 5 needed).
- Take a backup first:
  - `BAO_TOKEN=<token> ./scripts/backup.sh`

### Create the Key

```shell
./scripts/unseal-key-create.sh
```

This writes a 32-byte key to `./secrets/unseal-<id>.key`, adds `secrets/` to `.gitignore`, and prints the key as text plus the config block to use.

### Create Backup of Key

Store the printed base64 text in your password manager or on an offline drive. Keep it separate from the encrypted backups. If this key is lost, the vault
cannot be opened; Recovery keys do not replace it.

### Give the Container Access to the Key

The container runs as an unprivileged user and cannot read a key owned by you.

```shell
docker compose run --rm --no-deps --entrypoint id openbao   # note the uid and gid
sudo chown -R <uid>:<gid> secrets
```

Leave the modes alone (directory `700`, key `600`). After this, reading the key on the host needs `sudo`.

### Enable Secrets Directory Mount & Edit bao.hcl

In `.env`:

```env
OPENBAO_SECRETS_DIR=./secrets
```

Add the block printed by the script to the config file in use (whichever `OPENBAO_CONFIG_FILE` selects):

```hcl
seal "static" {
  current_key_id = "<id>"
  current_key    = "file:///openbao/secrets/unseal-<id>.key"
}
```

To keep auto-unseal switchable, put this block in a separate file such as `config/bao-autounseal.hcl` and choose it with `OPENBAO_CONFIG_FILE`.

### Restart and Migrate

```shell
docker compose up -d --force-recreate
## Run this 3 times, use a separate unseal key each time
docker compose exec -it openbao bao operator unseal -migrate
```

The logs will say it is entering seal migration mode. Run the unseal command three times with three different unseal keys until `bao status` shows
`Sealed false` and `Seal Type static`.

Your old unseal keys are now "recovery keys". Keep them, but they no longer unseal the vault; some privileged operations still need them.

### Verify

```shell
docker compose restart openbao
sleep 10
docker compose exec -T openbao bao status    # expect Sealed false
```

Then run `./scripts/backup.sh` for a fresh post-migration snapshot.

### Auto-Unseal Notes

- Keep the `seal "static"` block (and its key ID) for as long as you use that key.
  - Add the block to any other config files you use, such as `dev.bao.hcl`.
- To turn auto-unseal off, a seal migration back to Shamir is required.
  - OpenBao marks the old seal with `disabled = "true"` for this.
  - Take a backup before attempting to migrate back.
- If startup fails with `permission denied` on the key, repeat [step 3](#create-backup-of-key).
- A snapshot taken before the migration may not restore onto a vault using the new seal.
  - Take a new backup after migrating and test a restore.

## Backups

Create the backup AppRole and install the snapshot policy:

```shell
export BAO_TOKEN=<YOUR TOKEN>
./scripts/install-policies.sh -f -p config/policies/snapshot-agent.hcl
./scripts/approle-create.sh snapshot-agent
sudo install -d -m 700 /etc/openbao-backup
sudo cp .approle/snapshot-agent/{role_id,secret_id} /etc/openbao-backup/
sudo chmod 600 /etc/openbao-backup/*
```

Generate an `age` keypair. Put the public key in `backup-recipients.txt` and store the private key offline:

```shell
age-keygen -o backup.key
```

Schedule the nightly backup in cron:

```shell
15 3 * * * cd /path/to/docker_openbao && ./scripts/backup.sh >>logs/backup.log 2>&1
```

Run a restore drill after setup and about once a quarter:

```shell
./scripts/restore-test.sh backups/openbao-<timestamp>.snap.age backup.key
```

The drill asks for your original unseal keys. A `PASS` means the snapshot and the keys both work.

## Offen Backups

[Offen docker-volume-backup](https://github.com/offen/docker-volume-backup/) is an optional add-on that copies your backups offsite. It is disabled by default and enabled through compose [overlays](./overlays/), so you only run the destinations you configure.

### Overview

[`./scripts/backup.sh`](./scripts/backup.sh) creates the age-encrypted vault snapshots in `backups/`. Offen then packs the following into one archive, encrypts it with [age](https://github.com/FiloSottile/age), and uploads it:

- The snapshots in `./backups/` (or whatever path you set in `OPENBAO_BACKUP_DIR`)
- `config/` (policies and `bao.hcl`)
- Openbao logs

It does not back up `secrets/`, `.approle/`, or the raw `data/` directory. Snapshots already cover the data, and the unseal key must never be stored next to it.

> [!WARNING]
> Keep the unseal key (`secrets/unseal-*.key`) and the age private key (`.backup/age.key`) out of every offsite location. Store them in a password manager or offline. Anyone holding the archive and the keys can open the vault.

Each destination is its own overlay in `overlays/`:

| Overlay                   | Destination                             |
| ------------------------- | --------------------------------------- |
| `offen-backup-wasabi.yml` | [Wasabi](wasabisys.com) (S3-compatible) |
| `offen-backup-s3.yml`     | AWS S3/Other S3-compatible storage      |
| `offen-backup-dav.yml`    | WebDAV                                  |

### Configure

- Get your age public key(s) from the recipients file. If you ran [`./scripts/init-backup.sh`](./scripts/init-backup.sh), you should have a `backup-recipients.txt` with the public key. For several keys, join them with commas:

  ```shell
  grep -v '^#' backup-recipients.txt | paste -sd, -
  ```

```env
## Example with 2 keys joined by a comma
OFFEN_AGE_PUBLIC_KEYS=age123...,age456...

- Add the settings for each destination you want to [`.env`](./.env.example):

  ```env
  ## Shared
  OFFEN_AGE_PUBLIC_KEYS=age1...
  OFFEN_CRON=30 3 * * *
  OFFEN_RETENTION_DAYS=30
  OFFEN_ARCHIVE_DIR=./offsite

  ## WebDAV: the server address and the folder are separate values
  OFFEN_WEBDAV_URL=https://dav.example.com
  OFFEN_WEBDAV_PATH=/dav/home/<user>/appdata/openbao
  OFFEN_WEBDAV_USERNAME=<user>
  OFFEN_WEBDAV_PASSWORD=<dav user password>

  ## Wasabi / S3 (use the variable names from your overlay files)
  WASABI_BUCKET=some-offen-bucket-name
  WASABI_PATH=path/in/bucket/to/openbao
  WASABI_ENDPOINT=s3.wasabisys.com
  WASABI_ACCESS_KEY_ID=<your wasabi key id>
  WASABI_SECRET_ACCESS_KEY=<your wasabi secret access key>
  ```

- Start the destinations you want, passing only their overlays:

  ```shell
  docker compose -f compose.yml -f overlays/offen-backup-dav.yml [-f overlays/offen-backup-wasabi/s3/etc.yml] up -d
  ```

> [!NOTE]
> Compose reads every file you pass with `-f`, and each overlay requires its own variables. An overlay with a missing variable stops the whole command, so only include overlays you have configured.

### Run a Backup

Offen runs on its cron schedule. To run one immediately, use the [`./scripts/trigger-offen-backup.sh` wrapper script](./scripts/trigger-offen-backup.sh). It loads only the overlays you name and runs the backup in the services each defines:

```shell
./scripts/trigger-offen-backup.sh --help
./scripts/trigger-offen-backup.sh dav            ## one destination
./scripts/trigger-offen-backup.sh wasabi dav     ## several
./scripts/trigger-offen-backup.sh -a             ## every overlay found
./scripts/trigger-offen-backup.sh -n dav         ## dry run: print the commands only
```

The containers must already be running.

### Restore from an Offsite Archive

Download the `.tar.gz.age` file from your destination (or take it from `OFFEN_ARCHIVE_DIR`), then decrypt and extract it with your age private key:

```shell
age -d -i .backup/age.key backup-<timestamp>.tar.gz.age | tar xz
```

This produces `openbao-snapshots/`, `config/`, and `logs/`. The files in `openbao-snapshots/` are still age-encrypted. Decrypt one, then follow [Option B](#option-b-restore-the-snapshot-into-a-fresh-instance) to restore it:

```shell
age -d -i .backup/age.key openbao-snapshots/openbao-<timestamp>.snap.age > restore.snap
```

Test this decrypt-and-extract step after you first set it up, and again with each restore drill.

## Key/Token Rotation

> [!NOTE]
> You should rotate your keys every 3-6 months, at minimum. See the [rotation checklist](#rotation-checklist) for instructions.

### Rotate unseal keys

Rekeying generates a new set of unseal keys and invalidates the old set. Start the rekey, then submit existing keys until the threshold is reached:

```shell
docker compose exec -it openbao bao operator rekey -init -key-shares=5 -key-threshold=3
docker compose exec -it openbao bao operator rekey      ## repeat 3 times, one existing key each
```

The final run prints the new keys. Save them before doing anything else.

> [!WARNING]
> Snapshots taken before a rekey need the old unseal keys to restore. Keep the old keys until a snapshot taken after the rekey passes `restore-test.sh`.

### Rotate admin token

Log in with the current admin token, then create a new one and revoke the old one:

```shell
docker compose exec -it openbao bao login
docker compose exec -it openbao bao token create -policy=superuser -orphan
docker compose exec -it openbao bao token revoke <old-admin-token>
```

`-orphan` makes the new token independent of the one that created it, so revoking the old token doesn't also revoke the new one.

### Rotate root token

Root tokens can't be made with `token create`. Generate one from a quorum of unseal keys:

```shell
docker compose exec -it openbao bao operator generate-root -init
## note the Nonce and OTP it prints, then repeat 3 times with a different unseal key:
docker compose exec -it openbao bao operator generate-root
## the last run prints an Encoded Token; decode it:
docker compose exec -it openbao bao operator generate-root -decode=<encoded-token> -otp=<otp>
```

Use the root token for the task at hand, then revoke it:

```shell
docker compose exec -it openbao bao token revoke -self
```

### Rotation Checklist

- Make sure OpenBao is running and unsealed:

  ```shell
  docker compose ps
  docker compose exec -it openbao bao status
  ```

  - You should see `Sealed: false`.

- Take a fresh snapshot before changing anything:

  ```shell
  ./scripts/backup.sh
  ```

- Rotate the admin token:

  ```shell
  docker compose exec -it openbao bao login
  docker compose exec -it openbao bao token create -policy=superuser -orphan
  docker compose exec -it openbao bao token revoke <old-admin-token>
  ```

- Rotate unseal keys ("rekey"):

  ```shell
  docker compose exec -it openbao bao operator rekey -init -key-shares=5 -key-threshold=3
  docker compose exec -it openbao bao operator rekey
  ```

  - Submit 3 of the 5 existing keys (one per run). OpenBao then prints the new keys.
  - Save these in a password manager and your other storage locations.

- Test unsealing with the new keys:
  - Seal the vault:

    ```shell
    docker compose exec -it openbao bao operator seal
    ```

  - Unseal using the new keys (3 of 5):

    ```shell
    ./scripts/unseal-and-login.sh
    ```

  - Check that the vault is `Sealed: false`:

    ```shell
    docker compose exec -it openbao bao status
    ```

- Take another snapshot, then run `./scripts/restore-test.sh` on it with the new keys.

- Make sure the new admin token has the expected policies:

  ```shell
  docker compose exec -it openbao bao token lookup <new-token>
  ```

## Upgrading and downgrading OpenBao

When running Openbao:

- Pin the image tag in `.env` (`OPENBAO_IMAGE_TAG=2.6.6`).
  - Never use `latest`.
- Never point an older image at data that a newer image has opened.
  - A newer version may rewrite storage on startup, and the older one can then fail to load it.
  - A failed startup can still change data.
- Read the release notes for every version between the current and target one before upgrading.
- Upgrade one version at a time.
  - Do not jump across several minor versions.
- Treat a downgrade as a full re-initialize & data restore operation.

### Upgrade

- Check that the vault is healthy and unsealed:
  - `docker compose exec -it openbao bao status`
- Take a snapshot on the **current** version and keep the file:
  - `export BAO_TOKEN=<admin token>; ./scripts/backup.sh`
- Prove the snapshot restores:
  - `./scripts/restore-test.sh`
- Stop the container and copy the data folder (offline copy):
  - `docker compose stop openbao && sudo cp -a data data.pre-<new-version>`
- Set the new tag in `.env`: `OPENBAO_IMAGE_TAG=<new-version>`
- Start and unseal:
  - `docker compose up -d openbao`, then unseal with 3 keys in the web UI.
- Verify:
  - `bao status` shows `Sealed: false` and `HA Mode: active`.
  - Read a known secret, for example `bao kv get secret/shared/test`, and run `./scripts/tokens.sh list`.
- If any step fails, stop and follow the [rollback guide](#rollback-or-downgrade).
- After a few days of normal use, delete `data.pre-<new-version>`, and take a fresh snapshot on the new version.

### Rollback or downgrade

Use the snapshot from step 2 or the data copy from step 4. Do not simply change the tag back.

#### Option A: restore the data folder copy

This is the fastest, no snapshot needed.

- `docker compose stop openbao`
- `sudo mv data data.failed && sudo mv data.pre-<new-version> data`
- Set `OPENBAO_IMAGE_TAG` back to the old version in `.env`.
- `docker compose up -d openbao` and unseal with your existing keys.

#### Option B: restore the snapshot into a fresh instance

- Stop the stack and backup the data directory:
  - `docker compose stop openbao && sudo mv data data.failed && mkdir data`
- Set `OPENBAO_IMAGE_TAG` to the version the snapshot came from.
- Bring the stack back up with `docker compose up -d openbao`
- Initialize it:
  - `docker compose exec -it openbao bao operator init -key-shares=1 -key-threshold=1`.
  - Unseal with the temporary key, and log in with the temporary root token.
- Copy the snapshot in and restore it:
  - `docker cp backups/snapshots/<file>.snap openbao:/tmp/restore.snap`
  - `docker compose exec -it openbao bao operator raft snapshot restore -force /tmp/restore.snap`
- After the restore, the vault uses the original unseal keys and root token from the snapshotted vault.
  - Unseal again with the original keys.
- Verify again by reading a secret.

### Before every change

- Unseal keys and root token are stored offline.
- Latest snapshot is less than a day old and `restore-test.sh` passes.
- `.env` pins the exact image tag.
- Read the release notes for the target version.

## Fix Data Directory Permission Error

If you get an error like this when running Openbao with a host volume mount:

```plaintext
error initializing storage of type raft: failed to create fsm: failed to open bolt file: open /openbao/data/vault.db: permission denied
```

You can fix it by running the following commands:

```shell
docker compose stop openbao
ids=$(docker compose run --rm --no-deps --entrypoint sh openbao -c 'echo $(id -u):$(id -g)')
echo "$ids"
sudo chown -R "$ids" data
sudo chmod 700 data
docker compose up -d openbao
docker compose logs -f openbao
```

## Notes

- List secrets: `docker compose exec -it openbao bao secrets list`
- Enable KV engine: `docker compose exec -it openbao bao secrets enable -path=secret kv-v2`
- Write a secret to KV engine: `docker compose exec -it openbao bao kv put secret/app1 db_password="supersecret"`
- Create namespace: `docker compose exec -it openbao bao namespace create homelab.dev`
- Create a group: `bao write identity/group name="admins" policies="superuser"`

## Links

- [OpenBao home](https://openbao.org)
- [OpenBao docs](https://openbao.org/docs/what-is-openbao/)
