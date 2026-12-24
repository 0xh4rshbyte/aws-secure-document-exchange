run "github_lambda_signing_policy" {
  command = plan

  assert {
    condition = (
      output.github_lambda_signing_permissions.Version == "2012-10-17" &&
      length(output.github_lambda_signing_permissions.Statement) == 9
    )
    error_message = "The signing policy must contain nine statements using IAM policy version 2012-10-17."
  }

  assert {
    condition = (
      output.github_lambda_signing_permissions.Statement[0].Sid == "UploadUnsignedReleasePackages" &&
      output.github_lambda_signing_permissions.Statement[0].Action == ["s3:PutObject"] &&
      output.github_lambda_signing_permissions.Statement[0].Resource == "arn:aws:s3:::cloudsec-test-signing/unsigned/*"
    )
    error_message = "Unsigned uploads must be restricted to s3:PutObject on unsigned/*."
  }

  assert {
    condition = (
      output.github_lambda_signing_permissions.Statement[1].Sid == "ReadUnsignedReleasePackageVersions" &&
      output.github_lambda_signing_permissions.Statement[1].Action == ["s3:GetObjectVersion"] &&
      output.github_lambda_signing_permissions.Statement[1].Resource == "arn:aws:s3:::cloudsec-test-signing/unsigned/*"
    )
    error_message = "Unsigned version reads must be restricted to s3:GetObjectVersion on unsigned/*."
  }

  assert {
    condition = (
      output.github_lambda_signing_permissions.Statement[2].Sid == "WriteSignedArtifacts" &&
      output.github_lambda_signing_permissions.Statement[2].Action == ["s3:PutObject"] &&
      output.github_lambda_signing_permissions.Statement[2].Resource == "arn:aws:s3:::cloudsec-test-signing/signed/*"
    )
    error_message = "Signed writes must be restricted to s3:PutObject on signed/*."
  }

  assert {
    condition = (
      output.github_lambda_signing_permissions.Statement[3].Sid == "ReadVerifiedSignedArtifacts" &&
      output.github_lambda_signing_permissions.Statement[3].Action == ["s3:GetObject", "s3:GetObjectVersion"] &&
      output.github_lambda_signing_permissions.Statement[3].Resource == "arn:aws:s3:::cloudsec-test-signing/signed/*"
    )
    error_message = "Signed reads must retain GetObject and GetObjectVersion on signed/*."
  }

  assert {
    condition = (
      output.github_lambda_signing_permissions.Statement[4].Sid == "StartSigningWithApprovedProfileVersion" &&
      output.github_lambda_signing_permissions.Statement[5].Sid == "ReadApprovedSigningProfile" &&
      output.github_lambda_signing_permissions.Statement[6].Sid == "InspectSigningJobs"
    )
    error_message = "All three restricted Signer permissions must remain present."
  }

  assert {
    condition = (
      output.github_lambda_signing_permissions.Statement[7].Sid == "ReadSigningArtifactsBucketLocation" &&
      output.github_lambda_signing_permissions.Statement[7].Action == ["s3:GetBucketLocation"] &&
      output.github_lambda_signing_permissions.Statement[7].Resource == "arn:aws:s3:::cloudsec-test-signing"
    )
    error_message = "Bucket location access must be restricted to s3:GetBucketLocation on the exact signing bucket ARN."
  }

  assert {
    condition = (
      output.github_lambda_signing_permissions.Statement[8].Sid == "CheckSigningArtifactsBucket" &&
      output.github_lambda_signing_permissions.Statement[8].Action == ["s3:ListBucket"] &&
      output.github_lambda_signing_permissions.Statement[8].Resource == "arn:aws:s3:::cloudsec-test-signing"
    )
    error_message = "Bucket-level access must be restricted to s3:ListBucket on the exact signing bucket ARN."
  }
}
