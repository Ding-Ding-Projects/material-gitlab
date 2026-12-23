package oauthproxy

import (
	"fmt"
	"io"
	"net/http"
	"net/http/httptest"
	"net/url"
	"strings"
	"testing"

	"github.com/sirupsen/logrus"
	logrustest "github.com/sirupsen/logrus/hooks/test"
	"github.com/stretchr/testify/require"

	"gitlab.com/gitlab-org/gitlab/workhorse/internal/api"
	"gitlab.com/gitlab-org/gitlab/workhorse/internal/helper"
	"gitlab.com/gitlab-org/gitlab/workhorse/internal/testhelper"
)

const (
	decisionRailsBody = `{"destination":"rails"}`
	decisionIAMBody   = `{"destination":"iam"}`

	decisionRailsFlagDisabledBody = `{"destination":"rails","reason":"flag_disabled"}`
	decisionRailsRateLimitedBody  = `{"destination":"rails","reason":"rate_limited"}`
)

var testIAMServiceURL = helper.URLMustParse("http://iam.test:8084")

// recordingHandler captures invocation count and request body so tests can
// verify which proxy received the request and that the body survived the
// read-and-replay cycle in routeTokenEndpoint.
type recordingHandler struct {
	called   int
	lastBody string
}

func (h *recordingHandler) ServeHTTP(_ http.ResponseWriter, r *http.Request) {
	h.called++
	if r.Body != nil {
		body, _ := io.ReadAll(r.Body)
		h.lastBody = string(body)
	}
}

func newTestHandler() (*Handler, *recordingHandler, *recordingHandler) {
	rails := &recordingHandler{}
	iam := &recordingHandler{}
	return &Handler{RailsProxy: rails, IAMProxy: iam, IAMServiceURL: testIAMServiceURL}, rails, iam
}

func formPost(path, body string) *http.Request {
	r := httptest.NewRequest(http.MethodPost, path, strings.NewReader(body))
	r.Header.Set("Content-Type", "application/x-www-form-urlencoded")
	return r
}

// === BuildAuthorizeRoute ===

func TestBuildAuthorizeRoute_ReturnsRailsProxyUnchangedWhenIAMURLIsNil(t *testing.T) {
	rails := &recordingHandler{}
	built := (&Handler{RailsProxy: rails}).BuildAuthorizeRoute()

	// Zero-overhead invariant: when IAM routing is off, return the exact
	// RailsProxy with no wrapper.
	require.Same(t, rails, built)
}

func TestBuildAuthorizeRoute_FallsBackToRailsWhenDependenciesMissing(t *testing.T) {
	tests := []struct {
		name    string
		handler *Handler
	}{
		{
			name:    "IAMProxy nil",
			handler: &Handler{RailsProxy: &recordingHandler{}, API: &api.API{}, IAMServiceURL: testIAMServiceURL},
		},
		{
			name:    "API nil",
			handler: &Handler{RailsProxy: &recordingHandler{}, IAMProxy: &recordingHandler{}, IAMServiceURL: testIAMServiceURL},
		},
	}

	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			// Misconfigurations must degrade to RailsProxy at build time
			// rather than panic on the first request.
			require.Same(t, tt.handler.RailsProxy, tt.handler.BuildAuthorizeRoute())
		})
	}
}

func TestBuildAuthorizeRoute_Routing(t *testing.T) {
	tests := []struct {
		name     string
		method   string
		path     string
		query    string
		body     string
		decision string // what the routing endpoint returns; "" means no client_id seen
		wantIAM  bool
	}{
		{
			name: "GET authorize, FF enabled for client_id", method: http.MethodGet,
			path: "/oauth/authorize", query: "client_id=app-uid-1&response_type=code",
			decision: "iam", wantIAM: true,
		},
		{
			name: "GET authorize, FF disabled for client_id", method: http.MethodGet,
			path: "/oauth/authorize", query: "client_id=app-uid-2&response_type=code",
			decision: "rails", wantIAM: false,
		},
		{
			name: "GET authorize, missing client_id falls through to Rails decision", method: http.MethodGet,
			path: "/oauth/authorize", query: "response_type=code",
			decision: "rails", wantIAM: false,
		},
		{
			name: "POST authorize, FF enabled for client_id", method: http.MethodPost,
			path: "/oauth/authorize", body: "client_id=app-uid-3&scope=read",
			decision: "iam", wantIAM: true,
		},
		{
			name: "POST authorize, FF disabled for client_id", method: http.MethodPost,
			path: "/oauth/authorize", body: "client_id=app-uid-4&scope=read",
			decision: "rails", wantIAM: false,
		},
		{
			name: "unknown destination string falls back to Rails", method: http.MethodGet,
			path: "/oauth/authorize", query: "client_id=app-uid-5",
			decision: "somewhere-else", wantIAM: false,
		},
	}

	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			var seenClientID string
			h, rails, iam := newAuthorizeTestHandler(t, func(r *http.Request) (int, string) {
				seenClientID = r.URL.Query().Get("client_id")
				return http.StatusOK, fmt.Sprintf(`{"destination":%q}`, tt.decision)
			})

			req := buildAuthorizeRequest(tt.method, tt.path, tt.query, tt.body)
			h.BuildAuthorizeRoute().ServeHTTP(httptest.NewRecorder(), req)

			if tt.wantIAM {
				require.Equal(t, 1, iam.called, "expected request to go to IAM")
				require.Equal(t, 0, rails.called)
				if tt.body != "" {
					require.Equal(t, tt.body, iam.lastBody, "POST body must be preserved on the IAM path")
				}
			} else {
				require.Equal(t, 1, rails.called, "expected request to go to Rails")
				require.Equal(t, 0, iam.called)
				if tt.body != "" {
					require.Equal(t, tt.body, rails.lastBody, "POST body must be preserved on the Rails path")
				}
			}

			// The routing endpoint sees client_id in its query string regardless
			// of where it appeared in the original request (query vs body).
			wantClientID := expectedClientID(tt.query, tt.body)
			require.Equal(t, wantClientID, seenClientID,
				"client_id must reach the routing endpoint as a query parameter")
		})
	}
}

func TestBuildAuthorizeRoute_FallsBackToRailsWhenPreAuthorizeFails(t *testing.T) {
	h, rails, iam := newAuthorizeTestHandler(t, func(_ *http.Request) (int, string) {
		return http.StatusInternalServerError, ""
	})

	req := buildAuthorizeRequest(http.MethodGet, "/oauth/authorize", "client_id=app-uid-x", "")
	h.BuildAuthorizeRoute().ServeHTTP(httptest.NewRecorder(), req)

	require.Equal(t, 1, rails.called, "PreAuthorize errors fall back to Rails (safe default)")
	require.Equal(t, 0, iam.called)
}

func TestBuildAuthorizeRoute_RejectsOversizedPOSTBody(t *testing.T) {
	h, rails, iam := newAuthorizeTestHandler(t, func(_ *http.Request) (int, string) {
		return http.StatusOK, decisionRailsBody
	})

	body := strings.Repeat("x", maxOAuthBodySize+1)
	req := formPost("/oauth/authorize", body)
	rec := httptest.NewRecorder()

	h.BuildAuthorizeRoute().ServeHTTP(rec, req)

	require.Equal(t, http.StatusRequestEntityTooLarge, rec.Code)
	require.Equal(t, 0, rails.called, "oversized body must not reach Rails")
	require.Equal(t, 0, iam.called, "oversized body must not reach IAM")
}

func TestBuildAuthorizeRoute_FlowVerifierRoutesToIAMWithoutPreAuthorize(t *testing.T) {
	tests := []struct {
		name  string
		query string
	}{
		{"login_verifier", "login_verifier=lv_abc&client_id=app-uid-1"},
		{"consent_verifier", "consent_verifier=cv_xyz&client_id=app-uid-1"},
	}

	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			routingCalls := 0
			h, rails, iam := newAuthorizeTestHandler(t, func(_ *http.Request) (int, string) {
				routingCalls++
				return http.StatusOK, decisionRailsBody
			})

			req := buildAuthorizeRequest(http.MethodGet, "/oauth/authorize", tt.query, "")
			h.BuildAuthorizeRoute().ServeHTTP(httptest.NewRecorder(), req)

			require.Equal(t, 0, routingCalls, "a flow verifier must route to IAM without an oauth_routing call")
			require.Equal(t, 1, iam.called, "flow verifier routes to IAM regardless of FF")
			require.Equal(t, 0, rails.called)
		})
	}
}

func TestBuildAuthorizeRoute_OversizedClientIDRoutesToRailsWithoutPreAuthorize(t *testing.T) {
	oversized := strings.Repeat("a", maxClientIDLength+1)

	tests := []struct {
		name   string
		method string
		path   string
		query  string
		body   string
	}{
		{"GET", http.MethodGet, "/oauth/authorize", "client_id=" + oversized, ""},
		{"POST", http.MethodPost, "/oauth/authorize", "", "client_id=" + oversized},
	}

	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			routingCalls := 0
			h, rails, iam := newAuthorizeTestHandler(t, func(_ *http.Request) (int, string) {
				routingCalls++
				return http.StatusOK, decisionIAMBody
			})

			req := buildAuthorizeRequest(tt.method, tt.path, tt.query, tt.body)
			h.BuildAuthorizeRoute().ServeHTTP(httptest.NewRecorder(), req)

			require.Equal(t, 0, routingCalls, "oversized client_id must not trigger an oauth_routing call")
			require.Equal(t, 1, rails.called, "oversized client_id falls back to Rails")
			require.Equal(t, 0, iam.called, "oversized client_id must not reach IAM")
		})
	}
}

func TestBuildAuthorizeRoute_RoutesToRailsWhenPOSTBodyReadFails(t *testing.T) {
	h, rails, iam := newAuthorizeTestHandler(t, func(_ *http.Request) (int, string) {
		return http.StatusOK, decisionRailsBody
	})

	req := httptest.NewRequest(http.MethodPost, "/oauth/authorize", &erroringReader{})
	h.BuildAuthorizeRoute().ServeHTTP(httptest.NewRecorder(), req)

	require.Equal(t, 1, rails.called, "body-read errors fall back to Rails (safe default)")
	require.Equal(t, 0, iam.called)
}

// newAuthorizeTestHandler returns a Handler wired against an httptest server
// that impersonates the oauth_routing endpoint. The decisionFn callback lets
// each test control the response (status + body) and inspect the inbound
// request — e.g. to verify client_id propagation.
func newAuthorizeTestHandler(t *testing.T, decisionFn func(r *http.Request) (status int, body string)) (*Handler, *recordingHandler, *recordingHandler) {
	t.Helper()
	return newRoutingTestHandler(t, oauthRoutingPath, decisionFn)
}

func newRoutingTestHandler(t *testing.T, routingPath string, decisionFn func(r *http.Request) (status int, body string)) (*Handler, *recordingHandler, *recordingHandler) {
	t.Helper()

	// api.PreAuthorize signs outbound requests via secret.RoundTripper, which
	// requires the test secret file to be wired up.
	testhelper.ConfigureSecret()

	ts := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.URL.Path != routingPath {
			w.WriteHeader(http.StatusNotFound)
			return
		}
		status, body := decisionFn(r)
		w.Header().Set("Content-Type", api.ResponseContentType)
		w.WriteHeader(status)
		_, _ = io.WriteString(w, body)
	}))
	t.Cleanup(ts.Close)

	rails := &recordingHandler{}
	iam := &recordingHandler{}
	h := &Handler{
		RailsProxy:    rails,
		IAMProxy:      iam,
		IAMServiceURL: testIAMServiceURL,
		API:           api.NewAPI(helper.URLMustParse(ts.URL), "test", http.DefaultTransport),
	}
	return h, rails, iam
}

func buildAuthorizeRequest(method, path, query, body string) *http.Request {
	target := path
	if query != "" {
		target = path + "?" + query
	}
	if method == http.MethodPost {
		r := httptest.NewRequest(method, target, strings.NewReader(body))
		r.Header.Set("Content-Type", "application/x-www-form-urlencoded")
		return r
	}
	return httptest.NewRequest(method, target, nil)
}

func expectedClientID(query, body string) string {
	if query != "" {
		if v, err := url.ParseQuery(query); err == nil {
			return v.Get("client_id")
		}
	}
	if body != "" {
		if v, err := url.ParseQuery(body); err == nil {
			return v.Get("client_id")
		}
	}
	return ""
}

// === BuildRegisterRoute ===

func TestBuildRegisterRoute_FallsBackToRailsWhenDependenciesMissing(t *testing.T) {
	tests := []struct {
		name    string
		handler *Handler
	}{
		{
			name:    "IAMServiceURL nil",
			handler: &Handler{RailsProxy: &recordingHandler{}, IAMProxy: &recordingHandler{}},
		},
		{
			name:    "IAMProxy nil",
			handler: &Handler{RailsProxy: &recordingHandler{}, IAMServiceURL: testIAMServiceURL},
		},
		{
			name:    "API nil",
			handler: &Handler{RailsProxy: &recordingHandler{}, IAMProxy: &recordingHandler{}, IAMServiceURL: testIAMServiceURL},
		},
	}

	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			require.Same(t, tt.handler.RailsProxy, tt.handler.BuildRegisterRoute())
		})
	}
}

func TestBuildRegisterRoute_Routing(t *testing.T) {
	const body = `{"client_name":"MCP Client","redirect_uris":["http://localhost:1234/cb"]}`

	tests := []struct {
		name       string
		status     int
		decision   string
		wantIAM    bool
		wantReason string
	}{
		{"iam decision routes to IAM", http.StatusOK, decisionIAMBody, true, reasonDynamicClientRegistration},
		{"flag_disabled reason routes to Rails", http.StatusOK, decisionRailsFlagDisabledBody, false, reasonDynamicClientRegistrationFFDisabled},
		{"rate_limited reason routes to Rails", http.StatusOK, decisionRailsRateLimitedBody, false, reasonDynamicClientRegistrationRateLimited},
		{"destination without reason logs the generic reason", http.StatusOK, decisionRailsBody, false, reasonDynamicClientRegistration},
		{"unknown reason logs the generic reason", http.StatusOK, `{"destination":"rails","reason":"future_cause"}`, false, reasonDynamicClientRegistration},
		{"unknown decision falls back to Rails", http.StatusOK, `{"destination":"elsewhere"}`, false, reasonDynamicClientRegistration},
		{"register_routing error fails safe to Rails", http.StatusInternalServerError, "", false, reasonDynamicClientRegistrationPreAuthorizeError},
	}

	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			hook := logrustest.NewLocal(logrus.StandardLogger())
			t.Cleanup(hook.Reset)

			var decisionMethod, forwardedFor string
			h, rails, iam := newRoutingTestHandler(t, registerRoutingPath, func(r *http.Request) (int, string) {
				decisionMethod = r.Method
				forwardedFor = r.Header.Get("X-Forwarded-For")
				return tt.status, tt.decision
			})

			req := httptest.NewRequest(http.MethodPost, "/oauth/register", strings.NewReader(body))
			req.Header.Set("Content-Type", "application/json")
			req.Header.Set("X-Forwarded-For", "203.0.113.7")
			h.BuildRegisterRoute().ServeHTTP(httptest.NewRecorder(), req)

			require.Equal(t, http.MethodPost, decisionMethod)
			require.Equal(t, "203.0.113.7", forwardedFor)
			wantDest, got, other := destinationRails, rails, iam
			if tt.wantIAM {
				wantDest, got, other = destinationIAM, iam, rails
			}
			require.Equal(t, 1, got.called)
			require.Equal(t, 0, other.called)
			require.JSONEq(t, body, got.lastBody, "body must be preserved")
			requireRoutingDecisionLogged(t, hook, wantDest, tt.wantReason)
		})
	}
}

func requireRoutingDecisionLogged(t *testing.T, hook *logrustest.Hook, dest destination, reason string) {
	t.Helper()

	for _, e := range hook.AllEntries() {
		if e.Message == "oauthproxy: routing decision" {
			require.Equal(t, string(dest), e.Data["destination"])
			require.Equal(t, reason, e.Data["reason"])
			return
		}
	}
	require.Fail(t, "routing decision was not logged")
}

// === BuildTokenRoute ===

func TestBuildTokenRoute_ReturnsRailsProxyUnchangedWhenIAMURLIsNil(t *testing.T) {
	rails := &recordingHandler{}
	built := (&Handler{RailsProxy: rails}).BuildTokenRoute()

	require.Same(t, rails, built)
}

func TestBuildTokenRoute_FallsBackToRailsWhenIAMProxyIsNil(t *testing.T) {
	rails := &recordingHandler{}
	// IAMServiceURL set but IAMProxy left nil: misconfiguration must degrade
	// to RailsProxy at build time rather than panic on the first request.
	built := (&Handler{RailsProxy: rails, IAMServiceURL: testIAMServiceURL}).BuildTokenRoute()

	require.Same(t, rails, built)
}

func TestBuildTokenRoute_Routing(t *testing.T) {
	const (
		form           = "application/x-www-form-urlencoded"
		jsonType       = "application/json"
		multipartType  = "multipart/form-data; boundary=XB"
		tokenPath      = "/oauth/token"
		revokePath     = "/oauth/revoke"
		introspectPath = "/oauth/introspect"
		iamRefreshForm = "refresh_token=gliamrt-refreshme"
	)
	part := func(name, value string) string {
		return "--XB\r\nContent-Disposition: form-data; name=\"" + name + "\"\r\n\r\n" + value + "\r\n"
	}
	tests := []struct {
		name        string
		path        string
		contentType string
		body        string
		wantIAM     bool
		wantReason  string
	}{
		{name: "code gliamac- prefix", path: tokenPath, contentType: form, body: "grant_type=authorization_code&code=gliamac-abc123", wantIAM: true, wantReason: reasonIAMTokenPrefixMatch},
		{name: "refresh_token gliamrt- prefix", path: tokenPath, contentType: form, body: "grant_type=refresh_token&refresh_token=gliamrt-refreshme", wantIAM: true, wantReason: reasonIAMTokenPrefixMatch},
		{name: "token gliamat- prefix (revoke)", path: revokePath, contentType: form, body: "token=gliamat-revokeme", wantIAM: true, wantReason: reasonIAMTokenPrefixMatch},
		{name: "token gliamat- prefix (introspect)", path: introspectPath, contentType: form, body: "token=gliamat-introspectme", wantIAM: true, wantReason: reasonIAMTokenPrefixMatch},
		{name: "doorkeeper code", path: tokenPath, contentType: form, body: "grant_type=authorization_code&code=plain_doorkeeper_code", wantReason: reasonDoorkeeperToken},
		{name: "doorkeeper token", path: introspectPath, contentType: form, body: "token=plain_doorkeeper_token", wantReason: reasonDoorkeeperToken},
		{name: "empty body", path: tokenPath, wantReason: reasonNoTokenParam},
		{name: "empty token value", path: tokenPath, contentType: form, body: "grant_type=authorization_code&code=", wantReason: reasonDoorkeeperToken},
		{name: "no token-bearing param", path: tokenPath, contentType: form, body: "grant_type=client_credentials&client_id=demo", wantReason: reasonNoTokenParam},
		{name: "malformed body", path: tokenPath, contentType: form, body: "code=%zz", wantReason: reasonBodyParseError},
		{name: "refresh_token gliamrt- in the query", path: tokenPath + "?grant_type=refresh_token&refresh_token=gliamrt-refreshme", wantIAM: true, wantReason: reasonIAMTokenPrefixMatch},
		{name: "code gliamac- in the query", path: tokenPath + "?code=gliamac-abc123", contentType: form, body: "grant_type=authorization_code", wantIAM: true, wantReason: reasonIAMTokenPrefixMatch},
		{name: "query token wins over body", path: tokenPath + "?" + iamRefreshForm, contentType: form, body: "refresh_token=plain_doorkeeper_token", wantIAM: true, wantReason: reasonIAMTokenPrefixMatch},
		{name: "query doorkeeper token wins over body", path: tokenPath + "?refresh_token=plain_doorkeeper_token", contentType: form, body: iamRefreshForm, wantReason: reasonDoorkeeperToken},
		{name: "last query value wins", path: tokenPath + "?" + iamRefreshForm + "&refresh_token=plain_doorkeeper_token", wantReason: reasonDoorkeeperToken},
		{name: "query under a relative URL root", path: "/gitlab" + tokenPath + "?" + iamRefreshForm, wantIAM: true, wantReason: reasonIAMTokenPrefixMatch},
		{name: "query token with an unparsable body", path: tokenPath + "?" + iamRefreshForm, contentType: form, body: "code=%zz", wantIAM: true, wantReason: reasonIAMTokenPrefixMatch},
		{name: "IAM token in the body with one unparsable pair", path: tokenPath, contentType: form, body: "grant_type=refresh_token&refresh_token=gliamrt-refreshme&foo=a;b", wantIAM: true, wantReason: reasonIAMTokenPrefixMatch},
		{name: "last body value wins", path: tokenPath, contentType: form, body: "refresh_token=plain_doorkeeper_token&refresh_token=gliamrt-refreshme", wantIAM: true, wantReason: reasonIAMTokenPrefixMatch},
		{name: "revoke reads only the body", path: revokePath + "?token=gliamat-revokeme", contentType: form, body: "token=plain_doorkeeper_token", wantReason: reasonDoorkeeperToken},
		{name: "JSON refresh_token", path: tokenPath, contentType: jsonType, body: `{"grant_type":"refresh_token","refresh_token":"gliamrt-refreshme"}`, wantIAM: true, wantReason: reasonIAMTokenPrefixMatch},
		{name: "JSON with parameters on the media type", path: tokenPath, contentType: "application/json; charset=utf-8", body: `{"refresh_token":"gliamrt-refreshme"}`, wantIAM: true, wantReason: reasonIAMTokenPrefixMatch},
		{name: "JSON code", path: tokenPath, contentType: "application/vnd.git-lfs+json", body: `{"code":"gliamac-abc123"}`, wantIAM: true, wantReason: reasonIAMTokenPrefixMatch},
		{name: "a JSON type Rails does not register is not read as JSON", path: tokenPath, contentType: "text/x-json", body: `{"code":"gliamac-abc123"}`, wantReason: reasonNoTokenParam},
		{name: "JSON doorkeeper token with an IAM token inside another value", path: tokenPath, contentType: jsonType, body: `{"refresh_token":"plain_doorkeeper_token","x":"a&refresh_token=gliamrt-refreshme&b"}`, wantReason: reasonDoorkeeperToken},
		{name: "JSON last member wins", path: tokenPath, contentType: jsonType, body: `{"refresh_token":"plain_doorkeeper_token","refresh_token":"gliamrt-refreshme"}`, wantIAM: true, wantReason: reasonIAMTokenPrefixMatch},
		{name: "JSON array value counts as not sent", path: tokenPath, contentType: jsonType, body: `{"refresh_token":["gliamrt-refreshme"]}`, wantReason: reasonNoTokenParam},
		{name: "query token wins over a JSON body", path: tokenPath + "?" + iamRefreshForm, contentType: jsonType, body: `{"refresh_token":"plain_doorkeeper_token"}`, wantIAM: true, wantReason: reasonIAMTokenPrefixMatch},
		{name: "query doorkeeper token wins over a JSON body", path: tokenPath + "?refresh_token=plain_doorkeeper_token", contentType: jsonType, body: `{"refresh_token":"gliamrt-refreshme"}`, wantReason: reasonDoorkeeperToken},
		{name: "malformed JSON body", path: tokenPath, contentType: jsonType, body: `{"refresh_token":"gliamrt-refreshme"`, wantReason: reasonBodyParseError},
		{name: "query token with a malformed JSON body", path: tokenPath + "?" + iamRefreshForm, contentType: jsonType, body: `{"refresh_token":`, wantIAM: true, wantReason: reasonIAMTokenPrefixMatch},
		{name: "revoke does not read a JSON body", path: revokePath, contentType: jsonType, body: `{"token":"gliamat-revokeme"}`, wantReason: reasonNoTokenParam},
		{name: "multipart refresh_token", path: tokenPath, contentType: multipartType, body: part("refresh_token", "gliamrt-refreshme") + "--XB--\r\n", wantIAM: true, wantReason: reasonIAMTokenPrefixMatch},
		{name: "multipart doorkeeper token with an IAM token inside another value", path: tokenPath, contentType: multipartType, body: part("refresh_token", "plain_doorkeeper_token") + part("x", "a&refresh_token=gliamrt-refreshme&b") + "--XB--\r\n", wantReason: reasonDoorkeeperToken},
		{name: "multipart token on revoke", path: revokePath, contentType: multipartType, body: part("token", "gliamat-revokeme") + "--XB--\r\n", wantIAM: true, wantReason: reasonIAMTokenPrefixMatch},
		{name: "truncated multipart body", path: tokenPath, contentType: multipartType, body: part("refresh_token", "gliamrt-refreshme"), wantReason: reasonBodyParseError},
		{name: "query token with a truncated multipart body", path: tokenPath + "?" + iamRefreshForm, contentType: multipartType, body: part("grant_type", "refresh_token"), wantIAM: true, wantReason: reasonIAMTokenPrefixMatch},
		{name: "body with no Content-Type", path: tokenPath, body: iamRefreshForm, wantIAM: true, wantReason: reasonIAMTokenPrefixMatch},
		{name: "urlencoded with a malformed media type parameter", path: tokenPath, contentType: form + "; charset", body: iamRefreshForm, wantIAM: true, wantReason: reasonIAMTokenPrefixMatch},
		{name: "text/plain body is not read", path: tokenPath, contentType: "text/plain", body: iamRefreshForm, wantReason: reasonNoTokenParam},
		{name: "text/plain IAM code with a query doorkeeper token", path: tokenPath + "?grant_type=refresh_token&refresh_token=plain_doorkeeper_token", contentType: "text/plain", body: "code=gliamac-abc123", wantReason: reasonDoorkeeperToken},
		{name: "revoke does not read a body with no Content-Type", path: revokePath, body: "token=gliamat-revokeme", wantReason: reasonNoTokenParam},
	}

	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			hook := logrustest.NewLocal(logrus.StandardLogger())
			t.Cleanup(hook.Reset)
			h, rails, iam := newTestHandler()
			req := httptest.NewRequest(http.MethodPost, tt.path, strings.NewReader(tt.body))
			if tt.contentType != "" {
				req.Header.Set("Content-Type", tt.contentType)
			}

			h.BuildTokenRoute().ServeHTTP(httptest.NewRecorder(), req)

			wantDest, got, other := destinationRails, rails, iam
			if tt.wantIAM {
				wantDest, got, other = destinationIAM, iam, rails
			}
			require.Equal(t, 1, got.called)
			require.Equal(t, 0, other.called)
			require.Equal(t, tt.body, got.lastBody, "body must be preserved")
			requireRoutingDecisionLogged(t, hook, wantDest, tt.wantReason)
		})
	}
}

func TestBuildTokenRoute_RejectsOversizedBodyOfAnyContentType(t *testing.T) {
	for _, contentType := range []string{"application/x-www-form-urlencoded", "application/xml"} {
		t.Run(contentType, func(t *testing.T) {
			h, rails, iam := newTestHandler()
			req := httptest.NewRequest(http.MethodPost, "/oauth/token", strings.NewReader(strings.Repeat("x", maxOAuthBodySize+1)))
			req.Header.Set("Content-Type", contentType)
			rec := httptest.NewRecorder()

			h.BuildTokenRoute().ServeHTTP(rec, req)

			require.Equal(t, http.StatusRequestEntityTooLarge, rec.Code)
			require.Equal(t, 0, rails.called, "oversized body must not reach Rails")
			require.Equal(t, 0, iam.called, "oversized body must not reach IAM")
		})
	}
}

func TestBuildTokenRoute_RoutesToRailsWhenBodyReadFails(t *testing.T) {
	h, rails, iam := newTestHandler()
	built := h.BuildTokenRoute()

	// Substitute a body that returns an error on first Read.
	req := httptest.NewRequest(http.MethodPost, "/oauth/token", &erroringReader{})

	built.ServeHTTP(httptest.NewRecorder(), req)

	require.Equal(t, 1, rails.called, "body-read errors fall back to Rails (safe default)")
	require.Equal(t, 0, iam.called)
}

type erroringReader struct{}

func (*erroringReader) Read(_ []byte) (int, error) { return 0, io.ErrUnexpectedEOF }
func (*erroringReader) Close() error               { return nil }

// === BuildProviderCallbackRoute ===

func TestBuildProviderCallbackRoute_ReturnsRailsProxyUnchangedWhenIAMURLIsNil(t *testing.T) {
	rails := &recordingHandler{}
	built := (&Handler{RailsProxy: rails, IAMProxy: &recordingHandler{}}).BuildProviderCallbackRoute()

	require.Same(t, rails, built)
}

func TestBuildProviderCallbackRoute_Routing(t *testing.T) {
	const provider = "github"

	tests := []struct {
		name       string
		provider   string
		state      string
		cookie     *string
		wantIAM    bool
		wantReason string
	}{
		{"cookie equals state", provider, "s1", ptr("s1"), true, reasonIAMStateCookieMatch},
		{"no cookie", provider, "s1", nil, false, reasonNoIAMStateCookie},
		{"cookie differs from state", provider, "s1", ptr("stale"), false, reasonIAMStateCookieMismatch},
		{"empty state", provider, "", ptr("s1"), false, reasonIAMStateCookieMismatch},
		{"empty cookie and state", provider, "", ptr(""), false, reasonNoIAMStateCookie},
		{"iam_ provider with matching cookie", "iam_github", "s1", ptr("s1"), false, reasonIAMProviderCallback},
		{"IAM_ provider with matching cookie", "IAM_github", "s1", ptr("s1"), false, reasonIAMProviderCallback},
	}

	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			hook := logrustest.NewLocal(logrus.StandardLogger())
			t.Cleanup(hook.Reset)

			h, rails, iam := newTestHandler()
			target := "/users/auth/" + tt.provider + "/callback?" + url.Values{"code": {"c"}, "state": {tt.state}}.Encode()
			req := httptest.NewRequest(http.MethodGet, target, nil)
			if tt.cookie != nil {
				req.AddCookie(&http.Cookie{Name: iamStateCookieName, Value: *tt.cookie})
			}

			h.BuildProviderCallbackRoute().ServeHTTP(httptest.NewRecorder(), req)

			wantDest, got, other := destinationRails, rails, iam
			if tt.wantIAM {
				wantDest, got, other = destinationIAM, iam, rails
			}
			require.Equal(t, 1, got.called)
			require.Equal(t, 0, other.called)
			requireRoutingDecisionLogged(t, hook, wantDest, tt.wantReason)
		})
	}
}

func ptr(s string) *string { return &s }
