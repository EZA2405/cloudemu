package gcprest

import (
	"strings"

	cerrors "github.com/stackshy/cloudemu/v2/errors"
)

// ProjectRefusal is how an API words the refusal of a project that does not
// exist or is pending deletion.
type ProjectRefusal struct {
	code cerrors.Code
	// message is the text. "{project}" in it stands for the project id.
	message string
	// hidesDeleted is set when a project pending deletion gets the same answer.
	hidesDeleted bool
	// answers reports a path whose handler answers for the project itself. Nil
	// is none.
	answers func(path string) bool
}

// MissingProject is a project a request names and cannot use.
type MissingProject struct {
	// ID and Number name the project. Number is the ID when it does not exist.
	ID, Number string
	// Deleted is set while the project is pending deletion.
	Deleted bool
	// Service is the API of the request, such as "run".
	Service string
	// Path is the URL path of the request.
	Path string
}

// Refuse returns the refusal of p, or nil when the handler answers itself. A nil
// r uses the words most Google APIs share: 403 PERMISSION_DENIED with an
// ErrorInfo that names the API, which does not tell a missing project from one
// the caller may not see.
// https://cloud.google.com/iam/docs/permission-error-messages
func (r *ProjectRefusal) Refuse(p *MissingProject) error {
	switch {
	case r != nil && r.answers != nil && r.answers(p.Path):
		return nil
	case p.Deleted && (r == nil || !r.hidesDeleted):
		return projectDenied(p, "Project #"+p.Number+" has been deleted.")
	case r == nil:
		return projectDenied(p, "Permission denied on resource project "+p.ID+".")
	default:
		return cerrors.New(r.code, strings.ReplaceAll(r.message, "{project}", p.ID))
	}
}

func projectDenied(p *MissingProject, msg string) error {
	return cerrors.New(cerrors.PermissionDenied, msg).WithDetails(DeniedConsumer{Project: p.ID, Service: p.Service})
}

// ComputeProject is the 404 notFound of Compute Engine.
// https://cloud.google.com/compute/docs/reference/rest/v1/errors
func ComputeProject() *ProjectRefusal {
	return &ProjectRefusal{code: cerrors.NotFound, message: "The resource 'projects/{project}' was not found"}
}

// StorageProject is the 400 invalid of Cloud Storage.
// https://cloud.google.com/storage/docs/json_api/v1/status-codes
func StorageProject() *ProjectRefusal {
	return &ProjectRefusal{code: cerrors.InvalidArgument, message: "Unknown project id: {project}"}
}

// PubSubProject is the 404 NOT_FOUND of Pub/Sub, for a deleted project too.
// https://cloud.google.com/pubsub/docs/reference/error-codes
func PubSubProject() *ProjectRefusal {
	return &ProjectRefusal{
		code: cerrors.NotFound,
		message: "Requested project not found or user does not have access to it (project={project}). " +
			"Make sure to specify the unique project identifier and not the Google Cloud Console display name.",
		hidesDeleted: true,
	}
}

// ResourceManagerProject is the 403 PERMISSION_DENIED of Resource Manager. Its
// handler answers for the paths answers reports.
func ResourceManagerProject(answers func(path string) bool) *ProjectRefusal {
	return &ProjectRefusal{code: cerrors.PermissionDenied, message: "The caller does not have permission", answers: answers}
}
