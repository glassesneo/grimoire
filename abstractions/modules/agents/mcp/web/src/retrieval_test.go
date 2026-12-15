package main

import (
	"context"
	"encoding/json"
	"errors"
	"io"
	"math"
	"net/http"
	"reflect"
	"strings"
	"sync"
	"testing"
	"time"
)

var testEndpoints = map[string]string{
	string(ProviderParallelSearch):  "https://parallel.example/search",
	string(ProviderBraveLLMContext): "https://brave.example/context",
	string(ProviderBraveWebSearch):  "https://brave.example/web",
	string(ProviderExaSearch):       "https://exa.example/search",
	string(ProviderParallelExtract): "https://parallel.example/extract",
	string(ProviderExaContents):     "https://exa.example/contents",
}

func testConfig(apiKeyFile *string) RuntimeConfig {
	providers := make([]ProviderConfig, 0, len(allProviderIDs))
	for _, id := range allProviderIDs {
		var keyCopy *string
		if apiKeyFile != nil {
			s := *apiKeyFile
			keyCopy = &s
		}
		providers = append(providers, ProviderConfig{
			ID:         id,
			Kind:       id,
			Endpoint:   testEndpoints[id],
			APIKeyFile: keyCopy,
		})
	}
	return RuntimeConfig{
		SchemaVersion: ConfigSchemaVersion,
		Providers:     providers,
		Routing: RoutingConfig{
			GeneralFamilies: GeneralFamilyWeights{Parallel: 5, Brave: 1},
			BraveProviders:  BraveProviderWeights{BraveLLMContext: 2, BraveWebSearch: 1},
		},
		DeadlinesMs: DeadlinesMs{Search: 30000, Fetch: 60000},
		Retry:       RetryConfig{MaxRetries: 1, DefaultWaitMs: 1000},
	}
}

func strPtr(s string) *string { return &s }

func jsonResponse(status int, body any, headers map[string]string) *http.Response {
	b, _ := json.Marshal(body)
	h := http.Header{"Content-Type": []string{"application/json"}}
	for k, v := range headers {
		h.Set(k, v)
	}
	return &http.Response{
		StatusCode: status,
		Header:     h,
		Body:       io.NopCloser(strings.NewReader(string(b))),
	}
}

func emptyResponse(status int, headers map[string]string) *http.Response {
	h := http.Header{}
	for k, v := range headers {
		h.Set(k, v)
	}
	return &http.Response{
		StatusCode: status,
		Header:     h,
		Body:       io.NopCloser(strings.NewReader("")),
	}
}

func stubAdapter(id SearchProviderID, family ProviderFamily) SearchAdapter {
	return &funcSearchAdapter{
		id:           id,
		family:       family,
		capabilities: SearchCapabilities{Lanes: []SearchLane{LaneGeneral}},
		searchFn: func(context.Context, NormalizedSearchRequest) (AdapterSearchResponse, error) {
			return AdapterSearchResponse{}, errors.New("unused")
		},
	}
}

var baseRequest = NormalizedSearchRequest{
	Query:      "web retrieval",
	Intent:     IntentAuto,
	MaxResults: 10,
}

func TestGeneralRoutingWeights(t *testing.T) {
	choices := []SearchAdapter{
		stubAdapter(ProviderParallelSearch, FamilyParallel),
		stubAdapter(ProviderBraveLLMContext, FamilyBrave),
		stubAdapter(ProviderBraveWebSearch, FamilyBrave),
	}
	draws := func(vals ...float64) func() float64 {
		idx := 0
		return func() float64 {
			v := vals[idx]
			idx++
			return v
		}
	}
	cfg := testConfig(strPtr("/key"))
	eps := math.Nextafter(1.0, 2.0) - 1.0

	got, err := SelectSearchAdapter(choices, LaneGeneral, cfg, draws(5.0/6.0-eps))
	if err != nil || got.ID() != ProviderParallelSearch {
		t.Fatalf("expected parallel-search, got %v (err=%v)", got, err)
	}
	got, err = SelectSearchAdapter(choices, LaneGeneral, cfg, draws(5.0/6.0, 2.0/3.0-eps))
	if err != nil || got.ID() != ProviderBraveLLMContext {
		t.Fatalf("expected brave-llm-context, got %v (err=%v)", got, err)
	}
	got, err = SelectSearchAdapter(choices, LaneGeneral, cfg, draws(5.0/6.0, 2.0/3.0))
	if err != nil || got.ID() != ProviderBraveWebSearch {
		t.Fatalf("expected brave-web-search, got %v (err=%v)", got, err)
	}
}

func TestSuccessfulEmptySearchDoesNotFallback(t *testing.T) {
	var seen []string
	router := NewSearchRouter(SearchRouterDeps{
		HTTPDo: func(_ context.Context, req *http.Request) (*http.Response, error) {
			seen = append(seen, req.URL.String())
			return jsonResponse(200, map[string]any{"results": []any{}}, nil), nil
		},
		ReadTextFile: func(context.Context, string) (string, error) { return "synthetic-key", nil },
		Sleep:        func(context.Context, int) error { return nil },
		Now:          func() int64 { return 0 },
		RNG:          func() float64 { return 0 },
		RequestID:    func() string { return "req" },
	})
	res, err := router.Search(context.Background(), testConfig(strPtr("/key")), baseRequest)
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if res.Provider != ProviderParallelSearch || len(res.Results) != 0 || res.Fallback {
		t.Fatalf("unexpected result: %+v", res)
	}
	if !reflect.DeepEqual(seen, []string{testEndpoints[string(ProviderParallelSearch)]}) {
		t.Fatalf("unexpected endpoints: %v", seen)
	}
}

func TestFetchUsesParallelForRelevantAndExaForFull(t *testing.T) {
	var seen []string
	deps := FetchRouterDeps{
		HTTPDo: func(_ context.Context, req *http.Request) (*http.Response, error) {
			seen = append(seen, req.URL.String())
			return jsonResponse(200, map[string]any{"results": []any{}}, nil), nil
		},
		Now:          func() int64 { return 0 },
		ReadTextFile: func(context.Context, string) (string, error) { return "synthetic-key", nil },
		Sleep:        func(context.Context, int) error { return nil },
	}
	cfg := testConfig(strPtr("/key"))
	if _, err := RouteWebFetch(context.Background(), NormalizedFetchRequest{
		URLs: []string{"https://example.com"}, Mode: FetchModeRelevant, MaxCharsTotal: 24000,
	}, cfg, deps); err != nil {
		t.Fatalf("relevant fetch failed: %v", err)
	}
	if _, err := RouteWebFetch(context.Background(), NormalizedFetchRequest{
		URLs: []string{"https://example.com"}, Mode: FetchModeFull, MaxCharsTotal: 24000,
	}, cfg, deps); err != nil {
		t.Fatalf("full fetch failed: %v", err)
	}
	want := []string{testEndpoints[string(ProviderParallelExtract)], testEndpoints[string(ProviderExaContents)]}
	if !reflect.DeepEqual(seen, want) {
		t.Fatalf("got %v, want %v", seen, want)
	}
}

func TestExaMonthAndYearWindowsDoNotOverflow(t *testing.T) {
	reqMonth := baseRequest
	reqMonth.Freshness = FreshnessMonth
	month := BuildExaSearchBody(reqMonth, time.Date(2026, 3, 31, 0, 0, 0, 0, time.UTC).UnixMilli())

	reqYear := baseRequest
	reqYear.Freshness = FreshnessYear
	year := BuildExaSearchBody(reqYear, time.Date(2024, 2, 29, 0, 0, 0, 0, time.UTC).UnixMilli())

	reqDay := baseRequest
	reqDay.Freshness = FreshnessDay
	day := BuildExaSearchBody(reqDay, time.Date(2026, 3, 31, 0, 0, 0, 0, time.UTC).UnixMilli())

	if month["startPublishedDate"] != "2026-02-28T00:00:00.000Z" {
		t.Fatalf("month=%v", month["startPublishedDate"])
	}
	if year["startPublishedDate"] != "2023-02-28T00:00:00.000Z" {
		t.Fatalf("year=%v", year["startPublishedDate"])
	}
	if day["startPublishedDate"] != "2026-03-30T00:00:00.000Z" {
		t.Fatalf("day=%v", day["startPublishedDate"])
	}
}

type blockingReadCloser struct {
	started func()
	unblock <-chan struct{}
}

func (b *blockingReadCloser) Read([]byte) (int, error) {
	b.started()
	<-b.unblock
	return 0, errors.New("late dependency failure")
}

func (b *blockingReadCloser) Close() error { return nil }

func TestSearchSettlesOnCancelAndDeadlineWithoutFallback(t *testing.T) {
	for _, phase := range []string{"credential", "fetch", "body", "retry"} {
		for _, stop := range []string{"cancel", "deadline"} {
			t.Run(phase+"_"+stop, func(t *testing.T) {
				cfg := testConfig(strPtr("/key"))
				if stop == "deadline" {
					cfg.DeadlinesMs.Search = 30
				} else {
					cfg.DeadlinesMs.Search = 1000
				}
				ctx, cancel := context.WithCancel(context.Background())
				defer cancel()

				entered := make(chan struct{})
				var once sync.Once
				markEntered := func() { once.Do(func() { close(entered) }) }
				unblock := make(chan struct{})
				defer close(unblock)

				var seenMu sync.Mutex
				var seen []string

				router := NewSearchRouter(SearchRouterDeps{
					ReadTextFile: func(_ context.Context, _ string) (string, error) {
						if phase == "credential" {
							markEntered()
							<-unblock
							return "", errors.New("late dependency failure")
						}
						return "synthetic-key", nil
					},
					HTTPDo: func(_ context.Context, req *http.Request) (*http.Response, error) {
						seenMu.Lock()
						seen = append(seen, req.URL.String())
						seenMu.Unlock()
						if phase == "fetch" {
							markEntered()
							<-unblock
							return nil, errors.New("late dependency failure")
						}
						if phase == "body" {
							return &http.Response{
								StatusCode: 200,
								Header:     http.Header{},
								Body:       &blockingReadCloser{started: markEntered, unblock: unblock},
							}, nil
						}
						return emptyResponse(503, map[string]string{"Retry-After": "0"}), nil
					},
					Sleep: func(_ context.Context, _ int) error {
						markEntered()
						<-unblock
						return errors.New("late dependency failure")
					},
					Now:       func() int64 { return 0 },
					RNG:       func() float64 { return 0 },
					RequestID: func() string { return "req" },
				})

				errCh := make(chan error, 1)
				go func() {
					_, err := router.Search(ctx, cfg, baseRequest)
					errCh <- err
				}()

				select {
				case <-entered:
				case <-time.After(time.Second):
					t.Fatal("never entered blocked phase")
				}
				if stop == "cancel" {
					cancel()
				}
				select {
				case err := <-errCh:
					if err == nil {
						t.Fatal("expected error")
					}
					msg := strings.ToLower(err.Error())
					if stop == "cancel" && !strings.Contains(msg, "aborted") {
						t.Fatalf("expected aborted error, got: %v", err)
					}
					if stop == "deadline" && !strings.Contains(msg, "deadline") && !strings.Contains(msg, "timeout") {
						t.Fatalf("expected deadline/timeout error, got: %v", err)
					}
				case <-time.After(2 * time.Second):
					t.Fatal("search did not settle")
				}
				seenMu.Lock()
				n := len(seen)
				seenMu.Unlock()
				if n > 1 {
					t.Fatalf("expected no fallback, got %d requests", n)
				}
			})
		}
	}
}

func TestSearchRetriesOnceBeforeFallback(t *testing.T) {
	var seen []string
	var waits []int
	router := NewSearchRouter(SearchRouterDeps{
		HTTPDo: func(_ context.Context, req *http.Request) (*http.Response, error) {
			u := req.URL.String()
			seen = append(seen, u)
			if u == testEndpoints[string(ProviderParallelSearch)] {
				return emptyResponse(503, map[string]string{"Retry-After": "0.002"}), nil
			}
			return jsonResponse(200, map[string]any{"grounding": map[string]any{"generic": []any{}}}, nil), nil
		},
		ReadTextFile: func(context.Context, string) (string, error) { return "synthetic-key", nil },
		Sleep: func(_ context.Context, ms int) error {
			waits = append(waits, ms)
			return nil
		},
		Now:       func() int64 { return 0 },
		RNG:       func() float64 { return 0 },
		RequestID: func() string { return "req" },
	})
	res, err := router.Search(context.Background(), testConfig(strPtr("/key")), baseRequest)
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if !res.Fallback || res.Provider != ProviderBraveLLMContext {
		t.Fatalf("unexpected result: %+v", res)
	}
	wantSeen := []string{
		testEndpoints[string(ProviderParallelSearch)],
		testEndpoints[string(ProviderParallelSearch)],
		testEndpoints[string(ProviderBraveLLMContext)],
	}
	if !reflect.DeepEqual(seen, wantSeen) {
		t.Fatalf("seen=%v, want=%v", seen, wantSeen)
	}
	if !reflect.DeepEqual(waits, []int{2}) {
		t.Fatalf("waits=%v, want=[2]", waits)
	}
}

func TestSearchEligibilityHonorsRestrictions(t *testing.T) {
	var seen []string
	cfg := testConfig(strPtr("/key"))
	for i := range cfg.Providers {
		if cfg.Providers[i].ID == string(ProviderParallelSearch) {
			cfg.Providers[i].APIKeyFile = nil
		}
	}
	router := NewSearchRouter(SearchRouterDeps{
		HTTPDo: func(_ context.Context, req *http.Request) (*http.Response, error) {
			base := strings.Split(req.URL.String(), "?")[0]
			seen = append(seen, base)
			return jsonResponse(200, map[string]any{
				"results":   []any{},
				"grounding": map[string]any{"generic": []any{}},
				"web":       map[string]any{"results": []any{}},
			}, nil), nil
		},
		ReadTextFile: func(context.Context, string) (string, error) { return "synthetic-key", nil },
		Sleep:        func(context.Context, int) error { return nil },
		Now:          func() int64 { return 0 },
		RNG:          func() float64 { return 0 },
		RequestID:    func() string { return "req" },
	})
	if _, err := router.Search(context.Background(), cfg, baseRequest); err != nil {
		t.Fatalf("general search failed: %v", err)
	}
	withDomains := baseRequest
	withDomains.IncludeDomains = []string{"example.test"}
	if _, err := router.Search(context.Background(), cfg, withDomains); err != nil {
		t.Fatalf("domain search failed: %v", err)
	}
	discovery := baseRequest
	discovery.Intent = IntentDiscovery
	if _, err := router.Search(context.Background(), cfg, discovery); err != nil {
		t.Fatalf("discovery search failed: %v", err)
	}
	want := []string{
		testEndpoints[string(ProviderBraveLLMContext)],
		testEndpoints[string(ProviderBraveWebSearch)],
		testEndpoints[string(ProviderExaSearch)],
	}
	if !reflect.DeepEqual(seen, want) {
		t.Fatalf("seen=%v, want=%v", seen, want)
	}
}

func TestFetchRetainsOrderDuplicatesAndUTF16Budget(t *testing.T) {
	urls := []string{
		"https://example.test/a",
		"https://example.test/b",
		"https://example.test/a",
		"https://example.test/missing",
	}
	res, err := RouteWebFetch(context.Background(), NormalizedFetchRequest{
		URLs:          urls,
		Mode:          FetchModeFull,
		MaxCharsTotal: 7,
	}, testConfig(strPtr("/key")), FetchRouterDeps{
		HTTPDo: func(_ context.Context, _ *http.Request) (*http.Response, error) {
			return jsonResponse(200, map[string]any{
				"results": []any{
					map[string]any{"url": urls[1], "text": "abcd"},
					map[string]any{"url": urls[0], "text": "😀xy"},
				},
			}, nil), nil
		},
		ReadTextFile: func(context.Context, string) (string, error) { return "synthetic-key", nil },
		Sleep:        func(context.Context, int) error { return nil },
		Now:          func() int64 { return 0 },
	})
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	gotURLs := make([]string, len(res.Items))
	for i, item := range res.Items {
		gotURLs[i] = item.URL
	}
	if !reflect.DeepEqual(gotURLs, urls) {
		t.Fatalf("urls=%v, want=%v", gotURLs, urls)
	}
	if res.Items[0].Content == nil || *res.Items[0].Content != "😀xy" {
		t.Fatalf("item[0]=%+v", res.Items[0])
	}
	if res.Items[1].Content == nil || *res.Items[1].Content != "abc" || !res.Items[1].Truncated {
		t.Fatalf("item[1]=%+v", res.Items[1])
	}
	if res.Items[2].Content != nil || !res.Items[2].Truncated {
		t.Fatalf("item[2]=%+v", res.Items[2])
	}
	if res.Items[3].Error == nil || res.Items[3].Error.Category != "not-found" {
		t.Fatalf("item[3]=%+v", res.Items[3])
	}
}

func TestFetchFailureNeverSwitchesModes(t *testing.T) {
	var seen []string
	cfg := testConfig(strPtr("/key"))
	for _, mode := range []FetchMode{FetchModeFull, FetchModeRelevant} {
		_, err := RouteWebFetch(context.Background(), NormalizedFetchRequest{
			URLs:          []string{"https://example.test"},
			Mode:          mode,
			MaxCharsTotal: 100,
		}, cfg, FetchRouterDeps{
			HTTPDo: func(_ context.Context, req *http.Request) (*http.Response, error) {
				seen = append(seen, req.URL.String())
				return emptyResponse(403, nil), nil
			},
			ReadTextFile: func(context.Context, string) (string, error) { return "synthetic-key", nil },
			Sleep:        func(context.Context, int) error { return nil },
			Now:          func() int64 { return 0 },
		})
		if err == nil {
			t.Fatalf("expected error for mode %s", mode)
		}
	}
	want := []string{testEndpoints[string(ProviderExaContents)], testEndpoints[string(ProviderParallelExtract)]}
	if !reflect.DeepEqual(seen, want) {
		t.Fatalf("seen=%v, want=%v", seen, want)
	}
}

func TestPreCancelledSearchPerformsNoProviderRequest(t *testing.T) {
	calls := 0
	router := NewSearchRouter(SearchRouterDeps{
		HTTPDo: func(context.Context, *http.Request) (*http.Response, error) {
			calls++
			return nil, errors.New("unused")
		},
		ReadTextFile: func(context.Context, string) (string, error) {
			return "", errors.New("late read failure")
		},
		Sleep:     func(context.Context, int) error { return nil },
		Now:       func() int64 { return 0 },
		RNG:       func() float64 { return 0 },
		RequestID: func() string { return "req" },
	})
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	_, err := router.Search(ctx, testConfig(strPtr("/key")), baseRequest)
	if err == nil || !strings.Contains(err.Error(), "aborted") {
		t.Fatalf("expected aborted error, got %v", err)
	}
	if calls != 0 {
		t.Fatalf("expected 0 provider calls, got %d", calls)
	}
}
