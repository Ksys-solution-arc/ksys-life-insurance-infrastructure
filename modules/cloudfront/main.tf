# CloudFront distribution: the single public entry point for both portals and the API.
#   all paths -> ALB at origin.<domain> over HTTPS (with the secret X-Origin-Verify header)
#             -> KSYS gateway in EKS, which serves the portal pages and routes /api/*
# Nothing is cached (the gateway decides with Cache-Control). WAF (us-east-1) is attached;
# viewers get TLS 1.2+, HTTP/3 and security headers.
#
# The ALB receives Host: origin.<domain> for both portals, so a viewer-request function copies
# the viewer's host into X-Ksys-Viewer-Host. The gateway uses it to tell the customer portal
# (<domain>) from the staff portal (staff.<domain>), as ports 8080 and 8090 do locally.
#
# The same module also builds the partner distribution (partners.<domain>, environments/*/
# main.tf) with mtls_trust_store_id set: every viewer must then present a client certificate
# signed by a CA in that trust store (viewer mTLS, mode "required"), or the TLS handshake fails.
# Its viewer-request function (partner-viewer.js) passes the certificate's SHA-256 fingerprint to
# Kong, which maps it to one partner.

terraform {
  required_version = ">= 1.17"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75"
    }
  }
}

data "aws_cloudfront_cache_policy" "caching_disabled" {
  name = "Managed-CachingDisabled"
}

data "aws_cloudfront_origin_request_policy" "all_viewer_except_host" {
  name = "Managed-AllViewerExceptHostHeader"
}

data "aws_cloudfront_response_headers_policy" "security_headers" {
  name = "Managed-SecurityHeadersPolicy"
}

resource "aws_cloudfront_function" "viewer_host" {
  name    = "${var.name_prefix}-viewer-host"
  runtime = "cloudfront-js-2.0"
  comment = var.mtls_trust_store_id == null ? "Pass the portal host name to the KSYS gateway" : "Pass the partner host name and client certificate fingerprint to the KSYS gateway"
  publish = true
  code    = file("${path.module}/${var.viewer_function}.js")
}

resource "aws_cloudfront_distribution" "this" {
  #checkov:skip=CKV2_AWS_47:The WAF (modules/waf) includes AWSManagedRulesKnownBadInputsRuleSet, which covers Log4j; Checkov cannot follow the module
  #checkov:skip=CKV_AWS_305:The origin is the KSYS gateway, which serves "/" itself (customer or staff portal by host)
  #checkov:skip=CKV_AWS_310:Single origin (the ALB); there is no second origin to fail over to
  #checkov:skip=CKV_AWS_374:No geo restriction: policyholders may sign in from outside India
  #checkov:skip=CKV_AWS_86:WAF logs record every request (modules/waf), so CloudFront standard logs would duplicate them
  enabled         = true
  comment         = var.mtls_trust_store_id == null ? "KSYS Life Insurance ${var.name_prefix}" : "KSYS Life Insurance ${var.name_prefix} (partner API, client certificates required)"
  aliases         = var.aliases
  is_ipv6_enabled = true
  http_version    = var.mtls_trust_store_id == null ? "http2and3" : "http2" # trust stores need HTTP/3 off
  price_class     = var.price_class
  web_acl_id      = var.web_acl_arn

  origin {
    origin_id   = "gateway"
    domain_name = var.origin_domain

    custom_origin_config {
      http_port              = 80
      https_port             = 443
      origin_protocol_policy = "https-only"
      origin_ssl_protocols   = ["TLSv1.2"]
      origin_read_timeout    = 30
    }

    custom_header {
      name  = "X-Origin-Verify"
      value = var.origin_verify_secret
    }
  }

  default_cache_behavior {
    target_origin_id           = "gateway"
    viewer_protocol_policy     = var.mtls_trust_store_id == null ? "redirect-to-https" : "https-only"
    allowed_methods            = ["GET", "HEAD", "OPTIONS", "PUT", "POST", "PATCH", "DELETE"]
    cached_methods             = ["GET", "HEAD"]
    compress                   = true
    cache_policy_id            = data.aws_cloudfront_cache_policy.caching_disabled.id
    origin_request_policy_id   = data.aws_cloudfront_origin_request_policy.all_viewer_except_host.id
    response_headers_policy_id = data.aws_cloudfront_response_headers_policy.security_headers.id

    function_association {
      event_type   = "viewer-request"
      function_arn = aws_cloudfront_function.viewer_host.arn
    }
  }

  # Partner distribution only: no certificate, a certificate from another CA or an expired
  # certificate ends the TLS handshake (the request never reaches the ALB)
  dynamic "viewer_mtls_config" {
    for_each = var.mtls_trust_store_id == null ? [] : [var.mtls_trust_store_id]

    content {
      mode = "required"

      trust_store_config {
        trust_store_id                 = viewer_mtls_config.value
        advertise_trust_store_ca_names = true
        ignore_certificate_expiry      = false
      }
    }
  }

  restrictions {
    geo_restriction {
      restriction_type = "none"
    }
  }

  viewer_certificate {
    acm_certificate_arn      = var.acm_certificate_arn
    ssl_support_method       = "sni-only"
    minimum_protocol_version = "TLSv1.2_2021"
  }
}
