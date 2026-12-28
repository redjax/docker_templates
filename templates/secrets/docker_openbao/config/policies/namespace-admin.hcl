## Manage secrets only under secret/homelab.dev/ (KV v2)
path "secret/data/homelab.dev/*" {
  capabilities = ["create", "read", "update", "delete"]
}
path "secret/metadata/homelab.dev/*" {
  capabilities = ["read", "list", "delete"]
}
path "secret/delete/homelab.dev/*"   { capabilities = ["update"] }
path "secret/undelete/homelab.dev/*" { capabilities = ["update"] }
path "auth/token/create" {
  capabilities = ["update"]
}