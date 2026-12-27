// Package serviceusage implements the Service Usage v1 REST API
// (serviceusage.googleapis.com) for projects. gcloud and Terraform ask it
// whether an API is enabled before they use that API.
//
//	GET  /v1/projects/{p}/services                : services.list
//	GET  /v1/projects/{p}/services:batchGet       : services.batchGet
//	POST /v1/projects/{p}/services:batchEnable    : services.batchEnable
//	GET  /v1/projects/{p}/services/{s}            : services.get
//	POST /v1/projects/{p}/services/{s}:enable     : services.enable
//	POST /v1/projects/{p}/services/{s}:disable    : services.disable
//	GET  /v1/operations/{op}                      : operations.get
package serviceusage

import (
	"net/http"
	"strconv"
	"strings"

	cerrors "github.com/stackshy/cloudemu/v2/errors"
	"github.com/stackshy/cloudemu/v2/server"
	"github.com/stackshy/cloudemu/v2/server/gcp/sharedpath"
	"github.com/stackshy/cloudemu/v2/server/wire/gcprest"
	opdriver "github.com/stackshy/cloudemu/v2/services/operations/driver"
	"github.com/stackshy/cloudemu/v2/services/serviceusage/driver"
)

const (
	// serviceLabel is the googleapis host label of the API.
	serviceLabel = "serviceusage"

	apiPrefix      = "/v1/"
	projectsPrefix = "/v1/projects/"
	servicesSeg    = "services"

	verbList        = "list"
	verbGet         = "get"
	verbEnable      = "enable"
	verbDisable     = "disable"
	verbBatchGet    = "batchGet"
	verbBatchEnable = "batchEnable"
)

// Handler serves the services of a project and the polls of their operations.
type Handler struct {
	su  driver.ServiceUsage
	ops opdriver.Operations
}

// New returns a Service Usage handler over su. It polls the records in ops;
// with a nil ops no poll is its own.
func New(su driver.ServiceUsage, ops opdriver.Operations) *Handler {
	return &Handler{su: su, ops: ops}
}

// route is a parsed request path.
type route struct {
	project string
	service string // empty for the collection
	verb    string
}

// parse recognizes the calls on services, or ok=false.
func parse(r *http.Request) (rt route, ok bool) {
	rest, ok := strings.CutPrefix(r.URL.Path, projectsPrefix)
	if !ok {
		return route{}, false
	}

	project, rest, _ := strings.Cut(rest, "/")
	coll, service, item := strings.Cut(rest, "/")
	coll, verb, _ := strings.Cut(coll, ":")

	if project == "" || coll != servicesSeg || strings.Contains(service, "/") {
		return route{}, false
	}

	rt = route{project: project, verb: verb}

	if !item {
		if verb == "" {
			rt.verb = verbList
		}

		return rt, rt.verb == verbList && r.Method == http.MethodGet ||
			rt.verb == verbBatchGet && r.Method == http.MethodGet ||
			rt.verb == verbBatchEnable && r.Method == http.MethodPost
	}

	if verb != "" {
		return route{}, false
	}

	rt.service, rt.verb, _ = strings.Cut(service, ":")
	if rt.verb == "" {
		rt.verb = verbGet
	}

	return rt, rt.service != "" && (rt.verb == verbGet && r.Method == http.MethodGet ||
		(rt.verb == verbEnable || rt.verb == verbDisable) && r.Method == http.MethodPost)
}

func claimsServices(r *http.Request) bool {
	_, ok := parse(r)

	return ok
}

// claimsOperation accepts the operation names Service Usage hands out.
func (h *Handler) claimsOperation(r *http.Request) bool {
	name := strings.TrimPrefix(r.URL.Path, apiPrefix)

	return h.ops != nil && r.Method == http.MethodGet &&
		(name == driver.NoopOperation || strings.HasPrefix(name, driver.OperationPrefix) || strings.HasPrefix(name, driver.BatchOperationPrefix))
}

// Routes declares the services of a project and the operations, which share
// their path with other services.
func (h *Handler) Routes() []server.Route {
	const services = projectsPrefix + "{project}/" + servicesSeg

	return append(sharedpath.Routes(serviceLabel, claimsServices,
		services,
		services+":"+verbBatchGet,
		services+":"+verbBatchEnable,
		services+"/{service}",
	),
		sharedpath.RootOperations().Choose(serviceLabel, h.claimsOperation),
	)
}

// ServeHTTP dispatches on the verb of the path.
func (h *Handler) ServeHTTP(w http.ResponseWriter, r *http.Request) {
	rt, ok := parse(r)
	if !ok {
		h.getOperation(w, r)
		return
	}

	switch rt.verb {
	case verbList:
		h.list(w, r, rt.project)
	case verbBatchGet:
		h.batchGet(w, r, rt.project)
	case verbBatchEnable:
		h.batchEnable(w, r, rt.project)
	case verbEnable:
		h.enable(w, r, rt)
	case verbDisable:
		h.disable(w, r, rt)
	default:
		h.get(w, r, rt)
	}
}

func (h *Handler) get(w http.ResponseWriter, r *http.Request, rt route) {
	s, err := h.su.GetService(r.Context(), rt.project, rt.service)
	if err != nil {
		writeErr(w, err)
		return
	}

	gcprest.WriteJSON(w, http.StatusOK, toService(s))
}

func (h *Handler) batchGet(w http.ResponseWriter, r *http.Request, project string) {
	services, err := h.su.BatchGetServices(r.Context(), project, r.URL.Query()["names"])
	if err != nil {
		writeErr(w, err)
		return
	}

	gcprest.WriteJSON(w, http.StatusOK, servicesJSON{Services: toServices(services)})
}

func (h *Handler) list(w http.ResponseWriter, r *http.Request, project string) {
	q := r.URL.Query()

	size := 0

	if raw := q.Get("pageSize"); raw != "" {
		n, err := strconv.Atoi(raw)
		if err != nil {
			writeErr(w, cerrors.Newf(cerrors.InvalidArgument, "invalid pageSize %q", raw))
			return
		}

		size = n
	}

	page, err := h.su.ListServices(r.Context(), driver.ListServicesInput{
		Project: project, Filter: q.Get("filter"), PageSize: size, PageToken: q.Get("pageToken"),
	})
	if err != nil {
		writeErr(w, err)
		return
	}

	gcprest.WriteJSON(w, http.StatusOK, servicesJSON{Services: toServices(page.Services), NextPageToken: page.NextPageToken})
}

func (h *Handler) enable(w http.ResponseWriter, r *http.Request, rt route) {
	var req struct{}
	if !gcprest.DecodeOptionalJSON(w, r, &req) {
		return
	}

	out, err := h.su.EnableService(r.Context(), rt.project, rt.service)
	writeOperation(w, r, driver.OperationEnable, out, err)
}

func (h *Handler) batchEnable(w http.ResponseWriter, r *http.Request, project string) {
	var req struct {
		ServiceIDs []string `json:"serviceIds"`
	}

	if !gcprest.DecodeOptionalJSON(w, r, &req) {
		return
	}

	out, err := h.su.BatchEnableServices(r.Context(), project, req.ServiceIDs)
	writeOperation(w, r, driver.OperationBatchEnable, out, err)
}

func (h *Handler) disable(w http.ResponseWriter, r *http.Request, rt route) {
	var req struct {
		DisableDependentServices bool   `json:"disableDependentServices"`
		CheckIfServiceHasUsage   string `json:"checkIfServiceHasUsage"`
	}

	if !gcprest.DecodeOptionalJSON(w, r, &req) {
		return
	}

	out, err := h.su.DisableService(r.Context(), driver.DisableServiceInput{
		Project: rt.project, Service: rt.service,
		CheckIfServiceHasUsage: req.CheckIfServiceHasUsage, DisableDependentServices: req.DisableDependentServices,
	})
	writeOperation(w, r, driver.OperationDisable, out, err)
}

// writeErr writes a driver error, with the details Google adds for a service
// that does not exist.
func writeErr(w http.ResponseWriter, err error) {
	unknown, ok := cerrors.DetailOf[driver.UnknownServices](err)
	if !ok {
		gcprest.WriteCErr(w, err)
		return
	}

	names := strings.Join(unknown, ",")

	gcprest.WriteCErrDetails(w, err,
		map[string]any{
			"@type": "type.googleapis.com/google.rpc.PreconditionFailure",
			"violations": []map[string]string{{
				"type": "googleapis.com", "subject": "?error_code=220002&services=" + names,
			}},
		},
		map[string]any{
			"@type":    "type.googleapis.com/google.rpc.ErrorInfo",
			"reason":   cerrors.ReasonOf(err),
			"domain":   "serviceusage.googleapis.com",
			"metadata": map[string]string{"services": names},
		},
	)
}
