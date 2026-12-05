data "aws_caller_identity" "current" {}
data "aws_partition" "current" {}

# The Region each provider is configured for, read from the provider so the published value cannot drift
# from where resources are actually created.
data "aws_region" "primary" {}

data "aws_region" "dr" {
  provider = aws.eu_west_1
}

data "aws_region" "global" {
  provider = aws.us_east_1
}

data "aws_availability_zones" "available" {
  state = "available"
}

locals {
  availability_zones = slice(
    data.aws_availability_zones.available.names,
    0,
    2
  )
}
