package serviceusage

import (
	_ "embed" // catalog.tsv is embedded.
	"strings"
)

// catalogTSV lists the public Google APIs, one per line in name order: the
// host name, the title and, for an API CloudEmu serves, the word "served". The
// names and titles are those of the API discovery documents, plus the services
// that have none.
//
//go:embed catalog.tsv
var catalogTSV string

const servedMark = "served"

// api is one entry of the catalog.
type api struct {
	name  string
	title string
	// served marks an API CloudEmu serves. It is enabled in a new project.
	served bool
}

// loadCatalog returns the catalog in name order.
func loadCatalog() []api {
	lines := strings.Split(strings.TrimSpace(catalogTSV), "\n")
	out := make([]api, 0, len(lines))

	for _, line := range lines {
		name, rest, _ := strings.Cut(line, "\t")
		title, mark, _ := strings.Cut(rest, "\t")
		out = append(out, api{name: name, title: title, served: mark == servedMark})
	}

	return out
}
