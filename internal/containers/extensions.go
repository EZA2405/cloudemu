package containers

import (
	"context"
	"errors"
	"slices"
	"strings"

	"github.com/stackshy/cloudemu/v2/internal/lifecycle"
	"github.com/stackshy/cloudemu/v2/internal/memstore"
	"github.com/stackshy/cloudemu/v2/services/scope"
)

// PurgeExtensions deletes what other services keep on the ARM resource armID
// and on everything under it, such as its tags at scope and its event
// subscriptions. A later resource of the same id starts without them.
func (r *Registry) PurgeExtensions(ctx context.Context, armID string) error {
	if strings.Trim(armID, "/") == "" {
		return nil
	}

	r.mu.RLock()
	members := slices.Clone(r.extensions)
	r.mu.RUnlock()

	var errs []error
	for _, m := range members {
		errs = append(errs, m.PurgeTree(ctx, armID))
	}

	return errors.Join(errs...)
}

// Reporter is what a service that deletes ARM resources embeds. Its Extensions
// tell the registry of each delete. Without ReportTo they do nothing.
type Reporter struct{ ext Extensions }

// ReportTo sets the registry that hears of the deletes. subscription is the one
// of a resource whose record and request name none.
func (r *Reporter) ReportTo(registry *Registry, subscription string) {
	r.ext = Extensions{registry: registry, subscription: subscription}
}

// Extensions reports the deletes of the service. A delete defers Deleted or
// DeletedID as its first statement, so the report runs after every lock is
// released.
func (r *Reporter) Extensions() *Extensions { return &r.ext }

// Extensions purges what other services keep on the resources of one service.
type Extensions struct {
	registry     *Registry
	subscription string
}

// Deleted reports the delete of one resource unless *err is set. kind is the
// provider and the types, such as "Microsoft.Sql/servers/databases", and names
// has a name for each type. A resource without a group has no ARM id and no
// extensions.
func (e *Extensions) Deleted(ctx context.Context, err *error, sub, rg, kind string, names ...string) {
	if rg == "" {
		return
	}

	if sub == "" {
		sub = scope.SubscriptionOr(ctx, e.subscription)
	}

	e.DeletedID(ctx, err, armID(sub, rg, kind, names))
}

// DeletedID is Deleted for a resource whose ARM id is known. An empty id is
// no report.
func (e *Extensions) DeletedID(ctx context.Context, err *error, id string) {
	if e.registry == nil || id == "" || (err != nil && *err != nil) {
		return
	}

	if c, ok := ctx.Value(collectKey{}).(*memstore.Cell[[]string]); ok {
		_ = c.Mutate(func(ids *[]string) error {
			*ids = append(*ids, id)
			return nil
		})

		return
	}

	lifecycle.Defer(ctx, func(ctx context.Context) { _ = e.registry.PurgeExtensions(ctx, id) })
}

// armID is the id of the resource names of kind: "Microsoft.X/a/b" with the
// names n and m is ".../providers/Microsoft.X/a/n/b/m".
func armID(sub, rg, kind string, names []string) string {
	provider, types, _ := strings.Cut(kind, "/")

	var b strings.Builder

	b.WriteString("/subscriptions/" + sub + "/resourceGroups/" + rg + "/providers/" + provider)

	for i, t := range strings.Split(types, "/") {
		if i < len(names) {
			b.WriteString("/" + t + "/" + names[i])
		}
	}

	return b.String()
}

type collectKey struct{}

// collectDeleted returns ctx in which reports are kept, and the function that
// purges the extensions of what was reported. The delete of a container purges
// them before the container is gone: later, they could be those of a new
// container of the same name.
func (r *Registry) collectDeleted(ctx context.Context) (collecting context.Context, purge func() error) {
	c := memstore.NewCell[[]string](nil)

	return context.WithValue(ctx, collectKey{}, c), func() error {
		var errs []error
		for _, id := range c.Load() {
			errs = append(errs, r.PurgeExtensions(ctx, id))
		}

		return errors.Join(errs...)
	}
}

// ChildID is the ARM id of the resource name of type kind under parent, or ""
// when parent is "".
func ChildID(parent, kind, name string) string {
	if parent == "" {
		return ""
	}

	return parent + "/" + kind + "/" + name
}
