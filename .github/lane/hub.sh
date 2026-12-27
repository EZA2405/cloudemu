go build -o /tmp/cloudemu ./cmd/cloudemu
F=contrib/terraform/fixtures/azure-containers-events
python3 - <<'P'
p='contrib/terraform/fixtures/azure-containers-events/main.tf'
s=open(p).read()
i=s.index('resource "azurerm_container_registry"')
s=s[:i]+'''resource "azurerm_iothub" "hub" {
  name                = "cloudemu-tf-iothub"
  resource_group_name = azurerm_resource_group.rg.name
  location            = azurerm_resource_group.rg.location
  sku {
    name     = "S1"
    capacity = 1
  }
}
'''
open(p,'w').write(s)
print(s)
P
(cd contrib/terraform && CLOUDEMU_BIN=/tmp/cloudemu CLOUDEMU_REQUIRE_TOOLS=tofu CLOUDEMU_TF_LEG=azure go test -count=1 -v -timeout 30m -run 'TestTerraformLifecycle/^(azure-containers-events)$' . 2>&1) | tail -80
