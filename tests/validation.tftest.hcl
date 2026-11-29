# SPDX-License-Identifier: Apache-2.0
# Values the module refuses, each at plan against a mock provider.

mock_provider "google" {
  mock_data "google_project" {
    defaults = { number = "123456789012" }
  }
}

variables {
  project_id         = "proj-test"
  region             = "europe-west1"
  hostname           = "memory.example.com"
  auth_issuer        = "https://auth.example.com"
  auth_web_client_id = "knoggin-web"
  image              = "ghcr.io/knoggin-memory/knoggin@sha256:1111111111111111111111111111111111111111111111111111111111111111"
  admin_subjects     = ["user_admin"]
}

run "refuses_an_image_by_tag" {
  command = plan
  variables {
    image = "ghcr.io/knoggin-memory/knoggin:0.1.0"
  }
  expect_failures = [var.image]
}

run "refuses_undelete_days_below_seven" {
  command = plan
  variables {
    undelete_days = 3
  }
  expect_failures = [var.undelete_days]
}

run "refuses_undelete_days_above_thirty" {
  command = plan
  variables {
    undelete_days = 31
  }
  expect_failures = [var.undelete_days]
}

run "refuses_undelete_days_not_whole" {
  command = plan
  variables {
    undelete_days = 7.5
  }
  expect_failures = [var.undelete_days]
}

run "refuses_a_hostname_with_a_scheme" {
  command = plan
  variables {
    hostname = "https://memory.example.com"
  }
  expect_failures = [var.hostname]
}

run "refuses_a_hostname_with_a_path" {
  command = plan
  variables {
    hostname = "memory.example.com/knoggin"
  }
  expect_failures = [var.hostname]
}

run "refuses_a_hostname_with_a_port" {
  command = plan
  variables {
    hostname = "memory.example.com:8443"
  }
  expect_failures = [var.hostname]
}

run "refuses_db_availability_outside_its_set" {
  command = plan
  variables {
    db_availability = "MULTI"
  }
  expect_failures = [var.db_availability]
}

run "refuses_kms_protection_level_outside_its_set" {
  command = plan
  variables {
    kms_protection_level = "EXTERNAL"
  }
  expect_failures = [var.kms_protection_level]
}

run "refuses_release_channel_outside_its_set" {
  command = plan
  variables {
    release_channel = "EXTENDED"
  }
  expect_failures = [var.release_channel]
}

run "refuses_a_name_with_upper_case" {
  command = plan
  variables {
    name = "Knoggin"
  }
  expect_failures = [var.name]
}

run "refuses_a_name_too_long" {
  command = plan
  variables {
    name = "knoggin-0123456789abc"
  }
  expect_failures = [var.name]
}

run "refuses_an_issuer_without_https" {
  command = plan
  variables {
    auth_issuer = "http://auth.example.com"
  }
  expect_failures = [var.auth_issuer]
}

run "refuses_container_memory_below_512" {
  command = plan
  variables {
    container_memory_mib = 256
  }
  expect_failures = [var.container_memory_mib]
}

run "refuses_a_master_key_rotation_of_zero_days" {
  command = plan
  variables {
    master_key_rotation_days = 0
  }
  expect_failures = [var.master_key_rotation_days]
}

run "refuses_a_proxy_image_by_tag" {
  command = plan
  variables {
    sql_proxy_image = "gcr.io/cloud-sql-connectors/cloud-sql-proxy:2.28.0"
  }
  expect_failures = [var.sql_proxy_image]
}

run "refuses_a_bad_cidr" {
  command = plan
  variables {
    network_cidrs = { nodes = "10.10.0.0/20", pods = "10.32.0.0/33", services = "10.40.0.0/20", private_services = "10.50.0.0/20" }
  }
  expect_failures = [var.network_cidrs]
}

run "refuses_a_cidr_with_host_bits" {
  command = plan
  variables {
    network_cidrs = { nodes = "10.10.0.1/20", pods = "10.32.0.0/16", services = "10.40.0.0/20", private_services = "10.50.0.0/20" }
  }
  expect_failures = [var.network_cidrs]
}

run "refuses_no_admin" {
  command = plan
  variables {
    admin_subjects = []
    admin_emails   = []
  }
  expect_failures = [google_container_cluster.this]
}
