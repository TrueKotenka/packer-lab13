packer {
  required_plugins {
    qemu = {
      source  = "github.com/hashicorp/qemu"
      version = "= 1.1.4"
    }
    ansible = {
      source  = "github.com/hashicorp/ansible"
      version = "= 1.1.4"
    }
  }
}

variable "work" {
  type    = string
  default = env("LAB_RUN")
}

variable "accel" {
  type    = string
  default = env("LAB_ACCEL")
}

variable "base_image" {
  type    = string
  default = env("LAB_BASE")
}

variable "base_sha512" {
  type    = string
  default = env("LAB_SUM")
}

source "qemu" "debian" {
  iso_url          = var.base_image
  iso_checksum     = "sha512:${var.base_sha512}"
  disk_image       = true
  use_backing_file = false
  disk_size        = "5G"
  format           = "qcow2"
  output_directory = "${var.work}/image"
  vm_name          = "lab13.qcow2"
  accelerator      = var.accel
  cpu_model        = var.accel == "kvm" ? "host" : "max"
  cpus             = 2
  memory           = 1536
  headless         = true
  net_device       = "virtio-net-pci"
  disk_interface   = "virtio"
  qemuargs = [
    ["-serial", "file:${var.work}/build-serial.log"],
    ["-netdev", "user,id=user.0,hostfwd=tcp:127.0.0.1:{{ .SSHHostPort }}-:22"]
  ]

  cd_label = "cidata"
  cd_content = {
    "meta-data" = "instance-id: lab13-build\nlocal-hostname: lab13-build\n"
    "user-data" = <<-DATA
      #cloud-config
      ssh_pwauth: false
      ssh_authorized_keys:
        - ${trimspace(file("${var.work}/build_key.pub"))}
    DATA
  }

  ssh_username         = "debian"
  ssh_private_key_file = "${var.work}/build_key"
  ssh_timeout          = "12m"
  shutdown_timeout     = "3m"
  shutdown_command     = "sudo /usr/local/sbin/lab13-seal"
}

build {
  name    = "lab13"
  sources = ["source.qemu.debian"]

  provisioner "ansible" {
    playbook_file   = "ansible/bake.yml"
    user            = "debian"
    use_proxy       = false
    extra_arguments = ["-e", "ansible_python_interpreter=/usr/bin/python3"]
    ansible_env_vars = [
      "ANSIBLE_HOST_KEY_CHECKING=False",
      "ANSIBLE_PIPELINING=True",
      "ANSIBLE_NOCOLOR=True"
    ]
  }
}
