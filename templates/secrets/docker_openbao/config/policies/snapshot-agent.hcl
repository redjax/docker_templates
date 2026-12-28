## Backup job: take raft snapshots only
path "sys/storage/raft/snapshot" {
  capabilities = ["read"]
}