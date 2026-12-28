// Command platformcheck type-checks a command and everything it imports for
// other platforms, without compiling it:
//
//	go run ./internal/platformcheck ./cmd/cloudemu linux/arm64 windows/amd64
//
// A change that breaks one platform (a syscall Windows does not have, a file
// left out by a build tag) fails here in seconds; compiling the CLI for a
// platform takes minutes. The Release builds job runs it on a pull request and
// compiles every platform on development and before a release.
package main

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"go/ast"
	"go/parser"
	"go/token"
	"go/types"
	"io"
	"os"
	"os/exec"
	"path/filepath"
	"runtime"
	"strings"
	"sync"
)

const minArgs = 3 // the program, the package and one platform

var (
	errUsage     = errors.New("usage: platformcheck <package> <goos/goarch>, one or more platforms")
	errTypeCheck = errors.New("does not type-check")
	errNoImport  = errors.New("not among the listed packages")
)

func main() {
	if err := run(context.Background(), os.Args, os.Stdout); err != nil {
		fmt.Fprintln(os.Stderr, "platformcheck:", err)
		os.Exit(1)
	}
}

// run checks every platform, also after one failed, so one run shows them all.
func run(ctx context.Context, args []string, out io.Writer) error {
	if len(args) < minArgs {
		return errUsage
	}

	var errs []error

	for _, platform := range args[2:] {
		n, err := checkPlatform(ctx, ".", args[1], platform)
		if err != nil {
			errs = append(errs, fmt.Errorf("%s: %w", platform, err))

			continue
		}

		fmt.Fprintf(out, "%s: %d packages type-check\n", platform, n)
	}

	return errors.Join(errs...)
}

// listed is the part of a go list package this command reads.
type listed struct {
	ImportPath string
	Dir        string
	Standard   bool
	GoFiles    []string
	Imports    []string
	ImportMap  map[string]string
	Module     *struct{ GoVersion string }
}

// node is one package: done is closed when its result is set.
type node struct {
	listed
	done chan struct{}
	pkg  *types.Package
	err  error
}

// checkPlatform type-checks pkg and its dependencies, found from dir, and
// returns how many packages that are.
func checkPlatform(ctx context.Context, dir, pkg, platform string) (int, error) {
	goos, goarch, ok := strings.Cut(platform, "/")
	sizes := types.SizesFor("gc", goarch)

	if !ok || sizes == nil {
		return 0, errUsage
	}

	nodes, err := list(ctx, dir, pkg, goos, goarch)
	if err != nil {
		return 0, err
	}

	c := checker{fset: token.NewFileSet(), sizes: sizes, nodes: nodes, slots: make(chan struct{}, runtime.GOMAXPROCS(0))}

	var wg sync.WaitGroup

	for _, n := range nodes {
		wg.Go(func() { c.check(n) })
	}

	wg.Wait()

	var errs []error

	for _, n := range nodes {
		errs = append(errs, n.err)
	}

	return len(nodes), errors.Join(errs...)
}

// list returns pkg and its dependencies for a platform, without cgo as a
// release builds. go list fails on a missing package, file or embed pattern.
func list(ctx context.Context, dir, pkg, goos, goarch string) (map[string]*node, error) {
	const fields = "-json=ImportPath,Dir,Standard,GoFiles,Imports,ImportMap,Module"

	var stderr bytes.Buffer

	cmd := exec.CommandContext(ctx, "go", "list", "-deps", fields, "--", pkg) //nolint:gosec // the package the CI job names
	cmd.Dir = dir
	cmd.Stderr = &stderr
	cmd.Env = append(cmd.Environ(), "CGO_ENABLED=0", "GOOS="+goos, "GOARCH="+goarch)

	out, err := cmd.Output()
	if err != nil {
		return nil, fmt.Errorf("go list: %w: %s", err, stderr.String())
	}

	nodes := map[string]*node{}

	for dec := json.NewDecoder(bytes.NewReader(out)); dec.More(); {
		n := &node{done: make(chan struct{})}
		if err := dec.Decode(&n.listed); err != nil {
			return nil, fmt.Errorf("go list: %w", err)
		}

		nodes[n.ImportPath] = n
	}

	return nodes, nil
}

type checker struct {
	fset  *token.FileSet
	sizes types.Sizes
	nodes map[string]*node
	slots chan struct{} // one per package checked at the same time
}

// check type-checks one package once its imports are checked.
func (c *checker) check(n *node) {
	defer close(n.done)

	if n.ImportPath == "unsafe" {
		n.pkg = types.Unsafe

		return
	}

	for _, path := range n.Imports {
		if dep := c.nodes[path]; dep != nil {
			<-dep.done
		}
	}

	c.slots <- struct{}{}

	defer func() { <-c.slots }()

	files, err := c.parse(n)
	if err != nil {
		n.err = err

		return
	}

	conf := types.Config{
		Importer: importer{n: n, nodes: c.nodes},
		Sizes:    c.sizes,
		// The toolchain's own tests cover the bodies of the standard library.
		IgnoreFuncBodies: n.Standard,
	}
	if n.Module != nil && n.Module.GoVersion != "" {
		conf.GoVersion = "go" + n.Module.GoVersion
	}

	if n.pkg, err = conf.Check(n.ImportPath, c.fset, files, nil); err != nil {
		n.err = fmt.Errorf("%s %w: %w", n.ImportPath, errTypeCheck, err)
	}
}

func (c *checker) parse(n *node) ([]*ast.File, error) {
	files := make([]*ast.File, 0, len(n.GoFiles))

	for _, name := range n.GoFiles {
		// Comments hold the go:build line that sets a file's language version.
		f, err := parser.ParseFile(c.fset, filepath.Join(n.Dir, name), nil, parser.ParseComments|parser.SkipObjectResolution)
		if err != nil {
			return nil, err
		}

		files = append(files, f)
	}

	return files, nil
}

// importer resolves the imports of one package among the checked ones.
type importer struct {
	n     *node
	nodes map[string]*node
}

func (i importer) Import(path string) (*types.Package, error) {
	if mapped := i.n.ImportMap[path]; mapped != "" {
		path = mapped
	}

	dep := i.nodes[path]
	if dep == nil || dep.pkg == nil {
		return nil, fmt.Errorf("%s: %w", path, errNoImport)
	}

	return dep.pkg, nil
}
