#############################################################
# Policy for a "daily driver" user.                         #
#                                                           #
# Allows listing, reading, creating, and modifying secrets. #
# Allows only recoverable deletes.                          #
#############################################################

## List and browse anything under secret/
path "secret/metadata/*" {
  capabilities = ["read", "list"]
}

## Read, create, update and patch secret values
path "secret/data/*" {
  capabilities = ["create", "read", "update", "patch"]
}

## Recoverable delete: marks the latest version deleted
path "secret/delete/*" {
  capabilities = ["update"]
}

## Restore soft-deleted versions
path "secret/undelete/*" {
  capabilities = ["update"]
}

## Manage your own token (also covered by 'default', kept for clarity)
path "auth/token/lookup-self" {
  capabilities = ["read"]
}
path "auth/token/renew-self" {
  capabilities = ["update"]
}