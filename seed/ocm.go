package seed

import (
	"errors"
	"fmt"
	"slices"

	ocmdriver "github.com/stackshy/cloudemu/v2/services/ocm/driver"
)

var (
	errNoOCMDriver  = errors.New("fixtures declare ocmOfflineTokens but Target.OCM is nil")
	errOfflineToken = errors.New("ocmOfflineTokens: an empty token")
)

func validateOfflineTokens(tokens []string, d ocmdriver.OCM) error {
	if len(tokens) > 0 && d == nil {
		return errNoOCMDriver
	}

	if slices.Contains(tokens, "") {
		return errOfflineToken
	}

	return nil
}

func applyOfflineTokens(tokens []string, d ocmdriver.OCM) error {
	for i, token := range tokens {
		if err := d.SeedOfflineToken(token); err != nil {
			return fmt.Errorf("seed OCM offline token %d: %w", i, err)
		}
	}

	return nil
}
