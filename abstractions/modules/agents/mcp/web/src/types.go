package main

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"math"
	"net/http"
	"net/url"
	"os"
	"regexp"
	"strconv"
	"strings"
	"time"
	"unicode"
)

const (
	ConfigSchemaVersion       = 2
	SearchQueryMaxChars       = 400
	SearchQueryMaxWords       = 50
	ObjectiveMaxChars         = 2000
	SearchDefaultMaxResults   = 10
	FetchDefaultMaxCharsTotal = 24000
	ProtocolVersion           = "2025-11-25"
)

type SearchProviderID string

const (
	ProviderParallelSearch  SearchProviderID = "parallel-search"
	ProviderBraveLLMContext SearchProviderID = "brave-llm-context"
	ProviderBraveWebSearch  SearchProviderID = "brave-web-search"
	ProviderExaSearch       SearchProviderID = "exa-search"
)

type FetchProviderID string

const (
	ProviderParallelExtract FetchProviderID = "parallel-extract"
	ProviderExaContents     FetchProviderID = "exa-contents"
)

var allProviderIDs = []string{
	string(ProviderParallelSearch),
	string(ProviderBraveLLMContext),
	string(ProviderBraveWebSearch),
	string(ProviderExaSearch),
	string(ProviderParallelExtract),
	string(ProviderExaContents),
}

type ProviderFamily string

const (
	FamilyParallel ProviderFamily = "parallel"
	FamilyBrave    ProviderFamily = "brave"
	FamilyExa      ProviderFamily = "exa"
)

type SearchIntent string

const (
	IntentAuto      SearchIntent = "auto"
	IntentGeneral   SearchIntent = "general"
	IntentDiscovery SearchIntent = "discovery"
)

type SearchLane string

const (
	LaneGeneral   SearchLane = "general"
	LaneDiscovery SearchLane = "discovery"
)

type SearchFreshness string

const (
	FreshnessDay   SearchFreshness = "day"
	FreshnessWeek  SearchFreshness = "week"
	FreshnessMonth SearchFreshness = "month"
	FreshnessYear  SearchFreshness = "year"
)

type FetchMode string

const (
	FetchModeRelevant FetchMode = "relevant"
	FetchModeFull     FetchMode = "full"
)

type NormalizedSearchRequest struct {
	Query          string          `json:"query"`
	Objective      string          `json:"objective,omitempty"`
	Intent         SearchIntent    `json:"intent"`
	Freshness      SearchFreshness `json:"freshness,omitempty"`
	IncludeDomains []string        `json:"includeDomains,omitempty"`
	ExcludeDomains []string        `json:"excludeDomains,omitempty"`
	MaxResults     int             `json:"maxResults"`
}

type NormalizedFetchRequest struct {
	URLs          []string  `json:"urls"`
	Objective     string    `json:"objective,omitempty"`
	Mode          FetchMode `json:"mode"`
	MaxCharsTotal int       `json:"maxCharsTotal"`
}

type SearchSource struct {
	Provider SearchProviderID `json:"provider"`
	Rank     int              `json:"rank"`
	ResultID string           `json:"resultId,omitempty"`
}

type SearchResult struct {
	URL              string         `json:"url"`
	Title            string         `json:"title,omitempty"`
	Excerpts         []string       `json:"excerpts,omitempty"`
	Summary          string         `json:"summary,omitempty"`
	PublishedAt      string         `json:"publishedAt,omitempty"`
	Source           SearchSource   `json:"source"`
	ProviderMetadata map[string]any `json:"providerMetadata,omitempty"`
}

type NormalizationWarning struct {
	Provider    SearchProviderID `json:"provider"`
	ResultIndex *int             `json:"resultIndex,omitempty"`
	Field       string           `json:"field,omitempty"`
	Reason      string           `json:"reason"`
}

type AdapterSearchResponse struct {
	Results               []SearchResult
	ProviderRequestID     string
	ProviderSessionID     string
	Warnings              []any
	Usage                 []any
	UnsupportedHints      []string
	NormalizationWarnings []NormalizationWarning
	ProviderResultCount   int
}

type FetchSource struct {
	Provider FetchProviderID `json:"provider"`
}

type FetchItemError struct {
	Category string `json:"category"`
	Status   *int   `json:"status,omitempty"`
	Message  string `json:"message"`
}

type FetchItem struct {
	InputIndex       int             `json:"inputIndex"`
	URL              string          `json:"url"`
	Title            string          `json:"title,omitempty"`
	Excerpts         []string        `json:"excerpts,omitempty"`
	Content          *string         `json:"content,omitempty"`
	Source           FetchSource     `json:"source"`
	ProviderMetadata map[string]any  `json:"providerMetadata,omitempty"`
	Truncated        bool            `json:"truncated,omitempty"`
	Error            *FetchItemError `json:"error,omitempty"`
}

type AdapterFetchResponse struct {
	Items             []FetchItem `json:"items"`
	ProviderRequestID string      `json:"providerRequestId,omitempty"`
	ProviderSessionID string      `json:"providerSessionId,omitempty"`
	Warnings          []any       `json:"warnings,omitempty"`
	Usage             []any       `json:"usage,omitempty"`
	UnsupportedHints  []string    `json:"unsupportedHints,omitempty"`
}

type ProviderError struct {
	Provider  string
	Category  string
	Retryable bool
	Status    int
}

func (e *ProviderError) Error() string {
	return fmt.Sprintf("provider %s failed (%s)", e.Provider, e.Category)
}

type ReadinessError struct {
	Category string
	Provider string
}

func (e *ReadinessError) Error() string {
	if e.Provider == "" {
		return fmt.Sprintf("web retrieval %s", e.Category)
	}
	return fmt.Sprintf("web retrieval %s for %s", e.Category, e.Provider)
}

type AttemptError struct {
	Category  string `json:"category"`
	Status    *int   `json:"status,omitempty"`
	Retryable bool   `json:"retryable"`
}

type SearchAttempt struct {
	Provider   SearchProviderID `json:"provider"`
	LatencyMs  int64            `json:"latencyMs"`
	RetryCount int              `json:"retryCount"`
	Outcome    string           `json:"outcome"`
	Error      *AttemptError    `json:"error,omitempty"`
}

type SearchEligibilityDiagnostic struct {
	Provider SearchProviderID `json:"provider"`
	Category string           `json:"category"`
	Reason   string           `json:"reason"`
}

type SearchResponse struct {
	RequestID              string                        `json:"requestId"`
	Lane                   SearchLane                    `json:"lane"`
	InitialProvider        SearchProviderID              `json:"initialProvider"`
	Provider               SearchProviderID              `json:"provider"`
	Results                []SearchResult                `json:"results"`
	Fallback               bool                          `json:"fallback"`
	Attempts               []SearchAttempt               `json:"attempts"`
	EligibilityDiagnostics []SearchEligibilityDiagnostic `json:"eligibilityDiagnostics"`
	ProviderRequestID      string                        `json:"providerRequestId,omitempty"`
	ProviderSessionID      string                        `json:"providerSessionId,omitempty"`
	Warnings               []any                         `json:"warnings,omitempty"`
	Usage                  []any                         `json:"usage,omitempty"`
	UnsupportedHints       []string                      `json:"unsupportedHints,omitempty"`
	NormalizationWarnings  []NormalizationWarning        `json:"normalizationWarnings"`
	ProviderResultCount    int                           `json:"providerResultCount"`
	ReturnedResultCount    int                           `json:"returnedResultCount"`
}

type ProviderConfig struct {
	ID         string  `json:"id"`
	Kind       string  `json:"kind"`
	Endpoint   string  `json:"endpoint"`
	APIKeyFile *string `json:"apiKeyFile"`
}

type GeneralFamilyWeights struct {
	Parallel int `json:"parallel"`
	Brave    int `json:"brave"`
}

type BraveProviderWeights struct {
	BraveLLMContext int `json:"brave-llm-context"`
	BraveWebSearch  int `json:"brave-web-search"`
}

type RoutingConfig struct {
	GeneralFamilies GeneralFamilyWeights `json:"generalFamilies"`
	BraveProviders  BraveProviderWeights `json:"braveProviders"`
}

type DeadlinesMs struct {
	Search int `json:"search"`
	Fetch  int `json:"fetch"`
}

type RetryConfig struct {
	MaxRetries    int `json:"maxRetries"`
	DefaultWaitMs int `json:"defaultWaitMs"`
}

type RuntimeConfig struct {
	SchemaVersion int              `json:"schemaVersion"`
	Providers     []ProviderConfig `json:"providers"`
	Routing       RoutingConfig    `json:"routing"`
	DeadlinesMs   DeadlinesMs      `json:"deadlinesMs"`
	Retry         RetryConfig      `json:"retry"`
}

func CredentialReadFailureCategory(err error) string {
	if errors.Is(err, os.ErrNotExist) {
		return "credential-missing"
	}
	return "credential-unreadable"
}

func ContainsUnsafeControls(value string) bool {
	for _, r := range value {
		if r <= 0x08 || r == 0x0b || r == 0x0c || (r >= 0x0e && r <= 0x1f) || (r >= 0x7f && r <= 0x9f) {
			return true
		}
	}
	return false
}

func ContainsAnyControls(value string) bool {
	for _, r := range value {
		if r <= 0x1f ||
			(r >= 0x7f && r <= 0x9f) ||
			r == 0x061c ||
			(r >= 0x200e && r <= 0x200f) ||
			(r >= 0x2028 && r <= 0x202e) ||
			(r >= 0x2066 && r <= 0x2069) {
			return true
		}
	}
	return false
}

func NormalizeLineEndings(value string) string {
	value = strings.ReplaceAll(value, "\r\n", "\n")
	return strings.ReplaceAll(value, "\r", "\n")
}

func IsSafeHttpURL(value string) bool {
	if value != strings.TrimSpace(value) || ContainsAnyControls(value) {
		return false
	}
	u, err := url.Parse(value)
	if err != nil {
		return false
	}
	if u.Scheme != "http" && u.Scheme != "https" {
		return false
	}
	if u.Hostname() == "" || u.User != nil {
		return false
	}
	return true
}

func NormalizeDomain(value any, label string) (string, error) {
	s, ok := value.(string)
	if !ok || s == "" || s != strings.TrimSpace(s) || ContainsAnyControls(s) {
		return "", fmt.Errorf("%s must be a bare hostname", label)
	}
	if strings.ContainsAny(s, "/:?#@\\") {
		return "", fmt.Errorf("%s must be a bare hostname", label)
	}
	u, err := url.Parse("http://" + s)
	if err != nil || u.Hostname() == "" || u.Port() != "" || (u.Path != "" && u.Path != "/") || u.RawQuery != "" || u.Fragment != "" {
		return "", fmt.Errorf("%s must be a bare hostname", label)
	}
	return strings.ToLower(u.Hostname()), nil
}

func normalizeDomains(value any, label string) ([]string, error) {
	if value == nil {
		return nil, nil
	}
	arr, ok := value.([]any)
	if !ok || len(arr) < 1 || len(arr) > 20 {
		return nil, fmt.Errorf("%s must contain 1..20 domains", label)
	}
	seen := make(map[string]struct{}, len(arr))
	out := make([]string, 0, len(arr))
	for i, item := range arr {
		d, err := NormalizeDomain(item, fmt.Sprintf("%s[%d]", label, i))
		if err != nil {
			return nil, err
		}
		if _, dup := seen[d]; dup {
			return nil, fmt.Errorf("%s must not contain duplicate domains", label)
		}
		seen[d] = struct{}{}
		out = append(out, d)
	}
	return out, nil
}

func collapseSpaces(s string) string {
	var b strings.Builder
	inSpace := false
	for _, r := range strings.TrimSpace(s) {
		if unicode.IsSpace(r) {
			if !inSpace {
				b.WriteByte(' ')
				inSpace = true
			}
		} else {
			b.WriteRune(r)
			inSpace = false
		}
	}
	return b.String()
}

func utf16Len(s string) int {
	n := 0
	for _, r := range s {
		if r > 0xFFFF {
			n += 2
		} else {
			n++
		}
	}
	return n
}

func NormalizeSearchQuery(value any) (string, error) {
	s, ok := value.(string)
	if !ok {
		return "", errors.New("query must be a string")
	}
	if ContainsUnsafeControls(s) {
		return "", errors.New("query must not contain control characters")
	}
	q := collapseSpaces(s)
	if l := utf16Len(q); l < 1 || l > SearchQueryMaxChars {
		return "", fmt.Errorf("query must be 1..%d characters after trim", SearchQueryMaxChars)
	}
	if len(strings.Split(q, " ")) > SearchQueryMaxWords {
		return "", fmt.Errorf("query must contain at most %d words", SearchQueryMaxWords)
	}
	return q, nil
}

func asObject(value any, label string) (map[string]any, error) {
	m, ok := value.(map[string]any)
	if !ok || m == nil {
		return nil, fmt.Errorf("%s must be an object", label)
	}
	return m, nil
}

func exactKeys(m map[string]any, allowed []string, label string) error {
	set := make(map[string]struct{}, len(allowed))
	for _, k := range allowed {
		set[k] = struct{}{}
	}
	var unknown []string
	for k := range m {
		if _, ok := set[k]; !ok {
			unknown = append(unknown, k)
		}
	}
	if len(unknown) > 0 {
		return fmt.Errorf("%s contains unknown keys: %s", label, strings.Join(unknown, ", "))
	}
	return nil
}

func nonBlank(value any, label string) (string, error) {
	s, ok := value.(string)
	if !ok || strings.TrimSpace(s) == "" {
		return "", fmt.Errorf("%s must be a non-empty string", label)
	}
	return strings.TrimSpace(s), nil
}

func optionalObjective(m map[string]any) (string, error) {
	raw, exists := m["objective"]
	if !exists {
		return "", nil
	}
	s, ok := raw.(string)
	if !ok {
		return "", errors.New("objective must be a string")
	}
	if ContainsUnsafeControls(s) {
		return "", errors.New("objective must not contain control characters")
	}
	obj := strings.TrimSpace(s)
	if l := utf16Len(obj); l < 1 || l > ObjectiveMaxChars {
		return "", fmt.Errorf("objective must be 1..%d characters after trim", ObjectiveMaxChars)
	}
	return obj, nil
}

func asInt(value any) (int, bool) {
	switch v := value.(type) {
	case int:
		return v, true
	case int64:
		return int(v), true
	case float64:
		if math.IsNaN(v) || math.IsInf(v, 0) || math.Trunc(v) != v {
			return 0, false
		}
		return int(v), true
	case json.Number:
		s := v.String()
		if strings.ContainsAny(s, ".eE") {
			f, err := strconv.ParseFloat(s, 64)
			if err != nil || math.IsNaN(f) || math.IsInf(f, 0) || math.Trunc(f) != f {
				return 0, false
			}
			return int(f), true
		}
		i, err := strconv.ParseInt(s, 10, 64)
		if err != nil {
			return 0, false
		}
		return int(i), true
	default:
		return 0, false
	}
}

func integerInRange(value any, minVal, maxVal int, label string) (int, error) {
	n, ok := asInt(value)
	if !ok || n < minVal || n > maxVal {
		return 0, fmt.Errorf("%s must be an integer from %d to %d", label, minVal, maxVal)
	}
	return n, nil
}

func positiveInteger(value any, label string) (int, error) {
	n, ok := asInt(value)
	if !ok || n < 1 {
		return 0, fmt.Errorf("%s must be a positive integer", label)
	}
	return n, nil
}

func ParseWebSearchInput(value any) (NormalizedSearchRequest, error) {
	input, err := asObject(value, "web_search input")
	if err != nil {
		return NormalizedSearchRequest{}, err
	}
	if err := exactKeys(input, []string{
		"query", "objective", "intent", "freshness", "includeDomains", "excludeDomains", "maxResults",
	}, "web_search input"); err != nil {
		return NormalizedSearchRequest{}, err
	}
	intent := IntentAuto
	if raw, ok := input["intent"]; ok {
		s, ok := raw.(string)
		if !ok || (SearchIntent(s) != IntentAuto && SearchIntent(s) != IntentGeneral && SearchIntent(s) != IntentDiscovery) {
			return NormalizedSearchRequest{}, errors.New("intent must be auto, general, or discovery")
		}
		intent = SearchIntent(s)
	}
	var freshness SearchFreshness
	if raw, ok := input["freshness"]; ok {
		s, ok := raw.(string)
		if !ok || (SearchFreshness(s) != FreshnessDay && SearchFreshness(s) != FreshnessWeek && SearchFreshness(s) != FreshnessMonth && SearchFreshness(s) != FreshnessYear) {
			return NormalizedSearchRequest{}, errors.New("freshness must be day, week, month, or year")
		}
		freshness = SearchFreshness(s)
	}
	var includeDomains, excludeDomains []string
	if raw, ok := input["includeDomains"]; ok {
		if raw == nil {
			return NormalizedSearchRequest{}, errors.New("includeDomains must contain 1..20 domains")
		}
		includeDomains, err = normalizeDomains(raw, "includeDomains")
		if err != nil {
			return NormalizedSearchRequest{}, err
		}
	}
	if raw, ok := input["excludeDomains"]; ok {
		if raw == nil {
			return NormalizedSearchRequest{}, errors.New("excludeDomains must contain 1..20 domains")
		}
		excludeDomains, err = normalizeDomains(raw, "excludeDomains")
		if err != nil {
			return NormalizedSearchRequest{}, err
		}
	}
	for _, inc := range includeDomains {
		for _, exc := range excludeDomains {
			if inc == exc {
				return NormalizedSearchRequest{}, errors.New("includeDomains and excludeDomains must not overlap")
			}
		}
	}
	objective, err := optionalObjective(input)
	if err != nil {
		return NormalizedSearchRequest{}, err
	}
	query, err := NormalizeSearchQuery(input["query"])
	if err != nil {
		return NormalizedSearchRequest{}, err
	}
	maxResults := SearchDefaultMaxResults
	if raw, ok := input["maxResults"]; ok {
		maxResults, err = integerInRange(raw, 1, 20, "maxResults")
		if err != nil {
			return NormalizedSearchRequest{}, err
		}
	}
	return NormalizedSearchRequest{
		Query:          query,
		Objective:      objective,
		Intent:         intent,
		Freshness:      freshness,
		IncludeDomains: includeDomains,
		ExcludeDomains: excludeDomains,
		MaxResults:     maxResults,
	}, nil
}

func ParseWebFetchInput(value any) (NormalizedFetchRequest, error) {
	input, err := asObject(value, "web_fetch input")
	if err != nil {
		return NormalizedFetchRequest{}, err
	}
	if err := exactKeys(input, []string{"urls", "objective", "mode", "maxCharsTotal"}, "web_fetch input"); err != nil {
		return NormalizedFetchRequest{}, err
	}
	rawURLs, ok := input["urls"].([]any)
	if !ok || len(rawURLs) < 1 || len(rawURLs) > 20 {
		return NormalizedFetchRequest{}, errors.New("urls must contain 1..20 URLs")
	}
	urls := make([]string, 0, len(rawURLs))
	for i, item := range rawURLs {
		u, ok := item.(string)
		if !ok || !IsSafeHttpURL(u) {
			return NormalizedFetchRequest{}, fmt.Errorf("urls[%d] must be a safe HTTP(S) URL", i)
		}
		urls = append(urls, u)
	}
	mode := FetchModeRelevant
	if raw, ok := input["mode"]; ok {
		s, ok := raw.(string)
		if !ok || (FetchMode(s) != FetchModeRelevant && FetchMode(s) != FetchModeFull) {
			return NormalizedFetchRequest{}, errors.New("mode must be relevant or full")
		}
		mode = FetchMode(s)
	}
	objective, err := optionalObjective(input)
	if err != nil {
		return NormalizedFetchRequest{}, err
	}
	maxCharsTotal := FetchDefaultMaxCharsTotal
	if raw, ok := input["maxCharsTotal"]; ok {
		maxCharsTotal, err = integerInRange(raw, 1000, 200000, "maxCharsTotal")
		if err != nil {
			return NormalizedFetchRequest{}, err
		}
	}
	return NormalizedFetchRequest{
		URLs:          urls,
		Objective:     objective,
		Mode:          mode,
		MaxCharsTotal: maxCharsTotal,
	}, nil
}

func DaysInGregorianMonth(year, month int) int {
	if month == 2 {
		if year%4 == 0 && (year%100 != 0 || year%400 == 0) {
			return 29
		}
		return 28
	}
	days := [...]int{31, 0, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31}
	if month < 1 || month > 12 {
		return 0
	}
	return days[month-1]
}

var iso8601Re = regexp.MustCompile(`^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2}):(\d{2})(?:\.\d+)?(Z|[+-]\d{2}:\d{2})$`)

func IsValidISO8601Timestamp(value string) bool {
	if ContainsAnyControls(value) {
		return false
	}
	m := iso8601Re.FindStringSubmatch(value)
	if m == nil {
		return false
	}
	year, _ := strconv.Atoi(m[1])
	month, _ := strconv.Atoi(m[2])
	day, _ := strconv.Atoi(m[3])
	hour, _ := strconv.Atoi(m[4])
	minute, _ := strconv.Atoi(m[5])
	second, _ := strconv.Atoi(m[6])
	if month < 1 || month > 12 || day < 1 || day > DaysInGregorianMonth(year, month) || hour > 23 || minute > 59 || second > 59 {
		return false
	}
	_, err := time.Parse(time.RFC3339Nano, value)
	return err == nil
}

func decodeJSONUseNumber(data []byte) (any, error) {
	dec := json.NewDecoder(bytes.NewReader(data))
	dec.UseNumber()
	var v any
	if err := dec.Decode(&v); err != nil {
		return nil, err
	}
	var trailing any
	if err := dec.Decode(&trailing); err == nil {
		return nil, errors.New("unexpected trailing JSON data")
	}
	return v, nil
}

func ValidateRuntimeConfig(value any) (RuntimeConfig, error) {
	root, err := asObject(value, "web-retrieval config")
	if err != nil {
		return RuntimeConfig{}, err
	}
	if err := exactKeys(root, []string{"schemaVersion", "providers", "routing", "deadlinesMs", "retry"}, "web-retrieval config"); err != nil {
		return RuntimeConfig{}, err
	}
	ver, ok := asInt(root["schemaVersion"])
	if !ok || ver != ConfigSchemaVersion {
		return RuntimeConfig{}, errors.New("Unsupported web-retrieval config schemaVersion")
	}
	rawProviders, ok := root["providers"].([]any)
	if !ok {
		return RuntimeConfig{}, errors.New("web-retrieval config providers must be an array")
	}
	allowedIDs := make(map[string]struct{}, len(allProviderIDs))
	for _, id := range allProviderIDs {
		allowedIDs[id] = struct{}{}
	}
	seenIDs := make(map[string]struct{}, len(rawProviders))
	providers := make([]ProviderConfig, 0, len(rawProviders))
	for i, raw := range rawProviders {
		label := fmt.Sprintf("providers[%d]", i)
		item, err := asObject(raw, label)
		if err != nil {
			return RuntimeConfig{}, err
		}
		if err := exactKeys(item, []string{"id", "kind", "endpoint", "apiKeyFile"}, label); err != nil {
			return RuntimeConfig{}, err
		}
		id, err := nonBlank(item["id"], label+".id")
		if err != nil {
			return RuntimeConfig{}, err
		}
		if _, supported := allowedIDs[id]; !supported {
			return RuntimeConfig{}, fmt.Errorf("%s.id is not a supported provider ID", label)
		}
		if kind, ok := item["kind"].(string); !ok || kind != id {
			return RuntimeConfig{}, fmt.Errorf("%s.kind must match its provider ID", label)
		}
		endpoint, err := nonBlank(item["endpoint"], label+".endpoint")
		if err != nil {
			return RuntimeConfig{}, err
		}
		if !IsSafeHttpURL(endpoint) {
			return RuntimeConfig{}, fmt.Errorf("%s.endpoint must be a safe HTTP(S) URL", label)
		}
		var apiKeyFile *string
		if rawKey, exists := item["apiKeyFile"]; !exists {
			return RuntimeConfig{}, fmt.Errorf("%s.apiKeyFile must be a non-empty string", label)
		} else if rawKey != nil {
			k, err := nonBlank(rawKey, label+".apiKeyFile")
			if err != nil {
				return RuntimeConfig{}, err
			}
			apiKeyFile = &k
		}
		if _, dup := seenIDs[id]; dup {
			return RuntimeConfig{}, errors.New("web-retrieval config provider IDs must be unique")
		}
		seenIDs[id] = struct{}{}
		providers = append(providers, ProviderConfig{
			ID:         id,
			Kind:       id,
			Endpoint:   endpoint,
			APIKeyFile: apiKeyFile,
		})
	}
	for _, id := range allProviderIDs {
		if _, ok := seenIDs[id]; !ok {
			return RuntimeConfig{}, errors.New("web-retrieval config must define all supported provider IDs")
		}
	}

	routing, err := asObject(root["routing"], "routing")
	if err != nil {
		return RuntimeConfig{}, err
	}
	if err := exactKeys(routing, []string{"generalFamilies", "braveProviders"}, "routing"); err != nil {
		return RuntimeConfig{}, err
	}
	families, err := asObject(routing["generalFamilies"], "routing.generalFamilies")
	if err != nil {
		return RuntimeConfig{}, err
	}
	if err := exactKeys(families, []string{"parallel", "brave"}, "routing.generalFamilies"); err != nil {
		return RuntimeConfig{}, err
	}
	brave, err := asObject(routing["braveProviders"], "routing.braveProviders")
	if err != nil {
		return RuntimeConfig{}, err
	}
	if err := exactKeys(brave, []string{"brave-llm-context", "brave-web-search"}, "routing.braveProviders"); err != nil {
		return RuntimeConfig{}, err
	}

	deadlines, err := asObject(root["deadlinesMs"], "deadlinesMs")
	if err != nil {
		return RuntimeConfig{}, err
	}
	if err := exactKeys(deadlines, []string{"search", "fetch"}, "deadlinesMs"); err != nil {
		return RuntimeConfig{}, err
	}
	retry, err := asObject(root["retry"], "retry")
	if err != nil {
		return RuntimeConfig{}, err
	}
	if err := exactKeys(retry, []string{"maxRetries", "defaultWaitMs"}, "retry"); err != nil {
		return RuntimeConfig{}, err
	}
	maxRetries, ok := asInt(retry["maxRetries"])
	if !ok || maxRetries != 1 {
		return RuntimeConfig{}, errors.New("retry.maxRetries must be 1")
	}

	pWeight, err := positiveInteger(families["parallel"], "routing.generalFamilies.parallel")
	if err != nil {
		return RuntimeConfig{}, err
	}
	bWeight, err := positiveInteger(families["brave"], "routing.generalFamilies.brave")
	if err != nil {
		return RuntimeConfig{}, err
	}
	blcWeight, err := positiveInteger(brave["brave-llm-context"], "routing.braveProviders.brave-llm-context")
	if err != nil {
		return RuntimeConfig{}, err
	}
	bwsWeight, err := positiveInteger(brave["brave-web-search"], "routing.braveProviders.brave-web-search")
	if err != nil {
		return RuntimeConfig{}, err
	}
	searchDeadline, err := integerInRange(deadlines["search"], 1000, 120000, "deadlinesMs.search")
	if err != nil {
		return RuntimeConfig{}, err
	}
	fetchDeadline, err := integerInRange(deadlines["fetch"], 1000, 300000, "deadlinesMs.fetch")
	if err != nil {
		return RuntimeConfig{}, err
	}
	defaultWait, err := integerInRange(retry["defaultWaitMs"], 0, 30000, "retry.defaultWaitMs")
	if err != nil {
		return RuntimeConfig{}, err
	}

	return RuntimeConfig{
		SchemaVersion: ConfigSchemaVersion,
		Providers:     providers,
		Routing: RoutingConfig{
			GeneralFamilies: GeneralFamilyWeights{
				Parallel: pWeight,
				Brave:    bWeight,
			},
			BraveProviders: BraveProviderWeights{
				BraveLLMContext: blcWeight,
				BraveWebSearch:  bwsWeight,
			},
		},
		DeadlinesMs: DeadlinesMs{
			Search: searchDeadline,
			Fetch:  fetchDeadline,
		},
		Retry: RetryConfig{
			MaxRetries:    1,
			DefaultWaitMs: defaultWait,
		},
	}, nil
}

func LoadRuntimeConfig(ctx context.Context, path string) (RuntimeConfig, error) {
	if err := ctx.Err(); err != nil {
		return RuntimeConfig{}, err
	}
	raw, err := os.ReadFile(path)
	if err != nil {
		if ctx.Err() != nil {
			return RuntimeConfig{}, ctx.Err()
		}
		return RuntimeConfig{}, &ReadinessError{Category: "configuration-unavailable"}
	}
	decoded, err := decodeJSONUseNumber(raw)
	if err != nil {
		return RuntimeConfig{}, &ReadinessError{Category: "configuration-invalid"}
	}
	cfg, err := ValidateRuntimeConfig(decoded)
	if err != nil {
		return RuntimeConfig{}, &ReadinessError{Category: "configuration-invalid"}
	}
	return cfg, nil
}

func ParseRetryWaitMs(headers http.Header, defaultWaitMs int, nowMs int64) int {
	if headers == nil {
		return defaultWaitMs
	}
	if retryAfter := strings.TrimSpace(headers.Get("Retry-After")); retryAfter != "" {
		if seconds, err := strconv.ParseFloat(retryAfter, 64); err == nil && !math.IsNaN(seconds) && !math.IsInf(seconds, 0) && seconds >= 0 {
			return int(math.Ceil(seconds * 1000))
		}
		if t, err := http.ParseTime(retryAfter); err == nil {
			diff := t.UnixMilli() - nowMs
			if diff < 0 {
				return 0
			}
			return int(diff)
		}
	}
	if reset := headers.Get("X-RateLimit-Reset"); reset != "" {
		first := strings.TrimSpace(strings.Split(reset, ",")[0])
		if seconds, err := strconv.ParseFloat(first, 64); err == nil && !math.IsNaN(seconds) && !math.IsInf(seconds, 0) && seconds >= 0 {
			return int(math.Ceil(seconds * 1000))
		}
	}
	return defaultWaitMs
}

func DefaultSleep(ctx context.Context, ms int) error {
	if err := ctx.Err(); err != nil {
		return err
	}
	if ms <= 0 {
		return nil
	}
	timer := time.NewTimer(time.Duration(ms) * time.Millisecond)
	defer timer.Stop()
	select {
	case <-ctx.Done():
		return ctx.Err()
	case <-timer.C:
		return nil
	}
}
