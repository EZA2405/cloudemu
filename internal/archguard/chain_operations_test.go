package archguard

import (
	"fmt"
	"go/ast"
	"go/types"
	"maps"
	"path"
	"path/filepath"
	"slices"
	"strings"
	"testing"

	"github.com/stackshy/cloudemu/v2/internal/driverscan"
)

// TestGuardNoOperationOutsideChain keeps the driver interfaces complete: what
// code under server/ calls on a provider is declared by an interface of a
// driver package the provider imports. It type-checks server/ and follows
// every selected method. One declared by a provider type, or by an interface
// outside services/ that a provider of the same cloud satisfies, is an
// error when the provider method takes a context and no driver interface
// declares it. The way out is //cloudemu:nointercept <reason> on the method.
func TestGuardNoOperationOutsideChain(t *testing.T) {
	s := repo(t)
	st := newServerTypes(s, "services/", "providers/")

	outside := map[string]providerOps{}

	for _, dir := range mockDirs(t, s) {
		abs := filepath.Join(s.root, filepath.FromSlash(dir))

		methods, err := driverscan.OperationsOutsideDriver(s.root, abs)
		if err != nil {
			t.Fatal(err)
		}

		if len(methods) == 0 {
			continue
		}

		ops := providerOps{all: driverscan.MockMethods(abs), outside: map[string]bool{}}
		for _, m := range methods {
			ops.outside[m.Name] = true
		}

		outside[dir] = ops
	}

	dirs := map[string]bool{}
	for _, rel := range prodFiles(s.files, []string{"server/"}) {
		dirs[path.Dir(rel)] = true
	}

	for _, dir := range slices.Sorted(maps.Keys(dirs)) {
		files, err := st.parse(dir)
		if err != nil {
			t.Fatal(err)
		}

		for _, problem := range outsideCalls(st, dir, files, outside) {
			t.Error(problem)
		}
	}
}

// providerOps are the exported methods of a provider's Mock, and those of them
// the chain wraps although no driver interface declares them.
type providerOps struct {
	all, outside map[string]bool
}

// outsideCalls returns a line for each method selected in the package dir that
// is an operation outside the driver interfaces of its provider.
func outsideCalls(st *serverTypes, dir string, files map[string]*ast.File, outside map[string]providerOps) []string {
	info := &types.Info{Selections: map[*ast.SelectorExpr]*types.Selection{}}
	st.check(st.src.fset, modulePath+"/"+dir, files, info)

	var out []string

	for sel, picked := range info.Selections {
		fn, ok := picked.Obj().(*types.Func)
		if !ok || fn.Pkg() == nil {
			continue
		}

		for _, provider := range slices.Sorted(maps.Keys(outside)) {
			ops := outside[provider]
			if !ops.outside[fn.Name()] || !declaredFor(fn, dir, provider, ops.all) {
				continue
			}

			out = append(out, fmt.Sprintf("%s: %s.%s is an operation of %s that no driver interface declares: add it to one, "+
				"or mark the method //cloudemu:nointercept <reason>", st.src.fset.Position(sel.Pos()), types.ExprString(sel.X),
				fn.Name(), provider))
		}
	}

	slices.Sort(out)

	return out
}

// declaredFor reports whether the method fn, selected in the server package
// dir, may run on provider: it is a method of a type of provider, or of an
// interface outside services/ whose methods the provider's Mock all has.
func declaredFor(fn *types.Func, dir, provider string, methods map[string]bool) bool {
	from := strings.TrimPrefix(fn.Pkg().Path(), modulePath+"/")
	if from == provider {
		return true
	}

	iface, ok := fn.Signature().Recv().Type().Underlying().(*types.Interface)
	if !ok || strings.HasPrefix(from, "services/") || cloudOf(dir) != cloudOf(provider) {
		return false
	}

	for i := range iface.NumMethods() {
		if !methods[iface.Method(i).Name()] {
			return false
		}
	}

	return true
}

// cloudOf returns the cloud of a package directory: gcp for server/gcp/gke.
func cloudOf(dir string) string {
	parts := strings.Split(dir, "/")
	if len(parts) < 2 { //nolint:mnd // tree and cloud
		return ""
	}

	return parts[1]
}
