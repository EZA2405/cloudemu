package athena

import (
	"net/http"

	cerrors "github.com/stackshy/cloudemu/v2/errors"
	"github.com/stackshy/cloudemu/v2/server/wire"
	"github.com/stackshy/cloudemu/v2/server/wire/awsjson"
	athenadriver "github.com/stackshy/cloudemu/v2/services/athena/driver"
)

// errorTable holds the Athena exceptions that differ from the shared ones.
func errorTable() wire.Table[awsjson.Entry] {
	return awsjson.Errors().With(wire.Table[awsjson.Entry]{Codes: map[cerrors.Code]awsjson.Entry{
		cerrors.AlreadyExists:      {Status: http.StatusBadRequest, Type: athenadriver.ExInvalidRequest},
		cerrors.InvalidArgument:    {Status: http.StatusBadRequest, Type: athenadriver.ExInvalidRequest},
		cerrors.FailedPrecondition: {Status: http.StatusBadRequest, Type: athenadriver.ExInvalidRequest},
		cerrors.Throttled:          {Status: http.StatusBadRequest, Type: athenadriver.ExTooManyRequests},
		cerrors.Internal:           {Status: http.StatusInternalServerError, Type: athenadriver.ExInternalServer},
		cerrors.ResourceExhausted:  {Status: http.StatusBadRequest, Type: athenadriver.ExTooManyRequests},
	}, Reasons: awsjson.Reasons(map[int][]string{
		http.StatusBadRequest: {
			athenadriver.ExInternalServer,
			athenadriver.ExInvalidRequest,
			athenadriver.ExMetadata,
			athenadriver.ExResourceNotFound,
			athenadriver.ExTooManyRequests,
		},
	})})
}

// writeErr writes err as the exception its reason names, else as the one its
// code maps to.
func writeErr(w http.ResponseWriter, err error) {
	awsjson.WriteCErr(w, errorTable(), err)
}
