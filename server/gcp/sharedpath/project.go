package sharedpath

import (
	cerrors "github.com/stackshy/cloudemu/v2/errors"
	"github.com/stackshy/cloudemu/v2/server"
	"github.com/stackshy/cloudemu/v2/server/wire/gcprest"
)

// ComputeAPI gives routes the codec of the compute API and its 404 notFound for
// a missing project.
// https://cloud.google.com/compute/docs/reference/rest/v1/errors
func ComputeAPI(routes []server.Route) []server.Route {
	return server.WithCodec(gcprest.LegacyAPI, server.WithProjectRefusal(&server.ProjectRefusal{
		Code: cerrors.NotFound, Message: "The resource 'projects/{project}' was not found",
	}, routes))
}
