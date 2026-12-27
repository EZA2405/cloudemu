set +e +o pipefail; set -u
# terraform
BASE=ee7d7eb25; W=/tmp/gate; mkdir -p $W/home $W/gp; REPO=$PWD
git rev-parse -q --verify $BASE^{commit} >/dev/null || git fetch -q origin development
git worktree add -q --detach $W/src-base $BASE
go build -o $W/head ./cmd/cloudemu || exit 1
(cd $W/src-base && go build -buildvcs=false -o $W/base ./cmd/cloudemu) || exit 1
cd $W; mkdir tf; cat > tf/main.tf <<'T'
terraform {
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "6.50.0"
    }
  }
}
variable "p" { default = "tf-proj-1" }
variable "d" { default = "one" }
locals { g = "http://127.0.0.1:4569" }
provider "google" {
  access_token = "fake"
  region = "us-central1"
  zone = "us-central1-a"
  user_project_override = false
  resource_manager_custom_endpoint = "${local.g}/"
  resource_manager_v3_custom_endpoint = "${local.g}/v3/"
  service_usage_custom_endpoint = "${local.g}/"
  cloud_billing_custom_endpoint = "${local.g}/v1/"
  compute_custom_endpoint = "${local.g}/compute/v1/"
  storage_custom_endpoint = "${local.g}/storage/v1/"
  pubsub_custom_endpoint = "${local.g}/v1/"
  secret_manager_custom_endpoint = "${local.g}/v1/"
  iam_custom_endpoint = "${local.g}/v1/"
  cloud_tasks_custom_endpoint = "${local.g}/v2/"
  cloud_scheduler_custom_endpoint = "${local.g}/v1/"
  dns_custom_endpoint = "${local.g}/dns/v1/"
  kms_custom_endpoint = "${local.g}/v1/"
  artifact_registry_custom_endpoint = "${local.g}/v1/"
  big_query_custom_endpoint = "${local.g}/bigquery/v2/"
  cloud_run_v2_custom_endpoint = "${local.g}/v2/"
  vertex_ai_custom_endpoint = "${local.g}/v1/"
  logging_custom_endpoint = "${local.g}/v2/"
  redis_custom_endpoint = "${local.g}/v1/"
}
resource "google_project" "p" {
  project_id = var.p
  name = "TF ${var.d}"
  org_id = "123456789"
  deletion_policy = "DELETE"
  labels = { a = var.d }
}
resource "google_project_service" "s" {
  for_each = toset(["compute.googleapis.com", "pubsub.googleapis.com", "aiplatform.googleapis.com"])
  project = google_project.p.project_id
  service = each.key
  disable_on_destroy = var.d == "two"
}
locals { proj = google_project.p.project_id }
data "google_compute_network" "d" {
  name = "default"
  depends_on = [google_project.p]
  project = local.proj
}
data "google_compute_subnetwork" "d" {
  name = "default"
  depends_on = [google_project.p]
  project = local.proj
}
resource "google_compute_network" "c" {
  name = "custom"
  project = local.proj
  auto_create_subnetworks = false
}
resource "google_compute_subnetwork" "c" {
  name = "sub"
  project = local.proj
  network = google_compute_network.c.id
  ip_cidr_range = "10.5.0.0/24"
}
resource "google_compute_network" "a" {
  name = "auto"
  project = local.proj
  auto_create_subnetworks = true
}
resource "google_compute_instance" "vm" {
  for_each = { d = "default", a = google_compute_network.a.id }
  name = "vm-${each.key}"
  project = local.proj
  machine_type = "e2-micro"
  tags = ["web", var.d]
  boot_disk {
    initialize_params { image = "debian-cloud/debian-12" }
  }
  network_interface { network = each.value }
}
resource "google_compute_instance" "vc" {
  name = "vm-c"
  project = local.proj
  machine_type = "e2-micro"
  boot_disk {
    initialize_params { image = "debian-cloud/debian-12" }
  }
  network_interface { subnetwork = google_compute_subnetwork.c.id }
}
resource "google_compute_firewall" "f" {
  name = "fw"
  project = local.proj
  network = google_compute_network.c.name
  priority = var.d == "one" ? 1000 : 5
  description = var.d
  allow {
    protocol = "tcp"
    ports = ["80", "8000-9000"]
  }
  allow { protocol = "icmp" }
  source_ranges = ["10.0.0.0/8"]
  target_tags = ["web"]
  log_config { metadata = "INCLUDE_ALL_METADATA" }
}
resource "google_compute_firewall" "e" {
  name = "fw-egress"
  project = local.proj
  network = "default"
  direction = "EGRESS"
  disabled = var.d == "two"
  deny { protocol = "all" }
}
resource "google_compute_firewall" "sa" {
  name = "fw-sa"
  project = local.proj
  network = google_compute_network.a.id
  allow { protocol = "tcp" }
  source_tags = var.d == "one" ? ["x"] : ["y", "z"]
}
resource "google_storage_bucket" "b" {
  name = "tf-bucket-1"
  project = local.proj
  location = "US"
}
resource "google_pubsub_topic" "t" {
  name = "topic-t"
  project = local.proj
}
resource "google_secret_manager_secret" "s" {
  secret_id = "s"
  project = local.proj
  replication { 
    auto {} 
  }
}
resource "google_service_account" "sa" {
  account_id = "sa-tf-1"
  project = local.proj
}
resource "google_project_iam_member" "m" {
  project = local.proj
  role = "roles/viewer"
  member = google_service_account.sa.member
}
resource "google_cloud_tasks_queue" "q" {
  name = "q"
  location = "us-central1"
  project = local.proj
}
resource "google_dns_managed_zone" "z" {
  name = "z"
  dns_name = "ex.com."
  project = local.proj
}
resource "google_artifact_registry_repository" "r" {
  repository_id = "r"
  format = "DOCKER"
  location = "us-central1"
  project = local.proj
}
resource "google_bigquery_dataset" "ds" {
  dataset_id = "ds"
  project = local.proj
}
resource "google_vertex_ai_dataset" "v" {
  display_name = "v ${var.d}"
  metadata_schema_uri = "gs://google-cloud-aiplatform/schema/dataset/metadata/image_1.0.0.yaml"
  region = "us-central1"
  project = local.proj
}
resource "google_vertex_ai_endpoint" "e" {
  name = "123"
  display_name = "e ${var.d}"
  location = "us-central1"
  project = local.proj
}
T
mkdir ghost; sed -n '1,/^resource "google_project" "p"/p' tf/main.tf | sed '$d' > ghost/main.tf; cat >> ghost/main.tf <<'T'
resource "google_pubsub_topic" "t" {
  name = "topic-t"
  project = "ghost-1"
}
resource "google_storage_bucket" "b" {
  name = "gb-1"
  project = "ghost-1"
  location = "US"
}
resource "google_compute_network" "n" {
  name = "n"
  project = "ghost-1"
}
resource "google_secret_manager_secret" "s" {
  secret_id = "s"
  project = "ghost-1"
  replication { 
    auto {} 
  }
}
resource "google_project_service" "x" {
  project = "ghost-1"
  service = "run.googleapis.com"
}
T
sed '/^resource "google_project" "p"/,/^}/d; s/google_project.p.project_id/"cloudemu-local"/' tf/main.tf > /dev/null
export HOME=$W/home GOOGLE_APPLICATION_CREDENTIALS= CLOUDSDK_CONFIG=$W/gcloud TF_PLUGIN_CACHE_DIR=$W/gp
(cd tf && tofu init -no-color | tail -2); (cd ghost && tofu init -no-color | tail -2)
export HTTPS_PROXY=http://127.0.0.1:9 HTTP_PROXY=http://127.0.0.1:9 NO_PROXY=127.0.0.1,localhost
t() { echo "\$ tofu $*"; timeout 400 tofu "$@" -no-color -input=false > o.log 2>&1; echo "  [rc=$?]"; grep -E '^Error|│ Error|Error:|Plan:|complete!|No changes|will be (updated|destroyed)|must be replaced|^ +(~|-/\+) ' o.log | cut -c1-420 | head -60; }
for S in head base; do echo "=== side $S"; $W/$S serve --providers gcp > srv-$S.log 2>&1 & SP=$!; for i in $(seq 60); do curl -s -o /dev/null http://127.0.0.1:4569/_cloudemu/health && break; sleep 0.3; done
rm -f tf/terraform.tfstate* ghost/terraform.tfstate*
(cd ghost; t apply -auto-approve)
(cd tf; t apply -auto-approve; t plan -detailed-exitcode; t apply -auto-approve -var d=two; t plan -detailed-exitcode -var d=two; tofu import -no-color -var d=two 'google_compute_firewall.none' x 2>&1 | tail -1; t destroy -auto-approve -var d=two; t apply -auto-approve; t apply -auto-approve -var p=tf-proj-2; L=20 t destroy -auto-approve -var p=tf-proj-2 )
curl -s http://127.0.0.1:4569/v1/projects/tf-proj-1; kill $SP; wait $SP; tail -c 600 srv-$S.log; done
exit 0
