package aws

import (
	"net/http"
	"regexp"
	"strings"

	"github.com/stackshy/cloudemu/v2/server"
	"github.com/stackshy/cloudemu/v2/server/authctx"
	stssrv "github.com/stackshy/cloudemu/v2/server/aws/sts"
	"github.com/stackshy/cloudemu/v2/server/wire/awsauthz"
	"github.com/stackshy/cloudemu/v2/server/wire/awsjson"
	"github.com/stackshy/cloudemu/v2/server/wire/awsquery"
	iamdriver "github.com/stackshy/cloudemu/v2/services/iam/driver"
)

// servicePrefix is the shape of an IAM service prefix ("s3",
// "resource-explorer-2"). A service-wide plan is only built for a name of
// this shape, so an empty or malformed IAMService can never be evaluated as
// a wildcard.
var servicePrefix = regexp.MustCompile(`^[a-z0-9][a-z0-9-]*$`)

// planKind is how the gate authorizes one request, chosen from the handler
// dispatch will run.
type planKind int

const (
	// planNoHandler: no handler serves the request; dispatch answers 501.
	planNoHandler planKind = iota
	// planChecks: the handler (or the target of a JSON-RPC route) named the IAM checks.
	planChecks
	// planUnknownOp: the handler cannot name the operation and will answer
	// with an error, so only unrestricted callers are let through to it.
	planUnknownOp
	// planJSONDeny: a JSON-RPC target that names no operation.
	planJSONDeny
	// planServiceWide: a handler that only names its IAM service. Only a
	// grant covering every action of the service allows it.
	planServiceWide
	// planAuthnOnly: a handler IAM does not govern.
	planAuthnOnly
	// planUnmapped: anything else, including a request whose query string or
	// form body does not parse. Fails closed for restricted callers.
	planUnmapped
)

// authzPlan is the resolved authorization for one request.
type authzPlan struct {
	kind planKind
	// req is the probe the plan was resolved on, or nil when the request did
	// not parse. A deny is rendered from it, since its form is already parsed.
	req    *http.Request
	checks []awsauthz.Check
	// cond holds the service condition keys a ContextResolver returned.
	cond map[string]string
	// action names the operation in a deny message for the plans without
	// checks (the service-wide action for planServiceWide).
	action string
}

// resolvePlan picks the plan from the handler dispatch will run (h, found
// on probe by probeRoute, with the route that picked it). probed=false means
// the request did not parse.
func (g *gateConfig) resolvePlan(probe *http.Request, route *server.Route, h server.Handler, probed bool) authzPlan {
	if !probed {
		return authzPlan{kind: planUnmapped}
	}

	if h == nil {
		return authzPlan{kind: planNoHandler}
	}

	if plan, ok := g.resolverPlan(probe, h); ok {
		return plan
	}

	if svc := iamService(h); servicePrefix.MatchString(svc) {
		// Only a route that matched on X-Amz-Target reads it, so a forged
		// header cannot steer the action authorized for any other route.
		if route.Match.TargetPrefix != "" {
			return jsonRPCPlan(probe, route, svc)
		}

		return authzPlan{kind: planServiceWide, req: probe, action: svc + ":*"}
	}

	if g.authnOnly[h] {
		return authzPlan{kind: planAuthnOnly}
	}

	return authzPlan{kind: planUnmapped, req: probe}
}

// resolverPlan is the plan of a handler that names its own checks (a
// Resolver, or a ContextResolver that also returns condition keys). ok=false
// when h is neither.
func (g *gateConfig) resolverPlan(probe *http.Request, h server.Handler) (authzPlan, bool) {
	var (
		checks []awsauthz.Check
		cond   map[string]string
		known  bool
	)

	switch res := h.(type) {
	case awsauthz.ContextResolver:
		checks, cond, known = res.IAMChecksWithContext(probe, g.scope)
	case awsauthz.Resolver:
		checks, known = res.IAMChecks(probe, g.scope)
	default:
		return authzPlan{}, false
	}

	if !known {
		return authzPlan{kind: planUnknownOp, req: probe, action: iamService(h) + ":" + rawOperation(probe)}, true
	}

	return authzPlan{kind: planChecks, req: probe, checks: checks, cond: cond}, true
}

// jsonRPCPlan binds a JSON-RPC request to its action: the IAM service of the
// handler its route picked, and the operation that follows the route's target
// prefix. A target that names no operation fails closed. The resource is
// unknown: a JSON-RPC handler that can name its resources does so as a
// Resolver.
func jsonRPCPlan(probe *http.Request, route *server.Route, service string) authzPlan {
	op := strings.TrimPrefix(probe.Header.Get("X-Amz-Target"), route.Match.TargetPrefix)
	action := service + ":" + op

	if op == "" || strings.Contains(op, ".") {
		return authzPlan{kind: planJSONDeny, req: probe, action: action}
	}

	return authzPlan{kind: planChecks, req: probe, checks: awsauthz.Single(action, "")}
}

// forbiddenFor returns the first action of the plan that a credential of kind
// may never perform, or "".
func (p authzPlan) forbiddenFor(kind stssrv.SessionKind) string {
	if kind == stssrv.KindNone {
		return ""
	}

	for _, c := range p.checks {
		if kind.Forbids(c.Action) {
			return c.Action
		}
	}

	if p.action != "" && kind.Forbids(p.action) {
		return p.action
	}

	return ""
}

// denyTarget is the request a deny is rendered from: the probe when there is
// one, else the original request.
func (p authzPlan) denyTarget(r *http.Request) *http.Request {
	if p.req != nil {
		return p.req
	}

	return r
}

// iamService returns the IAM service prefix a handler declares, or "".
func iamService(h server.Handler) string {
	if n, ok := h.(awsauthz.ServiceNamer); ok {
		return n.IAMService()
	}

	return ""
}

// rawOperation names, for the deny message only, an operation the handler
// cannot name: the form Action of a query request, else the operation in
// X-Amz-Target of a JSON-RPC one. It never decides the authorization.
func rawOperation(probe *http.Request) string {
	if probe.Form != nil {
		if a := probe.Form.Get("Action"); a != "" {
			return a
		}
	}

	target := probe.Header.Get("X-Amz-Target")
	if op := target[strings.LastIndexByte(target, '.')+1:]; op != "" {
		return op
	}

	return "UnknownOperation"
}

// authorize applies plan to the authenticated caller p. On allow it returns
// the request carrying the principal and the gate's evaluation; on deny it
// has written the 403.
//
// kind is the STS session kind of a temporary credential. A role session is
// strict: its principal is the role, which is evaluated on its policies
// alone, so the root and no-policies bootstrap shortcuts that apply to IAM
// users do not apply. Every session kind is also barred from the STS and IAM
// operations AWS never lets it call (stssrv.SessionKind.Forbids), whatever
// its policies say.
func (g *gateConfig) authorize(
	w http.ResponseWriter, r *http.Request, h server.Handler, plan authzPlan, p *authctx.Principal, kind stssrv.SessionKind,
) (*http.Request, bool) {
	if plan.kind == planNoHandler || plan.kind == planAuthnOnly {
		return withPrincipal(r, *p), true
	}

	if plan.kind == planJSONDeny {
		writeAccessDenied(w, plan.denyTarget(r), h, denyMessage(p, plan.action, "", false))
		return r, false
	}

	if action := plan.forbiddenFor(kind); action != "" {
		writeAccessDenied(w, plan.denyTarget(r), h, "User: "+principalARN(p)+" is not authorized to perform: "+action)

		return r, false
	}

	ev := awsauthz.Evaluation{Principal: *p, CondCtx: awsauthz.ConditionContext(r, p, g.scope, g.clock.Now())}
	awsauthz.MergeContext(ev.CondCtx, plan.cond, iamService(h))
	strict := kind == stssrv.KindRole
	shortcut := !strict && (isAdminPrincipal(*p) || !principalHasPolicies(r, *p, g.iam))

	if msg := g.decide(r, p, plan, &ev, shortcut); msg != "" {
		writeAccessDenied(w, plan.denyTarget(r), h, msg)
		return r, false
	}

	r = withPrincipal(r, *p)

	return r.WithContext(awsauthz.WithEvaluation(r.Context(), &ev)), true
}

// decide evaluates the plans that depend on the caller's policies. It
// returns a deny message, or "" to allow, and records the ResourcePolicy
// decisions in ev.
func (g *gateConfig) decide(r *http.Request, p *authctx.Principal, plan authzPlan, ev *awsauthz.Evaluation, shortcut bool) string {
	var msg string

	switch plan.kind {
	case planChecks:
		ev.Decisions, msg = g.evaluateChecks(r, p, plan.checks, ev.CondCtx, shortcut)
	case planServiceWide:
		msg = g.evaluateServiceWide(r, p, plan.action, ev.CondCtx, shortcut)
	case planUnknownOp, planUnmapped:
		if !shortcut {
			msg = denyMessage(p, plan.action, "", false)
		}
	case planNoHandler, planAuthnOnly, planJSONDeny: // decided before the policies are read
	}

	return msg
}

// evaluateChecks evaluates each check against the caller's identity policies.
// It returns the decisions recorded for ResourcePolicy checks, and a deny
// message when a check denies the request.
func (g *gateConfig) evaluateChecks(
	r *http.Request, p *authctx.Principal, checks []awsauthz.Check, cctx map[string]string, shortcut bool,
) (decisions map[awsauthz.Check]awsauthz.Decision, denied string) {
	decisions = map[awsauthz.Check]awsauthz.Decision{}

	for _, c := range checks {
		d := awsauthz.Allowed
		if !shortcut {
			d = g.evaluate(r, p, c, cctx)
		}

		switch {
		case d == awsauthz.ExplicitDeny:
			return nil, denyMessage(p, c.Action, messageResource(c), true)
		case d == awsauthz.ImplicitDeny && c.Mode == awsauthz.Required:
			return nil, denyMessage(p, c.Action, messageResource(c), false)
		}

		if c.Mode == awsauthz.ResourcePolicy {
			decisions[c] = d
		}
	}

	return decisions, ""
}

// messageResource is the resource a deny message names for c.
func messageResource(c awsauthz.Check) string {
	if c.MessageResource != "" {
		return c.MessageResource
	}

	return c.Resource
}

// evaluateServiceWide allows the caller only when its policies grant every
// action of the service on every resource. action is "<svc>:*".
func (g *gateConfig) evaluateServiceWide(
	r *http.Request, p *authctx.Principal, action string, cctx map[string]string, shortcut bool,
) string {
	if shortcut {
		return ""
	}

	pe, ok := g.iam.(iamdriver.PermissionEvaluator)
	if !ok {
		return denyMessage(p, action, "*", false)
	}

	d := pe.EvaluateServiceWide(r.Context(), p.UserName, strings.TrimSuffix(action, ":*"), cctx)
	if d == iamdriver.DecisionAllowed {
		return ""
	}

	return denyMessage(p, action, "*", d == iamdriver.DecisionExplicitDeny)
}

// evaluate returns the identity decision for one check. An empty Resource is
// evaluated as an unknown resource.
func (g *gateConfig) evaluate(r *http.Request, p *authctx.Principal, c awsauthz.Check, cctx map[string]string) awsauthz.Decision {
	if pe, ok := g.iam.(iamdriver.PermissionEvaluator); ok {
		return awsauthz.Decision(pe.EvaluatePermission(r.Context(), iamdriver.EvalRequest{
			Principal: p.UserName, Action: c.Action, Resource: c.Resource, ResourceKnown: c.Resource != "", Context: cctx,
		}))
	}

	resource := c.Resource
	if resource == "" {
		resource = "*"
	}

	if checkPermission(r, p, g.iam, c.Action, resource, cctx) {
		return awsauthz.Allowed
	}

	return awsauthz.ImplicitDeny
}

// checkPermission is the fallback for an IAM driver without the tri-state
// PermissionEvaluator: a plain allow/deny for one action and resource.
func checkPermission(
	r *http.Request, p *authctx.Principal, iamDriver iamdriver.IAM, action, resource string, cctx map[string]string,
) bool {
	if ca, ok := iamDriver.(iamdriver.ContextualAuthorizer); ok {
		allowed, err := ca.CheckPermissionWithContext(r.Context(), p.UserName, action, resource, cctx)
		return err == nil && allowed
	}

	allowed, err := iamDriver.CheckPermission(r.Context(), p.UserName, action, resource)

	return err == nil && allowed
}

// isAdminPrincipal reports whether p is the account-root / bootstrap admin
// identity, which is always allowed (mirroring real IAM, where root has full
// access). A verified long-term key always resolves to a named IAM user, so in
// practice this guards an explicit root identity and the defensive empty-name
// case.
func isAdminPrincipal(p authctx.Principal) bool {
	return p.UserName == "" || p.UserName == "root" || strings.HasSuffix(p.ARN, ":root")
}

// principalHasPolicies reports whether the IAM driver can see any policies in
// effect for p. When the driver cannot be inspected, or the principal has no
// policies at all, authorization is left unenforced so a freshly created
// key-only user is not locked out before any policy is written.
func principalHasPolicies(r *http.Request, p authctx.Principal, iamDriver iamdriver.IAM) bool {
	inspector, ok := iamDriver.(iamdriver.PolicyInspector)
	if !ok {
		return false
	}

	return inspector.PrincipalHasPolicies(r.Context(), p.UserName)
}

// denyMessage is the AWS AccessDenied message for action on resource. An
// unknown resource is shown as "*"; with no action (a request the gate could
// not bind to any IAM service) the message names none.
func denyMessage(p *authctx.Principal, action, resource string, explicit bool) string {
	if action == "" {
		return "User: " + principalARN(p) + " is not authorized to perform this request"
	}

	if resource == "" {
		resource = "*"
	}

	msg := "User: " + principalARN(p) + " is not authorized to perform: " + action + " on resource: " + resource

	if explicit {
		return msg + " with an explicit deny in an identity-based policy"
	}

	return msg + " because no identity-based policy allows the " + action + " action"
}

// writeAccessDenied renders an authorization 403. A handler with its own 403
// shape writes it; otherwise the shape follows the request: the query
// protocol gets the XML AccessDenied error, everything else the JSON
// AccessDeniedException (with X-Amzn-Errortype).
func writeAccessDenied(w http.ResponseWriter, r *http.Request, h server.Handler, msg string) {
	if dw, ok := h.(awsauthz.DenyWriter); ok {
		dw.WriteAccessDenied(w, r, msg)
		return
	}

	if isQueryShaped(r) {
		awsquery.WriteXMLError(w, http.StatusForbidden, "AccessDenied", msg)
		return
	}

	awsjson.WriteError(w, http.StatusForbidden, "AccessDeniedException", msg)
}

// isQueryShaped reports whether r is an AWS query-protocol request: no
// X-Amz-Target, and a form body or an Action in the query string.
func isQueryShaped(r *http.Request) bool {
	if r.Header.Get("X-Amz-Target") != "" {
		return false
	}

	return strings.HasPrefix(r.Header.Get("Content-Type"), urlEncodedForm) || r.URL.Query().Get("Action") != ""
}

// principalARN returns a stable identifier for the caller in an error message,
// preferring the resolved ARN and falling back to the user name.
func principalARN(p *authctx.Principal) string {
	if p.ARN != "" {
		return p.ARN
	}

	return p.UserName
}
