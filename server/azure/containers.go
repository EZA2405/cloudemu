package azure

import (
	"context"
	"strings"

	cerrors "github.com/stackshy/cloudemu/v2/errors"
	"github.com/stackshy/cloudemu/v2/server"
	"github.com/stackshy/cloudemu/v2/server/azure/providers"
	"github.com/stackshy/cloudemu/v2/server/azure/resourcegroups"
	"github.com/stackshy/cloudemu/v2/server/wire/azurearm"
)

// containerChecker checks the containers of a resource before its handler
// runs: the subscription must have the resource provider registered, and the
// resource group must exist. ARM does both before it looks at the type.
type containerChecker struct {
	registrations *providers.Handler
	groups        *resourcegroups.Handler
}

func newContainerChecker(p *providers.Handler, rg *resourcegroups.Handler) containerChecker {
	return containerChecker{registrations: p, groups: rg}
}

// Check implements server.ContainerChecker.
func (k containerChecker) Check(_ context.Context, c *server.Call) error {
	if !isControlPlane(c.Resource) {
		return nil
	}

	rp, ok := azurearm.ParsePath(c.Resource)
	if !ok || rp.Provider == "" {
		return nil
	}

	if needsRegistration(c.Operation, rp.Provider, c.Resource) {
		if ok, msg := k.registrations.AdmitWrite(rp.Subscription, rp.Provider); !ok {
			return cerrors.NewReason(cerrors.FailedPrecondition, azurearm.ReasonNotRegistered, msg)
		}
	}

	return k.checkGroup(rp.Subscription, rp.ResourceGroup)
}

// checkGroup checks the resource group a resource lives in. A call on the
// group itself has no provider and does not get here, so a group can always be
// created.
func (k containerChecker) checkGroup(subscription, group string) error {
	if group == "" || k.groups.Exists(subscription, group) {
		return nil
	}

	return cerrors.NewReasonf(cerrors.NotFound, azurearm.ReasonResourceGroupNotFound,
		"Resource group '%s' could not be found.", group)
}

// isControlPlane reports whether a request path is an ARM control-plane path
// (under /subscriptions/). Data-plane URLs (blob/queue/table/Cosmos data) do
// not carry this prefix, so the containers and locks stages leave them alone.
func isControlPlane(urlPath string) bool {
	return strings.HasPrefix(strings.ToLower(urlPath), "/subscriptions/")
}
