package archguard

import "testing"

func TestZZList(t *testing.T) {
	s := repo(t)
	for _, x := range handlerRuleSites(s.packages(t, prodFiles(s.files, []string{"server/"}))) {
		t.Logf("SITE %s %s", x.key, x.pos)
	}
}
