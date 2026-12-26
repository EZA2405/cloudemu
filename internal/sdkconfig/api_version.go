package sdkconfig

import "strings"

// armVersion is the api-version of the Resource Manager's own API, which a path
// without a resource provider uses.
const armVersion = "2021-04-01"

// providerVersions maps an ARM namespace, or one of its resource types, to the
// api-version the SDK of this repository's go.mod sends for it. Namespaces without
// an SDK in go.mod have a stable version from their REST reference.
var providerVersions = map[string]string{ //nolint:gochecknoglobals // fixed table
	"microsoft.apimanagement":                  "2024-05-01",
	"microsoft.app":                            "2023-05-01",
	"microsoft.appconfiguration":               "2023-03-01",
	"microsoft.authorization":                  "2022-04-01",
	"microsoft.authorization/locks":            "2020-05-01",
	"microsoft.batch":                          "2024-02-01",
	"microsoft.cache":                          "2024-11-01",
	"microsoft.cache/redisenterprise":          "2024-10-01",
	"microsoft.cdn":                            "2024-02-01",
	"microsoft.chaos":                          "2024-01-01",
	"microsoft.cognitiveservices":              "2025-06-01",
	"microsoft.communication":                  "2023-04-01",
	"microsoft.compute":                        "2024-03-01",
	"microsoft.compute/disks":                  "2023-10-02",
	"microsoft.compute/snapshots":              "2023-10-02",
	"microsoft.containerinstance":              "2023-05-01",
	"microsoft.containerregistry":              "2023-07-01",
	"microsoft.containerservice":               "2025-02-01",
	"microsoft.costmanagement":                 "2021-10-01",
	"microsoft.dashboard":                      "2023-09-01",
	"microsoft.databricks":                     "2023-02-01",
	"microsoft.databricks/accessconnectors":    "2023-05-01",
	"microsoft.datafactory":                    "2018-06-01",
	"microsoft.dbformysql":                     "2021-05-01",
	"microsoft.dbforpostgresql":                "2021-06-01",
	"microsoft.dbforpostgresql/servergroupsv2": "2022-11-08",
	"microsoft.devcenter":                      "2023-04-01",
	"microsoft.devices":                        "2023-06-30",
	"microsoft.digitaltwins":                   "2023-01-31",
	"microsoft.documentdb":                     "2025-10-15",
	"microsoft.documentdb/mongoclusters":       "2024-07-01",
	"microsoft.elasticsan":                     "2023-01-01",
	"microsoft.eventgrid":                      "2025-02-15",
	"microsoft.eventhub":                       "2021-11-01",
	"microsoft.healthcareapis":                 "2023-11-01",
	"microsoft.insights":                       "2018-01-01",
	"microsoft.insights/actiongroups":          "2023-01-01",
	"microsoft.insights/activitylogalerts":     "2020-10-01",
	"microsoft.insights/autoscalesettings":     "2022-10-01",
	"microsoft.insights/components":            "2020-02-02",
	"microsoft.insights/diagnosticsettings":    "2021-05-01-preview",
	"microsoft.insights/eventtypes":            "2015-04-01",
	"microsoft.insights/metricalerts":          "2018-03-01",
	"microsoft.insights/webtests":              "2022-06-15",
	"microsoft.keyvault":                       "2024-11-01",
	"microsoft.kusto":                          "2022-12-29",
	"microsoft.loadtestservice":                "2022-12-01",
	"microsoft.logic":                          "2019-05-01",
	"microsoft.machinelearningservices":        "2024-04-01",
	"microsoft.managedidentity":                "2024-11-30",
	"microsoft.network":                        "2022-01-01",
	"microsoft.network/dnszones":               "2018-05-01",
	"microsoft.network/privatednszones":        "2020-06-01",
	"microsoft.notificationhubs":               "2017-04-01",
	"microsoft.operationalinsights":            "2021-06-01",
	"microsoft.purview":                        "2021-12-01",
	"microsoft.recoveryservices":               "2023-04-01",
	"microsoft.redhatopenshift":                "2023-11-22",
	"microsoft.resourcegraph":                  "2021-03-01",
	"microsoft.search":                         "2025-05-01",
	"microsoft.servicebus":                     "2021-11-01",
	"microsoft.signalrservice":                 "2023-02-01",
	"microsoft.sql":                            "2021-11-01",
	"microsoft.sqlvirtualmachine":              "2022-02-01",
	"microsoft.storage":                        "2024-01-01",
	"microsoft.storagecache":                   "2023-05-01",
	"microsoft.streamanalytics":                "2020-03-01",
	"microsoft.synapse":                        "2021-06-01",
	"microsoft.web":                            "2023-12-01",
}

// ARMURL returns rawURL, a URL or a path, with the api-version the SDK sends
// when it addresses the Resource Manager and carries none. Tests that build a raw
// request use it; a test about api-version itself spells its URL out.
func ARMURL(rawURL string) string {
	path, query, _ := strings.Cut(rawURL, "?")
	if _, rest, ok := strings.Cut(path, "://"); ok {
		_, path, _ = strings.Cut(rest, "/")
	}

	segs := strings.Split(strings.ToLower(strings.Trim(path, "/")), "/")
	if strings.Contains(query, "api-version=") || segs[0] != "subscriptions" && segs[0] != "providers" && segs[0] != "tenants" {
		return rawURL
	}

	sep := "?"
	if strings.Contains(rawURL, "?") {
		sep = "&"
	}

	return rawURL + sep + "api-version=" + versionOf(segs)
}

// versionOf is the api-version of the innermost provider of a lower-case path.
func versionOf(segs []string) string {
	for i := len(segs) - 2; i >= 0; i-- { //nolint:mnd // a provider needs its namespace after it
		if segs[i] != "providers" {
			continue
		}

		if i+2 < len(segs) {
			if v, ok := providerVersions[segs[i+1]+"/"+segs[i+2]]; ok {
				return v
			}
		}

		if v, ok := providerVersions[segs[i+1]]; ok {
			return v
		}

		break
	}

	return armVersion
}
