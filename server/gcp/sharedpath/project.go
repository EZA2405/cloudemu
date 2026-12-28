package sharedpath

import (
	"github.com/stackshy/cloudemu/v2/server"
	"github.com/stackshy/cloudemu/v2/server/wire/gcprest"
)

// ComputeAPI gives routes the codec and the project refusal of the compute API.
func ComputeAPI(routes []server.Route) []server.Route {
	return server.WithCodec(gcprest.LegacyAPI, server.WithProjectRefusal(gcprest.ComputeProject(), routes))
}
