# Public hosted zone (created, or an existing one looked up) and alias records:
#   <domain>          -> CloudFront (customer portal)
#   staff.<domain>    -> CloudFront (staff portal)
#   auth.<domain>     -> CloudFront (Keycloak sign-in pages)
#   origin.<domain>   -> ALB (only CloudFront uses this name; the ALB rejects direct requests)

terraform {
  required_version = ">= 1.17"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75"
    }
  }
}

resource "aws_route53_zone" "this" {
  #checkov:skip=CKV2_AWS_38:DNSSEC needs a us-east-1 KMS signing key and a DS record at the registrar; enable after go-live
  #checkov:skip=CKV2_AWS_39:Query logging needs a us-east-1 log group; not required for a public zone at launch
  count   = var.create_zone ? 1 : 0
  name    = var.domain_name
  comment = "KSYS Life Insurance public zone"
}

data "aws_route53_zone" "existing" {
  count        = var.create_zone ? 0 : 1
  name         = var.domain_name
  private_zone = false
}

locals {
  zone_id = var.create_zone ? aws_route53_zone.this[0].zone_id : data.aws_route53_zone.existing[0].zone_id
}

resource "aws_route53_record" "alias_a" {
  #checkov:skip=CKV2_AWS_23:Alias targets (CloudFront, ALB) come from other modules, which Checkov cannot follow
  for_each = var.alias_records
  zone_id  = local.zone_id
  name     = each.value.name
  type     = "A"

  alias {
    name                   = each.value.target_dns_name
    zone_id                = each.value.target_zone_id
    evaluate_target_health = false
  }
}

resource "aws_route53_record" "alias_aaaa" {
  for_each = { for key, record in var.alias_records : key => record if record.ipv6 }
  zone_id  = local.zone_id
  name     = each.value.name
  type     = "AAAA"

  alias {
    name                   = each.value.target_dns_name
    zone_id                = each.value.target_zone_id
    evaluate_target_health = false
  }
}
