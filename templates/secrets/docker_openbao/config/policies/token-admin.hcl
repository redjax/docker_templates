## Look up and revoke tokens, create child tokens
path "auth/token/create"          { capabilities = ["update"] }
path "auth/token/lookup"          { capabilities = ["update"] }
path "auth/token/lookup-accessor" { capabilities = ["update"] }
path "auth/token/revoke"          { capabilities = ["update"] }
path "auth/token/revoke-accessor" { capabilities = ["update"] }
