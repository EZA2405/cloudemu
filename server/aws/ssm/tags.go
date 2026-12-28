package ssm

import (
	"net/http"
	"sort"

	cerrors "github.com/stackshy/cloudemu/v2/errors"
	"github.com/stackshy/cloudemu/v2/server/wire"
	ssmdriver "github.com/stackshy/cloudemu/v2/services/parameterstore/driver"
)

// tagOps is the tagging family, routed by ResourceType.
func tagOps() map[string]handlerFunc {
	return map[string]handlerFunc{
		"AddTagsToResource":      (*Handler).addTagsToResource,
		"RemoveTagsFromResource": (*Handler).removeTagsFromResource,
		"ListTagsForResource":    (*Handler).listTagsForResource,
	}
}

// resourceTags returns the store as the tagging capability, or writes an error
// and returns false.
func (h *Handler) resourceTags(w http.ResponseWriter) (ssmdriver.ResourceTags, bool) {
	t, ok := h.store.(ssmdriver.ResourceTags)
	if !ok {
		writeErr(w, cerrors.NewReason(cerrors.Unimplemented, "UnsupportedOperationException", "this driver does not support tags"))
	}

	return t, ok
}

type ssmTag struct {
	Key   string `json:"Key"`
	Value string `json:"Value"`
}

// writeTagErr maps a tagging-operation error to its SSM JSON error response. A
// missing resource is InvalidResourceId here, distinct from writeErr's
// ParameterNotFound, which real SSM reserves for parameter-specific reads
// (GetParameter/DeleteParameter/…); the tagging API names its target by
// ResourceType+ResourceId and can point at any taggable SSM resource, not only
// a parameter.
func writeTagErr(w http.ResponseWriter, err error) {
	if cerrors.IsNotFound(err) {
		writeErr(w, wire.WithReason(err, "InvalidResourceId"))
		return
	}

	writeErr(w, err)
}

func (h *Handler) addTagsToResource(w http.ResponseWriter, r *http.Request) {
	var req struct {
		ResourceType string   `json:"ResourceType"`
		ResourceID   string   `json:"ResourceId"`
		Tags         []ssmTag `json:"Tags"`
	}

	if !wire.DecodeJSON(w, r, &req) {
		return
	}

	tagger, ok := h.resourceTags(w)
	if !ok {
		return
	}

	tags := make(map[string]string, len(req.Tags))
	for _, t := range req.Tags {
		tags[t.Key] = t.Value
	}

	if err := tagger.AddTagsToResource(r.Context(), req.ResourceType, req.ResourceID, tags); err != nil {
		writeTagErr(w, err)
		return
	}

	wire.WriteJSON(w, struct{}{})
}

func (h *Handler) removeTagsFromResource(w http.ResponseWriter, r *http.Request) {
	var req struct {
		ResourceType string   `json:"ResourceType"`
		ResourceID   string   `json:"ResourceId"`
		TagKeys      []string `json:"TagKeys"`
	}

	if !wire.DecodeJSON(w, r, &req) {
		return
	}

	tagger, ok := h.resourceTags(w)
	if !ok {
		return
	}

	if err := tagger.RemoveTagsFromResource(r.Context(), req.ResourceType, req.ResourceID, req.TagKeys); err != nil {
		writeTagErr(w, err)
		return
	}

	wire.WriteJSON(w, struct{}{})
}

func (h *Handler) listTagsForResource(w http.ResponseWriter, r *http.Request) {
	var req struct {
		ResourceType string `json:"ResourceType"`
		ResourceID   string `json:"ResourceId"`
	}

	if !wire.DecodeJSON(w, r, &req) {
		return
	}

	tagger, ok := h.resourceTags(w)
	if !ok {
		return
	}

	tags, err := tagger.ListTagsForResource(r.Context(), req.ResourceType, req.ResourceID)
	if err != nil {
		writeTagErr(w, err)
		return
	}

	wire.WriteJSON(w, map[string]any{"TagList": tagList(tags)})
}

// tagList renders tags sorted by key. Go map order is random, and real SSM
// returns a stable order.
func tagList(tags map[string]string) []ssmTag {
	out := make([]ssmTag, 0, len(tags))
	for k, v := range tags {
		out = append(out, ssmTag{Key: k, Value: v})
	}

	sort.Slice(out, func(i, j int) bool { return out[i].Key < out[j].Key })

	return out
}
