package aws

import (
	"net/http"
	"strings"

	"github.com/stackshy/cloudemu/v2/server"
	cloudtraildriver "github.com/stackshy/cloudemu/v2/services/cloudtrail/driver"
)

// eventLog records a CloudTrail management event for every request a handler
// served or IAM denied, with the error it answered, so LookupEvents reflects
// real API activity. A nil recorder (no CloudTrail backend) records nothing.
type eventLog struct {
	rec cloudtraildriver.EventRecorder
}

func newEventLog(rec cloudtraildriver.EventRecorder) eventLog { return eventLog{rec: rec} }

// Records implements server.AuditSink. CloudTrail has no event for a request
// that failed authentication or that no service claims.
func (l eventLog) Records(s server.Stage) bool {
	return l.rec != nil && (s == server.StageHandler || s == server.StageAuthorize)
}

// Begin implements server.AuditSink. The event is named once the handler has
// run, because it reads the form the handler parsed.
func (l eventLog) Begin(r *http.Request, c *server.Call) func(server.Result) {
	return func(res server.Result) {
		ev, ok := managementEvent(c.Handler, r)
		if !ok {
			return
		}

		if res.Status >= http.StatusBadRequest {
			ev.ErrorCode, ev.ErrorMessage = eventError(res)
		}

		l.rec.RecordEvent(ev)
	}
}

// eventError is the error of a failed call. A response that carries none,
// such as the answer to a HEAD, is named by its status.
func eventError(res server.Result) (code, message string) {
	if res.ErrorCode != "" {
		return res.ErrorCode, res.ErrorMessage
	}

	text := http.StatusText(res.Status)

	return strings.ReplaceAll(text, " ", ""), text
}
