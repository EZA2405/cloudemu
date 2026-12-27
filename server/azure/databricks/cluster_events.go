package databricks

import (
	"encoding/json"
	"net/http"
	"slices"

	"github.com/stackshy/cloudemu/v2/internal/pagination"
	dbxdriver "github.com/stackshy/cloudemu/v2/services/databricks/driver"
)

// The page size of clusters/events and the order that is not the default.
const (
	defaultEventLimit = 50
	maxEventLimit     = 500
	orderAscending    = "ASC"
)

// clusterEventsRequest is the body of clusters/events. Times are milliseconds
// since the epoch.
type clusterEventsRequest struct {
	ClusterID  string   `json:"cluster_id"`
	StartTime  int64    `json:"start_time,omitempty"`
	EndTime    int64    `json:"end_time,omitempty"`
	Order      string   `json:"order,omitempty"`
	EventTypes []string `json:"event_types,omitempty"`
	Offset     int      `json:"offset,omitempty"`
	Limit      int      `json:"limit,omitempty"`
	PageSize   int      `json:"page_size,omitempty"`
	PageToken  string   `json:"page_token,omitempty"`
}

type clusterEventJSON struct {
	ClusterID string   `json:"cluster_id"`
	Timestamp int64    `json:"timestamp"`
	Type      string   `json:"type"`
	Details   struct{} `json:"details"`
}

// clusterEventsResponse holds one page. NextPage is the request of the next
// one, and NextPageToken the same request as a token.
type clusterEventsResponse struct {
	Events        []clusterEventJSON    `json:"events,omitempty"`
	NextPage      *clusterEventsRequest `json:"next_page,omitempty"`
	NextPageToken string                `json:"next_page_token,omitempty"`
	TotalCount    int                   `json:"total_count"`
}

func (h *DataPlaneHandler) clusterEvents(w http.ResponseWriter, r *http.Request) {
	var in clusterEventsRequest
	if !dpDecode(w, r, &in) {
		return
	}

	if !in.resolve() {
		dpError(w, http.StatusBadRequest, "INVALID_PARAMETER_VALUE",
			"offset must not be negative, limit must be between 0 and 500 and page_token must come from an earlier answer")

		return
	}

	cluster, err := h.dp.GetCluster(r.Context(), in.ClusterID)
	if err != nil {
		dpWriteErr(w, err)

		return
	}

	events := matchingEvents(cluster, &in)
	out := clusterEventsResponse{TotalCount: len(events)}

	start := min(in.Offset, len(events))
	end := min(start+in.Limit, len(events))
	out.Events = events[start:end]

	if end < len(events) {
		out.NextPage, out.NextPageToken = in.next(end, events[0].Timestamp)
	}

	dpJSON(w, out)
}

// resolve puts the request a page token stands for in its place, checks the
// page and fills in its size.
func (in *clusterEventsRequest) resolve() bool {
	if in.PageToken != "" {
		raw, err := pagination.DecodeKey(in.PageToken)
		if err != nil {
			return false
		}

		id := in.ClusterID
		*in = clusterEventsRequest{}

		if json.Unmarshal([]byte(raw), in) != nil || in.ClusterID != id {
			return false
		}
	}

	if in.Offset < 0 || in.Limit < 0 || in.Limit > maxEventLimit {
		return false
	}

	if in.PageSize > 0 {
		in.Limit = min(in.PageSize, maxEventLimit)
	}

	if in.Limit == 0 {
		in.Limit = defaultEventLimit
	}

	return true
}

// next is the request of the page that starts at offset. Newest first, it
// ends at the newest event of this listing, so a later one does not shift it.
func (in *clusterEventsRequest) next(offset int, newest int64) (page *clusterEventsRequest, token string) {
	n := *in
	n.Offset, n.PageSize = offset, 0

	if n.Order != orderAscending && n.EndTime == 0 {
		n.EndTime = newest
	}

	raw, _ := json.Marshal(n) // strings and numbers always encode

	return &n, pagination.EncodeKey(string(raw))
}

// matchingEvents returns the events the request asks for, newest first unless
// it orders them ascending.
func matchingEvents(c *dbxdriver.Cluster, in *clusterEventsRequest) []clusterEventJSON {
	var out []clusterEventJSON

	for _, e := range c.Events {
		at := e.Time.UnixMilli()

		switch {
		case len(in.EventTypes) > 0 && !slices.Contains(in.EventTypes, e.Type),
			at < in.StartTime,
			in.EndTime != 0 && at > in.EndTime:
			continue
		}

		out = append(out, clusterEventJSON{ClusterID: c.ID, Timestamp: at, Type: e.Type})
	}

	if in.Order != orderAscending {
		slices.Reverse(out)
	}

	return out
}
