// Package oauthproxy routes OAuth requests between GitLab Rails (Doorkeeper)
// and the IAM Auth service during the AUTH-011 gradual rollout.
package oauthproxy

import (
	"bytes"
	"crypto/subtle"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"mime"
	"net/http"
	"net/url"
	"path"
	"strconv"
	"strings"

	"gitlab.com/gitlab-org/labkit/log"

	"gitlab.com/gitlab-org/gitlab/workhorse/internal/api"
	"gitlab.com/gitlab-org/gitlab/workhorse/internal/helper"
)

// oauthRoutingPath is the Rails endpoint Workhorse asks for a per-application
// routing decision on `/oauth/authorize`. See lib/api/internal/workhorse.rb.
const oauthRoutingPath = "/api/v4/internal/workhorse/oauth_routing"

// maxOAuthBodySize caps the in-memory buffer for /oauth/{token,revoke,introspect}
// bodies. These endpoints are pre-authentication, so an uncapped io.ReadAll would
// let an unauthenticated client force Workhorse to buffer arbitrary memory. Real
// OAuth form payloads sit well under 1 KiB; 1 MiB leaves comfortable headroom.
const maxOAuthBodySize = 1 << 20

// maxClientIDLength caps the client_id we forward to the oauth_routing endpoint.
// /oauth/authorize is pre-authentication; without a cap, an oversized query
// client_id would be forwarded to Rails (rejected by its `limit: 255`
// validation) before we fall back and proxy the request to Rails again — two
// internal calls per malformed request. Matches the Rails-side limit so a
// legitimate client_id is never rejected here.
const maxClientIDLength = 255

// iamTokenPrefixes mark tokens issued by the IAM Auth service so Workhorse can
// route follow-up requests in the same OAuth flow back to IAM without a
// feature-flag check. IAM wraps fosite's core strategy to stamp these instead
// of fosite's own unprefixed "ory_ac_"/"ory_rt_" tokens — see
// gitlab-org/auth/iam's auth/oauth/core/token_prefix.go.
var iamTokenPrefixes = []string{"gliamac-", "gliamat-", "gliamrt-"}

var tokenParamNames = []string{"code", "token", "refresh_token"}

// jsonMediaTypes are the media types Rails and IAM read as JSON. Rails'
// config/initializers/mime_types.rb replaces actionpack's Mime[:json] synonyms
// with these.
var jsonMediaTypes = map[string]bool{
	"application/json":                                   true,
	"application/vnd.git-lfs+json":                       true,
	"application/vnd.docker.distribution.events.v1+json": true,
}

// Sentinel errors returned by readFormBody so callers can map a body-handling
// failure to a response without the helper ever touching the ResponseWriter.
var (
	errBodyTooLarge   = errors.New("oauth: request body too large")
	errBodyReadFailed = errors.New("oauth: request body read failed")
	errBodyParseError = errors.New("oauth: request body parse failed")
)

func hasIAMTokenPrefix(value string) bool {
	for _, prefix := range iamTokenPrefixes {
		if strings.HasPrefix(value, prefix) {
			return true
		}
	}
	return false
}

// Handler routes OAuth requests between Rails and the IAM Auth service.
type Handler struct {
	API           *api.API
	Version       string
	RailsProxy    http.Handler
	IAMProxy      http.Handler
	IAMServiceURL *url.URL
}

// BuildAuthorizeRoute returns the http.Handler for /oauth/authorize. Extracts
// the request's client_id (query for GET, form body for POST), asks Rails for
// a per-application routing decision via the oauth_routing PreAuthorize
// endpoint, and forwards to IAM or Rails accordingly. Falls back to
// RailsProxy if the routing dependencies aren't wired — a misconfiguration
// degrades gracefully rather than panicking on the first request.
func (h *Handler) BuildAuthorizeRoute() http.Handler {
	if h.IAMServiceURL == nil || h.IAMProxy == nil || h.API == nil {
		return h.RailsProxy
	}

	return http.HandlerFunc(h.routeAuthorizeEndpoint)
}

func (h *Handler) routeAuthorizeEndpoint(w http.ResponseWriter, r *http.Request) {
	// A request carrying an IAM flow verifier is continuing a flow that already
	// started on IAM (post-login / post-consent redirect). Route it back to IAM
	// regardless of feature-flag state — no client_id lookup needed.
	if hasIAMFlowVerifier(r) {
		h.logDecision(r, destinationIAM, reasonIAMFlowVerifier)
		h.IAMProxy.ServeHTTP(w, r)
		return
	}

	clientID, err := extractClientID(w, r)
	if err != nil {
		h.handleBodyError(w, r, err)
		return
	}
	if len(clientID) > maxClientIDLength {
		// Route to Rails without consulting oauth_routing: an oversized
		// client_id can only be rejected by Rails' `limit: 255` anyway, so
		// skip the extra internal call for unauthenticated junk input.
		h.logDecision(r, destinationRails, reasonClientIDTooLong)
		h.RailsProxy.ServeHTTP(w, r)
		return
	}

	destination, err := h.requestRoutingDecision(r, clientID)
	if err != nil {
		// Fail-safe to Rails: a flaky internal API call must not break the
		// OAuth flow that worked yesterday. The error is logged via labkit
		// inside PreAuthorize; we just record the routing decision here.
		h.logDecision(r, destinationRails, reasonPreAuthorizeError)
		h.RailsProxy.ServeHTTP(w, r)
		return
	}

	if destination == string(destinationIAM) {
		h.logDecision(r, destinationIAM, reasonIAMRoutingEnabled)
		h.IAMProxy.ServeHTTP(w, r)
		return
	}
	h.logDecision(r, destinationRails, reasonDoorkeeperFFDisabled)
	h.RailsProxy.ServeHTTP(w, r)
}

// hasIAMFlowVerifier reports whether the request carries an IAM flow verifier
// query parameter. IAM sets these on the redirect back to /oauth/authorize, so
// they arrive in the query string for both GET and POST.
func hasIAMFlowVerifier(r *http.Request) bool {
	query := r.URL.Query()
	for _, p := range iamFlowVerifierParams {
		if query.Get(p) != "" {
			return true
		}
	}
	return false
}

// extractClientID returns the request's client_id. GET /oauth/authorize carries
// it in the query string; POST /oauth/authorize carries it in the form
// body, which is read via readFormBody (capped and replayed). It never writes to
// w — on a body-handling failure it returns one of the errBody* sentinels for
// the caller to map to a response via handleBodyError.
func extractClientID(w http.ResponseWriter, r *http.Request) (string, error) {
	if r.Method != http.MethodPost {
		return r.URL.Query().Get("client_id"), nil
	}
	params, err := readFormBody(w, r)
	if err != nil {
		return "", err
	}
	return params.Get("client_id"), nil
}

// readFormBody caps and reads the request body, replays it onto r so a
// downstream handler can still consume it, and parses it as form params.
//
// It never writes a response. The w parameter is required only by
// http.MaxBytesReader, which uses it to manage the connection when the cap is
// exceeded; readFormBody itself does not write to it. Replacing r.Body is the
// intentional body-replay both callers rely on, not a response side effect. On
// failure it returns errBodyTooLarge / errBodyReadFailed / errBodyParseError for
// the caller to map to a response; errBodyParseError comes with the pairs that
// did parse.
func readFormBody(w http.ResponseWriter, r *http.Request) (url.Values, error) {
	bodyBytes, err := readBody(w, r)
	if err != nil {
		return nil, err
	}
	return parseFormBody(bodyBytes)
}

// parseFormBody parses a urlencoded body. A parse error comes with the pairs
// that did parse.
func parseFormBody(body []byte) (url.Values, error) {
	params, err := url.ParseQuery(string(body))
	if err != nil {
		return params, errBodyParseError
	}
	return params, nil
}

// readBody caps and reads the request body and replays it onto r, as
// readFormBody describes.
func readBody(w http.ResponseWriter, r *http.Request) ([]byte, error) {
	r.Body = http.MaxBytesReader(w, r.Body, maxOAuthBodySize)
	bodyBytes, err := io.ReadAll(r.Body)
	if err != nil {
		var tooLarge *http.MaxBytesError
		if errors.As(err, &tooLarge) {
			return nil, errBodyTooLarge
		}
		return nil, errBodyReadFailed
	}
	r.Body = io.NopCloser(bytes.NewReader(bodyBytes))
	return bodyBytes, nil
}

// readTokenBody parses only a body IAM reads, the way IAM reads it, so a value
// IAM ignores cannot steer the request to IAM while IAM acts on another token.
// A body of any other type is still capped and replayed, but gives no params.
func readTokenBody(w http.ResponseWriter, r *http.Request, isTokenEndpoint bool) (url.Values, error) {
	bodyBytes, err := readBody(w, r)
	if err != nil {
		return nil, err
	}
	contentType := r.Header.Get("Content-Type")
	switch {
	case isTokenEndpoint && isJSONMediaType(contentType):
		return parseJSONBody(bodyBytes)
	case helper.IsContentType("multipart/form-data", contentType):
		return parseMultipartBody(contentType, bodyBytes)
	case isFormURLEncoded(contentType),
		isTokenEndpoint && contentType == "" && r.Method == http.MethodPost:
		return parseFormBody(bodyBytes)
	default:
		return url.Values{}, nil
	}
}

// isFormURLEncoded matches net/http's ParseForm, which reads the body when the
// media type parses as urlencoded, even if a parameter is malformed.
func isFormURLEncoded(contentType string) bool {
	mediaType, _, _ := mime.ParseMediaType(contentType)
	return mediaType == "application/x-www-form-urlencoded"
}

// isJSONMediaType reads the media type as actionpack and IAM do: the text
// before the first ";" or ",", trimmed and lowercased.
func isJSONMediaType(contentType string) bool {
	if i := strings.IndexAny(contentType, ";,"); i >= 0 {
		contentType = contentType[:i]
	}
	return jsonMediaTypes[strings.ToLower(strings.TrimSpace(contentType))]
}

// parseMultipartBody reads the form values with net/http, the code IAM runs.
func parseMultipartBody(contentType string, body []byte) (url.Values, error) {
	req := &http.Request{
		Method: http.MethodPost,
		URL:    &url.URL{},
		Header: http.Header{"Content-Type": {contentType}},
		Body:   io.NopCloser(bytes.NewReader(body)),
	}
	if err := req.ParseMultipartForm(maxOAuthBodySize); err != nil {
		return url.Values{}, errBodyParseError
	}
	defer func() { _ = req.MultipartForm.RemoveAll() }()
	return req.PostForm, nil
}

// parseJSONBody keeps the string, number and boolean members of a JSON object
// as text, as IAM does. null, array and object members, a body that is not an
// object, and an empty body give no params.
func parseJSONBody(body []byte) (url.Values, error) {
	values := url.Values{}
	if len(body) == 0 {
		return values, nil
	}
	decoder := json.NewDecoder(bytes.NewReader(body))
	decoder.UseNumber()
	var document any
	if err := decoder.Decode(&document); err != nil {
		return values, errBodyParseError
	}
	if _, err := decoder.Token(); !errors.Is(err, io.EOF) {
		return values, errBodyParseError
	}
	object, _ := document.(map[string]any)
	for key, value := range object {
		switch value := value.(type) {
		case string:
			values.Set(key, value)
		case json.Number:
			values.Set(key, value.String())
		case bool:
			values.Set(key, strconv.FormatBool(value))
		}
	}
	return values, nil
}

// handleBodyError renders the response for a readFormBody failure: 413 for an
// oversized body, otherwise a fail-safe proxy to Rails.
func (h *Handler) handleBodyError(w http.ResponseWriter, r *http.Request, err error) {
	switch {
	case errors.Is(err, errBodyTooLarge):
		h.logDecision(r, destinationRejected, reasonBodyTooLarge)
		http.Error(w, "request body too large", http.StatusRequestEntityTooLarge)
	case errors.Is(err, errBodyParseError):
		h.logDecision(r, destinationRails, reasonBodyParseError)
		h.RailsProxy.ServeHTTP(w, r)
	default: // errBodyReadFailed
		h.logDecision(r, destinationRails, reasonBodyReadError)
		h.RailsProxy.ServeHTTP(w, r)
	}
}

// requestRoutingDecision asks the Rails oauth_routing endpoint where to send
// this authorize request. It clones r so the client_id can be placed in the
// query string (where Grape's `optional :client_id` picks it up) — for POST
// /oauth/authorize the client_id lives in the body, not the query —
// without disturbing the live request's RawQuery, which is still forwarded to
// the chosen backend afterwards.
func (h *Handler) requestRoutingDecision(r *http.Request, clientID string) (string, error) {
	routingReq := r.Clone(r.Context())
	routingReq.URL.RawQuery = url.Values{"client_id": {clientID}}.Encode()

	decision, err := h.API.PreAuthorizeFixedPath(routingReq, http.MethodPost, oauthRoutingPath)
	if err != nil {
		return "", fmt.Errorf("oauth_routing: %w", err)
	}
	return decision.Destination, nil
}

const registerRoutingPath = "/api/v4/internal/workhorse/register_routing"

// BuildRegisterRoute returns the http.Handler for POST /oauth/register. There is
// no client_id to key a per-application decision on, so register_routing answers
// from the proxy_dcr_to_iam feature flag and the oauth_dynamic_registration rate limit.
func (h *Handler) BuildRegisterRoute() http.Handler {
	if h.IAMServiceURL == nil || h.IAMProxy == nil || h.API == nil {
		return h.RailsProxy
	}

	return http.HandlerFunc(h.routeRegisterEndpoint)
}

func (h *Handler) routeRegisterEndpoint(w http.ResponseWriter, r *http.Request) {
	decision, err := h.requestRegisterDecision(r)
	if err != nil {
		// Route to Rails so a flaky internal API call doesn't break registration.
		h.logDecision(r, destinationRails, reasonDynamicClientRegistrationPreAuthorizeError)
		h.RailsProxy.ServeHTTP(w, r)
		return
	}

	if decision.Destination == string(destinationIAM) {
		h.logDecision(r, destinationIAM, reasonDynamicClientRegistration)
		h.IAMProxy.ServeHTTP(w, r)
		return
	}
	h.logDecision(r, destinationRails, registerRouteFallbackReason(decision.Reason))
	h.RailsProxy.ServeHTTP(w, r)
}

func (h *Handler) requestRegisterDecision(r *http.Request) (*api.Response, error) {
	decision, err := h.API.PreAuthorizeFixedPath(r, http.MethodPost, registerRoutingPath)
	if err != nil {
		return nil, fmt.Errorf("register_routing: %w", err)
	}
	return decision, nil
}

// registerRoutingReasons are the cause values Rails returns for destination
// "rails" (lib/api/internal/workhorse.rb).
const (
	registerRoutingReasonFlagDisabled = "flag_disabled"
	registerRoutingReasonRateLimited  = "rate_limited"
)

// registerRouteFallbackReason maps a register_routing cause to the log reason.
// Unknown causes fall back to the generic reason.
func registerRouteFallbackReason(reason string) string {
	switch reason {
	case registerRoutingReasonFlagDisabled:
		return reasonDynamicClientRegistrationFFDisabled
	case registerRoutingReasonRateLimited:
		return reasonDynamicClientRegistrationRateLimited
	default:
		return reasonDynamicClientRegistration
	}
}

// BuildTokenRoute returns the http.Handler for /oauth/token, /oauth/revoke,
// and /oauth/introspect. Routes to IAM if any token param carries an
// IAM-prefixed token; otherwise to Rails. The body is read by its Content-Type
// (see readTokenBody), and /oauth/token reads token params from the query
// string as well. Falls back to RailsProxy if
// IAMProxy is nil despite IAMServiceURL being set — a misconfiguration
// degrades gracefully rather than panicking on the first request.
func (h *Handler) BuildTokenRoute() http.Handler {
	if h.IAMServiceURL == nil || h.IAMProxy == nil {
		return h.RailsProxy
	}

	return http.HandlerFunc(h.routeTokenEndpoint)
}

func (h *Handler) routeTokenEndpoint(w http.ResponseWriter, r *http.Request) {
	isTokenEndpoint := path.Base(r.URL.Path) == "token"
	params, err := readTokenBody(w, r, isTokenEndpoint)
	bodyUnparsable := errors.Is(err, errBodyParseError) && isTokenEndpoint
	if bodyUnparsable {
		// IAM drops unparsable urlencoded pairs and still reads the query; a
		// malformed JSON or multipart body gets 400 from IAM and Rails alike.
		err = nil
	}
	if err != nil {
		h.handleBodyError(w, r, err)
		return
	}
	if isTokenEndpoint {
		overrideWithQuery(params, r.URL.Query())
	}

	hasAnyTokenParam := false
	for _, name := range tokenParamNames {
		if hasIAMTokenPrefix(params.Get(name)) {
			h.logDecision(r, destinationIAM, reasonIAMTokenPrefixMatch)
			h.IAMProxy.ServeHTTP(w, r)
			return
		}
		if params.Has(name) {
			hasAnyTokenParam = true
		}
	}

	reason := reasonNoTokenParam
	if hasAnyTokenParam {
		reason = reasonDoorkeeperToken
	}
	if bodyUnparsable {
		reason = reasonBodyParseError
	}
	h.logDecision(r, destinationRails, reason)
	h.RailsProxy.ServeHTTP(w, r)
}

// overrideWithQuery sets each token param to the value /oauth/token reads: the
// last query value, else the last body value (gitlab-org/auth/iam!1520).
func overrideWithQuery(body, query url.Values) {
	for _, name := range tokenParamNames {
		values := body[name]
		if q := query[name]; len(q) > 0 {
			values = q
		}
		if len(values) > 0 {
			body[name] = values[len(values)-1:]
		}
	}
}

// iamStateCookieName is the cookie IAM sets on its federation authorize
// response, holding the state it sends to the provider.
const iamStateCookieName = "iam_oauth_state"

// iamProviderPrefix marks the IAM-to-Rails strategies (iam_github and so on),
// whose callbacks always belong to Rails.
const iamProviderPrefix = "iam_"

// BuildProviderCallbackRoute returns the http.Handler for GET
// /users/auth/{provider}/callback. The provider callback URL IAM registers is
// the one the direct Rails strategy owns, so only the state cookie tells a
// federated callback apart.
func (h *Handler) BuildProviderCallbackRoute() http.Handler {
	if h.IAMServiceURL == nil || h.IAMProxy == nil {
		return h.RailsProxy
	}

	return http.HandlerFunc(h.routeProviderCallback)
}

func (h *Handler) routeProviderCallback(w http.ResponseWriter, r *http.Request) {
	provider := path.Base(path.Dir(r.URL.Path))
	// OmniAuth matches callback paths case-insensitively.
	if strings.HasPrefix(strings.ToLower(provider), iamProviderPrefix) {
		h.logDecision(r, destinationRails, reasonIAMProviderCallback)
		h.RailsProxy.ServeHTTP(w, r)
		return
	}

	cookie, err := r.Cookie(iamStateCookieName)
	if err != nil || cookie.Value == "" {
		h.logDecision(r, destinationRails, reasonNoIAMStateCookie)
		h.RailsProxy.ServeHTTP(w, r)
		return
	}

	// A stale cookie from an abandoned IAM attempt must not capture a direct
	// callback, so the cookie has to match this callback's state.
	state := r.URL.Query().Get("state")
	if subtle.ConstantTimeCompare([]byte(cookie.Value), []byte(state)) != 1 {
		h.logDecision(r, destinationRails, reasonIAMStateCookieMismatch)
		h.RailsProxy.ServeHTTP(w, r)
		return
	}

	h.logDecision(r, destinationIAM, reasonIAMStateCookieMatch)
	h.IAMProxy.ServeHTTP(w, r)
}

type destination string

const (
	destinationRails    destination = "rails"
	destinationIAM      destination = "iam"
	destinationRejected destination = "rejected"
)

const (
	reasonIAMTokenPrefixMatch                        = "iam_token_prefix_match"
	reasonIAMRoutingEnabled                          = "iam_routing_enabled"
	reasonDoorkeeperToken                            = "doorkeeper_token"
	reasonDoorkeeperFFDisabled                       = "doorkeeper_ff_disabled"
	reasonNoTokenParam                               = "no_token_param" // #nosec G101 -- routing-decision log reason, not a credential
	reasonBodyReadError                              = "body_read_error"
	reasonBodyParseError                             = "body_parse_error"
	reasonBodyTooLarge                               = "body_too_large"
	reasonPreAuthorizeError                          = "preauthorize_error"
	reasonClientIDTooLong                            = "client_id_too_long"
	reasonIAMFlowVerifier                            = "iam_flow_verifier"
	reasonDynamicClientRegistration                  = "dynamic_client_registration"
	reasonDynamicClientRegistrationFFDisabled        = "dynamic_client_registration_ff_disabled"
	reasonDynamicClientRegistrationRateLimited       = "dynamic_client_registration_rate_limited"
	reasonDynamicClientRegistrationPreAuthorizeError = "dynamic_client_registration_preauthorize_error"
	reasonIAMStateCookieMatch                        = "iam_state_cookie_match"
	reasonIAMStateCookieMismatch                     = "iam_state_cookie_mismatch"
	reasonNoIAMStateCookie                           = "no_iam_state_cookie"
	reasonIAMProviderCallback                        = "iam_provider_callback"
)

// iamFlowVerifierParams are query parameters the IAM Auth service sets when it
// redirects the user agent back to /oauth/authorize to continue an
// IAM-initiated flow (after login or consent). Their presence means the flow
// already started on IAM, so the request must be routed back to IAM regardless
// of feature-flag state to preserve flow continuity. See the IAM service's
// handleAuthorize (gitlab-org/auth/iam, auth/oauth/server/handler.go).
var iamFlowVerifierParams = []string{"login_verifier", "consent_verifier"}

func (h *Handler) logDecision(r *http.Request, dest destination, reason string) {
	log.WithContextFields(r.Context(), log.Fields{
		"method":      r.Method,
		"path":        r.URL.Path,
		"destination": string(dest),
		"reason":      reason,
	}).Info("oauthproxy: routing decision")
}
