package azure

import (
	"context"
	"strings"

	"github.com/stackshy/cloudemu/v2/services/scope"
)

// orphans finds the resources of every service in a resource group that does
// not exist, in the list Resource Graph is made from.
type orphans struct {
	ids func(ctx context.Context) ([]string, error)
	// subscription is the one the list names for a service that does not record
	// its own: a group of any subscription then counts, by its name.
	subscription string
	named        func(group string) bool
}

var _ scope.Validator = orphans{}

// Orphans implements scope.Validator.
func (o orphans) Orphans(ctx context.Context, live scope.Containers) []string {
	ids, err := o.ids(ctx)
	if err != nil {
		return []string{"the resource list: " + err.Error()}
	}

	var out []string

	for _, id := range ids {
		segs := strings.Split(id, "/")
		// /subscriptions/{sub}/resourceGroups/{group}/providers/...
		const groupAt, minSegs = 4, 6
		if len(segs) < minSegs || !strings.EqualFold(segs[groupAt-1], "resourceGroups") {
			continue
		}

		sub, group := segs[groupAt-2], segs[groupAt]
		if _, ok := live.State(ctx, scope.Scope{Subscription: sub, ResourceGroup: group}); ok {
			continue
		}

		if sub != o.subscription || !o.named(group) {
			out = append(out, id)
		}
	}

	return out
}
