# Points a personal-account CloudFront distribution's custom origin directly
# at the real avhana-amalgam-infra DEV ALB, to probe whether the ALB's
# security group (scoped only to the CloudFront origin-facing IPv6 prefix
# list, not to this specific distribution) lets an unrelated distribution
# reach the origin.
#
# origin_domain_name is deliberately not tracked in a .tfvars file — pass it
# via TF_VAR_origin_domain_name. See README for the real value.
#
# NOTE: the Host-forgery variant (Lambda@Edge origin-request) was removed —
# AWS blocks Lambda@Edge origin functions on IPv6/dualstack origins, and this
# origin must be IPv6 to reach the no-public-IPv4 ALB. See README "Verdict".

variable "origin_domain_name" {
  description = "Raw ALB hostname to use as the CloudFront custom origin"
  type        = string
  sensitive   = true
}

resource "aws_cloudfront_distribution" "bypass_test" {
  enabled = true

  origin {
    domain_name = var.origin_domain_name
    origin_id   = "alb-origin"

    custom_origin_config {
      http_port                = 80
      https_port               = 443
      origin_protocol_policy   = "https-only"
      origin_ssl_protocols     = ["TLSv1.2"]
      origin_read_timeout      = 30
      origin_keepalive_timeout = 5
      ip_address_type          = "ipv6"
    }
  }

  default_cache_behavior {
    allowed_methods        = ["GET", "HEAD"]
    cached_methods         = ["GET", "HEAD"]
    target_origin_id       = "alb-origin"
    viewer_protocol_policy = "redirect-to-https"

    forwarded_values {
      query_string = false
      cookies {
        forward = "none"
      }
    }
  }

  viewer_certificate {
    cloudfront_default_certificate = true
  }

  restrictions {
    geo_restriction {
      restriction_type = "none"
    }
  }
}

output "distribution_domain_name" {
  value = aws_cloudfront_distribution.bypass_test.domain_name
}
