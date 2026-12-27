package gcp

import (
	"context"
	"slices"
	"strings"

	cerrors "github.com/stackshy/cloudemu/v2/errors"
	"github.com/stackshy/cloudemu/v2/server"
	"github.com/stackshy/cloudemu/v2/server/gcp/sharedpath"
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

	missing := &server.MissingProject{
		ID: project, Number: k.number(ctx, project), Path: c.Resource,
		Deleted: cerrors.ReasonOf(err) == crmdriver.ReasonProjectPendingDeletion,
	}

	if c.Route.RefuseProject != nil {
		return c.Route.RefuseProject(missing)
	}

	return sharedpath.RefuseProject(auditService(c.Handler, c.Resource), missing)
}

func pathSegments(path string) []string { return strings.Split(strings.Trim(path, "/"), "/") }

// pathProject splits the segments of an API path at projects/{p}, which follows
// the version: "/v1/projects/{p}/topics", "/compute/v1/projects/{p}/zones". An
// object name that holds "projects" is not one.
func pathProject(segs []string) (project string, rest []string, ok bool) {
	i := slices.Index(segs, projectsSegment)
	if i < 1 || i+1 >= len(segs) || !isAPIVersion(segs[i-1]) {
		return "", nil, false
	}

	project, rest = segs[i+1], segs[i+2:]
	// "{p}:{verb}" ends a Resource Manager path. A domain-scoped project id
	// ("example.com:id") has a dot before its colon.
	if name, _, found := strings.Cut(project, ":"); found && len(rest) == 0 && !strings.Contains(name, ".") {
		project = name
	}

	return project, rest, project != ""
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
