set -e
go build -o /tmp/cloudemu ./cmd/cloudemu
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 ./cmd/cloudemu -run 'Golden|RoundTrip|Roundtrip|Container|Persist'
/tmp/cloudemu serve > /tmp/serve.log 2>&1 &
sleep 4; mkdir -p /tmp/tf; cd /tmp/tf
cat > main.tf <<'TF'
terraform { required_providers { google = { source = "hashicorp/google", version = "~> 6.0" } } }
variable "size" { default = 1 }
provider "google" {
  project = "mock-project"
  region  = "us-central1"
  access_token = "fake"
  compute_custom_endpoint = "http://127.0.0.1:4569/compute/v1/"
}
resource "google_compute_instance_template" "t" {
  name         = "tpl"
  machine_type = "e2-small"
  labels       = { env = "dev" }
  disk {
    source_image = "debian-cloud/debian-12"
    boot         = true
  }
  network_interface { network = "default" }
}
resource "google_compute_instance_group_manager" "m" {
  name               = "mig"
  zone               = "us-central1-a"
  base_instance_name = "vm"
  target_size        = var.size
  version { instance_template = google_compute_instance_template.t.self_link_unique }
}
TF
export HTTPS_PROXY= HTTP_PROXY=
tofu init -no-color > init.log || { tail -20 init.log; exit 1; }
tofu apply -no-color -auto-approve | tail -15
tofu plan -no-color -detailed-exitcode | tail -5
tofu plan -no-color -detailed-exitcode > /dev/null
tofu apply -no-color -auto-approve -var size=3 | tail -5
tofu plan -no-color -detailed-exitcode -var size=3 > /dev/null
tofu destroy -no-color -auto-approve -var size=3 | tail -4
test "$(curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:4569/compute/v1/projects/mock-project/global/instanceTemplates/tpl)" = 404
echo TF-OK
