package databricks

import (
	"slices"

	"github.com/stackshy/cloudemu/v2/services/databricks/driver"
)

// The cluster event types the backend records.
// https://docs.databricks.com/api/azure/workspace/clusters/events
const (
	eventCreating    = "CREATING"
	eventStarting    = "STARTING"
	eventRestarting  = "RESTARTING"
	eventTerminating = "TERMINATING"
	eventRunning     = "RUNNING"
	eventEdited      = "EDITED"
	eventResizing    = "RESIZING"
	eventPinned      = "PINNED"
	eventUnpinned    = "UNPINNED"
)

// logClusterEvents adds events to the log of c, a copy that is not stored
// yet. The log it had is shared with readers, so it gets a new one.
func (m *Mock) logClusterEvents(c *driver.Cluster, types ...string) {
	c.Events = slices.Clone(c.Events)

	for _, t := range types {
		c.Events = append(c.Events, driver.ClusterEvent{Time: m.opts.Clock.Now().UTC(), Type: t})
	}
}
