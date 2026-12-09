# 13 — CloudFront IPv6 custom-origin bypass

Verifies a finding from reviewing `avhana-amalgam-infra`: its ALB runs
`dualstack-without-public-ipv4`, so it has a real, globally-routable public
IPv6 address, reached by CloudFront as a **custom origin** over the internet
(not a VPC origin). The only thing gating access is a security-group rule
scoped to the `com.amazonaws.global.ipv6.cloudfront.origin-facing` managed
prefix list — every CloudFront edge on Earth, not just that one
distribution. No WAF on the ALB, no origin-verification header.

This experiment stands up **only a CloudFront distribution** in the personal
account, with its origin pointed at the real `avhana-amalgam-infra` DEV ALB
(a different, `amalgam-rx` work account). No ALB, VPC, or target group of our
own — CloudFront-only.

## Part 0 — direct reachability (no Terraform)

```sh
dig +short AAAA <alb-hostname>   # public IPv6 present
dig +short A    <alb-hostname>   # empty — no IPv4
openssl s_client -connect <alb-hostname>:443 -servername <alb-hostname> </dev/null
```

Result: AAAA resolved (3 addresses), no A record. Direct TCP/TLS from an
ordinary laptop IP to the ALB **hangs indefinitely** — SG silently drops the
SYN (no RST/ICMP-unreachable). Confirms the SG blocks arbitrary internet
sources, which is exactly what Part 1 routes around by originating from a
real CloudFront edge instead.

## Part 1 — the bypass

```sh
cd experiments/13-cloudfront-ipv6-origin-bypass
export TF_VAR_origin_domain_name=<real ALB hostname>   # not tracked in a .tfvars
AWS_PROFILE=sourav terraform init
AWS_PROFILE=sourav terraform apply
curl -s -o /dev/null -w '%{http_code}\n' https://$(AWS_PROFILE=sourav terraform output -raw distribution_domain_name)/
```

A **404** response proves the bypass: the ALB's HTTPS listener only forwards
to a target group when `Host` matches a configured sponsor hostname, and
returns a `fixed-response` 404 otherwise. This distribution's own
`*.cloudfront.net` domain doesn't match any sponsor hostname, so a 404 means
the request reached the ALB's listener at all — the SG's origin-facing
prefix list let an unrelated distribution straight through.

**Destroy when not actively poking at it** — CloudFront take-down is ~15 min.

```sh
AWS_PROFILE=sourav terraform destroy
```

## Not built here

- **Part 1b** (forge `Host` via Lambda@Edge to reach a live target group) —
  optional, higher-stakes, only if Part 1 alone isn't convincing.
- **Part 2** (VPC-origins migration rehearsal) — separate concern, needs its
  own throwaway ALB, unrelated to the SG-gap finding above.

See the original handoff doc for full detail on both.

## Verdict (2026-08-22)

The Host-forgery bypass is **effectively closed** by the ALB's IPv6-only origin
design — not by an explicit control, but as a side-effect. Chain of findings:

1. **Direct hit blocked at the SG** (Part 0). ALB publishes AAAA only, no A;
   direct TCP/TLS from an arbitrary IP hangs (SG drops the SYN).
2. **Reaching the ALB requires IPv6.** No public IPv4 / no A record, so the
   CloudFront custom origin must be `ip_address_type = "ipv6"`. This needs
   aws provider **6.x** (5.94.1 rejects the argument) — matches amalgam's 6.57.1.
3. **The cert check needs a forged Host.** Over HTTPS the ALB presents the
   client-app cert (e.g. `devteva.amalnprod.avhana.com`), not `*.elb.amazonaws.com`.
   With no matching Host forwarded, CloudFront 502s at origin-cert validation
   (`x-cache: Error from cloudfront`) — the request never reaches the listener.
4. **Only Lambda@Edge origin-request can forge Host** — CloudFront Functions
   run at viewer-request only, where `Host` is a **read-only** header (editing
   it → 502). Correction: this must be an **origin-request** trigger, not a
   response one.
5. **Lambda@Edge origin functions are blocked on IPv6/dualstack origins.**
   Confirmed three ways: Terraform `UpdateDistribution`, the CloudFront API,
   and the console UI (screenshot) — identical message:
   > Lambda@Edge function associations for origin requests or origin responses
   > are only supported for IPv4 connections. The distribution that you
   > attempted to associate with the function has either IPv6 or dualstack
   > origin settings.

⇒ To reach the ALB you need IPv6; the only mechanism that can forge a
cert-matching Host (Lambda@Edge origin-request) can't attach to an IPv6 origin;
the mechanism that can attach (CloudFront Functions) can't touch Host. **No
edge-function path both reaches the origin and presents an accepted Host.**

**Caveat — not documented.** The "Lambda@Edge origin functions ⊥ IPv6/dualstack
custom origins" rule is **observed** (API + console, 2026-08-22), not stated in
AWS prose docs. The Lambda@Edge restrictions page, the enable-IPv6 page, the
origin-settings reference, and the IPv6-origins launch blog all omit it. Adjacent
*documented* rules (don't confuse): VPC origins don't support Lambda@Edge; IPv6/
dualstack exclude S3 and VPC origins. Before this becomes load-bearing in a
security argument, confirm with AWS support / re:Post that it's intended, not a
transient gate.

**Residual gap (defense-in-depth, not a hole).** The SG still lets *any*
CloudFront edge open TCP/TLS to the ALB (org-wide prefix list) — the origin
fails *closed at cert validation* rather than at the network. A secret origin
header or VPC origins would reject earlier. Neither exists in amalgam today.
