variable "subscription_id" {
  description = "The subscription that DecentAI runs in."
  type        = string
}

variable "location" {
  description = "Where everything runs, such as northeurope. It has Azure DocumentDB."
  type        = string
}

variable "ssh_public_key" {
  description = "Your SSH public key, which opens a shell on the machines."
  type        = string
}

variable "ssh_source" {
  description = "Where SSH may come from: an address range, such as 203.0.113.0/24."
  type        = string
}

variable "name" {
  description = "The start of every name here, and the resource group's name."
  type        = string
  default     = "decentai"
  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{0,14}[a-z0-9]$", var.name))
    error_message = "A name is 2 to 16 lower-case letters, digits and dashes, starting with a letter."
  }
}

variable "domain" {
  description = "Where people reach DecentAI, such as ai.example.com. It points at the load balancer's address, which the outputs give, unless the zone below holds it."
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
  description = "An Azure DNS zone that holds the domain, which is then pointed at the load balancer: its name and its resource group. Left out, you point it."
  type        = object({ name = string, resource_group = string })
  default     = null
}

variable "decentai_version" {
  description = "The version that a machine is made with. A machine that runs is upgraded on itself."
  type        = string
  default     = "1.0.0"
  validation {
    condition     = can(regex("^\\d+\\.\\d+\\.\\d+$", var.decentai_version))
    error_message = "A version, such as 1.0.0."
  }
}

variable "main_machines" {
  description = "Machines that serve people: each runs a controller, a monitor, an api node and an edge. Without a licence a deployment runs one api node: the second machine's waits until a licence lets it in."
  type        = number
  default     = 1
  validation {
    condition     = var.main_machines >= 1 && var.main_machines <= 100 && floor(var.main_machines) == var.main_machines
    error_message = "From 1 to 100."
  }
}

variable "main_machine_type" {
  description = "Each main machine's type: 4 GB of memory at least. ARM works too, such as Standard_D2ps_v6."
  type        = string
  default     = "Standard_D2as_v5"
}

variable "worker_machines" {
  description = "Machines that do the work: each runs a runtime and a sandbox. Without a licence a deployment runs one of each."
  type        = number
  default     = 1
  validation {
    condition     = var.worker_machines >= 0 && var.worker_machines <= 1000 && floor(var.worker_machines) == var.worker_machines
    error_message = "From 0 to 1000."
  }
}

variable "worker_machine_type" {
  description = "Each worker's type: 4 GB of memory at least. ARM works too, such as Standard_D2ps_v6."
  type        = string
  default     = "Standard_D2as_v5"
}

variable "worker_kinds" {
  description = "The nodes that each worker runs."
  type        = list(string)
  default     = ["runtime", "sandbox"]
  validation {
    condition     = length(var.worker_kinds) > 0 && alltrue([for kind in var.worker_kinds : contains(["runtime", "sandbox"], kind)])
    error_message = "runtime, sandbox, or both."
  }
}

variable "api_variables" {
  description = "More variables of the api nodes, read when the deployment is made, such as the server that sends mail: API_MAIL_SERVER, API_MAIL_FROM, API_MAIL_USERNAME, API_MAIL_PASSWORD."
  type        = map(string)
  default     = {}
  sensitive   = true
}

variable "protect" {
  description = "Keeps the databases and the files from being deleted. To delete everything, apply with false first, and then destroy."
  type        = bool
  default     = true
}

variable "zones" {
  description = "The zones of the location that the machines are spread over. None, [], where it has none."
  type        = list(string)
  default     = ["1", "2", "3"]
}

variable "database_tier" {
  description = "How large each of the two databases is, such as M10, M20 or M30. It may be changed later."
  type        = string
  default     = "M10"
}

variable "database_disk" {
  description = "Each database's disk, in GB. It may grow later, and never shrink."
  type        = number
  default     = 32
}

variable "database_standby" {
  description = "Keeps a second copy of each database in another zone, which takes over when the first is lost. It needs M30 or larger."
  type        = bool
  default     = false
}

variable "files_replication" {
  description = "How Azure keeps the files: LRS, three copies in one place, or ZRS, in three zones."
  type        = string
  default     = "LRS"
  validation {
    condition     = contains(["LRS", "ZRS", "GRS", "GZRS"], var.files_replication)
    error_message = "LRS, ZRS, GRS or GZRS."
  }
}
