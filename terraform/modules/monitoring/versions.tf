terraform {
  required_version = ">= 1.10.0"

  required_providers {
    aws = {
      source = "hashicorp/aws"
      # CloudFront のメトリクスとログ配信は us-east-1 にあるため、us-east-1 のプロバイダーも受け取る
      configuration_aliases = [aws.us_east_1]
    }
  }
}
