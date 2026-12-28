## app1: read/write its own secrets, read shared (KV v2 paths)
path "secret/data/app1/*" {
  capabilities = ["create", "read", "update"]
}
path "secret/metadata/app1/*" {
  capabilities = ["read", "list"]
}
path "secret/data/shared/*" {
  capabilities = ["read"]
}