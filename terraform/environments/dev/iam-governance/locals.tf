locals {
  github_backend_image_oidc_subject = (
    "repo:0xh4rshbyte@181367948/aws-secure-document-exchange@1465807272:environment:backend-image-publish"
  )

  github_frontend_oidc_subject = (
    "repo:0xh4rshbyte@181367948/aws-secure-document-exchange@1465807272:environment:frontend-production"
  )

  github_lambda_signing_oidc_subject = (
    "repo:0xh4rshbyte@181367948/aws-secure-document-exchange@1465807272:environment:lambda-signing"
  )
}
