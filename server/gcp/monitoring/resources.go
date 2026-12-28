package monitoring

import (
	"cmp"
	"net/http"
	"strconv"
	"strings"

	"github.com/stackshy/cloudemu/v2/internal/pagination"
	mondriver "github.com/stackshy/cloudemu/v2/services/monitoring/driver"
)

// listField is the response field a collection's items are listed under.
func listField(kind string) string {
	switch kind {
	case mondriver.GCPGroups:
		return "group"
	case mondriver.GCPChannelDescriptors:
		return "channelDescriptors"
	case mondriver.GCPMonitoredResourceDescriptors:
		return "resourceDescriptors"
	default:
		return kind
	}
}

// idParam is the query parameter carrying a caller-chosen resource id.
func idParam(kind string) string {
	switch kind {
	case mondriver.GCPServices:
		return "serviceId"
	case mondriver.GCPServiceObjectives:
		return "serviceLevelObjectiveId"
	default:
		return ""
	}
}

func serveCollection(w http.ResponseWriter, r *http.Request, gcp mondriver.GCPMonitoring, rt route) {
	switch {
	case r.Method == http.MethodGet:
		listResources(w, r, gcp, rt)
	case r.Method == http.MethodPost && !readOnly(rt.kind):
		var doc map[string]any
		if !decodeBody(w, r, &doc) {
			return
		}

		var id string
		if p := idParam(rt.kind); p != "" {
			id = r.URL.Query().Get(p)
		}

		respond(w)(gcp.GCPCreate(r.Context(), rt.kind, rt.parent, id, doc))
	default:
		methodNotAllowed(w)
	}
}

func serveResource(w http.ResponseWriter, r *http.Request, gcp mondriver.GCPMonitoring, rt route) {
	switch {
	case r.Method == http.MethodGet:
		respond(w)(gcp.GCPGet(r.Context(), rt.kind, rt.name()))
	case readOnly(rt.kind):
		methodNotAllowed(w)
	case r.Method == http.MethodPatch || r.Method == http.MethodPut:
		updateResource(w, r, gcp, rt)
	case r.Method == http.MethodDelete && rt.kind != mondriver.GCPSnoozes:
		deleteResource(w, r, gcp, rt)
	default:
		methodNotAllowed(w)
	}
}

func updateResource(w http.ResponseWriter, r *http.Request, gcp mondriver.GCPMonitoring, rt route) {
	var doc map[string]any
	if !decodeBody(w, r, &doc) {
		return
	}

	var mask []string
	if m := r.URL.Query().Get("updateMask"); m != "" {
		mask = strings.Split(m, ",")
	}

	respond(w)(gcp.GCPUpdate(r.Context(), rt.kind, rt.name(), doc, mask))
}

func deleteResource(w http.ResponseWriter, r *http.Request, gcp mondriver.GCPMonitoring, rt route) {
	q := r.URL.Query()
	force, _ := strconv.ParseBool(cmp.Or(q.Get("force"), q.Get("recursive")))

	if err := gcp.GCPDelete(r.Context(), rt.kind, rt.name(), force); err != nil {
		writeErr(w, err)
		return
	}

	writeJSON(w, http.StatusOK, map[string]any{})
}

// respond writes a resource or the error that replaced it.
func respond(w http.ResponseWriter) func(map[string]any, error) {
	return func(doc map[string]any, err error) {
		if err != nil {
			writeErr(w, err)
			return
		}

		writeJSON(w, http.StatusOK, doc)
	}
}

// listFilter is the list filter, plus the hierarchy selectors of groups.list
// written as filter terms.
func listFilter(r *http.Request, kind string) string {
	q := r.URL.Query()
	filter := q.Get("filter")

	if kind != mondriver.GCPGroups {
		return filter
	}

	for _, p := range []string{"childrenOfGroup", "ancestorsOfGroup", "descendantsOfGroup"} {
		if v := q.Get(p); v != "" {
			filter = strings.TrimSpace(filter + " " + p + "=" + strconv.Quote(v))
		}
	}

	return filter
}

// pageSize reads the size of the requested page, zero for all items.
func pageSize(w http.ResponseWriter, r *http.Request) (size int, ok bool) {
	s := r.URL.Query().Get("pageSize")
	if s == "" {
		return 0, true
	}

	n, err := strconv.Atoi(s)
	if err != nil || n < 0 {
		writeError(w, http.StatusBadRequest, statusInvalid, "Field page_size had an invalid value: "+s)
		return 0, false
	}

	return n, true
}

// pageOf cuts the requested page out of items, in the order of the positions
// pos returns.
func pageOf[T any](
	w http.ResponseWriter, r *http.Request, items []T, pos func(T) []string,
) (page []T, next string, ok bool) {
	size, ok := pageSize(w, r)
	if !ok {
		return nil, "", false
	}

	page, next, err := pagination.SortedPage(items, pos, pagination.Ascending, r.URL.Query().Get("pageToken"), size)
	if err != nil {
		writeError(w, http.StatusBadRequest, statusInvalid, "Field page_token had an invalid value.")
		return nil, "", false
	}

	return page, next, true
}

func listResources(w http.ResponseWriter, r *http.Request, gcp mondriver.GCPMonitoring, rt route) {
	size, ok := pageSize(w, r)
	if !ok {
		return
	}

	page, err := gcp.GCPListPage(r.Context(), rt.kind, rt.parent, listFilter(r, rt.kind), r.URL.Query().Get("pageToken"), size)
	if err != nil {
		writeErr(w, err)
		return
	}

	out := map[string]any{}
	if len(page.Items) > 0 {
		out[listField(rt.kind)] = page.Items
		out["totalSize"] = page.Total
	}

	if page.NextPageToken != "" {
		out["nextPageToken"] = page.NextPageToken
	}

	writeJSON(w, http.StatusOK, out)
}

// listGroupMembers reports no members: group filters are not evaluated against
// the emulated resources.
func listGroupMembers(w http.ResponseWriter, r *http.Request, gcp mondriver.GCPMonitoring, rt route) {
	if r.Method != http.MethodGet {
		methodNotAllowed(w)
		return
	}

	if _, err := gcp.GCPGet(r.Context(), rt.kind, rt.name()); err != nil {
		writeErr(w, err)
		return
	}

	writeJSON(w, http.StatusOK, map[string]any{})
}
