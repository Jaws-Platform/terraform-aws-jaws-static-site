variable "name" {
  description = "Zone name as a lowercase FQDN without a trailing dot, for example `example.com`."
  type        = string

  validation {
    condition     = can(regex("^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\\.)+[a-z]{2,63}$", var.name))
    error_message = "name must be a lowercase FQDN without a trailing dot (e.g. `example.com`)."
  }
}

variable "comment" {
  description = "Zone comment. State who owns the zone and who owns its records, for example `Zone managed by acme/acme-infra; each site's stack manages its own records`."
  type        = string

  validation {
    condition     = length(trimspace(var.comment)) > 0 && length(var.comment) <= 256
    error_message = "comment must be a non-empty string of at most 256 characters."
  }
}

variable "caa_issuers" {
  description = "Certificate authorities allowed to issue for the zone and its subdomains, as CAA `issue` domains. The default is the four Amazon CAs that ACM needs. An empty list creates no CAA record."
  type        = list(string)
  default     = ["amazon.com", "amazontrust.com", "awstrust.com", "amazonaws.com"]

  validation {
    condition     = alltrue([for i in var.caa_issuers : can(regex("^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\\.)+[a-z]{2,63}$", i))])
    error_message = "every CAA issuer must be a bare lowercase domain without quotes (e.g. `amazon.com`)."
  }
}

variable "caa_ttl" {
  description = "TTL in seconds of the CAA record."
  type        = number
  default     = 300

  validation {
    condition     = var.caa_ttl >= 0 && floor(var.caa_ttl) == var.caa_ttl
    error_message = "caa_ttl must be a non-negative whole number of seconds."
  }
}

variable "txt_records" {
  description = "Zone-level TXT records that belong to the zone owner rather than to a project, such as domain-verification tokens (`_github-pages-challenge-<user>`) or SPF. Keyed by the record name relative to the zone (`@` for the apex); each value is the list of strings for that record. Pass bare strings of 1 to 2048 characters without a double quote; the AWS provider adds the quotes Route 53 wants, and the module splits a string over 255 characters into the 255-character chunks Route 53 requires (a 4096-bit DKIM key is about 800 characters)."
  type        = map(list(string))
  default     = {}

  validation {
    condition = alltrue([
      for k, _ in var.txt_records :
      k == "@" || (
        can(regex("^[a-z0-9_]([a-z0-9_-]{0,61}[a-z0-9_])?(\\.[a-z0-9_]([a-z0-9_-]{0,61}[a-z0-9_])?)*$", k))
        && k != var.name && !endswith(k, ".${var.name}")
      )
    ])
    error_message = "every txt_records key must be `@` or a lowercase record name relative to the zone (e.g. `_github-pages-challenge-octocat`), not a FQDN."
  }

  validation {
    condition     = alltrue([for _, values in var.txt_records : length(values) > 0])
    error_message = "every txt_records entry needs at least one string."
  }

  validation {
    condition     = alltrue([for _, values in var.txt_records : alltrue([for s in values : length(s) > 0 && length(s) <= 2048 && !strcontains(s, "\"")])])
    error_message = "every TXT string must be 1 to 2048 characters and contain no double quotes; the AWS provider adds the quotes Route 53 needs, and the module splits a string over 255 characters."
  }
}

variable "txt_ttl" {
  description = "TTL in seconds of the TXT records."
  type        = number
  default     = 300

  validation {
    condition     = var.txt_ttl >= 0 && floor(var.txt_ttl) == var.txt_ttl
    error_message = "txt_ttl must be a non-negative whole number of seconds."
  }
}

variable "mx_records" {
  description = "Zone-level MX records, keyed by the record name relative to the zone (`@` for the apex); each value is the list of mail exchangers for that name. Hosts are lowercase without a trailing dot, for example `mx.example.net`."
  type        = map(list(object({ priority = number, host = string })))
  default     = {}

  validation {
    condition = alltrue([
      for k, _ in var.mx_records :
      k == "@" || (
        can(regex("^[a-z0-9_]([a-z0-9_-]{0,61}[a-z0-9_])?(\\.[a-z0-9_]([a-z0-9_-]{0,61}[a-z0-9_])?)*$", k))
        && k != var.name && !endswith(k, ".${var.name}")
      )
    ])
    error_message = "every mx_records key must be `@` or a lowercase record name relative to the zone (e.g. `mail`), not a FQDN."
  }

  validation {
    condition     = alltrue([for _, values in var.mx_records : length(values) > 0])
    error_message = "every mx_records entry needs at least one mail exchanger."
  }

  validation {
    condition     = alltrue([for _, values in var.mx_records : alltrue([for v in values : v.priority >= 0 && v.priority <= 65535 && floor(v.priority) == v.priority])])
    error_message = "every MX priority must be a whole number from 0 to 65535."
  }

  validation {
    condition     = alltrue([for _, values in var.mx_records : alltrue([for v in values : can(regex("^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\\.)+[a-z]{2,63}$", v.host))])])
    error_message = "every MX host must be a lowercase FQDN without a trailing dot (e.g. `mx.example.net`), so Route 53's read-back matches the configuration."
  }
}

variable "mx_ttl" {
  description = "TTL in seconds of the MX records."
  type        = number
  default     = 300

  validation {
    condition     = var.mx_ttl >= 0 && floor(var.mx_ttl) == var.mx_ttl
    error_message = "mx_ttl must be a non-negative whole number of seconds."
  }
}

variable "name_tag" {
  description = "Value of the zone's `Name` tag. Left `null`, it falls back to `name`. Set it to an existing zone's current `Name` tag to adopt the zone without a tag change."
  type        = string
  default     = null
}

variable "component" {
  description = "Value of the `Component` tag on the zone."
  type        = string
  default     = "dns"

  validation {
    condition     = length(var.component) > 0
    error_message = "component must not be empty."
  }
}
