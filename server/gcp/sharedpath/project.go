package sharedpath

import (
	cerrors "github.com/stackshy/cloudemu/v2/errors"
	"github.com/stackshy/cloudemu/v2/server"
	"github.com/stackshy/cloudemu/v2/server/wire/gcprest"
)

// RefuseProject words the refusal of a project as most Google APIs do: 403
// PERMISSION_DENIED with an ErrorInfo that names service, which does not tell a
// missing project from one the caller may not see.
// https://cloud.google.com/iam/docs/permission-error-messages
func RefuseProject(service string, p *server.MissingProject) error {
	msg := "Permission denied on resource project " + p.ID + "."
	if p.Deleted {
		msg = "Project #" + p.Number + " has been deleted."
	}

	return cerrors.New(cerrors.PermissionDenied, msg).WithDetails(gcprest.DeniedConsumer{Project: p.ID, Service: service})
}

// refuseComputeProject answers a missing project with 404 notFound.
// https://cloud.google.com/compute/docs/reference/rest/v1/errors
func refuseComputeProject(p *server.MissingProject) error {
	if p.Deleted {
		return RefuseProject(Compute, p)
	}

	return cerrors.New(cerrors.NotFound, "The resource 'projects/"+p.ID+"' was not found")
}

// ComputeAPI gives routes the codec and the project refusal of the compute API.
func ComputeAPI(routes []server.Route) []server.Route {
	return server.WithCodec(gcprest.LegacyAPI, server.WithProjectRefusal(refuseComputeProject, routes))
}
