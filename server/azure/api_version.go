package azure

import (
	"regexp"
	"time"
)

// Path segments of the provider registration API.
const (
	segProviders  = "providers"
	segRegister   = "register"
	segUnregister = "unregister"
)

const (
	// firstAPIVersion is the date of the oldest api-version of any resource
	// type, 2014-01-01 of Microsoft.Sql.
	firstAPIVersion = "2014-01-01"
	// firstResourcesAPIVersion is the date of the oldest Microsoft.Resources
	// api-version, 2014-04-01-preview.
	firstResourcesAPIVersion = "2014-04-01"
)

// reAPIVersion matches an ARM api-version: a date with an optional preview
// style suffix, which older types write in upper case (2014-07-31-Preview).
var reAPIVersion = regexp.MustCompile(`(?i)^(\d{4}-\d{2}-\d{2})(-(preview|alpha|beta|privatepreview))?$`)

// apiVersionDate returns the date of version, which compares as a string, and
// false when version is malformed.
func apiVersionDate(version string) (date string, ok bool) {
	m := reAPIVersion.FindStringSubmatch(version)
	if m == nil {
		return "", false
	}

	_, err := time.Parse(time.DateOnly, m[1])

	return m[1], err == nil
}
