// Package ocierr builds the errors several OCI services share.
package ocierr

import cerrors "github.com/stackshy/cloudemu/v2/errors"

// Required refuses a request whose field has no value.
func Required(field, value string) error {
	if value == "" {
		return cerrors.New(cerrors.InvalidArgument, field+" is required")
	}

	return nil
}

// RequireCompartment refuses a create or a move that names no compartment.
func RequireCompartment(id string) error { return Required("compartmentId", id) }
