cd contrib/terraform || exit 1
CLOUDEMU_TF_LEG=azure CLOUDEMU_REQUIRE_TOOLS=tofu go test -count=1 -parallel 4 -timeout 40m .
