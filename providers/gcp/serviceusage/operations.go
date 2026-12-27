package serviceusage

import (
	"context"
	"encoding/json"

	"github.com/stackshy/cloudemu/v2/internal/idgen"
	opdriver "github.com/stackshy/cloudemu/v2/services/operations/driver"
	"github.com/stackshy/cloudemu/v2/services/serviceusage/driver"
)

// The describe functions of the methods marked //cloudemu:operation. A call
// that changed nothing leaves no operation.

func (m *Mock) enableServiceOperation(_ context.Context, project, _ string, out *driver.Change) (opdriver.Start, bool) {
	return m.operation(driver.OperationPrefix, driver.OperationEnable, project, out)
}

func (m *Mock) batchEnableServicesOperation(_ context.Context, project string, _ []string, out *driver.Change) (opdriver.Start, bool) {
	return m.operation(driver.BatchOperationPrefix, driver.OperationBatchEnable, project, out)
}

func (m *Mock) disableServiceOperation(_ context.Context, in driver.DisableServiceInput, out *driver.Change) (opdriver.Start, bool) {
	return m.operation(driver.OperationPrefix, driver.OperationDisable, in.Project, out)
}

func (m *Mock) operation(prefix, verb, project string, out *driver.Change) (opdriver.Start, bool) {
	if !out.Changed {
		return opdriver.Start{}, false
	}

	raw, err := json.Marshal(out)
	if err != nil {
		return opdriver.Start{}, false
	}

	id, number := m.project(project)

	return opdriver.Start{
		Name:    prefix + number + "-" + idgen.UUID(),
		Service: driver.OperationService,
		Parent:  "projects/" + id,
		Type:    verb,
		Target:  "projects/" + id + "/services/" + out.Services[0].Name,
		Result:  raw,
	}, true
}
