package resourcegroups

import (
	"context"
	"strings"

	"github.com/stackshy/cloudemu/v2/config"
	"github.com/stackshy/cloudemu/v2/features/intercept"
	"github.com/stackshy/cloudemu/v2/internal/idgen"
	"github.com/stackshy/cloudemu/v2/providers/operations"
	opdriver "github.com/stackshy/cloudemu/v2/services/operations/driver"
)

const (
	operationService = "Microsoft.Resources"

	// OperationMove is the type of the operation a move of a group's resources
	// starts. A finished move has no body to answer.
	OperationMove = "move"
)

// RecordMove is called once the resources of the group sub/name moved, or were
// checked for a move.
//
//cloudemu:operation arm
func (*Mock) RecordMove(_ context.Context, _, _ string) error { return nil }

func (*Mock) recordMoveOperation(_ context.Context, sub, name string) (opdriver.Start, bool) {
	return operation(sub, OperationMove, name, "move-"+idgen.UUID()), true
}

// operation describes an operation ARM reports with Location only.
func operation(sub, verb, group, id string) opdriver.Start {
	s := opdriver.ARMStart("/subscriptions/"+sub+"/operationresults/"+id, operationService, verb,
		"/subscriptions/"+sub+"/resourceGroups/"+strings.ToLower(group))
	s.ResultPath = s.Name

	return s
}

// defaultRecords caps the operation records NewDefault keeps.
const defaultRecords = 1000

// NewDefault returns the store of a server that was wired without one. Its
// calls start operations as the provider's do.
func NewDefault() *API {
	o := config.NewOptions()
	records := operations.New(o.Clock, operations.Limits{Total: defaultRecords})

	return NewAPI(New(o), intercept.New(o, "azure", intercept.WithOperations(records)), "resourcegroups")
}
