terraform {
  backend "s3" {
    key          = "environments/dev/foundation/terraform.tfstate"
    region       = "ap-south-1"
    encrypt      = true
    use_lockfile = true
  }
}
