package resourcegroups

import (
	"net/http"

	cerrors "github.com/stackshy/cloudemu/v2/errors"
	"github.com/stackshy/cloudemu/v2/server/wire"
	"github.com/stackshy/cloudemu/v2/server/wire/azurearm"
	"github.com/stackshy/cloudemu/v2/services/resourcegroups/driver"
)

// errorTable holds the answers that differ from ARM's shared ones: a missing
// group has its own code, and a refused write or move is the conflict its reason
// names.
func errorTable() wire.Table[azurearm.Entry] {
	t := wire.Table[azurearm.Entry]{
		Codes: map[cerrors.Code]azurearm.Entry{
			cerrors.NotFound: {Status: http.StatusNotFound, Code: "ResourceGroupNotFound"},
		},
		Reasons: map[string]azurearm.Entry{
			driver.ReasonInvalidMove:      {Status: http.StatusBadRequest, Code: driver.ReasonInvalidMove},
			driver.ReasonResourceNotFound: {Status: http.StatusNotFound, Code: driver.ReasonResourceNotFound},
		},
	}

	for _, reason := range []string{
		driver.ReasonBeingDeleted, driver.ReasonBeingMoved, driver.ReasonInvalidLocation,
		driver.ReasonMoveNotSupported, driver.ReasonMoveValidation, driver.ReasonScopeLocked,
	} {
		t.Reasons[reason] = azurearm.Entry{Status: http.StatusConflict, Code: reason}
	}

	return azurearm.Errors().With(t)
}

// WriteErr answers with an error of the resource group provider.
func WriteErr(w http.ResponseWriter, err error) {
	azurearm.WriteCErrFrom(w, errorTable(), err)
}
