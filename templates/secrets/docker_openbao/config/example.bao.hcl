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