variable "project_id" {
  description = "The project that DecentAI runs in."
  type        = string
}

variable "zone" {
  description = "Where the machines run, such as europe-west1-b. Its region is the zone's name without its last part."
  type        = string
  default     = "europe-west1-b"
}

variable "name" {
  description = "The start of every name here, and of the secrets in Secret Manager: no other secret of the project may start with it."
  type        = string
  default     = "decentai"
  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{0,18}[a-z0-9]$", var.name))
    error_message = "A name is 2 to 20 lower-case letters, digits and dashes, starting with a letter."
  }
}

variable "domain" {
  description = "Where people reach DecentAI, such as ai.example.com. It points at the machine's address, which the outputs give, unless the Cloud DNS zone below holds it."
  type        = string
  validation {
    condition     = can(regex("^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\\.)+[a-z]{2,63}$", var.domain))
    error_message = "A domain name in lower case, such as ai.example.com."
  }
}

variable "email" {
  description = "The root user's email. Let's Encrypt is given it too, for the domain's certificate."
  type        = string
  validation {
    condition     = can(regex("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$", var.email))
    error_message = "An email address."
  }
}

variable "dns_zone" {
  description = "A Cloud DNS managed zone of the project that holds the domain, which is then pointed at the machine. Empty, you point it."
  type        = string
  default     = ""
}

variable "decentai_version" {
  description = "The version installed when the machines are made. A machine is upgraded on itself later, with install.sh and `decentai upgrade`."
  type        = string
  default     = "1.0.4"
  validation {
    condition     = can(regex("^\\d+\\.\\d+\\.\\d+$", var.decentai_version))
    error_message = "A version, such as 1.0.4."
  }
}

variable "machine_type" {
  description = "The machine runs every kind of node: 8 GB of memory at least. t2a is ARM (Ampere), in a few regions only."
  type        = string
  default     = "e2-standard-2"
  validation {
    condition     = contains(["e2-standard-2", "e2-standard-4", "e2-standard-8", "n2d-standard-2", "n2d-standard-4", "n2d-standard-8", "t2a-standard-2", "t2a-standard-4", "t2a-standard-8"], var.machine_type)
    error_message = "One of e2-standard-2, -4, -8; n2d-standard-2, -4, -8; t2a-standard-2, -4, -8."
  }
}

variable "disk_size" {
  description = "The machine's disk, in GB, which holds the database and every node's data."
  type        = number
  default     = 40
  validation {
    condition     = var.disk_size >= 20 && var.disk_size <= 2000
    error_message = "From 20 to 2000 GB."
  }
}

variable "workers" {
  description = "Machines that add runtimes and sandboxes. Without a licence a deployment runs one node of each kind, which the machine runs already: a worker's nodes are kept out until a licence lets them in."
  type        = number
  default     = 0
  validation {
    condition     = var.workers >= 0 && var.workers <= 100 && floor(var.workers) == var.workers
    error_message = "From 0 to 100."
  }
}

variable "worker_machine_type" {
  description = "Each worker's type. t2a is ARM (Ampere), in a few regions only."
  type        = string
  default     = "e2-standard-2"
  validation {
    condition     = contains(["e2-standard-2", "e2-standard-4", "e2-standard-8", "n2d-standard-2", "n2d-standard-4", "n2d-standard-8", "t2a-standard-2", "t2a-standard-4", "t2a-standard-8"], var.worker_machine_type)
    error_message = "One of e2-standard-2, -4, -8; n2d-standard-2, -4, -8; t2a-standard-2, -4, -8."
  }
}

variable "worker_kinds" {
  description = "The nodes each worker runs."
  type        = list(string)
  default     = ["runtime", "sandbox"]
  validation {
    condition     = length(var.worker_kinds) > 0 && alltrue([for kind in var.worker_kinds : contains(["runtime", "sandbox"], kind)])
    error_message = "runtime, sandbox, or both."
  }
}

variable "ssh_source_ranges" {
  description = "Where SSH may come from. Google's own range for IAP, which `gcloud compute ssh --tunnel-through-iap` and the console's SSH come through, unless you say otherwise."
  type        = list(string)
  default     = ["35.235.240.0/20"]
}
