package acm

import (
	"net/http"

	cerrors "github.com/stackshy/cloudemu/v2/errors"
	"github.com/stackshy/cloudemu/v2/server/wire"
	"github.com/stackshy/cloudemu/v2/server/wire/awsjson"
	acmdriver "github.com/stackshy/cloudemu/v2/services/acm/driver"
)

// errorTable holds the ACM exceptions that differ from the shared ones.
func errorTable() wire.Table[awsjson.Entry] {
	return awsjson.Errors().With(wire.Table[awsjson.Entry]{Codes: map[cerrors.Code]awsjson.Entry{
		cerrors.FailedPrecondition: {Status: http.StatusBadRequest, Type: "ResourceInUseException"},
		cerrors.Internal:           {Status: http.StatusInternalServerError, Type: "InternalException"},
		cerrors.Aborted:            {Status: http.StatusBadRequest, Type: "ConflictException"},
	}, Reasons: awsjson.Reasons(map[int][]string{
		http.StatusBadRequest: {
			acmdriver.ExInvalidArn,
			acmdriver.ExInvalidDomainValidationOptions,
			acmdriver.ExInvalidParameter,
			acmdriver.ExInvalidState,
			acmdriver.ExRequestInProgress,
			acmdriver.ExTooManyTags,
		},
	})})
}

// writeErr writes err as the exception its reason names, else as the one its
// code maps to.
func writeErr(w http.ResponseWriter, err error) {
	awsjson.WriteCErr(w, errorTable(), err)
}
