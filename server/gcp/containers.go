package gcp

import (
	"context"
	"net/http"
	"slices"
	"strings"

	cerrors "github.com/stackshy/cloudemu/v2/errors"
	"github.com/stackshy/cloudemu/v2/server"
	"github.com/stackshy/cloudemu/v2/server/wire/gcprest"
	crmdriver "github.com/stackshy/cloudemu/v2/services/resourcemanager/driver"
	"github.com/stackshy/cloudemu/v2/services/scope"
)

const (
	pubsubService = "pubsub"
	crmService    = "cloudresourcemanager"
)

// projectChecker refuses a request in a project that does not exist or is
// pending deletion, before any service looks at the resource.
type projectChecker struct {
	projects scope.Containers
	buckets  bucketProjects // nil without Cloud Storage
	// srv finds the handler of a refused request, which tells the API whose
	// answer it gets.
	srv *server.Server
}

// newProjectChecker returns the checker of the projects in d. ok is false when d
// has none, and then every project id is accepted.
func newProjectChecker(d *Drivers, srv *server.Server) (*projectChecker, bool) {
	projects, ok := d.ResourceManager.(scope.Containers)
	if !ok {
		return nil, false
	}

	buckets, _ := d.Storage.(bucketProjects)

	return &projectChecker{projects: projects, buckets: buckets, srv: srv}, true
}

func (c *projectChecker) admit(w http.ResponseWriter, r *http.Request) (*http.Request, bool) {
	in := NormalizeAlias(r) // the router normalizes only after this check

	project := c.projectOf(in)
	if project == "" {
		return r, true
	}

	err := crmdriver.CheckProject(r.Context(), c.projects, project)
	if err == nil {
		return r, true
	}

	_, _, h := c.srv.Resolve(r)
	if h == nil { // an unknown API answers that it is not implemented
		return r, true
	}

	writeProjectError(w, auditService(h, in.URL.Path), project, c.number(r.Context(), project), err)

	return r, false
}

// projectOf returns the project the request acts in: the one in its path, the
// one a bucket is created or listed in, or the owner of the bucket it names. It
// is "" for the wildcard "-", for a request in no project and for the Resource
// Manager calls that answer for a missing or deleted project themselves.
func (c *projectChecker) projectOf(r *http.Request) string {
	segs := strings.Split(strings.Trim(r.URL.Path, "/"), "/")

	if project, rest, ok := pathProject(segs); ok {
		if len(rest) == 0 && segs[0] != computeService && !isPolicyVerb(customVerb(r.URL.Path)) {
			return ""
		}

		if project == "-" || project == "_" {
			return ""
		}

		return project
	}

	return c.bucketProject(r, segs)
}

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

// isPolicyVerb reports whether a verb on a project works on its IAM policy,
// which only an active project has.
func isPolicyVerb(verb string) bool {
	return verb == "getIamPolicy" || verb == "setIamPolicy" || verb == "testIamPermissions"
}

// bucketProject is the project of a Cloud Storage request.
func (c *projectChecker) bucketProject(r *http.Request, segs []string) string {
	if c.buckets == nil {
		return ""
	}

	i := slices.Index(segs, "b")
	if i < 1 || !isAPIVersion(segs[i-1]) { // the XML API: /{bucket}/{object}
		return c.ownerOf(r.Context(), segs[0])
	}

	if i+1 == len(segs) {
		return r.URL.Query().Get("project")
	}

	return c.ownerOf(r.Context(), segs[i+1])
}

func (c *projectChecker) ownerOf(ctx context.Context, bucket string) string {
	project, err := c.buckets.BucketProject(ctx, bucket)
	if err != nil {
		return ""
	}

	return project
}

// number is the number of project, or its id when it does not exist.
func (c *projectChecker) number(ctx context.Context, project string) string {
	if crm, ok := c.projects.(crmdriver.ResourceManager); ok {
		if p, err := crm.GetProject(ctx, project); err == nil {
			return p.Number
		}
	}

	return project
}

// writeProjectError answers for a project the way the API of service does.
//
//   - Compute Engine: 404 notFound
//     https://cloud.google.com/compute/docs/reference/rest/v1/errors
//   - Cloud Storage: 400 invalid
//     https://cloud.google.com/storage/docs/json_api/v1/status-codes
//   - Pub/Sub: 404 NOT_FOUND
//     https://cloud.google.com/pubsub/docs/reference/error-codes
//   - every other API: 403 PERMISSION_DENIED, which does not tell a missing
//     project from one the caller may not see, with an ErrorInfo
//     https://cloud.google.com/iam/docs/permission-error-messages
//
// A project pending deletion is a 403 for every API but Pub/Sub, whose 404 covers
// it.
func writeProjectError(w http.ResponseWriter, service, project, number string, err error) {
	if cerrors.ReasonOf(err) == crmdriver.ReasonProjectPendingDeletion && service != pubsubService {
		if service == computeService || service == storageService {
			w = gcprest.Legacy(w)
		}

		gcprest.WriteProjectDenied(w, service, project, "Project #"+number+" has been deleted.")

		return
	}

	switch service {
	case computeService:
		gcprest.WriteCErr(gcprest.Legacy(w), cerrors.New(cerrors.NotFound, "The resource 'projects/"+project+"' was not found"))
	case storageService:
		gcprest.WriteCErr(gcprest.Legacy(w), cerrors.New(cerrors.InvalidArgument, "Unknown project id: "+project))
	case pubsubService:
		gcprest.WriteCErr(w, cerrors.New(cerrors.NotFound, "Requested project not found or user does not have access to it (project="+
			project+"). Make sure to specify the unique project identifier and not the Google Cloud Console display name."))
	case crmService:
		gcprest.WriteCErr(w, cerrors.New(cerrors.PermissionDenied, "The caller does not have permission"))
	default:
		gcprest.WriteProjectDenied(w, service, project, "Permission denied on resource project "+project+".")
	}
}
