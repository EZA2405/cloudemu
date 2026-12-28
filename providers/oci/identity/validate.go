package identity

import (
	"slices"
	"strings"

	cerrors "github.com/stackshy/cloudemu/v2/errors"
	"github.com/stackshy/cloudemu/v2/internal/ocierr"
	"github.com/stackshy/cloudemu/v2/services/iam/driver"
)

// checkCompartmentSpec refuses a compartment without a parent or description.
func checkCompartmentSpec(spec *driver.OCICompartmentSpec) error {
	if err := ocierr.RequireCompartment(spec.ParentID); err != nil {
		return err
	}

	return ocierr.Required("description", strings.TrimSpace(spec.Description))
}

// checkDynamicGroupSpec refuses a dynamic group without a compartment or a
// matching rule.
func checkDynamicGroupSpec(spec *driver.OCIDynamicGroupSpec) error {
	if err := ocierr.RequireCompartment(spec.CompartmentID); err != nil {
		return err
	}

	return ocierr.Required("matchingRule", strings.TrimSpace(spec.MatchingRule))
}

// checkCompartmentState refuses a lifecycle state OCI does not have. Case does
// not matter, and empty selects every state.
func checkCompartmentState(state string) error {
	states := []string{"CREATING", "ACTIVE", "INACTIVE", "DELETING", "DELETED"}

	if state == "" || slices.Contains(states, strings.ToUpper(state)) {
		return nil
	}

	return cerrors.Newf(cerrors.InvalidArgument, "lifecycleState %s is not one of %s", state, strings.Join(states, ", "))
}
