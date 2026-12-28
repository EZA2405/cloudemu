package driver

import (
	"context"

	"github.com/stackshy/cloudemu/v2/services/scope"
)

// AzureReasonApexRecordSet is the ARM code that refuses the delete of the SOA or
// NS record set at the apex of a zone.
const AzureReasonApexRecordSet = "BadRequest"

// AzureZones are the calls that name a zone the way ARM does, by subscription,
// resource group and name in any casing. Each returns NotFound without the zone.
type AzureZones interface {
	FindZone(ctx context.Context, in scope.Scope, name string) (*ZoneInfo, error)
	// DeleteRecordSet deletes a record set. A non-empty ifMatch has to be its
	// ETag. The SOA and NS record sets at the apex live as long as the zone.
	DeleteRecordSet(ctx context.Context, in scope.Scope, zone, name, recordType, ifMatch string) error
}
