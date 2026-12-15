package main

import (
	"context"
	crand "crypto/rand"
	"errors"
	"fmt"
	"math"
	mathrand "math/rand/v2"
	"net/http"
	"os"
	"slices"
	"strings"
	"sync"
	"time"
)

const credentialReadConcurrency = 4

type ReadTextFileFunc func(ctx context.Context, path string) (string, error)
type SleepFunc func(ctx context.Context, ms int) error

type SearchRouterDeps struct {
	HTTPDo       HTTPDoFunc
	ReadTextFile ReadTextFileFunc
	Sleep        SleepFunc
	Now          func() int64
	RNG          func() float64
	RequestID    func() string
}

func randomUUID() string {
	var b [16]byte
	_, _ = crand.Read(b[:])
	b[6] = (b[6] & 0x0f) | 0x40
	b[8] = (b[8] & 0x3f) | 0x80
	return fmt.Sprintf("%08x-%04x-%04x-%04x-%012x", b[0:4], b[4:6], b[6:8], b[8:10], b[10:16])
}

func DefaultSearchRouterDeps() SearchRouterDeps {
	client := &http.Client{}
	return SearchRouterDeps{
		HTTPDo: func(ctx context.Context, req *http.Request) (*http.Response, error) {
			return client.Do(req.WithContext(ctx))
		},
		ReadTextFile: func(ctx context.Context, path string) (string, error) {
			if err := ctx.Err(); err != nil {
				return "", err
			}
			b, err := os.ReadFile(path)
			if err != nil {
				return "", err
			}
			return string(b), nil
		},
		Sleep:     DefaultSleep,
		Now:       func() int64 { return time.Now().UnixMilli() },
		RNG:       mathrand.Float64,
		RequestID: randomUUID,
	}
}

type SearchRoutingError struct {
	Message                string
	EligibilityDiagnostics []SearchEligibilityDiagnostic
	Attempts               []SearchAttempt
}

func (e *SearchRoutingError) Error() string {
	return e.Message
}

type weightedOption[T any] struct {
	value  T
	weight int
}

var maxSampleExclusive = math.Nextafter(1.0, 0.0)

func weightedChoice[T any](choices []weightedOption[T], rng func() float64) (T, error) {
	var zero T
	if len(choices) == 0 {
		return zero, errors.New("no weighted choices")
	}
	if len(choices) == 1 {
		return choices[0].value, nil
	}
	total := 0
	for _, c := range choices {
		total += c.weight
	}
	r := rng()
	if r < 0 {
		r = 0
	}
	if r > maxSampleExclusive {
		r = maxSampleExclusive
	}
	sample := r * float64(total)
	cumulative := 0.0
	for _, c := range choices {
		cumulative += float64(c.weight)
		if sample < cumulative {
			return c.value, nil
		}
	}
	return choices[len(choices)-1].value, nil
}

func SelectSearchAdapter(eligible []SearchAdapter, lane SearchLane, cfg RuntimeConfig, rng func() float64) (SearchAdapter, error) {
	if lane == LaneDiscovery {
		for _, a := range eligible {
			if a.ID() == ProviderExaSearch {
				return a, nil
			}
		}
		return nil, errors.New("web_search has no eligible discovery provider")
	}
	var parallel SearchAdapter
	var brave []SearchAdapter
	for _, a := range eligible {
		if a.ID() == ProviderParallelSearch {
			parallel = a
		} else if a.Family() == FamilyBrave {
			brave = append(brave, a)
		}
	}
	var families []weightedOption[ProviderFamily]
	if parallel != nil {
		families = append(families, weightedOption[ProviderFamily]{
			value:  FamilyParallel,
			weight: cfg.Routing.GeneralFamilies.Parallel,
		})
	}
	if len(brave) > 0 {
		families = append(families, weightedOption[ProviderFamily]{
			value:  FamilyBrave,
			weight: cfg.Routing.GeneralFamilies.Brave,
		})
	}
	family, err := weightedChoice(families, rng)
	if err != nil {
		return nil, err
	}
	if family == FamilyParallel {
		return parallel, nil
	}
	braveChoices := make([]weightedOption[SearchAdapter], 0, len(brave))
	for _, a := range brave {
		w := cfg.Routing.BraveProviders.BraveWebSearch
		if a.ID() == ProviderBraveLLMContext {
			w = cfg.Routing.BraveProviders.BraveLLMContext
		}
		braveChoices = append(braveChoices, weightedOption[SearchAdapter]{value: a, weight: w})
	}
	return weightedChoice(braveChoices, rng)
}

func capabilityDiagnostics(a SearchAdapter, req NormalizedSearchRequest, lane SearchLane) []SearchEligibilityDiagnostic {
	var diags []SearchEligibilityDiagnostic
	caps := a.Capabilities()
	if !hasLane(caps.Lanes, lane) {
		diags = append(diags, SearchEligibilityDiagnostic{
			Provider: a.ID(),
			Category: "capability",
			Reason:   "lane",
		})
	}
	if (len(req.IncludeDomains) > 0 || len(req.ExcludeDomains) > 0) && !caps.Domains {
		diags = append(diags, SearchEligibilityDiagnostic{
			Provider: a.ID(),
			Category: "capability",
			Reason:   "domains",
		})
	}
	return diags
}

func readFileWithContext(ctx context.Context, fn ReadTextFileFunc, path string) (string, error) {
	if err := ctx.Err(); err != nil {
		return "", err
	}
	type result struct {
		text string
		err  error
	}
	ch := make(chan result, 1)
	go func() {
		text, err := fn(ctx, path)
		ch <- result{text: text, err: err}
	}()
	select {
	case <-ctx.Done():
		return "", ctx.Err()
	case res := <-ch:
		return res.text, res.err
	}
}

func sleepWithContext(ctx context.Context, fn SleepFunc, ms int) error {
	if err := ctx.Err(); err != nil {
		return err
	}
	ch := make(chan error, 1)
	go func() {
		ch <- fn(ctx, ms)
	}()
	select {
	case <-ctx.Done():
		return ctx.Err()
	case err := <-ch:
		return err
	}
}

func loadEligibleSearchAdapters(ctx context.Context, cfg RuntimeConfig, deps SearchRouterDeps) ([]SearchAdapter, []SearchEligibilityDiagnostic, error) {
	if err := ctx.Err(); err != nil {
		return nil, nil, err
	}
	searchIDs := map[string]bool{
		string(ProviderParallelSearch):  true,
		string(ProviderBraveLLMContext): true,
		string(ProviderBraveWebSearch):  true,
		string(ProviderExaSearch):       true,
	}
	var providers []ProviderConfig
	for _, p := range cfg.Providers {
		if searchIDs[p.ID] {
			providers = append(providers, p)
		}
	}

	type loadResult struct {
		adapter    SearchAdapter
		diagnostic *SearchEligibilityDiagnostic
		err        error
	}
	results := make([]loadResult, len(providers))
	sem := make(chan struct{}, credentialReadConcurrency)
	var wg sync.WaitGroup
	for i, p := range providers {
		if err := ctx.Err(); err != nil {
			wg.Wait()
			return nil, nil, err
		}
		wg.Add(1)
		sem <- struct{}{}
		go func(idx int, prov ProviderConfig) {
			defer wg.Done()
			defer func() { <-sem }()
			pid := SearchProviderID(prov.ID)
			if prov.APIKeyFile == nil {
				results[idx] = loadResult{
					diagnostic: &SearchEligibilityDiagnostic{
						Provider: pid,
						Category: "credential",
						Reason:   "credential-not-configured",
					},
				}
				return
			}
			raw, err := readFileWithContext(ctx, deps.ReadTextFile, *prov.APIKeyFile)
			if err != nil {
				if ctx.Err() != nil {
					results[idx] = loadResult{err: ctx.Err()}
					return
				}
				results[idx] = loadResult{
					diagnostic: &SearchEligibilityDiagnostic{
						Provider: pid,
						Category: "credential",
						Reason:   CredentialReadFailureCategory(err),
					},
				}
				return
			}
			key := strings.TrimSpace(raw)
			if key == "" {
				results[idx] = loadResult{
					diagnostic: &SearchEligibilityDiagnostic{
						Provider: pid,
						Category: "credential",
						Reason:   "credential-empty",
					},
				}
				return
			}
			a, err := CreateSearchAdapter(prov, key, SearchAdapterDeps{
				HTTPDo: deps.HTTPDo,
				Now:    deps.Now,
			}, cfg.Retry.DefaultWaitMs)
			if err != nil {
				results[idx] = loadResult{err: err}
				return
			}
			results[idx] = loadResult{adapter: a}
		}(i, p)
	}
	wg.Wait()
	if err := ctx.Err(); err != nil {
		return nil, nil, err
	}
	var adapters []SearchAdapter
	var diagnostics []SearchEligibilityDiagnostic
	for _, r := range results {
		if r.err != nil {
			return nil, nil, r.err
		}
		if r.adapter != nil {
			adapters = append(adapters, r.adapter)
		}
		if r.diagnostic != nil {
			diagnostics = append(diagnostics, *r.diagnostic)
		}
	}
	return adapters, diagnostics, nil
}

func searchProviderFailure(err error, provider SearchProviderID, timedOut bool) *ProviderError {
	var pe *ProviderError
	if errors.As(err, &pe) {
		return pe
	}
	if timedOut || errors.Is(err, context.DeadlineExceeded) {
		return &ProviderError{Provider: string(provider), Category: "timeout", Retryable: true}
	}
	return &ProviderError{Provider: string(provider), Category: "network", Retryable: true}
}

func runSearchAttempt(
	ctx context.Context,
	deadlineCtx context.Context,
	adapter SearchAdapter,
	req NormalizedSearchRequest,
	deadlineAt int64,
	deps SearchRouterDeps,
) (*AdapterSearchResponse, SearchAttempt, error) {
	started := deps.Now()
	retryCount := 0
	for {
		resp, err := adapter.Search(ctx, req)
		if err == nil {
			latency := deps.Now() - started
			if latency < 0 {
				latency = 0
			}
			return &resp, SearchAttempt{
				Provider:   adapter.ID(),
				LatencyMs:  latency,
				RetryCount: retryCount,
				Outcome:    "success",
			}, nil
		}
		if isSearchMappingError(err) {
			return nil, SearchAttempt{}, err
		}
		timedOut := deadlineCtx.Err() != nil
		failure := searchProviderFailure(err, adapter.ID(), timedOut)
		var reqErr *SearchRequestError
		canRetry := retryCount == 0 &&
			errors.As(err, &reqErr) &&
			reqErr.Retryable &&
			reqErr.RetryAfterMs != nil &&
			deps.Now()+int64(*reqErr.RetryAfterMs) < deadlineAt &&
			ctx.Err() == nil
		if canRetry {
			if sleepErr := sleepWithContext(ctx, deps.Sleep, *reqErr.RetryAfterMs); sleepErr != nil {
				interrupted := searchProviderFailure(nil, adapter.ID(), deadlineCtx.Err() != nil)
				latency := deps.Now() - started
				if latency < 0 {
					latency = 0
				}
				return nil, SearchAttempt{
					Provider:   adapter.ID(),
					LatencyMs:  latency,
					RetryCount: retryCount,
					Outcome:    "error",
					Error: &AttemptError{
						Category:  interrupted.Category,
						Retryable: interrupted.Retryable,
					},
				}, nil
			}
			retryCount = 1
			continue
		}
		latency := deps.Now() - started
		if latency < 0 {
			latency = 0
		}
		attErr := &AttemptError{
			Category:  failure.Category,
			Retryable: failure.Retryable,
		}
		if failure.Status != 0 {
			s := failure.Status
			attErr.Status = &s
		}
		return nil, SearchAttempt{
			Provider:   adapter.ID(),
			LatencyMs:  latency,
			RetryCount: retryCount,
			Outcome:    "error",
			Error:      attErr,
		}, nil
	}
}

func exhaustionError(attempts []SearchAttempt, diagnostics []SearchEligibilityDiagnostic) *SearchRoutingError {
	parts := make([]string, 0, len(attempts))
	for _, a := range attempts {
		cat := "unknown"
		status := ""
		if a.Error != nil {
			cat = a.Error.Category
			if a.Error.Status != nil {
				status = fmt.Sprintf("/%d", *a.Error.Status)
			}
		}
		parts = append(parts, fmt.Sprintf("%s:%s%s", a.Provider, cat, status))
	}
	return &SearchRoutingError{
		Message:                fmt.Sprintf("web_search providers exhausted after %d attempt(s): %s", len(attempts), strings.Join(parts, ",")),
		EligibilityDiagnostics: diagnostics,
		Attempts:               attempts,
	}
}

type SearchRouter struct {
	deps SearchRouterDeps
}

func NewSearchRouter(deps SearchRouterDeps) *SearchRouter {
	return &SearchRouter{deps: deps}
}

func (r *SearchRouter) Search(callerCtx context.Context, cfg RuntimeConfig, req NormalizedSearchRequest) (SearchResponse, error) {
	lane := LaneGeneral
	if req.Intent == IntentDiscovery {
		lane = LaneDiscovery
	}
	deadlineMs := cfg.DeadlinesMs.Search
	deadlineAt := r.deps.Now() + int64(deadlineMs)

	deadlineCtx, cancelDeadline := context.WithTimeout(context.Background(), time.Duration(deadlineMs)*time.Millisecond)
	defer cancelDeadline()

	opCtx, cancelOp := context.WithCancel(callerCtx)
	defer cancelOp()
	stopWatch := context.AfterFunc(deadlineCtx, cancelOp)
	defer stopWatch()

	adapters, credDiags, err := loadEligibleSearchAdapters(opCtx, cfg, r.deps)
	if err != nil {
		if callerCtx.Err() != nil {
			return SearchResponse{}, errors.New("web_search request aborted")
		}
		if deadlineCtx.Err() != nil {
			return SearchResponse{}, errors.New("web_search deadline exceeded")
		}
		return SearchResponse{}, err
	}
	if callerCtx.Err() != nil {
		return SearchResponse{}, errors.New("web_search request aborted")
	}

	diagnostics := append([]SearchEligibilityDiagnostic{}, credDiags...)
	eligible := make([]SearchAdapter, 0, len(adapters))
	for _, a := range adapters {
		capDiags := capabilityDiagnostics(a, req, lane)
		diagnostics = append(diagnostics, capDiags...)
		if len(capDiags) == 0 {
			eligible = append(eligible, a)
		}
	}
	if len(eligible) == 0 {
		parts := make([]string, 0, len(diagnostics))
		for _, d := range diagnostics {
			parts = append(parts, fmt.Sprintf("%s:%s", d.Provider, d.Reason))
		}
		suffix := ""
		if len(parts) > 0 {
			suffix = fmt.Sprintf(" (%s)", strings.Join(parts, ","))
		}
		return SearchResponse{}, &SearchRoutingError{
			Message:                fmt.Sprintf("web_search has no eligible %s provider%s", lane, suffix),
			EligibilityDiagnostics: diagnostics,
		}
	}

	remaining := slices.Clone(eligible)
	attempts := []SearchAttempt{}
	initial, err := SelectSearchAdapter(remaining, lane, cfg, r.deps.RNG)
	if err != nil {
		return SearchResponse{}, err
	}
	selected := initial

	for {
		resp, attempt, err := runSearchAttempt(opCtx, deadlineCtx, selected, req, deadlineAt, r.deps)
		if err != nil {
			return SearchResponse{}, err
		}
		attempts = append(attempts, attempt)
		if resp != nil {
			results := resp.Results
			if len(results) > req.MaxResults {
				results = results[:req.MaxResults]
			}
			if results == nil {
				results = []SearchResult{}
			}
			normWarnings := resp.NormalizationWarnings
			if normWarnings == nil {
				normWarnings = []NormalizationWarning{}
			}
			var unsupported []string
			seenHint := map[string]bool{}
			for _, h := range resp.UnsupportedHints {
				if !seenHint[h] {
					seenHint[h] = true
					unsupported = append(unsupported, h)
				}
			}
			if req.Freshness != "" && !selected.Capabilities().Freshness && !seenHint["freshness"] {
				unsupported = append(unsupported, "freshness")
			}
			return SearchResponse{
				RequestID:              r.deps.RequestID(),
				Lane:                   lane,
				InitialProvider:        initial.ID(),
				Provider:               selected.ID(),
				Results:                results,
				Fallback:               selected.ID() != initial.ID(),
				Attempts:               attempts,
				EligibilityDiagnostics: diagnostics,
				ProviderRequestID:      resp.ProviderRequestID,
				ProviderSessionID:      resp.ProviderSessionID,
				Warnings:               resp.Warnings,
				Usage:                  resp.Usage,
				UnsupportedHints:       unsupported,
				NormalizationWarnings:  normWarnings,
				ProviderResultCount:    resp.ProviderResultCount,
				ReturnedResultCount:    len(results),
			}, nil
		}
		if callerCtx.Err() != nil {
			return SearchResponse{}, errors.New("web_search request aborted")
		}
		for i, a := range remaining {
			if a.ID() == selected.ID() {
				remaining = append(remaining[:i], remaining[i+1:]...)
				break
			}
		}
		if len(remaining) == 0 || deadlineCtx.Err() != nil {
			return SearchResponse{}, exhaustionError(attempts, diagnostics)
		}
		selected, err = SelectSearchAdapter(remaining, lane, cfg, r.deps.RNG)
		if err != nil {
			return SearchResponse{}, err
		}
	}
}
