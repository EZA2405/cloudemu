package ocierr

import (
	"testing"

	cerrors "github.com/stackshy/cloudemu/v2/errors"
)

func TestRequired(t *testing.T) {
	if err := Required("shape", "x"); err != nil {
		t.Errorf("a given field: %v, want nil", err)
	}

	err := RequireCompartment("")
	if cerrors.GetCode(err) != cerrors.InvalidArgument || cerrors.Message(err) != "compartmentId is required" {
		t.Errorf("no compartment: %v, want compartmentId is required", err)
	}
}
