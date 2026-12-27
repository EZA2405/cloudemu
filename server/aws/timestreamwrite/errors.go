package timestreamwrite

import (
	"net/http"

	cerrors "github.com/stackshy/cloudemu/v2/errors"
	"github.com/stackshy/cloudemu/v2/server/wire"
	"github.com/stackshy/cloudemu/v2/server/wire/awsjson"
	tsdriver "github.com/stackshy/cloudemu/v2/services/timestreamwrite/driver"
)

// errorTable holds the Timestream exceptions that differ from the shared ones.
func errorTable() wire.Table[awsjson.Entry] {
	return awsjson.Errors().With(wire.Table[awsjson.Entry]{Codes: map[cerrors.Code]awsjson.Entry{
		cerrors.Internal:          {Status: http.StatusInternalServerError, Type: tsdriver.ExInternalServer},
		cerrors.ResourceExhausted: {Status: http.StatusBadRequest, Type: tsdriver.ExServiceQuotaExceeded},
		cerrors.Aborted:           {Status: http.StatusBadRequest, Type: tsdriver.ExConflict},
	}, Reasons: awsjson.Reasons(map[int][]string{
		http.StatusBadRequest: {
			tsdriver.ExConflict,
			tsdriver.ExRejectedRecords,
			tsdriver.ExResourceNotFound,
			tsdriver.ExServiceQuotaExceeded,
			tsdriver.ExThrottling,
			tsdriver.ExValidation,
		},
		http.StatusInternalServerError: {
			tsdriver.ExInternalServer,
		},
	})})
}

// writeErr writes err as the exception its reason names, else as the one its
// code maps to. RejectedRecordsException lists the records.
func writeErr(w http.ResponseWriter, err error) {
	if rejected, ok := cerrors.DetailOf[tsdriver.RejectedRecords](err); ok {
		awsjson.WriteErrorFields(w, errorTable().Resolve(err), cerrors.Message(err),
			map[string]any{"RejectedRecords": rejectedToWire(rejected.Records)})

		return
	}

	awsjson.WriteCErr(w, errorTable(), err)
}
