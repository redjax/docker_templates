# OpenBao <!-- omit in toc -->

[OpenBao](https://openbao.org) is an open-source fork of Hashicorp Vault.

## Table of Contents <!-- omit in toc -->

- [Setup Steps](#setup-steps)
  - [Create non-root admin user](#create-non-root-admin-user)
  - [Machine access (AppRole)](#machine-access-approle)
- [Backups](#backups)
- [Key/Token Rotation](#keytoken-rotation)
  - [Rotate unseal keys](#rotate-unseal-keys)
  - [Rotate admin token](#rotate-admin-token)
  - [Rotate root token](#rotate-root-token)
  - [Rotation Checklist](#rotation-checklist)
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

## Notes

- List secrets: `docker compose exec -it openbao bao secrets list`
- Enable KV engine: `docker compose exec -it openbao bao secrets enable -path=secret kv-v2`
- Write a secret to KV engine: `docker compose exec -it openbao bao kv put secret/app1 db_password="supersecret"`
- Create namespace: `docker compose exec -it openbao bao namespace create homelab.dev`
- Create a group: `bao write identity/group name="admins" policies="superuser"`

## Links

- [OpenBao home](https://openbao.org)
- [OpenBao docs](https://openbao.org/docs/what-is-openbao/)
