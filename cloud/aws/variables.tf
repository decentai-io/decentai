variable "region" {
  description = "Where everything runs, such as eu-west-1."
  type        = string
}

variable "name" {
  description = "The start of every name here."
  type        = string
  default     = "decentai"
  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{0,14}[a-z0-9]$", var.name))
    error_message = "A name is 2 to 16 lower-case letters, digits and dashes, starting with a letter."
  }
}

variable "domain" {
  description = "Where people reach DecentAI, such as ai.example.com. It points at the load balancer's addresses, which the outputs give, unless the zone below holds it."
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
  description = "The id of a Route 53 hosted zone that holds the domain, which is then pointed at the load balancer. Empty, you point it."
  type        = string
  default     = ""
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
  description = "Each main machine's type: 4 GB of memory at least. ARM (Graviton) works too, such as m7g.large."
  type        = string
  default     = "m7i.large"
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
  description = "Each worker's type: 4 GB of memory at least. ARM (Graviton) works too, such as m7g.large."
  type        = string
  default     = "m7i.large"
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

variable "database_instances" {
  description = "How many machines Amazon runs for each of the two databases: with 2, in two zones, one takes over when the other is lost."
  type        = number
  default     = 1
  validation {
    condition     = var.database_instances >= 1 && var.database_instances <= 16
    error_message = "From 1 to 16."
  }
}

variable "database_capacity" {
  description = "How small and how large each database's machine may become, in DocumentDB's capacity units, about 2 GB of memory each. Amazon scales it between the two by its load."
  type        = object({ least = number, most = number })
  default     = { least = 0.5, most = 16 }
}
