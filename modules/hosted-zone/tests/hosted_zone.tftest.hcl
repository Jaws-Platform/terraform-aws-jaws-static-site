mock_provider "aws" {
  override_during = plan

  mock_resource "aws_route53_zone" {
    defaults = {
      zone_id      = "Z0123456789ABCDEFGHIJ"
      arn          = "arn:aws:route53:::hostedzone/Z0123456789ABCDEFGHIJ"
      name_servers = ["ns-1.awsdns-01.org", "ns-2.awsdns-02.com"]
    }
  }
}

variables {
  name    = "acme-corp.example"
  comment = "acme-technologies: zone owned by example-org/acme-technologies-infra; records owned by project repos"
}

run "zone_passes_name_and_comment_through" {
  command = plan

  assert {
    condition     = aws_route53_zone.this.name == "acme-corp.example"
    error_message = "zone name must be var.name"
  }

  assert {
    condition     = aws_route53_zone.this.comment == var.comment
    error_message = "zone comment must be var.comment"
  }
}

run "tags_default_name_to_zone_name" {
  command = plan

  assert {
    condition     = aws_route53_zone.this.tags == tomap({ Name = "acme-corp.example", Component = "dns" })
    error_message = "without name_tag, Name falls back to the zone name and Component is dns"
  }
}

run "name_tag_overrides_name" {
  command = plan

  variables {
    name_tag = "acme-technologies-infra-dns-zone"
  }

  assert {
    condition     = aws_route53_zone.this.tags["Name"] == "acme-technologies-infra-dns-zone"
    error_message = "name_tag must set the Name tag"
  }
}

run "default_caa_allows_amazon_issuers" {
  command = plan

  assert {
    condition = aws_route53_record.caa[0].records == toset([
      "0 issue \"amazon.com\"",
      "0 issue \"amazontrust.com\"",
      "0 issue \"awstrust.com\"",
      "0 issue \"amazonaws.com\"",
    ])
    error_message = "the default CAA issuers are the four Amazon CAs ACM needs"
  }
}

run "caa_record_for_two_issuers" {
  command = plan

  variables {
    caa_issuers = ["amazon.com", "letsencrypt.org"]
  }

  assert {
    condition     = length(aws_route53_record.caa) == 1
    error_message = "a non-empty issuer list creates one CAA record"
  }

  assert {
    condition = (
      aws_route53_record.caa[0].type == "CAA" &&
      aws_route53_record.caa[0].name == "acme-corp.example" &&
      aws_route53_record.caa[0].ttl == 300 &&
      aws_route53_record.caa[0].zone_id == "Z0123456789ABCDEFGHIJ"
    )
    error_message = "the CAA record must sit at the zone apex with TTL 300"
  }

  assert {
    condition     = aws_route53_record.caa[0].records == toset(["0 issue \"amazon.com\"", "0 issue \"letsencrypt.org\""])
    error_message = "each issuer must become a quoted `0 issue \"<issuer>\"` value"
  }
}

run "no_caa_record_for_empty_list" {
  command = plan

  variables {
    caa_issuers = []
  }

  assert {
    condition     = length(aws_route53_record.caa) == 0
    error_message = "an empty issuer list creates no CAA record"
  }
}

run "caa_ttl_is_configurable" {
  command = plan

  variables {
    caa_ttl = 3600
  }

  assert {
    condition     = aws_route53_record.caa[0].ttl == 3600
    error_message = "caa_ttl must set the CAA record TTL"
  }
}

run "outputs" {
  command = plan

  assert {
    condition = (
      output.zone_id == "Z0123456789ABCDEFGHIJ" &&
      output.arn == "arn:aws:route53:::hostedzone/Z0123456789ABCDEFGHIJ" &&
      output.name == "acme-corp.example" &&
      output.name_servers == tolist(["ns-1.awsdns-01.org", "ns-2.awsdns-02.com"])
    )
    error_message = "outputs must describe the zone"
  }
}

run "rejects_trailing_dot" {
  command = plan

  variables {
    name = "acme-corp.example."
  }

  expect_failures = [var.name]
}

run "rejects_empty_comment" {
  command = plan

  variables {
    comment = ""
  }

  expect_failures = [var.comment]
}

run "rejects_quoted_issuer" {
  command = plan

  variables {
    caa_issuers = ["\"amazon.com\""]
  }

  expect_failures = [var.caa_issuers]
}

run "no_txt_records_by_default" {
  command = plan

  assert {
    condition     = length(aws_route53_record.txt) == 0
    error_message = "without txt_records the module creates no TXT record"
  }
}

run "txt_record_per_label_with_bare_values" {
  command = plan

  variables {
    txt_records = {
      "_github-pages-challenge-octocat" = ["0123456789abcdef0123456789abcd"]
      "@"                               = ["v=spf1 -all", "google-site-verification=abc123"]
    }
  }

  assert {
    condition     = length(aws_route53_record.txt) == 2
    error_message = "each txt_records key creates one TXT record"
  }

  assert {
    condition = (
      aws_route53_record.txt["_github-pages-challenge-octocat"].type == "TXT" &&
      aws_route53_record.txt["_github-pages-challenge-octocat"].name == "_github-pages-challenge-octocat.acme-corp.example" &&
      aws_route53_record.txt["_github-pages-challenge-octocat"].ttl == 300 &&
      aws_route53_record.txt["_github-pages-challenge-octocat"].zone_id == "Z0123456789ABCDEFGHIJ"
    )
    error_message = "a label key becomes <label>.<zone> with the default TTL"
  }

  assert {
    condition     = aws_route53_record.txt["_github-pages-challenge-octocat"].records == toset(["0123456789abcdef0123456789abcd"])
    error_message = "TXT strings are passed bare; the AWS provider adds the quotes Route 53 wants"
  }

  assert {
    condition     = aws_route53_record.txt["@"].name == "acme-corp.example"
    error_message = "the @ key is the zone apex"
  }

  assert {
    condition     = aws_route53_record.txt["@"].records == toset(["v=spf1 -all", "google-site-verification=abc123"])
    error_message = "every string of a record is passed through unchanged"
  }
}

run "txt_ttl_is_configurable" {
  command = plan

  variables {
    txt_records = { "_github-pages-challenge-octocat" = ["0123456789abcdef0123456789abcd"] }
    txt_ttl     = 60
  }

  assert {
    condition     = aws_route53_record.txt["_github-pages-challenge-octocat"].ttl == 60
    error_message = "txt_ttl must set the TXT record TTL"
  }
}

run "rejects_txt_record_with_no_values" {
  command = plan

  variables {
    txt_records = { "_github-pages-challenge-octocat" = [] }
  }

  expect_failures = [var.txt_records]
}

run "rejects_txt_value_with_a_quote" {
  command = plan

  variables {
    txt_records = { "_github-pages-challenge-octocat" = ["\"0123abcd\""] }
  }

  expect_failures = [var.txt_records]
}

run "rejects_fqdn_txt_key" {
  command = plan

  variables {
    txt_records = { "_github-pages-challenge-octocat.acme-corp.example" = ["0123456789abcdef0123456789abcd"] }
  }

  expect_failures = [var.txt_records]
}

run "no_mx_records_by_default" {
  command = plan

  assert {
    condition     = length(aws_route53_record.mx) == 0
    error_message = "without mx_records the module creates no MX record"
  }
}

run "mx_record_at_the_apex" {
  command = plan

  variables {
    mx_records = { "@" = [{ priority = 10, host = "mx.example.net" }, { priority = 20, host = "mx2.example.net" }] }
  }

  assert {
    condition = (
      aws_route53_record.mx["@"].name == "acme-corp.example" &&
      aws_route53_record.mx["@"].type == "MX" &&
      aws_route53_record.mx["@"].ttl == 300 &&
      aws_route53_record.mx["@"].zone_id == "Z0123456789ABCDEFGHIJ"
    )
    error_message = "the @ key is the zone apex, with TTL 300"
  }

  assert {
    condition     = aws_route53_record.mx["@"].records == toset(["10 mx.example.net", "20 mx2.example.net"])
    error_message = "each exchanger becomes `<priority> <host>`"
  }
}

run "mx_ttl_is_configurable" {
  command = plan

  variables {
    mx_records = { "mail" = [{ priority = 10, host = "mx.example.net" }] }
    mx_ttl     = 60
  }

  assert {
    condition     = aws_route53_record.mx["mail"].ttl == 60 && aws_route53_record.mx["mail"].name == "mail.acme-corp.example"
    error_message = "mx_ttl must set the MX record TTL"
  }
}

run "rejects_mx_with_no_values" {
  command = plan

  variables {
    mx_records = { "@" = [] }
  }

  expect_failures = [var.mx_records]
}

run "rejects_mx_priority_negative" {
  command = plan

  variables {
    mx_records = { "@" = [{ priority = -1, host = "mx.example.net" }] }
  }

  expect_failures = [var.mx_records]
}

run "rejects_mx_priority_too_large" {
  command = plan

  variables {
    mx_records = { "@" = [{ priority = 65536, host = "mx.example.net" }] }
  }

  expect_failures = [var.mx_records]
}

run "rejects_mx_priority_fractional" {
  command = plan

  variables {
    mx_records = { "@" = [{ priority = 1.5, host = "mx.example.net" }] }
  }

  expect_failures = [var.mx_records]
}

run "rejects_mx_host_with_trailing_dot" {
  command = plan

  variables {
    mx_records = { "@" = [{ priority = 10, host = "mx.example.net." }] }
  }

  expect_failures = [var.mx_records]
}

run "rejects_uppercase_mx_host" {
  command = plan

  variables {
    mx_records = { "@" = [{ priority = 10, host = "MX.example.net" }] }
  }

  expect_failures = [var.mx_records]
}

run "rejects_fqdn_mx_key" {
  command = plan

  variables {
    mx_records = { "acme-corp.example" = [{ priority = 10, host = "mx.example.net" }] }
  }

  expect_failures = [var.mx_records]
}

run "long_txt_value_is_split" {
  command = plan

  variables {
    txt_records = { "mail._domainkey" = [replace(format("%0600d", 0), "0", "a")] }
  }

  assert {
    condition = aws_route53_record.txt["mail._domainkey"].records == toset([
      "${replace(format("%0255d", 0), "0", "a")}\"\"${replace(format("%0255d", 0), "0", "a")}\"\"${replace(format("%090d", 0), "0", "a")}"
    ])
    error_message = "a 600-character value must become chunks of 255, 255 and 90 joined by \"\""
  }
}

run "txt_value_of_255_is_unchanged" {
  command = plan

  variables {
    txt_records = { "mail._domainkey" = [replace(format("%0255d", 0), "0", "a")] }
  }

  assert {
    condition     = aws_route53_record.txt["mail._domainkey"].records == toset([replace(format("%0255d", 0), "0", "a")])
    error_message = "a value of 255 characters must pass through unchanged"
  }
}

run "txt_value_of_2048_is_accepted" {
  command = plan

  variables {
    txt_records = { "mail._domainkey" = [replace(format("%02048d", 0), "0", "a")] }
  }

  assert {
    condition     = length(aws_route53_record.txt) == 1
    error_message = "a value of 2048 characters is accepted"
  }
}

run "rejects_txt_value_over_2048" {
  command = plan

  variables {
    txt_records = { "mail._domainkey" = [replace(format("%02049d", 0), "0", "a")] }
  }

  expect_failures = [var.txt_records]
}

run "rejects_quote_in_a_long_txt_value" {
  command = plan

  variables {
    txt_records = { "mail._domainkey" = ["${replace(format("%0300d", 0), "0", "a")}\"b"] }
  }

  expect_failures = [var.txt_records]
}
