package main

import (
	"bytes"
	"context"
	"encoding/json"
	"net/http"
	"strings"
)

type FetchAdapterDeps struct {
	HTTPDo HTTPDoFunc
	Now    func() int64
}

type FetchAdapterConfig struct {
	Endpoint string
	APIKey   string
}

type FetchAdapter interface {
	ID() FetchProviderID
	Fetch(ctx context.Context, req NormalizedFetchRequest) (AdapterFetchResponse, error)
}

type FetchHTTPError struct {
	ProviderError
	RetryWaitMs int
}

func (e *FetchHTTPError) Unwrap() error {
	return &e.ProviderError
}

func optionalSafeFetchText(v any) (string, bool) {
	s, ok := v.(string)
	if !ok || ContainsUnsafeControls(s) {
		return "", false
	}
	norm := strings.TrimSpace(NormalizeLineEndings(s))
	if norm == "" {
		return "", false
	}
	return norm, true
}

func optionalStringArray(v any) []string {
	arr, ok := v.([]any)
	if !ok {
		return nil
	}
	var out []string
	for _, item := range arr {
		if s, ok := optionalSafeFetchText(item); ok {
			out = append(out, s)
		}
	}
	if len(out) == 0 {
		return nil
	}
	return out
}

func optionalHTTPStatus(v any) (int, bool) {
	n, ok := asInt(v)
	if !ok || n < 100 || n > 599 {
		return 0, false
	}
	return n, true
}

func parseFetchItemError(v any) *FetchItemError {
	if v == nil {
		return nil
	}
	var rec map[string]any
	if s, ok := v.(string); ok {
		rec = map[string]any{"message": s}
	} else if m, ok := asMap(v); ok {
		rec = m
	} else {
		return &FetchItemError{Category: "provider", Message: "Provider reported a URL failure"}
	}
	rawStatus := rec["status"]
	if rawStatus == nil {
		rawStatus = rec["statusCode"]
	}
	status, hasStatus := optionalHTTPStatus(rawStatus)
	if !hasStatus {
		return &FetchItemError{Category: "provider", Message: "Provider reported a URL failure"}
	}
	cat := "http"
	msg := "Provider reported a URL failure"
	if status == 404 {
		cat = "not-found"
		msg = "Provider reported URL not found"
	}
	return &FetchItemError{
		Category: cat,
		Status:   &status,
		Message:  msg,
	}
}

func allowlistedMetadata(raw map[string]any, fields []string) map[string]any {
	meta := map[string]any{}
	for _, f := range fields {
		v, exists := raw[f]
		if !exists || v == nil {
			continue
		}
		if num, ok := isFiniteNumber(v); ok {
			meta[f] = num
		} else if b, ok := v.(bool); ok {
			meta[f] = b
		} else if s, ok := optionalSafeFetchText(v); ok {
			meta[f] = s
		}
	}
	if len(meta) == 0 {
		return nil
	}
	return meta
}

func extractResponseMetadata(root map[string]any, resp *AdapterFetchResponse) {
	for _, k := range []string{"request_id", "requestId", "extract_id", "extractId"} {
		if s, ok := optionalSafeFetchText(root[k]); ok {
			resp.ProviderRequestID = s
			break
		}
	}
	for _, k := range []string{"session_id", "sessionId"} {
		if s, ok := optionalSafeFetchText(root[k]); ok {
			resp.ProviderSessionID = s
			break
		}
	}
	if arr, ok := root["warnings"].([]any); ok {
		resp.Warnings = arr
	}
	if u, exists := root["usage"]; exists && u != nil {
		if arr, ok := u.([]any); ok {
			resp.Usage = arr
		} else {
			resp.Usage = []any{u}
		}
	}
}

type normalizedFetchEntry struct {
	title            string
	excerpts         []string
	content          *string
	providerMetadata map[string]any
	err              *FetchItemError
}

func projectFetchByInput(req NormalizedFetchRequest, provider FetchProviderID, entries map[string]normalizedFetchEntry) []FetchItem {
	items := make([]FetchItem, len(req.URLs))
	for i, u := range req.URLs {
		entry, ok := entries[u]
		if !ok {
			items[i] = FetchItem{
				InputIndex: i,
				URL:        u,
				Source:     FetchSource{Provider: provider},
				Error: &FetchItemError{
					Category: "not-found",
					Message:  "Provider returned no result for this URL",
				},
			}
			continue
		}
		items[i] = FetchItem{
			InputIndex:       i,
			URL:              u,
			Title:            entry.title,
			Excerpts:         entry.excerpts,
			Content:          entry.content,
			Source:           FetchSource{Provider: provider},
			ProviderMetadata: entry.providerMetadata,
			Error:            entry.err,
		}
	}
	return items
}

func addReportedFetchErrors(root map[string]any, entries map[string]normalizedFetchEntry) {
	errs, ok := root["errors"].([]any)
	if !ok {
		return
	}
	for _, v := range errs {
		raw, ok := asMap(v)
		if !ok {
			continue
		}
		u, ok := raw["url"].(string)
		if !ok || !IsSafeHttpURL(u) {
			continue
		}
		target := raw["error"]
		if target == nil {
			target = raw
		}
		fe := parseFetchItemError(target)
		if fe == nil {
			fe = &FetchItemError{Category: "provider", Message: "Provider reported a URL failure"}
		}
		entries[u] = normalizedFetchEntry{err: fe}
	}
}

func BuildParallelExtractBody(req NormalizedFetchRequest) map[string]any {
	body := map[string]any{
		"urls":            req.URLs,
		"max_chars_total": req.MaxCharsTotal,
	}
	if req.Objective != "" {
		body["objective"] = req.Objective
	}
	return body
}

func NormalizeParallelExtractResponse(payload any, req NormalizedFetchRequest) (AdapterFetchResponse, error) {
	const provider = ProviderParallelExtract
	root, ok := asMap(payload)
	if !ok {
		return AdapterFetchResponse{}, &ProviderError{Provider: string(provider), Category: "invalid-response", Retryable: false}
	}
	rawResults, ok := root["results"].([]any)
	if !ok {
		return AdapterFetchResponse{}, &ProviderError{Provider: string(provider), Category: "invalid-response", Retryable: false}
	}
	entries := map[string]normalizedFetchEntry{}
	for _, v := range rawResults {
		raw, ok := asMap(v)
		if !ok {
			continue
		}
		u, ok := raw["url"].(string)
		if !ok || !IsSafeHttpURL(u) {
			continue
		}
		if fe := parseFetchItemError(raw["error"]); fe != nil {
			entries[u] = normalizedFetchEntry{err: fe}
			continue
		}
		title, _ := optionalSafeFetchText(raw["title"])
		entries[u] = normalizedFetchEntry{
			title:            title,
			excerpts:         optionalStringArray(raw["excerpts"]),
			providerMetadata: allowlistedMetadata(raw, []string{"id", "result_id"}),
		}
	}
	addReportedFetchErrors(root, entries)
	resp := AdapterFetchResponse{
		Items: projectFetchByInput(req, provider, entries),
	}
	extractResponseMetadata(root, &resp)
	return resp, nil
}

func BuildExaContentsBody(req NormalizedFetchRequest) map[string]any {
	return map[string]any{
		"urls": req.URLs,
		"text": true,
	}
}

func NormalizeExaContentsResponse(payload any, req NormalizedFetchRequest) (AdapterFetchResponse, error) {
	const provider = ProviderExaContents
	root, ok := asMap(payload)
	if !ok {
		return AdapterFetchResponse{}, &ProviderError{Provider: string(provider), Category: "invalid-response", Retryable: false}
	}
	rawResults, ok := root["results"].([]any)
	if !ok {
		return AdapterFetchResponse{}, &ProviderError{Provider: string(provider), Category: "invalid-response", Retryable: false}
	}
	entries := map[string]normalizedFetchEntry{}
	for _, v := range rawResults {
		raw, ok := asMap(v)
		if !ok {
			continue
		}
		u, ok := raw["url"].(string)
		if !ok || !IsSafeHttpURL(u) {
			continue
		}
		if fe := parseFetchItemError(raw["error"]); fe != nil {
			entries[u] = normalizedFetchEntry{err: fe}
			continue
		}
		content, hasContent := optionalSafeFetchText(raw["text"])
		if !hasContent {
			entries[u] = normalizedFetchEntry{
				err: &FetchItemError{
					Category: "invalid-response",
					Message:  "Provider returned no text for this URL",
				},
			}
			continue
		}
		title, _ := optionalSafeFetchText(raw["title"])
		c := content
		entries[u] = normalizedFetchEntry{
			title:            title,
			content:          &c,
			providerMetadata: allowlistedMetadata(raw, []string{"id", "author", "publishedDate", "image", "favicon"}),
		}
	}
	addReportedFetchErrors(root, entries)
	resp := AdapterFetchResponse{
		Items: projectFetchByInput(req, provider, entries),
	}
	extractResponseMetadata(root, &resp)
	if req.Objective != "" {
		resp.UnsupportedHints = []string{"objective"}
	}
	return resp, nil
}

type httpFetchAdapter struct {
	id        FetchProviderID
	cfg       FetchAdapterConfig
	deps      FetchAdapterDeps
	buildBody func(req NormalizedFetchRequest) map[string]any
	normalize func(payload any, req NormalizedFetchRequest) (AdapterFetchResponse, error)
}

func (a *httpFetchAdapter) ID() FetchProviderID { return a.id }

func (a *httpFetchAdapter) Fetch(ctx context.Context, req NormalizedFetchRequest) (AdapterFetchResponse, error) {
	bodyBytes, _ := json.Marshal(a.buildBody(req))
	httpReq, err := http.NewRequestWithContext(ctx, http.MethodPost, a.cfg.Endpoint, bytes.NewReader(bodyBytes))
	if err != nil {
		return AdapterFetchResponse{}, &ProviderError{Provider: string(a.id), Category: "network", Retryable: false}
	}
	httpReq.Header.Set("Accept", "application/json")
	httpReq.Header.Set("Content-Type", "application/json")
	httpReq.Header.Set("x-api-key", a.cfg.APIKey)

	resp, err := doHTTPWithContext(ctx, a.deps.HTTPDo, httpReq)
	if err != nil {
		if ctx.Err() != nil {
			return AdapterFetchResponse{}, ctx.Err()
		}
		return AdapterFetchResponse{}, &ProviderError{Provider: string(a.id), Category: "network", Retryable: false}
	}
	if resp.StatusCode < 200 || resp.StatusCode >= 300 {
		_ = resp.Body.Close()
		category := "http"
		if resp.StatusCode == 401 || resp.StatusCode == 403 {
			category = "credential-remote-auth"
		} else if resp.StatusCode == 429 {
			category = "rate-limit"
		}
		retryable := resp.StatusCode == 429 || resp.StatusCode == 502 || resp.StatusCode == 503 || resp.StatusCode == 504
		return AdapterFetchResponse{}, &FetchHTTPError{
			ProviderError: ProviderError{
				Provider:  string(a.id),
				Category:  category,
				Retryable: retryable,
				Status:    resp.StatusCode,
			},
			RetryWaitMs: ParseRetryWaitMs(resp.Header, -1, a.deps.Now()),
		}
	}
	data, err := readAllWithContext(ctx, resp.Body)
	if err != nil {
		if ctx.Err() != nil {
			return AdapterFetchResponse{}, ctx.Err()
		}
		return AdapterFetchResponse{}, &ProviderError{Provider: string(a.id), Category: "invalid-response", Retryable: false}
	}
	payload, err := decodeJSONUseNumber(data)
	if err != nil {
		if ctx.Err() != nil {
			return AdapterFetchResponse{}, ctx.Err()
		}
		return AdapterFetchResponse{}, &ProviderError{Provider: string(a.id), Category: "invalid-response", Retryable: false}
	}
	return a.normalize(payload, req)
}

func CreateParallelExtractAdapter(cfg FetchAdapterConfig, deps FetchAdapterDeps) FetchAdapter {
	return &httpFetchAdapter{
		id:        ProviderParallelExtract,
		cfg:       cfg,
		deps:      deps,
		buildBody: BuildParallelExtractBody,
		normalize: NormalizeParallelExtractResponse,
	}
}

func CreateExaContentsAdapter(cfg FetchAdapterConfig, deps FetchAdapterDeps) FetchAdapter {
	return &httpFetchAdapter{
		id:        ProviderExaContents,
		cfg:       cfg,
		deps:      deps,
		buildBody: BuildExaContentsBody,
		normalize: NormalizeExaContentsResponse,
	}
}
