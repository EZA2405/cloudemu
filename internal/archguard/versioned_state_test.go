package archguard

import (
	"go/ast"
	"maps"
	"slices"
	"strings"
	"testing"
)

const metricStorePath = modulePath + "/internal/monitoring/metricstore"

// versioned checks one type with a Generation method.
type versioned struct {
	coverage

	root    string
	saved   map[*ast.FuncDecl]bool // the Snapshot call graph
	install map[*ast.FuncDecl]bool // what only builds or restores the service
	metrics map[string]bool        // fields that are metric stores
}

func newVersioned(p *goPkg, kinds map[string]map[string]string, root string) *versioned {
	snap := p.methods[root]["Snapshot"]

	return &versioned{
		coverage: coverage{p: p, kinds: kinds, read: snapshotReads(p, snap), seen: map[string]bool{root: true}},
		root:     root,
		saved:    snapshotCalls(p, snap),
		install:  installOnly(p, root),
		metrics:  map[string]bool{},
	}
}

func (v *versioned) add(f field, typ, why string) {
	v.out = append(v.out, site{key: v.p.dir + "." + typ + "." + f.name + ": " + why, pos: v.p.pos(f.node)})
}

// TestVersionedCandidates is temporary.
func TestVersionedCandidates(t *testing.T) {
	s := repo(t)
	kinds := moduleTypeKinds(t, s)

	ok := 0

	for _, p := range s.packages(t, prodFiles(s.files, []string{"providers/"})) {
		for _, root := range slices.Sorted(maps.Keys(p.methods)) {
			ms := p.methods[root]
			if ms["Snapshot"] == nil || ms["Restore"] == nil || p.structType(root) == nil {
				continue
			}

			v := newVersioned(p, kinds, root)
			v.fields(root)
			v.clockReads()

			if len(v.out) == 0 {
				ok++
				t.Logf("OK %s.%s", p.dir, root)

				continue
			}

			for i, o := range v.out {
				if i < 4 {
					t.Logf("NO %d %s", len(v.out), strings.TrimPrefix(o.key, "providers/"))
				}
			}
		}
	}

	t.Logf("TOTAL ok %d", ok)
}

// fields checks the state fields of typ, which is the root or a struct the
// root holds once.
func (v *versioned) fields(typ string) {
	f := v.p.file(typ)

	for _, fl := range v.stateFields(typ) {
		if emb := v.embeddedStruct(fl); emb != "" {
			if !v.seen[emb] {
				v.seen[emb] = true
				v.fields(emb)
			}

			continue
		}

		if !v.read[fl.name] {
			continue
		}

		switch {
		case syncKind(f, fl.typ) == "memstore":
			if w := v.assigned(fl.name); w != "" {
				v.add(fl, typ, "store replaced in "+w)
			}

			if elem, ok := isMemstore(f, derefType(fl.typ)); ok {
				v.stored(fl, typ, elem)
			}
		case v.isMetricStore(f, fl.typ):
			v.metrics[fl.name] = true
		case v.localStruct(fl.typ) != "" && !v.seen[v.localStruct(fl.typ)]:
			if w := v.assigned(fl.name); w != "" {
				v.add(fl, typ, "replaced in "+w)
			}

			v.seen[v.localStruct(fl.typ)] = true
			v.fields(v.localStruct(fl.typ))
		default:
			if w := v.assigned(fl.name); w != "" {
				v.add(fl, typ, "written outside a store in "+w)
			} else if !scalar(fl.typ) {
				v.add(fl, typ, "not a store")
			}
		}
	}
}

func (v *versioned) localStruct(e ast.Expr) string {
	if id, ok := derefType(e).(*ast.Ident); ok && v.p.structType(id.Name) != nil {
		return id.Name
	}

	return ""
}

func scalar(e ast.Expr) bool {
	id, ok := e.(*ast.Ident)

	return ok && slices.Contains([]string{"string", "bool", "int", "int32", "int64", "uint64", "float64"}, id.Name)
}

func (v *versioned) isMetricStore(f *ast.File, e ast.Expr) bool {
	name, ok := isPkgSel(derefType(e), importName(f, metricStorePath))

	return ok && name == "Store"
}

// stored looks for state a value of a store keeps behind a lock or an atomic
// of its own.
func (v *versioned) stored(at field, typ string, elem ast.Expr) {
	switch x := derefType(elem).(type) {
	case *ast.MapType:
		v.stored(at, typ, x.Value)
	case *ast.ArrayType:
		v.stored(at, typ, x.Elt)
	case *ast.Ident:
		st := v.p.structType(x.Name)
		if st == nil || v.seen["stored "+x.Name] {
			return
		}

		v.seen["stored "+x.Name] = true

		for _, fl := range fields(st) {
			switch k := syncKind(v.p.file(x.Name), fl.typ); k {
			case "mutex", "rwmutex", "atomic", "syncmap":
				v.add(fl, x.Name, "stored value with its own "+k)
			case "memstore":
				if e, ok := isMemstore(v.p.file(x.Name), derefType(fl.typ)); ok {
					v.stored(fl, x.Name, e)
				}
			default:
				v.stored(fl, x.Name, fl.typ)
			}
		}
	}
}

// assigned names a function that writes a field called name after the
// service was built.
func (v *versioned) assigned(name string) string {
	for _, fn := range allFuncs(v.p) {
		if v.install[fn] || fn.Body == nil {
			continue
		}

		found := false

		ast.Inspect(fn.Body, func(n ast.Node) bool {
			if n == nil {
				return true
			}

			ws, _ := writes(n)
			for _, w := range ws {
				if _, names := selectorChain(w); len(names) > 0 && names[0] == name {
					found = true
				}
			}

			if c, ok := n.(*ast.CallExpr); ok {
				if sel, ok := c.Fun.(*ast.SelectorExpr); ok && slices.Contains([]string{"Add", "Store", "CompareAndSwap", "Swap"}, sel.Sel.Name) {
					if in, ok := sel.X.(*ast.SelectorExpr); ok && in.Sel.Name == name {
						found = true
					}
				}
			}

			return !found
		})

		if found {
			return fn.Name.Name
		}
	}

	return ""
}

func (v *versioned) clockReads() {
	for fn := range v.saved {
		if fn.Body == nil {
			continue
		}

		ast.Inspect(fn.Body, func(n ast.Node) bool {
			if sel, ok := n.(*ast.SelectorExpr); ok && (sel.Sel.Name == "Now" || sel.Sel.Name == "Since" || sel.Sel.Name == "now") {
				v.out = append(v.out, site{key: v.p.dir + "." + fn.Name.Name + ": the saved state depends on the time", pos: v.p.pos(sel)})
			}

			return true
		})
	}
}

func allFuncs(p *goPkg) []*ast.FuncDecl {
	var out []*ast.FuncDecl

	for _, n := range slices.Sorted(maps.Keys(p.funcs)) {
		out = append(out, p.funcs[n])
	}

	for _, t := range slices.Sorted(maps.Keys(p.methods)) {
		for _, n := range slices.Sorted(maps.Keys(p.methods[t])) {
			out = append(out, p.methods[t][n])
		}
	}

	return out
}

func snapshotCalls(p *goPkg, from *ast.FuncDecl) map[*ast.FuncDecl]bool {
	byName := map[string][]*ast.FuncDecl{}
	for _, fn := range allFuncs(p) {
		byName[fn.Name.Name] = append(byName[fn.Name.Name], fn)
	}

	queue := []*ast.FuncDecl{from}
	seen := map[*ast.FuncDecl]bool{}

	for len(queue) > 0 {
		fn := queue[0]
		queue = queue[1:]

		if seen[fn] || fn.Body == nil {
			continue
		}

		seen[fn] = true

		ast.Inspect(fn.Body, func(n ast.Node) bool {
			switch n := n.(type) {
			case *ast.SelectorExpr:
				queue = append(queue, byName[n.Sel.Name]...)
			case *ast.Ident:
				queue = append(queue, byName[n.Name]...)
			}

			return true
		})
	}

	return seen
}

// installOnly returns the constructors, Restore, and the functions only they
// call.
func installOnly(p *goPkg, root string) map[*ast.FuncDecl]bool {
	out := map[*ast.FuncDecl]bool{p.methods[root]["Restore"]: true}

	for name, fn := range p.funcs {
		if isCtorName(name) {
			out[fn] = true
		}
	}

	callers := map[string][]*ast.FuncDecl{}

	for _, fn := range allFuncs(p) {
		if fn.Body == nil {
			continue
		}

		ast.Inspect(fn.Body, func(n ast.Node) bool {
			switch n := n.(type) {
			case *ast.SelectorExpr:
				callers[n.Sel.Name] = append(callers[n.Sel.Name], fn)
			case *ast.Ident:
				callers[n.Name] = append(callers[n.Name], fn)
			}

			return true
		})
	}

	for grew := true; grew; {
		grew = false

		for _, fn := range allFuncs(p) {
			from := callers[fn.Name.Name]
			if out[fn] || ast.IsExported(fn.Name.Name) || len(from) == 0 {
				continue
			}

			if !slices.ContainsFunc(from, func(c *ast.FuncDecl) bool { return !out[c] }) {
				out[fn], grew = true, true
			}
		}
	}

	return out
}
