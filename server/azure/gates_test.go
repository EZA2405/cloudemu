package azure

import (
	"testing"

	"github.com/stackshy/cloudemu/v2/internal/servetest"
	"github.com/stackshy/cloudemu/v2/server"
)

// TestGuardStagesPerCloud pins the adapter behind every stage of the pipeline.
func TestGuardStagesPerCloud(t *testing.T) {
	g := newGates(&Drivers{}, &wiring{})

	servetest.CheckStages(t, &g, "server/azure", map[server.Stage]string{
		server.StageAuthenticate: "azure.bearerAuthenticator",
		server.StageAdmit:        "azure.versionAdmitter",
		server.StageScope:        "azure.scopeResolver",
		server.StageAuthorize:    "server.AuthorizationNotModeled",
		server.StageContainers:   "azure.containerChecker",
		server.StageLocks:        "azure.lockChecker",
		"audit":                  "azure.activityLog",
	})
}
