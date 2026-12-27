package gcp

import (
	"context"
	"slices"
	"strings"

	cerrors "github.com/stackshy/cloudemu/v2/errors"
	"github.com/stackshy/cloudemu/v2/server"
	"github.com/stackshy/cloudemu/v2/server/wire/gcprest"
	crmdriver "github.com/stackshy/cloudemu/v2/services/resourcemanager/driver"
	"github.com/stackshy/cloudemu/v2/services/scope"
)

// containerChecker refuses a call in a project that does not exist or is
// pending deletion, before any service looks at the resource. The route says how
// its API words the refusal.
type containerChecker struct {
	projects scope.Containers // nil accepts every project id
}

func newContainerChecker(d *Drivers) containerChecker {
	projects, _ := d.ResourceManager.(scope.Containers)

	return containerChecker{projects: projects}
}

// Check implements server.ContainerChecker.
func (k containerChecker) Check(ctx context.Context, c *server.Call) error {
	project := c.Scope.Project
	if k.projects == nil || project == "" || project == "-" || project == "_" {
		return nil
	}

	err := crmdriver.CheckProject(ctx, k.projects, project)
	if err == nil {
		return nil
	}

	words := c.Route.MissingProject
	deleted := cerrors.ReasonOf(err) == crmdriver.ReasonProjectPendingDeletion

	switch {
	case words != nil && words.Answers != nil && words.Answers(c.Resource):
		return nil
	case deleted && (words == nil || !words.HidesDeleted):
		return projectDenied(c, "Project #"+k.number(ctx, project)+" has been deleted.")
	case words == nil:
		return projectDenied(c, "Permission denied on resource project "+project+".")
	default:
		return cerrors.New(words.Code, strings.ReplaceAll(words.Message, "{project}", project))
	}
}

// projectDenied is the refusal most Google APIs share: 403 PERMISSION_DENIED
// with an ErrorInfo that names the API, which does not tell a missing project
// from one the caller may not see.
// https://cloud.google.com/iam/docs/permission-error-messages
func projectDenied(c *server.Call, msg string) error {
	return cerrors.New(cerrors.PermissionDenied, msg).
		WithDetails(gcprest.DeniedConsumer{Project: c.Scope.Project, Service: auditService(c.Handler, c.Resource)})
}

func pathSegments(path string) []string { return strings.Split(strings.Trim(path, "/"), "/") }

// pathProject splits the segments of an API path at projects/{p}, which follows
// the version: "/v1/projects/{p}/topics", "/compute/v1/projects/{p}/zones". An
// object name that holds "projects" is not one.
func pathProject(segs []string) (project string, ok bool) {
	i := slices.Index(segs, projectsSegment)
	if i < 1 || i+1 >= len(segs) || !isAPIVersion(segs[i-1]) {
		return "", false
	}

	project = segs[i+1]
	// "{p}:{verb}" ends a Resource Manager path. A domain-scoped project id
	// ("example.com:id") has a dot before its colon.
	if name, _, found := strings.Cut(project, ":"); found && i+2 == len(segs) && !strings.Contains(name, ".") {
		project = name
	}

	return project, project != ""
}

func isAPIVersion(seg string) bool {
	return seg == "beta" || seg == "alpha" || (len(seg) > 1 && seg[0] == 'v' && seg[1] >= '0' && seg[1] <= '9')
}

// number is the number of project, or its id when it does not exist.
func (k containerChecker) number(ctx context.Context, project string) string {
	if crm, ok := k.projects.(crmdriver.ResourceManager); ok {
		if p, err := crm.GetProject(ctx, project); err == nil {
			return p.Number
		}
	}

	return project
}
