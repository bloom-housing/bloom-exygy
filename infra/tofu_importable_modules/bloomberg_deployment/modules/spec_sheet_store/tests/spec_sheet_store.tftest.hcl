mock_provider "aws" {}

variables {
  bucket = "state-bucket"
}

override_data {
  target = data.aws_s3_objects.all
  values = {
    keys = [
      "bloomberg-config/_shared/shared_settings.yaml",
      "bloomberg-config/alpha/jurisdiction-spec.yaml",
      "bloomberg-config/beta/jurisdiction-spec.yaml",
      "bloomberg-config/beta/notes.txt",
      "bloomberg-config/beta/old/jurisdiction-spec.yaml",
    ]
  }
}

override_data {
  target = data.aws_s3_object.shared_settings
  values = { body = "observability_region: us-east-1\n" }
}

override_data {
  target = data.aws_s3_object.spec["bloomberg-config/alpha/jurisdiction-spec.yaml"]
  values = { body = "jurisdiction_name: alpha\naws_region: us-west-2\n" }
}

override_data {
  target = data.aws_s3_object.spec["bloomberg-config/beta/jurisdiction-spec.yaml"]
  values = { body = "jurisdiction_name: beta\n" }
}

run "reads_only_top_level_spec_sheets" {
  command = plan

  variables {
    jurisdiction_name = "alpha"
  }

  assert {
    condition     = toset(keys(output.specs)) == toset(["alpha", "beta"])
    error_message = "Expected exactly alpha and beta: ${jsonencode(keys(output.specs))}"
  }
  assert {
    condition     = output.spec.aws_region == "us-west-2"
    error_message = "spec should be alpha's spec sheet."
  }
  assert {
    condition     = output.shared_settings.observability_region == "us-east-1"
    error_message = "shared_settings not decoded."
  }
}

run "no_jurisdiction_gives_null_spec" {
  command = plan

  assert {
    condition     = output.spec == null
    error_message = "spec should be null without jurisdiction_name."
  }
}

run "missing_jurisdiction_fails" {
  command = plan

  variables {
    jurisdiction_name = "gamma"
  }

  expect_failures = [output.spec]
}

run "name_must_match_directory" {
  command = plan

  override_data {
    target = data.aws_s3_object.spec["bloomberg-config/beta/jurisdiction-spec.yaml"]
    values = { body = "jurisdiction_name: alpha\n" }
  }

  expect_failures = [data.aws_s3_object.spec]
}

run "binary_upload_reads_empty_and_fails" {
  command = plan

  override_data {
    target = data.aws_s3_object.shared_settings
    values = { body = "" }
  }

  expect_failures = [data.aws_s3_object.shared_settings]
}
