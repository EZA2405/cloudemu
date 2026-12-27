package kendra

import (
	"net/http"

	cerrors "github.com/stackshy/cloudemu/v2/errors"
	"github.com/stackshy/cloudemu/v2/server/wire"
	"github.com/stackshy/cloudemu/v2/server/wire/awsjson"
	kendradriver "github.com/stackshy/cloudemu/v2/services/kendra/driver"
)

// errorTable holds the Kendra exceptions that differ from the shared ones.
func errorTable() wire.Table[awsjson.Entry] {
	return awsjson.Errors().With(wire.Table[awsjson.Entry]{Codes: map[cerrors.Code]awsjson.Entry{
		cerrors.AlreadyExists:     {Status: http.StatusBadRequest, Type: kendradriver.ExResourceAlreadyExist},
		cerrors.Internal:          {Status: http.StatusInternalServerError, Type: kendradriver.ExInternalServer},
		cerrors.ResourceExhausted: {Status: http.StatusBadRequest, Type: "ServiceQuotaExceededException"},
		cerrors.Aborted:           {Status: http.StatusBadRequest, Type: kendradriver.ExConflict},
	}, Reasons: awsjson.Reasons(map[int][]string{
		http.StatusBadRequest: {
			kendradriver.ExConflict,
			kendradriver.ExFeaturedConflict,
			kendradriver.ExResourceAlreadyExist,
			kendradriver.ExResourceInUse,
			kendradriver.ExResourceNotFound,
			kendradriver.ExValidation,
		},
		http.StatusInternalServerError: {
			kendradriver.ExInternalServer,
		},
	})})
}

// writeErr writes err as the exception its reason names, else as the one its
// code maps to. A featured results conflict lists the sets it collides with.
func writeErr(w http.ResponseWriter, err error) {
	conflict, _ := cerrors.DetailOf[kendradriver.ConflictDetails](err)
	if len(conflict.Items) == 0 {
		awsjson.WriteCErr(w, errorTable(), err)

		return
	}

	items := make([]map[string]string, len(conflict.Items))
	for i, c := range conflict.Items {
		items[i] = map[string]string{"QueryText": c.QueryText, "SetName": c.SetName, "SetId": c.SetID}
	}

	awsjson.WriteErrorFields(w, errorTable().Resolve(err), cerrors.Message(err), map[string]any{"ConflictingItems": items})
}
