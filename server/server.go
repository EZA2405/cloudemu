// Package server provides a pluggable SDK-compatible HTTP server.
//
// The core Server is protocol-agnostic: its Router picks the Handler of each
// request from the routes the handlers declare. Each Handler is a
// self-contained package (e.g. server/aws/s3, server/aws/dynamodb) that speaks
// its own wire format. A cloud builds its Server once, with New or MustNew,
// from its gates and its handlers; adding a service is one new package and one
// entry in that cloud's handler list.
package server

import (
	"errors"
	"fmt"
	"net/http"
	"slices"

	opdriver "github.com/stackshy/cloudemu/v2/services/operations/driver"
)

// Handler is a self-contained protocol handler served by a Server. Routes
// declares the requests it serves; ServeHTTP writes the response. The routes
// are read once, when the server is built.
type Handler interface {
	Routes() []Route
	ServeHTTP(w http.ResponseWriter, r *http.Request)
}

// PublicRequester is an optional Handler capability for services that serve some
// operations without credentials (AWS noAuth operations such as Cognito
// InitiateAuth, or an API Gateway invoke). PublicRequest reports whether the
// handler serves r as one of those public operations. It must answer true only
// for the exact public routes the handler itself serves, since an
// authentication hook lets such requests through unsigned. It must decide from
// the method, URL and headers alone and leave the body unread, because the
// same request is then authorized from its body.
type PublicRequester interface {
	PublicRequest(r *http.Request) bool
}

// Gates holds what a cloud's server needs besides its handlers. Cloud names
// the cloud the server speaks for, such as "aws" or "gcp". Normalizers run in
// order on every request before it is routed.
type Gates struct {
	Cloud       string
	Normalizers []Normalizer
}

var (
	errNoCloud    = errors.New("server: Gates.Cloud is empty")
	errNilHandler = errors.New("server: nil handler")
)

// Server routes incoming HTTP requests to its Handlers. Server itself
// implements http.Handler, so httptest.NewServer(srv) works.
type Server struct {
	router *Router
	// observer, when set, is called after a handler serves a request. It is a
	// generic post-dispatch hook (protocol-agnostic) used, for example, to record
	// API activity for CloudTrail. Nil by default, so it adds no behavior.
	observer func(*http.Request)
	// handlerObserver is like observer but also receives the handler that
	// served the request, so a hook can ask it about the operation it ran.
	handlerObserver func(Handler, *http.Request)
	// around, when set, serves a matched request in place of the handler's
	// own ServeHTTP, and is expected to call it.
	around func(Handler, http.ResponseWriter, *http.Request)
	// preDispatch, when set, runs before routing. It may authenticate
	// the request, replace it (e.g. attaching a resolved principal to the
	// context), and report whether dispatch should proceed. When it returns
	// proceed=false it has already written the response. Nil by default, so it
	// adds no behavior; the default request path is byte-for-byte unchanged.
	preDispatch func(http.ResponseWriter, *http.Request) (*http.Request, bool)
	// notImplemented, when set, writes the response for a request no route
	// claims, so each cloud can answer in its own error format. Nil keeps the
	// plain-text 501.
	notImplemented http.HandlerFunc
}

// New builds the Server of one cloud from its gates and its handlers. It
// fails when a handler declares no routes or two routes overlap. The order of
// hs matters only between routes the router cannot rank by their keys (see
// NewRouter).
func New(g Gates, hs ...Handler) (*Server, error) {
	if g.Cloud == "" {
		return nil, errNoCloud
	}

	for i, h := range hs {
		if h == nil {
			return nil, fmt.Errorf("%w at position %d of the %s handlers", errNilHandler, i, g.Cloud)
		}
	}

	rt, err := NewRouter(hs, slices.Clone(g.Normalizers)...)
	if err != nil {
		return nil, fmt.Errorf("%s handlers: %w", g.Cloud, err)
	}

	return &Server{router: rt}, nil
}

// MustNew is New for a cloud's assembly code, whose gates and handlers are
// fixed: an error there is a programming mistake, so it panics.
func MustNew(g Gates, hs ...Handler) *Server {
	s, err := New(g, hs...)
	if err != nil {
		panic(err)
	}

	return s
}

// SetObserver installs a post-dispatch hook called with each request a handler
// served. It is generic and optional; passing nil disables it.
func (s *Server) SetObserver(fn func(*http.Request)) {
	s.observer = fn
}

// SetHandlerObserver installs a post-dispatch hook called, after any observer
// set with SetObserver, with the handler that served each request and the
// request. It is generic and optional; passing nil disables it.
func (s *Server) SetHandlerObserver(fn func(Handler, *http.Request)) {
	s.handlerObserver = fn
}

// SetAround installs a hook that runs a matched request: it is given the
// handler and must call its ServeHTTP, so it can look at state before the
// request and at the response after it. Passing nil disables it.
func (s *Server) SetAround(fn func(Handler, http.ResponseWriter, *http.Request)) {
	s.around = fn
}

// SetPreDispatch installs a hook that runs before routing. It may
// authenticate the request and return a replacement request (e.g. with a
// principal on its context); returning proceed=false stops dispatch after the
// hook has written the response. It is generic and optional; passing nil
// disables it, restoring the default request path exactly.
func (s *Server) SetPreDispatch(fn func(http.ResponseWriter, *http.Request) (*http.Request, bool)) {
	s.preDispatch = fn
}

// SetNotImplemented installs the writer for requests no route claims.
// Passing nil restores the plain-text 501.
func (s *Server) SetNotImplemented(fn http.HandlerFunc) {
	s.notImplemented = fn
}

// ServeHTTP dispatches to the handler of the route that claims the request, or
// responds 501 Not Implemented if none does.
func (s *Server) ServeHTTP(w http.ResponseWriter, r *http.Request) {
	// Every dispatch gets its own slot, one inside another request included,
	// so a sub-request never fills the slot of the request around it.
	r = r.WithContext(opdriver.WithSlot(r.Context()))

	if s.preDispatch != nil {
		var proceed bool
		if r, proceed = s.preDispatch(w, r); !proceed {
			return
		}
	}

	r, _, h := s.Resolve(r)
	if h != nil {
		if s.around != nil {
			s.around(h, w, r)
		} else {
			h.ServeHTTP(w, r)
		}

		if s.observer != nil {
			s.observer(r)
		}

		if s.handlerObserver != nil {
			s.handlerObserver(h, r)
		}

		return
	}

	if s.notImplemented != nil {
		s.notImplemented(w, r)
		return
	}

	http.Error(w, "no handler registered for this request", http.StatusNotImplemented)
}

// Resolve runs the normalizers and returns the request they produced, the
// route that claims it and the handler that would serve it. Both are nil when
// nothing serves the request. A pre-dispatch hook uses it to bind a decision
// to the handler that actually runs. The body of r stays readable from its
// first byte.
func (s *Server) Resolve(r *http.Request) (*http.Request, *Route, Handler) {
	return s.router.Resolve(r)
}
