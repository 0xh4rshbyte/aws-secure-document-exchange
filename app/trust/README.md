# Private CA trust certificate

Place the public root CA certificate at:

`app/trust/private-root-ca.crt`

This certificate is public trust material, not a private key.
The Docker image includes it so local HTTPS health checks can validate
the ECS server certificate chain.

Never place the CA private key, ECS private key, or ALB private key here.
