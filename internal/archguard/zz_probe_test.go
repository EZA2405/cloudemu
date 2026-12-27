package archguard

import (
	"go/ast"
	"testing"
)

func TestZZLockLocalIfaces(t *testing.T) {
	s := repo(t)
	ifaces, engines := driverInterfaces(t, s), engineHelpers(t, s)
	for _, p := range s.packages(t, prodFiles(s.files, []string{"providers/"})) {
		services := serviceFields(p, ifaces)
		local := map[string]map[string]bool{}
		for name := range p.types {
			for _, fl := range fields(p.structType(name)) {
				id, ok := fl.typ.(*ast.Ident)
				isF := false
				if _, f := fl.typ.(*ast.FuncType); f { isF = true }
				if ok && p.types[id.Name] != nil {
					if _, i := p.types[id.Name].Type.(*ast.InterfaceType); i { isF = true }
				}
				if isF {
					if local[name] == nil { local[name] = map[string]bool{} }
					local[name][fl.name] = true
				}
			}
		}
		lc := callingMethods(p, local, engines)
		sc := callingMethods(p, services, engines)
		for recv, ms := range p.methods {
			for _, fn := range ms {
				if fn.Body == nil || recvName(fn) == "" { continue }
				for _, n := range lockedServiceCalls(fn, local[recv], lc[recv], p.outside(fn, nil)) {
					t.Logf("LOCAL %s %s", declKey(p.declFile[fn], fn), p.pos(n))
				}
				ast.Inspect(fn.Body, func(n ast.Node) bool {
					c, ok := n.(*ast.CallExpr)
					if !ok { return true }
					sel, ok := c.Fun.(*ast.SelectorExpr)
					if !ok { return true }
					switch sel.Sel.Name { case "Update", "UpdateOrDelete", "Mutate": default: return true }
					for _, a := range c.Args {
						if l, ok := a.(*ast.FuncLit); ok {
							for _, x := range serviceCalls(l.Body, recvName(fn), services[recv], sc[recv], p.outside(fn, engines)) {
								t.Logf("CALLBACK %s %s", declKey(p.declFile[fn], fn), p.pos(x))
							}
							for _, x := range serviceCalls(l.Body, recvName(fn), local[recv], lc[recv], p.outside(fn, engines)) {
								t.Logf("CALLBACK-LOCAL %s %s", declKey(p.declFile[fn], fn), p.pos(x))
							}
						}
					}
					return true
				})
			}
		}
	}
}
