// Package serviceusage is the in-memory backend of Service Usage: which Google
// APIs a project has enabled.
//
// Every API CloudEmu serves is enabled in a new project, and the other public
// APIs are disabled. The state is a record: a call to a disabled API still
// works. Dependencies between services are not modeled, so a disable is never
// refused because another service needs it.
package serviceusage

import (
	"context"
	"slices"
	"strings"
	"sync"

	"github.com/stackshy/cloudemu/v2/config"
	cerrors "github.com/stackshy/cloudemu/v2/errors"
	rmdriver "github.com/stackshy/cloudemu/v2/services/resourcemanager/driver"
	"github.com/stackshy/cloudemu/v2/services/serviceusage/driver"
)

var _ driver.ServiceUsage = (*Mock)(nil)

// Projects translates between the ids and the numbers of projects.
type Projects interface {
	NumberForID(id string) string
	IDForNumber(number string) (id string, ok bool)
}

// Mock holds the services whose state in a project is not the default one.
type Mock struct {
	opts    *config.Options
	catalog []api
	index   map[string]int // service name to its place in catalog

	projects Projects // set once, while the provider is built

	mu sync.RWMutex
	// states holds, by project id and service name, whether a service is
	// enabled.
	states map[string]map[string]bool
}

// New returns a backend in which every project has the default services.
func New(opts *config.Options) *Mock {
	m := &Mock{opts: opts, catalog: loadCatalog(), index: map[string]int{}, states: map[string]map[string]bool{}}
	for i := range m.catalog {
		m.index[m.catalog[i].name] = i
	}

	return m
}

// SetProjects wires the project numbers. Call it before the first request.
func (m *Mock) SetProjects(p Projects) { m.projects = p }

// project returns the id and the number of the project called idOrNumber.
func (m *Mock) project(idOrNumber string) (id, number string) {
	id = idOrNumber

	switch {
	case idOrNumber == rmdriver.ImplicitProjectNumber: // the number of every project nobody created
		id = m.opts.ProjectID
	case m.projects != nil:
		if known, ok := m.projects.IDForNumber(idOrNumber); ok {
			id = known
		}
	}

	if m.projects == nil {
		return id, rmdriver.ImplicitProjectNumber
	}

	return id, m.projects.NumberForID(id)
}

// find returns the catalog places of names without duplicates, or an error
// that lists the names that are no service.
func (m *Mock) find(names ...string) ([]int, error) {
	out := make([]int, 0, len(names))

	var unknown driver.UnknownServices

	for _, name := range names {
		i, ok := m.index[name]

		switch {
		case !ok:
			unknown = append(unknown, name)
		case !slices.Contains(out, i):
			out = append(out, i)
		}
	}

	if len(unknown) > 0 {
		return nil, cerrors.NewReason(cerrors.PermissionDenied, driver.ReasonServiceNotFound,
			"Not found or permission denied for service(s): "+strings.Join(unknown, ",")+".").WithDetails(unknown)
	}

	return out, nil
}

// enabled reports the state of a service. Caller holds the lock.
func (m *Mock) enabled(project string, a *api) bool {
	if on, ok := m.states[project][a.name]; ok {
		return on
	}

	return a.served
}

// service renders a. Caller holds the lock.
func (m *Mock) service(project, number string, a *api) driver.Service {
	s := driver.Service{Project: number, Name: a.name, Title: a.title, State: driver.StateDisabled}
	if m.enabled(project, a) {
		s.State = driver.StateEnabled
	}

	return s
}

// GetService returns a service and its state in project.
func (m *Mock) GetService(_ context.Context, project, service string) (*driver.Service, error) {
	out, err := m.get(project, service)
	if err != nil {
		return nil, err
	}

	return &out[0], nil
}

// BatchGetServices returns up to MaxBatchGet services of project.
func (m *Mock) BatchGetServices(_ context.Context, project string, names []string) ([]driver.Service, error) {
	if len(names) == 0 || len(names) > driver.MaxBatchGet {
		return nil, cerrors.Newf(cerrors.InvalidArgument, "names must have between 1 and %d services, got %d", driver.MaxBatchGet, len(names))
	}

	id, _ := m.project(project)
	services := make([]string, 0, len(names))

	for _, name := range names {
		rest, ok := strings.CutPrefix(name, "projects/")
		parent, service, found := strings.Cut(rest, "/services/")

		if !ok || !found || strings.Contains(service, "/") {
			return nil, cerrors.Newf(cerrors.InvalidArgument, "invalid service name %q", name)
		}

		if owner, _ := m.project(parent); owner != id {
			return nil, cerrors.Newf(cerrors.InvalidArgument, "service %q is not of the parent projects/%s", name, project)
		}

		services = append(services, service)
	}

	return m.get(project, services...)
}

func (m *Mock) get(project string, services ...string) ([]driver.Service, error) {
	found, err := m.find(services...)
	if err != nil {
		return nil, err
	}

	id, number := m.project(project)

	m.mu.RLock()
	defer m.mu.RUnlock()

	return m.render(id, number, found), nil
}

// render returns the services at the catalog places. Caller holds the lock.
func (m *Mock) render(project, number string, places []int) []driver.Service {
	out := make([]driver.Service, 0, len(places))
	for _, i := range places {
		out = append(out, m.service(project, number, &m.catalog[i]))
	}

	return out
}

// EnableService enables a service in project.
//
//cloudemu:operation lro
func (m *Mock) EnableService(_ context.Context, project, service string) (*driver.Change, error) {
	return m.enable(project, service)
}

// BatchEnableServices enables up to MaxBatchEnable services in project.
//
//cloudemu:operation lro
func (m *Mock) BatchEnableServices(_ context.Context, project string, services []string) (*driver.Change, error) {
	if len(services) == 0 || len(services) > driver.MaxBatchEnable {
		return nil, cerrors.Newf(cerrors.InvalidArgument,
			"serviceIds must have between 1 and %d services, got %d", driver.MaxBatchEnable, len(services))
	}

	return m.enable(project, services...)
}

func (m *Mock) enable(project string, services ...string) (*driver.Change, error) {
	found, err := m.find(services...)
	if err != nil {
		return nil, err
	}

	id, number := m.project(project)

	m.mu.Lock()
	defer m.mu.Unlock()

	changed := false

	for _, i := range found {
		if a := &m.catalog[i]; !m.enabled(id, a) {
			m.set(id, a, true)

			changed = true
		}
	}

	return &driver.Change{Services: m.render(id, number, found), Changed: changed}, nil
}

// DisableService disables an enabled service in a project.
//
//cloudemu:operation lro
func (m *Mock) DisableService(_ context.Context, in driver.DisableServiceInput) (*driver.Change, error) {
	switch in.CheckIfServiceHasUsage {
	case "", "CHECK_IF_SERVICE_HAS_USAGE_UNSPECIFIED", "SKIP", "CHECK":
	default:
		return nil, cerrors.Newf(cerrors.InvalidArgument, "invalid checkIfServiceHasUsage %q", in.CheckIfServiceHasUsage)
	}

	found, err := m.find(in.Service)
	if err != nil {
		return nil, err
	}

	id, number := m.project(in.Project)
	a := &m.catalog[found[0]]

	m.mu.Lock()
	defer m.mu.Unlock()

	if !m.enabled(id, a) {
		return nil, cerrors.Newf(cerrors.FailedPrecondition, "The service %s is not enabled for project %s.", a.name, number)
	}

	m.set(id, a, false)

	return &driver.Change{Services: m.render(id, number, found), Changed: true}, nil
}

// set stores the state of a service, or drops it when it is the default one.
// Caller holds the lock.
func (m *Mock) set(project string, a *api, on bool) {
	if on == a.served {
		delete(m.states[project], a.name)

		if len(m.states[project]) == 0 {
			delete(m.states, project)
		}

		return
	}

	if m.states[project] == nil {
		m.states[project] = map[string]bool{}
	}

	m.states[project][a.name] = on
}
