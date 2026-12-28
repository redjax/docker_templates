ui = true
disable_standby_reads = true

storage "raft" {
  path    = "/openbao/data"
  node_id = "node1"
}

listener "tcp" {
  address         = "0.0.0.0:8200"
  ## LAN-only behind a TLS-terminating reverse proxy. For direct exposure, set
  #  tls_cert_file / tls_key_file and remove tls_disable.
  tls_disable     = 1
}

## Must be the URL clients actually use (your proxy URL when you have one)
api_addr     = "http://127.0.0.1:8200"
cluster_addr = "http://127.0.0.1:8201"

## Enable audit logging
audit "file" "to-file" {
  description = "Audit log on the logs volume"
  options {
    file_path = "/openbao/logs/audit.log"
  }
}

audit "file" "to-stdout" {
  description = "Audit log to container stdout"
  options {
    file_path = "stdout"
  }
}

## Auto-unseal: OpenBao opens itself on startup using a key file,
#  so you no longer type unseal keys after every restart.
#
# This is generally not recommended in a production environment.
# seal "static" {
#   ## A label for this key. Use any string. Must never change for this key.
#   current_key_id = "20261228-1"

#   ## Where the key file is inside the container.
#   #  The file must be exactly 32 random bytes.
#   current_key    = "file:///openbao/secrets/unseal-20261228-1.key"
# }