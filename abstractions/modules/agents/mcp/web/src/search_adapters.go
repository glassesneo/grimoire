package main

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"math"
	"net/http"
	"net/url"
	"slices"
	"strconv"
	"strings"
	"time"
)

type HTTPDoFunc func(ctx context.Context, req *http.Request) (*http.Response, error)

type SearchCapabilities struct {
	Lanes     []SearchLane
	Freshness bool
	Domains   bool
	Objective bool
}

type SearchAdapter interface {
	ID() SearchProviderID
	Family() ProviderFamily
	Capabilities() SearchCapabilities
	Search(ctx context.Context, req NormalizedSearchRequest) (AdapterSearchResponse, error)
}

type SearchAdapterDeps struct {
	HTTPDo HTTPDoFunc
	Now    func() int64
}

type SearchRequestError struct {
	ProviderError
	RetryAfterMs *int
}

func (e *SearchRequestError) Unwrap() error {
	return &e.ProviderError
}

type SearchMappingError struct {
	Message string
}

func (e *SearchMappingError) Error() string {
	return e.Message
}

var freshnessToBrave = map[SearchFreshness]string{
	FreshnessDay:   "pd",
	FreshnessWeek:  "pw",
	FreshnessMonth: "pm",
	FreshnessYear:  "py",
}

func asMap(v any) (map[string]any, bool) {
	m, ok := v.(map[string]any)
	return m, ok && m != nil
}

func requiredRecord(v any, provider SearchProviderID) (map[string]any, error) {
	m, ok := asMap(v)
	if !ok {
		return nil, &ProviderError{Provider: string(provider), Category: "invalid-response", Retryable: false}
	}
	return m, nil
}

func requiredArray(v any, provider SearchProviderID) ([]any, error) {
	arr, ok := v.([]any)
	if !ok {
		return nil, &ProviderError{Provider: string(provider), Category: "invalid-response", Retryable: false}
	}
	return arr, nil
}

func intPtr(v int) *int {
	return &v
}

func safeText(v any, provider SearchProviderID, resultIndex int, field string, warnings *[]NormalizationWarning) (string, bool) {
	if v == nil {
		return "", false
	}
	s, ok := v.(string)
	if !ok {
		*warnings = append(*warnings, NormalizationWarning{
			Provider:    provider,
			ResultIndex: intPtr(resultIndex),
			Field:       field,
			Reason:      "expected text",
		})
		return "", false
	}
	if ContainsAnyControls(s) {
		*warnings = append(*warnings, NormalizationWarning{
			Provider:    provider,
			ResultIndex: intPtr(resultIndex),
			Field:       field,
			Reason:      "unsafe control characters",
		})
		return "", false
	}
	trimmed := strings.TrimSpace(s)
	if trimmed == "" {
		return "", false
	}
	return trimmed, true
}

func safeTextArray(v any, provider SearchProviderID, resultIndex int, field string, warnings *[]NormalizationWarning) []string {
	if v == nil {
		return nil
	}
	arr, ok := v.([]any)
	if !ok {
		*warnings = append(*warnings, NormalizationWarning{
			Provider:    provider,
			ResultIndex: intPtr(resultIndex),
			Field:       field,
			Reason:      "expected text array",
		})
		return nil
	}
	var texts []string
	for i, item := range arr {
		if t, ok := safeText(item, provider, resultIndex, fmt.Sprintf("%s[%d]", field, i), warnings); ok {
			texts = append(texts, t)
		}
	}
	if len(texts) == 0 {
		return nil
	}
	return texts
}

func safeDate(v any, provider SearchProviderID, resultIndex int, field string, warnings *[]NormalizationWarning, metadata map[string]any) string {
	text, ok := safeText(v, provider, resultIndex, field, warnings)
	if !ok {
		return ""
	}
	if IsValidISO8601Timestamp(text) {
		return text
	}
	metadata[field] = text
	*warnings = append(*warnings, NormalizationWarning{
		Provider:    provider,
		ResultIndex: intPtr(resultIndex),
		Field:       field,
		Reason:      "invalid ISO 8601 timestamp",
	})
	return ""
}

func isFiniteNumber(v any) (any, bool) {
	switch n := v.(type) {
	case json.Number:
		f, err := n.Float64()
		if err != nil || math.IsNaN(f) || math.IsInf(f, 0) {
			return nil, false
		}
		return n, true
	case float64:
		if math.IsNaN(n) || math.IsInf(n, 0) {
			return nil, false
		}
		return n, true
	case int:
		return n, true
	case int64:
		return n, true
	default:
		return nil, false
	}
}

func nativeScalar(metadata map[string]any, key string, v any) {
	if num, ok := isFiniteNumber(v); ok {
		metadata[key] = num
		return
	}
	if b, ok := v.(bool); ok {
		metadata[key] = b
		return
	}
	if s, ok := v.(string); ok && !ContainsAnyControls(s) {
		metadata[key] = s
	}
}

func nativeNumberArray(metadata map[string]any, key string, v any) {
	arr, ok := v.([]any)
	if !ok {
		return
	}
	out := make([]any, 0, len(arr))
	for _, item := range arr {
		num, ok := isFiniteNumber(item)
		if !ok {
			return
		}
		out = append(out, num)
	}
	metadata[key] = out
}

func nativeStringArray(metadata map[string]any, key string, v any) {
	arr, ok := v.([]any)
	if !ok {
		return
	}
	out := make([]string, 0, len(arr))
	for _, item := range arr {
		s, ok := item.(string)
		if !ok || ContainsAnyControls(s) {
			return
		}
		out = append(out, s)
	}
	metadata[key] = out
}

type commonResultFields struct {
	excerpts       any
	summary        any
	publishedAt    any
	publishedField string
	resultID       any
}

func commonResult(
	item map[string]any,
	provider SearchProviderID,
	index int,
	warnings *[]NormalizationWarning,
	fields commonResultFields,
	metadata map[string]any,
) (SearchResult, bool) {
	u, ok := item["url"].(string)
	if !ok || !IsSafeHttpURL(u) {
		*warnings = append(*warnings, NormalizationWarning{
			Provider:    provider,
			ResultIndex: intPtr(index),
			Field:       "url",
			Reason:      "unsafe or missing HTTP(S) URL",
		})
		return SearchResult{}, false
	}
	title, _ := safeText(item["title"], provider, index, "title", warnings)
	excerpts := safeTextArray(fields.excerpts, provider, index, "excerpts", warnings)
	summary, _ := safeText(fields.summary, provider, index, "summary", warnings)
	pubField := fields.publishedField
	if pubField == "" {
		pubField = "publishedAt"
	}
	publishedAt := safeDate(fields.publishedAt, provider, index, pubField, warnings, metadata)
	resultID, _ := safeText(fields.resultID, provider, index, "id", warnings)

	res := SearchResult{
		URL:         u,
		Title:       title,
		Excerpts:    excerpts,
		Summary:     summary,
		PublishedAt: publishedAt,
		Source: SearchSource{
			Provider: provider,
			Rank:     index + 1,
			ResultID: resultID,
		},
	}
	if len(metadata) > 0 {
		res.ProviderMetadata = metadata
	}
	return res, true
}

func normalizeParallel(payload any) (AdapterSearchResponse, error) {
	const provider = ProviderParallelSearch
	root, err := requiredRecord(payload, provider)
	if err != nil {
		return AdapterSearchResponse{}, err
	}
	rawResults, err := requiredArray(root["results"], provider)
	if err != nil {
		return AdapterSearchResponse{}, err
	}
	warnings := []NormalizationWarning{}
	results := []SearchResult{}
	for i, raw := range rawResults {
		item, ok := asMap(raw)
		if !ok {
			warnings = append(warnings, NormalizationWarning{
				Provider:    provider,
				ResultIndex: intPtr(i),
				Reason:      "expected result object",
			})
			continue
		}
		metadata := map[string]any{}
		if res, ok := commonResult(item, provider, i, &warnings, commonResultFields{
			excerpts:       item["excerpts"],
			publishedAt:    item["publish_date"],
			publishedField: "publish_date",
		}, metadata); ok {
			results = append(results, res)
		}
	}
	out := AdapterSearchResponse{
		Results:               results,
		NormalizationWarnings: warnings,
		ProviderResultCount:   len(rawResults),
	}
	if s, ok := root["search_id"].(string); ok {
		out.ProviderRequestID = s
	}
	if s, ok := root["session_id"].(string); ok {
		out.ProviderSessionID = s
	}
	if arr, ok := root["warnings"].([]any); ok {
		out.Warnings = arr
	}
	if arr, ok := root["usage"].([]any); ok {
		out.Usage = arr
	}
	return out, nil
}

func normalizeBraveLLM(payload any, req NormalizedSearchRequest) (AdapterSearchResponse, error) {
	const provider = ProviderBraveLLMContext
	root, err := requiredRecord(payload, provider)
	if err != nil {
		return AdapterSearchResponse{}, err
	}
	grounding, err := requiredRecord(root["grounding"], provider)
	if err != nil {
		return AdapterSearchResponse{}, err
	}
	rawResults, err := requiredArray(grounding["generic"], provider)
	if err != nil {
		return AdapterSearchResponse{}, err
	}
	sources := map[string]any{}
	if rawSources, exists := root["sources"]; exists {
		sources, err = requiredRecord(rawSources, provider)
		if err != nil {
			return AdapterSearchResponse{}, err
		}
	}
	warnings := []NormalizationWarning{}
	results := []SearchResult{}
	for i, raw := range rawResults {
		item, ok := asMap(raw)
		if !ok {
			warnings = append(warnings, NormalizationWarning{
				Provider:    provider,
				ResultIndex: intPtr(i),
				Reason:      "expected result object",
			})
			continue
		}
		metadata := map[string]any{}
		var publishedAt any
		if u, ok := item["url"].(string); ok {
			if src, ok := asMap(sources[u]); ok {
				nativeScalar(metadata, "hostname", src["hostname"])
				nativeStringArray(metadata, "age", src["age"])
				if age, ok := src["age"].([]any); ok && len(age) > 3 {
					publishedAt = age[3]
				}
			}
		}
		if res, ok := commonResult(item, provider, i, &warnings, commonResultFields{
			excerpts:       item["snippets"],
			publishedAt:    publishedAt,
			publishedField: "age",
		}, metadata); ok {
			results = append(results, res)
		}
	}
	var unsupported []string
	if req.Objective != "" {
		unsupported = append(unsupported, "objective")
	}
	if len(req.IncludeDomains) > 0 || len(req.ExcludeDomains) > 0 {
		unsupported = append(unsupported, "domains")
	}
	return AdapterSearchResponse{
		Results:               results,
		UnsupportedHints:      unsupported,
		NormalizationWarnings: warnings,
		ProviderResultCount:   len(rawResults),
	}, nil
}

func normalizeBraveWeb(payload any, req NormalizedSearchRequest) (AdapterSearchResponse, error) {
	const provider = ProviderBraveWebSearch
	root, err := requiredRecord(payload, provider)
	if err != nil {
		return AdapterSearchResponse{}, err
	}
	web, err := requiredRecord(root["web"], provider)
	if err != nil {
		return AdapterSearchResponse{}, err
	}
	rawResults, err := requiredArray(web["results"], provider)
	if err != nil {
		return AdapterSearchResponse{}, err
	}
	warnings := []NormalizationWarning{}
	results := []SearchResult{}
	for i, raw := range rawResults {
		item, ok := asMap(raw)
		if !ok {
			warnings = append(warnings, NormalizationWarning{
				Provider:    provider,
				ResultIndex: intPtr(i),
				Reason:      "expected result object",
			})
			continue
		}
		metadata := map[string]any{}
		nativeScalar(metadata, "age", item["age"])
		var excerpts any
		if desc, exists := item["description"]; exists {
			excerpts = []any{desc}
		}
		if res, ok := commonResult(item, provider, i, &warnings, commonResultFields{
			excerpts: excerpts,
		}, metadata); ok {
			results = append(results, res)
		}
	}
	var unsupported []string
	if req.Objective != "" {
		unsupported = []string{"objective"}
	}
	return AdapterSearchResponse{
		Results:               results,
		UnsupportedHints:      unsupported,
		NormalizationWarnings: warnings,
		ProviderResultCount:   len(rawResults),
	}, nil
}

func normalizeExa(payload any) (AdapterSearchResponse, error) {
	const provider = ProviderExaSearch
	root, err := requiredRecord(payload, provider)
	if err != nil {
		return AdapterSearchResponse{}, err
	}
	rawResults, err := requiredArray(root["results"], provider)
	if err != nil {
		return AdapterSearchResponse{}, err
	}
	warnings := []NormalizationWarning{}
	results := []SearchResult{}
	for i, raw := range rawResults {
		item, ok := asMap(raw)
		if !ok {
			warnings = append(warnings, NormalizationWarning{
				Provider:    provider,
				ResultIndex: intPtr(i),
				Reason:      "expected result object",
			})
			continue
		}
		metadata := map[string]any{}
		for _, k := range []string{"author", "image", "favicon", "score"} {
			nativeScalar(metadata, k, item[k])
		}
		nativeNumberArray(metadata, "highlightScores", item["highlightScores"])
		if res, ok := commonResult(item, provider, i, &warnings, commonResultFields{
			excerpts:       item["highlights"],
			summary:        item["summary"],
			publishedAt:    item["publishedDate"],
			publishedField: "publishedDate",
			resultID:       item["id"],
		}, metadata); ok {
			results = append(results, res)
		}
	}
	out := AdapterSearchResponse{
		Results:               results,
		NormalizationWarnings: warnings,
		ProviderResultCount:   len(rawResults),
	}
	if s, ok := root["requestId"].(string); ok {
		out.ProviderRequestID = s
	}
	if cost, exists := root["cost"]; exists && cost != nil {
		out.Usage = []any{cost}
	}
	return out, nil
}

func readAllWithContext(ctx context.Context, r io.ReadCloser) ([]byte, error) {
	type result struct {
		data []byte
		err  error
	}
	ch := make(chan result, 1)
	go func() {
		defer r.Close()
		data, err := io.ReadAll(r)
		ch <- result{data: data, err: err}
	}()
	select {
	case <-ctx.Done():
		_ = r.Close()
		return nil, ctx.Err()
	case res := <-ch:
		return res.data, res.err
	}
}

func doHTTPWithContext(ctx context.Context, httpDo HTTPDoFunc, req *http.Request) (*http.Response, error) {
	type result struct {
		resp *http.Response
		err  error
	}
	ch := make(chan result, 1)
	go func() {
		resp, err := httpDo(ctx, req)
		ch <- result{resp: resp, err: err}
	}()
	select {
	case <-ctx.Done():
		return nil, ctx.Err()
	case res := <-ch:
		return res.resp, res.err
	}
}

func sendSearchJSON(
	ctx context.Context,
	provider SearchProviderID,
	method string,
	endpoint string,
	headers map[string]string,
	body []byte,
	deps SearchAdapterDeps,
	defaultRetryWaitMs int,
) (any, error) {
	var bodyReader io.Reader
	if body != nil {
		bodyReader = bytes.NewReader(body)
	}
	req, err := http.NewRequestWithContext(ctx, method, endpoint, bodyReader)
	if err != nil {
		return nil, &ProviderError{Provider: string(provider), Category: "network", Retryable: true}
	}
	for k, v := range headers {
		req.Header.Set(k, v)
	}
	resp, err := doHTTPWithContext(ctx, deps.HTTPDo, req)
	if err != nil {
		if ctx.Err() != nil {
			return nil, ctx.Err()
		}
		return nil, &ProviderError{Provider: string(provider), Category: "network", Retryable: true}
	}
	if resp.StatusCode < 200 || resp.StatusCode >= 300 {
		_ = resp.Body.Close()
		credFailure := resp.StatusCode == 401 || resp.StatusCode == 403
		retryable := resp.StatusCode == 429 || resp.StatusCode == 502 || resp.StatusCode == 503 || resp.StatusCode == 504
		category := "http"
		if credFailure {
			category = "credential-remote-auth"
		} else if resp.StatusCode == 429 {
			category = "rate-limit"
		}
		var retryAfter *int
		if retryable {
			w := ParseRetryWaitMs(resp.Header, defaultRetryWaitMs, deps.Now())
			retryAfter = &w
		}
		return nil, &SearchRequestError{
			ProviderError: ProviderError{
				Provider:  string(provider),
				Category:  category,
				Retryable: retryable,
				Status:    resp.StatusCode,
			},
			RetryAfterMs: retryAfter,
		}
	}
	data, err := readAllWithContext(ctx, resp.Body)
	if err != nil {
		if ctx.Err() != nil {
			return nil, ctx.Err()
		}
		return nil, &ProviderError{Provider: string(provider), Category: "invalid-response", Retryable: false}
	}
	payload, err := decodeJSONUseNumber(data)
	if err != nil {
		if ctx.Err() != nil {
			return nil, ctx.Err()
		}
		return nil, &ProviderError{Provider: string(provider), Category: "invalid-response", Retryable: false}
	}
	return payload, nil
}

func ExaStartDate(freshness SearchFreshness, nowMs int64) string {
	t := time.UnixMilli(nowMs).UTC()
	switch freshness {
	case FreshnessDay:
		t = t.AddDate(0, 0, -1)
	case FreshnessWeek:
		t = t.AddDate(0, 0, -7)
	default:
		year, month, day := t.Date()
		m := int(month)
		if freshness == FreshnessMonth {
			m--
			if m < 1 {
				m = 12
				year--
			}
		} else {
			year--
		}
		maxDay := DaysInGregorianMonth(year, m)
		if day > maxDay {
			day = maxDay
		}
		t = time.Date(year, time.Month(m), day, t.Hour(), t.Minute(), t.Second(), t.Nanosecond(), time.UTC)
	}
	return t.Format("2006-01-02T15:04:05.000Z")
}

func BuildParallelSearchBody(req NormalizedSearchRequest) map[string]any {
	body := map[string]any{
		"mode":            "turbo",
		"search_queries":  []string{req.Query},
		"max_chars_total": 20000,
	}
	if req.Objective != "" {
		body["objective"] = req.Objective
	}
	return body
}

func BuildBraveLLMContextBody(req NormalizedSearchRequest) map[string]any {
	snippets := 3 * req.MaxResults
	if snippets > 256 {
		snippets = 256
	}
	body := map[string]any{
		"q":                          req.Query,
		"count":                      req.MaxResults,
		"maximum_number_of_urls":     req.MaxResults,
		"maximum_number_of_tokens":   4096,
		"maximum_number_of_snippets": snippets,
		"context_threshold_mode":     "balanced",
		"safesearch":                 "moderate",
		"enable_source_metadata":     true,
	}
	if req.Freshness != "" {
		body["freshness"] = freshnessToBrave[req.Freshness]
	}
	return body
}

func BuildBraveWebSearchURL(endpoint string, req NormalizedSearchRequest) (string, error) {
	parts := []string{req.Query}
	for _, d := range req.IncludeDomains {
		parts = append(parts, "site:"+d)
	}
	for _, d := range req.ExcludeDomains {
		parts = append(parts, "-site:"+d)
	}
	query, err := NormalizeSearchQuery(strings.Join(parts, " "))
	if err != nil {
		return "", &SearchMappingError{Message: "query with domain operators exceeds Brave Web Search limits"}
	}
	u, err := url.Parse(endpoint)
	if err != nil {
		return "", err
	}
	q := u.Query()
	q.Set("q", query)
	q.Set("count", strconv.Itoa(req.MaxResults))
	if req.Freshness != "" {
		q.Set("freshness", freshnessToBrave[req.Freshness])
	}
	u.RawQuery = q.Encode()
	return u.String(), nil
}

func BuildExaSearchBody(req NormalizedSearchRequest, nowMs int64) map[string]any {
	query := req.Query
	if req.Objective != "" {
		query = fmt.Sprintf("%s\n\nSearch objective: %s", req.Query, req.Objective)
	}
	body := map[string]any{
		"query":      query,
		"type":       "auto",
		"numResults": req.MaxResults,
		"contents":   map[string]any{"highlights": true},
	}
	if len(req.IncludeDomains) > 0 {
		body["includeDomains"] = req.IncludeDomains
	}
	if len(req.ExcludeDomains) > 0 {
		body["excludeDomains"] = req.ExcludeDomains
	}
	if req.Freshness != "" {
		body["startPublishedDate"] = ExaStartDate(req.Freshness, nowMs)
	}
	return body
}

type funcSearchAdapter struct {
	id           SearchProviderID
	family       ProviderFamily
	capabilities SearchCapabilities
	searchFn     func(ctx context.Context, req NormalizedSearchRequest) (AdapterSearchResponse, error)
}

func (a *funcSearchAdapter) ID() SearchProviderID             { return a.id }
func (a *funcSearchAdapter) Family() ProviderFamily           { return a.family }
func (a *funcSearchAdapter) Capabilities() SearchCapabilities { return a.capabilities }
func (a *funcSearchAdapter) Search(ctx context.Context, req NormalizedSearchRequest) (AdapterSearchResponse, error) {
	return a.searchFn(ctx, req)
}

func hasLane(lanes []SearchLane, lane SearchLane) bool {
	return slices.Contains(lanes, lane)
}

func CreateSearchAdapter(cfg ProviderConfig, apiKey string, deps SearchAdapterDeps, defaultRetryWaitMs int) (SearchAdapter, error) {
	switch SearchProviderID(cfg.ID) {
	case ProviderParallelSearch:
		return &funcSearchAdapter{
			id:           ProviderParallelSearch,
			family:       FamilyParallel,
			capabilities: SearchCapabilities{Lanes: []SearchLane{LaneGeneral}, Freshness: false, Domains: false, Objective: true},
			searchFn: func(ctx context.Context, req NormalizedSearchRequest) (AdapterSearchResponse, error) {
				body, _ := json.Marshal(BuildParallelSearchBody(req))
				payload, err := sendSearchJSON(ctx, ProviderParallelSearch, http.MethodPost, cfg.Endpoint, map[string]string{
					"Accept":       "application/json",
					"Content-Type": "application/json",
					"x-api-key":    apiKey,
				}, body, deps, defaultRetryWaitMs)
				if err != nil {
					return AdapterSearchResponse{}, err
				}
				return normalizeParallel(payload)
			},
		}, nil
	case ProviderBraveLLMContext:
		return &funcSearchAdapter{
			id:           ProviderBraveLLMContext,
			family:       FamilyBrave,
			capabilities: SearchCapabilities{Lanes: []SearchLane{LaneGeneral}, Freshness: true, Domains: false, Objective: false},
			searchFn: func(ctx context.Context, req NormalizedSearchRequest) (AdapterSearchResponse, error) {
				body, _ := json.Marshal(BuildBraveLLMContextBody(req))
				payload, err := sendSearchJSON(ctx, ProviderBraveLLMContext, http.MethodPost, cfg.Endpoint, map[string]string{
					"Accept":               "application/json",
					"Content-Type":         "application/json",
					"X-Subscription-Token": apiKey,
				}, body, deps, defaultRetryWaitMs)
				if err != nil {
					return AdapterSearchResponse{}, err
				}
				return normalizeBraveLLM(payload, req)
			},
		}, nil
	case ProviderBraveWebSearch:
		return &funcSearchAdapter{
			id:           ProviderBraveWebSearch,
			family:       FamilyBrave,
			capabilities: SearchCapabilities{Lanes: []SearchLane{LaneGeneral}, Freshness: true, Domains: true, Objective: false},
			searchFn: func(ctx context.Context, req NormalizedSearchRequest) (AdapterSearchResponse, error) {
				u, err := BuildBraveWebSearchURL(cfg.Endpoint, req)
				if err != nil {
					return AdapterSearchResponse{}, err
				}
				payload, err := sendSearchJSON(ctx, ProviderBraveWebSearch, http.MethodGet, u, map[string]string{
					"Accept":               "application/json",
					"X-Subscription-Token": apiKey,
				}, nil, deps, defaultRetryWaitMs)
				if err != nil {
					return AdapterSearchResponse{}, err
				}
				return normalizeBraveWeb(payload, req)
			},
		}, nil
	case ProviderExaSearch:
		return &funcSearchAdapter{
			id:           ProviderExaSearch,
			family:       FamilyExa,
			capabilities: SearchCapabilities{Lanes: []SearchLane{LaneDiscovery}, Freshness: true, Domains: true, Objective: true},
			searchFn: func(ctx context.Context, req NormalizedSearchRequest) (AdapterSearchResponse, error) {
				body, _ := json.Marshal(BuildExaSearchBody(req, deps.Now()))
				payload, err := sendSearchJSON(ctx, ProviderExaSearch, http.MethodPost, cfg.Endpoint, map[string]string{
					"Accept":       "application/json",
					"Content-Type": "application/json",
					"x-api-key":    apiKey,
				}, body, deps, defaultRetryWaitMs)
				if err != nil {
					return AdapterSearchResponse{}, err
				}
				return normalizeExa(payload)
			},
		}, nil
	default:
		return nil, fmt.Errorf("provider %s is not a search provider", cfg.ID)
	}
}

func isSearchMappingError(err error) bool {
	var target *SearchMappingError
	return errors.As(err, &target)
}
