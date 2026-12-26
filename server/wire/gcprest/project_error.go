package gcprest

import (
	"net/http"

	"github.com/stackshy/cloudemu/v2/server/wire"
)

// WriteProjectDenied writes the 403 of a call whose project cannot be used, with
// the ErrorInfo that names the project and the API.
// https://github.com/googleapis/googleapis/blob/master/google/api/error_reason.proto
func WriteProjectDenied(w http.ResponseWriter, service, project, msg string) {
	e := Entry{HTTP: http.StatusForbidden, Status: codePermissionDenied, Reason: reasonForbidden}
	if _, ok := w.(legacyWriter); ok {
		writeLegacyEntry(w, e, msg)
		return
	}

	wire.NoteError(w, e.Status, msg)
	WriteJSON(w, e.HTTP, errorEnvelope{
		Error: errorBody{
			Code:    e.HTTP,
			Message: msg,
			Status:  e.Status,
			Errors:  []errorDetail{{Message: msg, Domain: domainGlobal, Reason: e.Reason}},
			Details: []any{map[string]any{
				"@type":  "type.googleapis.com/google.rpc.ErrorInfo",
				"reason": "CONSUMER_INVALID",
				"domain": "googleapis.com",
				"metadata": map[string]string{
					"consumer": "projects/" + project,
					"service":  service + ".googleapis.com",
				},
			}},
		},
	})
}
