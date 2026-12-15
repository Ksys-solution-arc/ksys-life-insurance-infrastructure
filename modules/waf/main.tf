# WAF web ACL for CloudFront (scope CLOUDFRONT, so the caller passes the us-east-1 provider).
#   1  staff portal + staff sign-in IP allow-list (only when staff_allowed_cidrs is set)
#   10 AWS IP reputation list
#   20 AWS common rule set (body size rule counted, not blocked: claim forms can be large)
#   30 AWS known bad inputs
#   40 AWS SQL injection rule set (PostgreSQL backends)
#   50 rate limit per client IP
# Requests are logged to CloudWatch Logs with authorization and cookie headers redacted.

terraform {
  required_version = ">= 1.17"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75"
    }
  }
}

locals {
  managed_rule_groups = [
    { name = "AWSManagedRulesAmazonIpReputationList", priority = 10, count_rules = [] },
    { name = "AWSManagedRulesCommonRuleSet", priority = 20, count_rules = ["SizeRestrictions_BODY"] },
    { name = "AWSManagedRulesKnownBadInputsRuleSet", priority = 30, count_rules = [] },
    { name = "AWSManagedRulesSQLiRuleSet", priority = 40, count_rules = [] },
  ]
  staff_allow_list = length(var.staff_allowed_cidrs) > 0
}

resource "aws_wafv2_ip_set" "staff" {
  count              = local.staff_allow_list ? 1 : 0
  name               = "${var.name_prefix}-staff-allowed"
  description        = "Networks allowed to open the staff portal"
  scope              = "CLOUDFRONT"
  ip_address_version = "IPV4"
  addresses          = var.staff_allowed_cidrs
}

resource "aws_wafv2_web_acl" "this" {
  name        = "${var.name_prefix}-cloudfront"
  description = "KSYS Life CloudFront protection"
  scope       = "CLOUDFRONT"

  default_action {
    allow {}
  }

  dynamic "rule" {
    for_each = local.staff_allow_list ? [1] : []

    content {
      name     = "staff-portal-ip-allow-list"
      priority = 1

      action {
        block {}
      }

      # Blocked from outside the allow-list: the staff portal, and the staff realm's sign-in
      # pages on the Keycloak host (auth.<domain>/realms/ksys-staff/...)
      statement {
        and_statement {
          statement {
            or_statement {
              statement {
                byte_match_statement {
                  search_string         = var.staff_host
                  positional_constraint = "EXACTLY"

                  field_to_match {
                    single_header {
                      name = "host"
                    }
                  }

                  text_transformation {
                    priority = 0
                    type     = "LOWERCASE"
                  }
                }
              }

              statement {
                and_statement {
                  statement {
                    byte_match_statement {
                      search_string         = var.auth_host
                      positional_constraint = "EXACTLY"

                      field_to_match {
                        single_header {
                          name = "host"
                        }
                      }

                      text_transformation {
                        priority = 0
                        type     = "LOWERCASE"
                      }
                    }
                  }

                  statement {
                    byte_match_statement {
                      search_string         = "/realms/ksys-staff/"
                      positional_constraint = "STARTS_WITH"

                      field_to_match {
                        uri_path {}
                      }

                      text_transformation {
                        priority = 0
                        type     = "LOWERCASE"
                      }
                    }
                  }
                }
              }
            }
          }

          statement {
            not_statement {
              statement {
                ip_set_reference_statement {
                  arn = aws_wafv2_ip_set.staff[0].arn
                }
              }
            }
          }
        }
      }

      visibility_config {
        cloudwatch_metrics_enabled = true
        metric_name                = "staff-portal-ip-allow-list"
        sampled_requests_enabled   = true
      }
    }
  }

  dynamic "rule" {
    for_each = local.managed_rule_groups

    content {
      name     = rule.value.name
      priority = rule.value.priority

      override_action {
        none {}
      }

      statement {
        managed_rule_group_statement {
          name        = rule.value.name
          vendor_name = "AWS"

          dynamic "rule_action_override" {
            for_each = rule.value.count_rules

            content {
              name = rule_action_override.value

              action_to_use {
                count {}
              }
            }
          }
        }
      }

      visibility_config {
        cloudwatch_metrics_enabled = true
        metric_name                = rule.value.name
        sampled_requests_enabled   = true
      }
    }
  }

  rule {
    name     = "rate-limit-per-ip"
    priority = 50

    action {
      block {}
    }

    statement {
      rate_based_statement {
        limit              = var.rate_limit
        aggregate_key_type = "IP"
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "rate-limit-per-ip"
      sampled_requests_enabled   = true
    }
  }

  visibility_config {
    cloudwatch_metrics_enabled = true
    metric_name                = "${var.name_prefix}-cloudfront"
    sampled_requests_enabled   = true
  }
}

# WAF log group names must start with aws-waf-logs-; CloudFront WAF logs live in us-east-1.
resource "aws_cloudwatch_log_group" "waf" {
  #checkov:skip=CKV_AWS_158:Encrypted with the logs KMS key when the main region is us-east-1 (log_kms_key_arn); null only if aws_region moves elsewhere
  name              = "aws-waf-logs-${var.name_prefix}"
  retention_in_days = var.log_retention_days
  kms_key_id        = var.log_kms_key_arn
}

resource "aws_wafv2_web_acl_logging_configuration" "this" {
  resource_arn            = aws_wafv2_web_acl.this.arn
  log_destination_configs = [aws_cloudwatch_log_group.waf.arn]

  redacted_fields {
    single_header {
      name = "authorization"
    }
  }

  redacted_fields {
    single_header {
      name = "cookie"
    }
  }
}
