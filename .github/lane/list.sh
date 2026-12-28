cat > internal/archguard/zz_list_test.go <<'Y'
package archguard

import ("fmt";"os";"strings";"testing")

func TestZZList(t *testing.T) {
	s := repo(t)
	n := map[string]int{}
	for _, x := range handlerRuleSites(s.packages(t, prodFiles(s.files, []string{"server/"}))) {
		for _, p := range strings.Fields(os.Getenv("LISTPKG")) {
			if x.key == "server/azure/"+p { n[p]++; fmt.Println(x.pos) }
		}
	}
	fmt.Println(n)
}
Y
LISTPKG="vnet virtualmachines loadbalancer deployments images disks snapshots sshpublickeys resourcegroups resourcegraph tags dns privatedns firewall bastion applicationgateway providers containerinstances batch functions" go test -count=1 -run TestZZList -v ./internal/archguard
rm internal/archguard/zz_list_test.go
