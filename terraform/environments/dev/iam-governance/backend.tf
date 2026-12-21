terraform {
  backend "s3" {
    key          = "environments/dev/iam-governance/terraform.tfstate"
    region       = "ap-south-1"
    encrypt      = true
    use_lockfile = true
  }
}
